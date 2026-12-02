import XCTest
import os
@testable import MacOSCleaner

final class ScanResourcePolicyTests: XCTestCase {

    // MARK: - Hardware -> Recommended Mode

    func testRecommendedMode_hardwareFixtures() {
        let gb: UInt64 = 1024 * 1024 * 1024

        let m1Base = HardwareProfile(processorName: "Apple M1", isAppleSilicon: true, pCoreCount: 4, eCoreCount: 4, hasPerfLevels: true, physicalMemoryBytes: 8 * gb)
        XCTAssertEqual(ScanResourceMode.recommended(for: m1Base), .economy)

        let m2_16GB = HardwareProfile(processorName: "Apple M2", isAppleSilicon: true, pCoreCount: 4, eCoreCount: 4, hasPerfLevels: true, physicalMemoryBytes: 16 * gb)
        XCTAssertEqual(ScanResourceMode.recommended(for: m2_16GB), .economy)

        let m2Pro = HardwareProfile(processorName: "Apple M2 Pro", isAppleSilicon: true, pCoreCount: 6, eCoreCount: 4, hasPerfLevels: true, physicalMemoryBytes: 16 * gb)
        XCTAssertEqual(ScanResourceMode.recommended(for: m2Pro), .balanced)

        let m2Max = HardwareProfile(processorName: "Apple M2 Max", isAppleSilicon: true, pCoreCount: 12, eCoreCount: 4, hasPerfLevels: true, physicalMemoryBytes: 32 * gb)
        XCTAssertEqual(ScanResourceMode.recommended(for: m2Max), .balanced)

        let intel4 = HardwareProfile(processorName: "Intel Core i5", isAppleSilicon: false, pCoreCount: 4, eCoreCount: 0, hasPerfLevels: false, physicalMemoryBytes: 16 * gb)
        XCTAssertEqual(ScanResourceMode.recommended(for: intel4), .economy)

        let intel8 = HardwareProfile(processorName: "Intel Core i9", isAppleSilicon: false, pCoreCount: 8, eCoreCount: 0, hasPerfLevels: false, physicalMemoryBytes: 32 * gb)
        XCTAssertEqual(ScanResourceMode.recommended(for: intel8), .economy)

        let missingPerfLevels = HardwareProfile.detect(
            sysctlInt: { key in
                if key == "hw.optional.arm64" { return 1 }
                if key == "hw.physicalcpu" { return 8 }
                return nil // hw.perflevel* absent (e.g. VM)
            },
            sysctlString: { key in key == "hw.machine" ? "arm64" : nil },
            physicalMemory: 16 * gb
        )
        XCTAssertFalse(missingPerfLevels.hasPerfLevels)
        XCTAssertEqual(ScanResourceMode.recommended(for: missingPerfLevels), .economy)
    }

    // MARK: - Policy Parameters & Auto-Downgrade

    func testPolicyParametersPerMode() {
        let m2Pro = HardwareProfile(
            processorName: "Apple M2 Pro",
            isAppleSilicon: true,
            pCoreCount: 6,
            eCoreCount: 4,
            hasPerfLevels: true,
            physicalMemoryBytes: 16 * 1024 * 1024 * 1024
        )
        let nominal = SystemPowerState(isLowPowerModeEnabled: false, thermalState: .nominal)

        let economy = ScanResourcePolicy(mode: .economy, hardware: m2Pro, powerState: nominal)
        XCTAssertEqual(economy.effectiveMode, .economy)
        XCTAssertEqual(economy.taskPriority, .background)
        XCTAssertEqual(economy.dispatchQoS, .background)
        XCTAssertEqual(economy.qualityOfService, .background)
        XCTAssertEqual(economy.maxParallelCategories, 1)
        XCTAssertEqual(economy.timeoutMultiplier, 4)

        let balanced = ScanResourcePolicy(mode: .balanced, hardware: m2Pro, powerState: nominal)
        XCTAssertEqual(balanced.effectiveMode, .balanced)
        XCTAssertEqual(balanced.taskPriority, .utility)
        XCTAssertEqual(balanced.dispatchQoS, .utility)
        XCTAssertEqual(balanced.qualityOfService, .utility)
        XCTAssertEqual(balanced.maxParallelCategories, 4)
        XCTAssertEqual(balanced.timeoutMultiplier, 2)

        let power = ScanResourcePolicy(mode: .power, hardware: m2Pro, powerState: nominal)
        XCTAssertEqual(power.effectiveMode, .power)
        XCTAssertEqual(power.taskPriority, .userInitiated)
        XCTAssertEqual(power.dispatchQoS, .userInitiated)
        XCTAssertEqual(power.qualityOfService, .userInitiated)
        XCTAssertEqual(power.maxParallelCategories, 6)
        XCTAssertEqual(power.timeoutMultiplier, 1)
    }

    func testPolicyAutoDowngrade_lowPowerAndThermalState() {
        let hw = HardwareProfile(
            processorName: "Apple M3 Max",
            isAppleSilicon: true,
            pCoreCount: 12,
            eCoreCount: 4,
            hasPerfLevels: true,
            physicalMemoryBytes: 36 * 1024 * 1024 * 1024
        )

        let balancedLowPower = ScanResourcePolicy(
            mode: .balanced,
            hardware: hw,
            powerState: SystemPowerState(isLowPowerModeEnabled: true, thermalState: .nominal)
        )
        XCTAssertEqual(balancedLowPower.effectiveMode, .economy)
        XCTAssertEqual(balancedLowPower.maxParallelCategories, 1)
        XCTAssertEqual(balancedLowPower.timeoutMultiplier, 4)

        let balancedSerious = ScanResourcePolicy(
            mode: .balanced,
            hardware: hw,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .serious)
        )
        XCTAssertEqual(balancedSerious.effectiveMode, .economy)

        let powerSerious = ScanResourcePolicy(
            mode: .power,
            hardware: hw,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .serious)
        )
        XCTAssertEqual(powerSerious.effectiveMode, .power)

        let powerCritical = ScanResourcePolicy(
            mode: .power,
            hardware: hw,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .critical)
        )
        XCTAssertEqual(powerCritical.effectiveMode, .balanced)
        XCTAssertEqual(powerCritical.taskPriority, .utility)
        XCTAssertEqual(powerCritical.timeoutMultiplier, 2)
    }

    // MARK: - Timeouts & ×2 Retry

    func testCleanupTimeoutsScaled() {
        let base = CleanupTimeouts(fast: .seconds(30), system: .seconds(120), full: .seconds(300), scatteredJunk: .seconds(600))
        let x4 = base.scaled(by: 4)
        XCTAssertEqual(x4.fast, .seconds(120))
        XCTAssertEqual(x4.system, .seconds(480))
        XCTAssertEqual(x4.full, .seconds(1200))
        XCTAssertEqual(x4.scatteredJunk, .seconds(2400))
    }

    func testDirectorySizeTimeout_retriesWithDoubleTimeoutAndSucceedsOnSecondAttempt() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let cacheDir = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.example.slow", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

        let attempts = OSAllocatedUnfairLock(initialState: 0)
        let sizeCache = DirectorySizeCache { _, cancelFlag in
            let attempt = attempts.withLock { val -> Int in
                val += 1
                return val
            }
            // Attempt 1 sleeps longer than 80ms timeout; Attempt 2 finishes within 160ms ×2 retry.
            let targetMs = attempt == 1 ? 250 : 20
            let deadline = Date().addingTimeInterval(Double(targetMs) / 1000.0)
            while Date() < deadline {
                if cancelFlag.isCancelled { return nil }
                Thread.sleep(forTimeInterval: 0.005)
            }
            return CachedDirectoryInfo(size: 12 * 1024 * 1024, fileCount: 42, timestamp: Date())
        }

        let powerPolicy = ScanResourcePolicy(
            mode: .power,
            hardware: .baseM1,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .nominal)
        )
        let engine = CleanupEngine(
            commandRunner: MockCommandRunner(),
            fileSystemContext: ctx,
            sizeCache: sizeCache,
            policyProvider: { powerPolicy },
            dynamicCacheSizeTimeout: .milliseconds(80)
        )

        let measurement = await ScanResourcePolicy.$active.withValue(powerPolicy) {
            await engine.getDirectorySizeWithTimeout(cacheDir.path, timeout: .milliseconds(80))
        }
        XCTAssertEqual(measurement, .measured(12 * 1024 * 1024))
        XCTAssertEqual(attempts.withLock { $0 }, 2)
    }

    func testDynamicCacheDiscovery_marksUnknownSizeInsteadOfDroppingAfterBothTimeoutsFail() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let cacheDir = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.example.stuck", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

        let attempts = OSAllocatedUnfairLock(initialState: 0)
        let sizeCache = DirectorySizeCache { _, cancelFlag in
            attempts.withLock { $0 += 1 }
            let deadline = Date().addingTimeInterval(1.0)
            while Date() < deadline {
                if cancelFlag.isCancelled { return nil }
                Thread.sleep(forTimeInterval: 0.005)
            }
            return CachedDirectoryInfo(size: 50 * 1024 * 1024, fileCount: 1, timestamp: Date())
        }

        let powerPolicy = ScanResourcePolicy(
            mode: .power,
            hardware: .baseM1,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .nominal)
        )
        let engine = CleanupEngine(
            commandRunner: MockCommandRunner(),
            fileSystemContext: ctx,
            sizeCache: sizeCache,
            policyProvider: { powerPolicy },
            dynamicCacheSizeTimeout: .milliseconds(40)
        )

        let capturedEvents = CleanupEventBatcher()
        _ = try await engine.scan(categories: [.dynamicCacheDiscovery]) { event in
            capturedEvents.append(event)
        }

        let events = capturedEvents.drain()
        let unknownItem = events.first { event in
            if case .fileItem(let path, _, _, _, _, _, let isSelected, _, _, let isSizeUnknown) = event {
                return path == cacheDir.path && isSizeUnknown && !isSelected
            }
            return false
        }
        XCTAssertNotNil(unknownItem, "Timed-out cache entry must be surfaced with isSizeUnknown = true instead of dropped silently")
        XCTAssertEqual(attempts.withLock { $0 }, 2, "Should try once + one ×2 retry before marking size unknown")
    }

    // MARK: - Settings & Banner Policy

    @MainActor
    func testAppSettings_firstLaunchManualSelectionAndReset() {
        let suiteName = "com.macoscleaner.tests.settings.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults, hardware: .baseM1)
        XCTAssertEqual(settings.scanResourceMode, .economy)
        XCTAssertTrue(settings.scanResourceModeAutoAssigned)
        XCTAssertFalse(settings.hasShownResourceModeBanner)

        settings.selectScanResourceMode(.balanced)
        XCTAssertEqual(settings.scanResourceMode, .balanced)
        XCTAssertFalse(settings.scanResourceModeAutoAssigned)
        XCTAssertTrue(settings.hasShownResourceModeBanner)

        // Reloading from same defaults preserves manual choice and cleared auto-assigned flag.
        let reloaded = AppSettings(defaults: defaults, hardware: .baseM1)
        XCTAssertEqual(reloaded.scanResourceMode, .balanced)
        XCTAssertFalse(reloaded.scanResourceModeAutoAssigned)
        XCTAssertTrue(reloaded.hasShownResourceModeBanner)

        // resetAll restores recommendation and resets banner flags.
        reloaded.resetAll()
        XCTAssertEqual(reloaded.scanResourceMode, .economy)
        XCTAssertTrue(reloaded.scanResourceModeAutoAssigned)
        XCTAssertFalse(reloaded.hasShownResourceModeBanner)
    }

    func testResourceModeBannerPolicy_visibilityMatrix() {
        let eligible: [NavigationItem] = [.cleanup, .uninstaller, .diskSpace, .duplicates]
        let ineligible: [NavigationItem] = [.dashboard, .processes, .startupServices, .privacy, .settings]

        for item in eligible {
            XCTAssertTrue(
                ResourceModeBannerPolicy.shouldShow(
                    selectedItem: item,
                    mode: .economy,
                    isAutoAssigned: true,
                    hasShownBanner: false,
                    isFDASheetPresented: false,
                    isUpdateSheetPresented: false
                ),
                "Expected banner eligible in \(item)"
            )
        }

        for item in ineligible {
            XCTAssertFalse(
                ResourceModeBannerPolicy.shouldShow(
                    selectedItem: item,
                    mode: .economy,
                    isAutoAssigned: true,
                    hasShownBanner: false,
                    isFDASheetPresented: false,
                    isUpdateSheetPresented: false
                ),
                "Expected banner hidden in \(item)"
            )
        }

        // Hidden while FDA or update sheet is open.
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .economy, isAutoAssigned: true,
            hasShownBanner: false, isFDASheetPresented: true, isUpdateSheetPresented: false
        ))
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .economy, isAutoAssigned: true,
            hasShownBanner: false, isFDASheetPresented: false, isUpdateSheetPresented: true
        ))
        // Shown once both sheets close.
        XCTAssertTrue(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .economy, isAutoAssigned: true,
            hasShownBanner: false, isFDASheetPresented: false, isUpdateSheetPresented: false
        ))
        // Never shown again once marked shown, or when mode was manually selected / non-economy.
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .economy, isAutoAssigned: true,
            hasShownBanner: true, isFDASheetPresented: false, isUpdateSheetPresented: false
        ))
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .economy, isAutoAssigned: false,
            hasShownBanner: false, isFDASheetPresented: false, isUpdateSheetPresented: false
        ))
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .balanced, isAutoAssigned: true,
            hasShownBanner: false, isFDASheetPresented: false, isUpdateSheetPresented: false
        ))
    }

    // MARK: - Identical Scan Quality Across All 3 Modes

    func testScanQualityIdenticalAcrossEconomyBalancedAndPower() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let fm = FileManager.default
        let logDir = ctx.homeDirectory.appendingPathComponent("Library/Logs/TestApp", isDirectory: true)
        let cacheDir = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.test.demo", isDirectory: true)
        try fm.createDirectory(at: logDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        try Data(repeating: 0x11, count: 16 * 1024).write(to: logDir.appendingPathComponent("a.log"))
        try Data(repeating: 0x22, count: 6 * 1024 * 1024).write(to: cacheDir.appendingPathComponent("blob.bin"))

        let categories: [CleanupCategory] = [.userLogs, .dynamicCacheDiscovery, .appCaches]
        var snapshotsByMode: [ScanResourceMode: [String: Int64]] = [:]

        for mode in ScanResourceMode.allCases {
            let policy = ScanResourcePolicy(
                mode: mode,
                hardware: .baseM1,
                powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .nominal)
            )
            let engine = CleanupEngine(
                commandRunner: MockCommandRunner(),
                fileSystemContext: ctx,
                policyProvider: { policy }
            )
            let batcher = CleanupEventBatcher()
            _ = try await engine.scan(categories: categories) { event in
                batcher.append(event)
            }

            var found: [String: Int64] = [:]
            for event in batcher.drain() {
                if case .fileItem(let path, let sizeBytes, _, _, _, _, _, _, _, _) = event {
                    found[path] = sizeBytes
                }
            }
            snapshotsByMode[mode] = found
        }

        XCTAssertFalse(snapshotsByMode[.economy]?.isEmpty ?? true)
        XCTAssertEqual(snapshotsByMode[.economy], snapshotsByMode[.balanced])
        XCTAssertEqual(snapshotsByMode[.balanced], snapshotsByMode[.power])
    }

    // MARK: - Shell PATH Caching & CommandCache

    func testProcessCleanupActor_resolvesPathOnceAndCachesCommandExists() async throws {
        let mock = MockCommandRunner()
        mock.runDelay = .zero
        mock.availableCommands = ["brew", "npm"]
        mock.runHandler = { cmd, args in
            if args.first == "-ilc" {
                return CommandResult(
                    stdout: "banner noise\n__MC_PATH_START__/custom/bin:/opt/homebrew/bin__MC_PATH_END__\n",
                    stderr: "",
                    exitCode: 0
                )
            }
            return CommandResult(stdout: "ok", stderr: "", exitCode: 0)
        }

        let actor = ProcessCleanupActor(
            commandRunner: mock,
            environment: ["SHELL": "/bin/zsh", "PATH": "/usr/bin:/bin"],
            homeDirectory: "/Users/test",
            useDirectPathLookup: false
        )

        let path1 = await actor.resolvedUserPath()
        let path2 = await actor.resolvedUserPath()
        XCTAssertEqual(path1, path2)
        XCTAssertTrue(path1.contains("/custom/bin"))

        _ = try await actor.runTool("brew", arguments: ["--cache"])
        _ = try await actor.runTool("npm", arguments: ["config", "get", "cache"])

        let shellProbes = mock.recordedRunCalls.filter { $0.arguments.first == "-ilc" }
        XCTAssertEqual(shellProbes.count, 1, "PATH should be resolved via $SHELL -ilc exactly once")

        let envRuns = mock.recordedRunCalls.filter { $0.command == "/usr/bin/env" }
        XCTAssertEqual(envRuns.count, 2)
        XCTAssertTrue(envRuns.allSatisfy { $0.environment?["PATH"] == path1 })

        // CommandCache deduplicates repeated commandExists checks.
        let exists1 = await actor.commandExists("brew")
        let exists2 = await actor.commandExists("brew")
        let missing1 = await actor.commandExists("nonexistent_tool")
        let missing2 = await actor.commandExists("nonexistent_tool")
        XCTAssertTrue(exists1)
        XCTAssertTrue(exists2)
        XCTAssertFalse(missing1)
        XCTAssertFalse(missing2)
        XCTAssertEqual(mock.commandExistsCallCount, 2, "Each unique command should be checked once via CommandCache")
    }

    func testProcessCleanupActor_directPathLookupFindsExecutableWithZeroSubprocesses() async throws {
        let tempBin = FileManager.default.temporaryDirectory.appendingPathComponent("mc_bin_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempBin, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempBin) }

        let toolURL = tempBin.appendingPathComponent("my_fake_cli")
        try "#!/bin/sh\necho hi\n".write(to: toolURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: toolURL.path)

        let mock = MockCommandRunner()
        mock.runDelay = .zero
        mock.runHandler = { _, args in
            if args.first == "-ilc" {
                return CommandResult(stdout: "__MC_PATH_START__\(tempBin.path)__MC_PATH_END__", stderr: "", exitCode: 0)
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        let actor = ProcessCleanupActor(
            commandRunner: mock,
            environment: ["SHELL": "/bin/zsh", "PATH": tempBin.path],
            homeDirectory: tempBin.path,
            useDirectPathLookup: true
        )

        let found = await actor.commandExists("my_fake_cli")
        let notFound = await actor.commandExists("definitely_missing_cli_xyz")
        XCTAssertTrue(found)
        XCTAssertFalse(notFound)
        XCTAssertEqual(mock.commandExistsCallCount, 0, "Direct PATH executable lookup must not spawn commandExists subprocesses")
    }

    // MARK: - Main Thread: CleanupItemManager Index & CleanupEventBatcher

    func testCleanupItemManager_indexedDeduplicationAndIncrementalSums() {
        let manager = CleanupItemManager()
        let sizes: [Int64] = [
            2 * 1024 * 1024 + 512,
            5 * 1024 * 1024 + 1024,
            10 * 1024 * 1024
        ]

        for (idx, size) in sizes.enumerated() {
            manager.appendFileItem(
                path: "/tmp/group/file_\(idx)",
                sizeBytes: size,
                modificationDate: nil,
                isDirectory: false,
                category: "Caches",
                parentName: "Caches"
            )
        }
        // Duplicate path with different trailing slash / normalization must be ignored.
        manager.appendFileItem(
            path: "/tmp/group//file_1",
            sizeBytes: 99 * 1024 * 1024,
            modificationDate: nil,
            isDirectory: false,
            category: "Caches",
            parentName: "Caches"
        )

        XCTAssertEqual(manager.items.count, 1)
        let group = manager.items[0]
        XCTAssertEqual(group.children.count, 3)

        let expectedBytes = group.children.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let expectedMB = group.children.reduce(0) { $0 + $1.sizeMB }
        XCTAssertEqual(group.sizeBytes, expectedBytes)
        XCTAssertEqual(group.sizeMB, expectedMB)
    }

    func testCleanupEventBatcher_preservesOrderAndDropsNothing() async {
        let batcher = CleanupEventBatcher()
        let total = 500
        for i in 0..<total {
            batcher.append(.log("entry_\(i)"))
        }
        let drained = batcher.drain()
        XCTAssertEqual(drained.count, total)
        for (i, event) in drained.enumerated() {
            if case .log(let msg) = event {
                XCTAssertEqual(msg, "entry_\(i)")
            } else {
                XCTFail("Unexpected event at index \(i)")
            }
        }
        XCTAssertTrue(batcher.drain().isEmpty)
    }

    // MARK: - Cleanup Without Redundant Post-Delete Walk

    func testFileCleanupActor_cleanContentsComputesFreedWithoutPostDeleteWalk() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let targetDir = ctx.homeDirectory.appendingPathComponent("Library/Caches/CleanNoRewalk", isDirectory: true)
        let childDirA = targetDir.appendingPathComponent("subA", isDirectory: true)
        let childDirB = targetDir.appendingPathComponent("subB", isDirectory: true)
        try FileManager.default.createDirectory(at: childDirA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: childDirB, withIntermediateDirectories: true)
        try Data(repeating: 0xAA, count: 4096).write(to: childDirA.appendingPathComponent("a.bin"))
        try Data(repeating: 0xBB, count: 8192).write(to: childDirB.appendingPathComponent("b.bin"))

        let walkedPaths = OSAllocatedUnfairLock<[String]>(initialState: [])
        let sizeCache = DirectorySizeCache { path, _ in
            walkedPaths.withLock { $0.append(path) }
            let size = FileManager.default.getPhysicalDirectorySize(url: URL(fileURLWithPath: path))
            return CachedDirectoryInfo(size: size, fileCount: 1, timestamp: Date())
        }

        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let trashManager = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)
        let fileActor = FileCleanupActor(
            safetyManager: safety,
            sizeCache: sizeCache,
            fileSystemContext: ctx,
            trashManager: trashManager
        )

        let (freed, _, failedCount) = try await fileActor.cleanContents(of: targetDir.path, dryRun: false, bypassTrash: false)
        XCTAssertEqual(failedCount, 0)
        XCTAssertGreaterThan(freed, 0)

        let recorded = walkedPaths.withLock { $0 }
        XCTAssertFalse(recorded.contains(targetDir.path), "Should not perform full parent directory walk before or after delete")
        XCTAssertEqual(Set(recorded), Set([childDirA.path, childDirB.path]), "Each deleted child directory should be measured exactly once before delete")
        XCTAssertEqual(recorded.count, 2)
    }
}
