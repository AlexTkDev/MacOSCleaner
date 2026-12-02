import Darwin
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

        let m3_8GB = HardwareProfile(processorName: "Apple M3", isAppleSilicon: true, pCoreCount: 6, eCoreCount: 4, hasPerfLevels: true, physicalMemoryBytes: 8 * gb)
        XCTAssertEqual(ScanResourceMode.recommended(for: m3_8GB), .economy)

        let m2Pro = HardwareProfile(processorName: "Apple M2 Pro", isAppleSilicon: true, pCoreCount: 6, eCoreCount: 4, hasPerfLevels: true, physicalMemoryBytes: 16 * gb)
        XCTAssertEqual(ScanResourceMode.recommended(for: m2Pro), .power)

        let m2Max = HardwareProfile(processorName: "Apple M2 Max", isAppleSilicon: true, pCoreCount: 12, eCoreCount: 4, hasPerfLevels: true, physicalMemoryBytes: 32 * gb)
        XCTAssertEqual(ScanResourceMode.recommended(for: m2Max), .power)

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

    // MARK: - Policy Parameters, QoS & Auto-Downgrade

    func testPolicyParametersPerMode() {
        let gb: UInt64 = 1024 * 1024 * 1024
        let m2Pro = HardwareProfile(
            processorName: "Apple M2 Pro",
            isAppleSilicon: true,
            pCoreCount: 6,
            eCoreCount: 4,
            hasPerfLevels: true,
            physicalMemoryBytes: 16 * gb
        )
        let m2Max = HardwareProfile(
            processorName: "Apple M2 Max",
            isAppleSilicon: true,
            pCoreCount: 12,
            eCoreCount: 4,
            hasPerfLevels: true,
            physicalMemoryBytes: 32 * gb
        )
        let dualCore = HardwareProfile(
            processorName: "Dual Core",
            isAppleSilicon: true,
            pCoreCount: 2,
            eCoreCount: 2,
            hasPerfLevels: true,
            physicalMemoryBytes: 8 * gb
        )
        let nominal = SystemPowerState(isLowPowerModeEnabled: false, thermalState: .nominal)

        let economy = ScanResourcePolicy(mode: .economy, hardware: m2Pro, powerState: nominal)
        XCTAssertEqual(economy.effectiveMode, .economy)
        XCTAssertEqual(economy.taskPriority, .utility)
        XCTAssertEqual(economy.dispatchQoS, .utility)
        XCTAssertEqual(economy.qualityOfService, .utility)
        XCTAssertEqual(economy.activityOptions, .userInitiatedAllowingIdleSystemSleep)
        XCTAssertEqual(economy.maxParallelCategories, 2) // min(2, max(1, 6 / 2))

        let economySmall = ScanResourcePolicy(mode: .economy, hardware: dualCore, powerState: nominal)
        XCTAssertEqual(economySmall.maxParallelCategories, 1) // min(2, max(1, 2 / 2))

        let power = ScanResourcePolicy(mode: .power, hardware: m2Pro, powerState: nominal)
        XCTAssertEqual(power.effectiveMode, .power)
        XCTAssertEqual(power.taskPriority, .userInitiated)
        XCTAssertEqual(power.dispatchQoS, .userInitiated)
        XCTAssertEqual(power.qualityOfService, .userInitiated)
        XCTAssertEqual(power.activityOptions, .userInitiated)
        XCTAssertEqual(power.maxParallelCategories, 6)

        let powerMax = ScanResourcePolicy(mode: .power, hardware: m2Max, powerState: nominal)
        XCTAssertEqual(powerMax.maxParallelCategories, 8) // capped at 8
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

        let powerLowPower = ScanResourcePolicy(
            mode: .power,
            hardware: hw,
            powerState: SystemPowerState(isLowPowerModeEnabled: true, thermalState: .nominal)
        )
        XCTAssertEqual(powerLowPower.effectiveMode, .economy)
        XCTAssertEqual(powerLowPower.taskPriority, .utility)
        XCTAssertEqual(powerLowPower.maxParallelCategories, 2)

        let powerFair = ScanResourcePolicy(
            mode: .power,
            hardware: hw,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .fair)
        )
        XCTAssertEqual(powerFair.effectiveMode, .power)

        let powerSerious = ScanResourcePolicy(
            mode: .power,
            hardware: hw,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .serious)
        )
        XCTAssertEqual(powerSerious.effectiveMode, .economy)
        XCTAssertEqual(powerSerious.dispatchQoS, .utility)

        let powerCritical = ScanResourcePolicy(
            mode: .power,
            hardware: hw,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .critical)
        )
        XCTAssertEqual(powerCritical.effectiveMode, .economy)
    }

    func testBlockingIO_executesAtPolicyQoS() async {
        let nominal = SystemPowerState(isLowPowerModeEnabled: false, thermalState: .nominal)
        let economy = ScanResourcePolicy(mode: .economy, hardware: .baseM1, powerState: nominal)
        let power = ScanResourcePolicy(mode: .power, hardware: .baseM1, powerState: nominal)

        let economyQoS = await BlockingIO.run(qos: economy.dispatchQoS) { _ in
            qos_class_self()
        }
        let powerQoS = await BlockingIO.run(qos: power.dispatchQoS) { _ in
            qos_class_self()
        }

        XCTAssertEqual(economyQoS, QOS_CLASS_UTILITY)
        XCTAssertEqual(powerQoS, QOS_CLASS_USER_INITIATED)
    }

    // MARK: - Timeouts, Category Retry & Unknown Size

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
            // Attempt 1 sleeps longer than 150ms base timeout; Attempt 2 finishes well within 300ms ×2 retry.
            let targetMs = attempt == 1 ? 450 : 20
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
            dynamicCacheSizeTimeout: .milliseconds(150)
        )

        let measurement = await ScanResourcePolicy.$active.withValue(powerPolicy) {
            await engine.getDirectorySizeWithTimeout(cacheDir.path, timeout: .milliseconds(150))
        }
        XCTAssertEqual(measurement, .measured(12 * 1024 * 1024))
        XCTAssertEqual(attempts.withLock { $0 }, 2)
    }

    func testCleanupEngine_retriesTimedOutCategoryOnceSequentiallyWithDoubleTimeout() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        // First call sleeps past 120ms timeout; sequential retry with 240ms timeout succeeds quickly.
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let mock = MockCommandRunner()
        mock.runDelay = .zero
        mock.availableCommands = ["dscacheutil", "killall"]
        mock.runHandler = { command, _ in
            guard command == "/usr/bin/dscacheutil" else {
                return CommandResult(stdout: "", stderr: "", exitCode: 0)
            }
            let attempt = calls.withLock { count -> Int in
                count += 1
                return count
            }
            if attempt == 1 {
                try await Task.sleep(for: .milliseconds(350))
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        let powerPolicy = ScanResourcePolicy(
            mode: .power,
            hardware: .baseM1,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .nominal)
        )
        let engine = CleanupEngine(
            commandRunner: mock,
            timeouts: CleanupTimeouts(fast: .milliseconds(120)),
            fileSystemContext: ctx,
            policyProvider: { powerPolicy }
        )

        let events = CleanupEventBatcher()
        let results = try await engine.run(categories: [.appCaches, .dnsFlush], dryRun: false) { event in
            events.append(event)
        }

        let logged = events.drain().compactMap { event -> String? in
            if case .log(let msg) = event { return msg }
            return nil
        }

        XCTAssertEqual(calls.withLock { $0 }, 2, "Timed-out category should run main pass + 1 sequential retry")
        XCTAssertTrue(logged.contains { $0.contains("retrying after timeout") })
        XCTAssertFalse(logged.contains { $0.contains("timed out") && $0.contains("skipped") })
        XCTAssertTrue(results.allSatisfy { $0.failedCount == 0 })
    }

    func testCleanupEngine_logsSkippedOnlyAfterRetryAlsoTimesOut() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let calls = OSAllocatedUnfairLock(initialState: 0)
        let mock = MockCommandRunner()
        mock.runDelay = .zero
        mock.availableCommands = ["dscacheutil"]
        mock.runHandler = { command, _ in
            if command == "/usr/bin/dscacheutil" {
                calls.withLock { $0 += 1 }
                try await Task.sleep(for: .milliseconds(500))
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        let engine = CleanupEngine(
            commandRunner: mock,
            timeouts: CleanupTimeouts(fast: .milliseconds(60)),
            fileSystemContext: ctx
        )

        let events = CleanupEventBatcher()
        let results = try await engine.run(categories: [.dnsFlush], dryRun: false) { event in
            events.append(event)
        }

        let logged = events.drain().compactMap { event -> String? in
            if case .log(let msg) = event { return msg }
            return nil
        }
        XCTAssertEqual(calls.withLock { $0 }, 2, "Should try main pass and exactly one retry before giving up")
        XCTAssertEqual(logged.filter { $0.contains("timed out") && $0.contains("skipped") }.count, 1)
        XCTAssertEqual(results.first?.failedCount, 1)
        XCTAssertEqual(results.first?.skippedCount, 1)
    }

    func testProcessCleanupActor_runToolRetriesOnTimeoutOnlyWhenEnabled() async throws {
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let timeouts = OSAllocatedUnfairLock<[Duration]>(initialState: [])

        let mock = MockCommandRunner()
        mock.runDelay = .zero
        mock.runHandler = { _, _ in
            let attempt = calls.withLock { count -> Int in
                count += 1
                return count
            }
            if attempt == 1 {
                throw CommandRunnerError.timeout
            }
            return CommandResult(stdout: "/opt/homebrew/Caches\n", stderr: "", exitCode: 0)
        }

        let probeEnv = UserShellEnvironment(
            baseEnvironment: ["SHELL": "/bin/zsh", "PATH": "/usr/bin:/bin"],
            homeDirectory: "/Users/test",
            probe: { _, _, _, _, _ in
                CommandResult(
                    stdout: "__MC_ENV_START__PATH=/opt/homebrew/bin:/usr/bin\0__MC_ENV_END____MC_FN_START____MC_FN_END__",
                    stderr: "",
                    exitCode: 0
                )
            }
        )
        let actor = ProcessCleanupActor(commandRunner: mock, shellEnvironment: probeEnv)

        let retried = try await actor.runTool("brew", arguments: ["--cache"], timeout: .seconds(5), retryOnTimeout: true)
        XCTAssertEqual(retried.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "/opt/homebrew/Caches")
        XCTAssertEqual(calls.withLock { $0 }, 2)
        XCTAssertEqual(mock.recordedRunCalls.map(\.timeout), [.seconds(5), .seconds(10)])

        // Destructive call with retryOnTimeout: false must fail immediately without retry.
        calls.withLock { $0 = 0 }
        timeouts.withLock { $0.removeAll() }
        do {
            _ = try await actor.runTool("brew", arguments: ["cleanup"], timeout: .seconds(5), retryOnTimeout: false)
            XCTFail("Expected CommandRunnerError.timeout")
        } catch CommandRunnerError.timeout {
            XCTAssertEqual(calls.withLock { $0 }, 1)
        }
    }

    func testDynamicCacheDiscovery_unknownSizeDryRunAndCleanupContract() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let cachesRoot = ctx.homeDirectory.appendingPathComponent("Library/Caches", isDirectory: true)
        let safeStuckDir = cachesRoot.appendingPathComponent("com.example.stuck", isDirectory: true)
        let unsafeStuckDir = cachesRoot.appendingPathComponent("WeirdCustomCache", isDirectory: true)
        try FileManager.default.createDirectory(at: safeStuckDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: unsafeStuckDir, withIntermediateDirectories: true)
        let payloadSize = 4096
        try Data(repeating: 0xAA, count: payloadSize).write(to: safeStuckDir.appendingPathComponent("blob.bin"))
        try Data(repeating: 0xBB, count: payloadSize).write(to: unsafeStuckDir.appendingPathComponent("data.bin"))

        let attemptsByPath = OSAllocatedUnfairLock<[String: Int]>(initialState: [:])
        let sizeCache = DirectorySizeCache { path, cancelFlag in
            let attempt = attemptsByPath.withLock { dict -> Int in
                let next = (dict[path] ?? 0) + 1
                dict[path] = next
                return next
            }
            // Attempts 1 and 2 simulate stuck dry-run sizing; attempt 3 (during cleanup removal) returns physical size.
            if attempt <= 2 {
                let deadline = Date().addingTimeInterval(1.0)
                while Date() < deadline {
                    if cancelFlag.isCancelled { return nil }
                    Thread.sleep(forTimeInterval: 0.005)
                }
            }
            let size = FileManager.default.getPhysicalDirectorySize(url: URL(fileURLWithPath: path))
            return CachedDirectoryInfo(size: size, fileCount: 1, timestamp: Date())
        }

        let engine = CleanupEngine(
            commandRunner: MockCommandRunner(),
            fileSystemContext: ctx,
            sizeCache: sizeCache,
            dynamicCacheSizeTimeout: .milliseconds(50)
        )

        // 1. Dry run: safe reverse-DNS -> selectable fileItem (unselected); unsafe -> non-deletable preview.
        let dryEvents = CleanupEventBatcher()
        _ = try await engine.scan(categories: [.dynamicCacheDiscovery]) { event in
            dryEvents.append(event)
        }

        let events = dryEvents.drain()
        let safeItem = events.first { event in
            if case .fileItem(let path, _, _, _, _, let parent, let isSelected, _, _, let isSizeUnknown) = event {
                return path == safeStuckDir.path && parent == "Review manually" && !isSelected && isSizeUnknown
            }
            return false
        }
        XCTAssertNotNil(safeItem, "Safe reverse-DNS unknown-size cache must appear as unselected fileItem")

        let unsafePreview = events.first { event in
            if case .preview(let label, _, let deletable, let parent, _) = event {
                return label.hasPrefix("WeirdCustomCache") && !deletable && parent == "Review manually"
            }
            return false
        }
        XCTAssertNotNil(unsafePreview, "Non-safe-pattern unknown-size cache must appear as non-deletable preview")

        let unsafeAttemptsAfterScan = attemptsByPath.withLock { $0[unsafeStuckDir.path] ?? 0 }

        // 2. Cleanup: selected safe path is measured once more (attempt 3 returns a size) and removed.
        //    The unselected entry is not measured again.
        var cleanupOptions = CleanupOptions()
        cleanupOptions.selectedPaths = [CleanupItemManager.selectionKey(safeStuckDir.path)]

        let cleanEvents = CleanupEventBatcher()
        let results = try await engine.run(categories: [.dynamicCacheDiscovery], dryRun: false, options: cleanupOptions) { event in
            cleanEvents.append(event)
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: safeStuckDir.path), "Selected safe unknown-size path must be removed")
        XCTAssertTrue(FileManager.default.fileExists(atPath: unsafeStuckDir.path), "Unsafe unknown-size path must never be removed")
        XCTAssertGreaterThan(results.first?.freedBytes ?? 0, 0, "Actual freed bytes must be counted for unknown-size deletion")

        let cleanLogs = cleanEvents.drain().compactMap { event -> String? in
            if case .log(let msg) = event { return msg }
            return nil
        }
        let unsafeAttempts = attemptsByPath.withLock { $0[unsafeStuckDir.path] ?? 0 }
        XCTAssertEqual(unsafeAttempts, unsafeAttemptsAfterScan, "Unselected cache must not be measured during cleanup")
        XCTAssertFalse(
            cleanLogs.contains { $0.contains("WeirdCustomCache") },
            "Unselected cache is skipped silently: \(cleanLogs)"
        )
        XCTAssertFalse(
            cleanLogs.contains { $0.contains("⚠️") && $0.contains("Dynamic cache discovery") },
            "Unselected cache must not look like a failed deletion: \(cleanLogs)"
        )
    }

    // MARK: - Settings Migration & Banner Policy

    @MainActor
    func testAppSettings_firstLaunchManualSelectionAndReset() {
        let suiteName = "com.macoscleaner.tests.settings.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults, hardware: .baseM1, policyCenter: nil)
        XCTAssertEqual(settings.scanResourceMode, .economy)
        XCTAssertTrue(settings.scanResourceModeAutoAssigned)
        XCTAssertFalse(settings.hasShownResourceModeBanner)

        settings.selectScanResourceMode(.power)
        XCTAssertEqual(settings.scanResourceMode, .power)
        XCTAssertFalse(settings.scanResourceModeAutoAssigned)
        XCTAssertTrue(settings.hasShownResourceModeBanner)

        let reloaded = AppSettings(defaults: defaults, hardware: .baseM1, policyCenter: nil)
        XCTAssertEqual(reloaded.scanResourceMode, .power)
        XCTAssertFalse(reloaded.scanResourceModeAutoAssigned)
        XCTAssertTrue(reloaded.hasShownResourceModeBanner)

        reloaded.resetAll()
        XCTAssertEqual(reloaded.scanResourceMode, .economy)
        XCTAssertTrue(reloaded.scanResourceModeAutoAssigned)
        XCTAssertFalse(reloaded.hasShownResourceModeBanner)
    }

    @MainActor
    func testAppSettings_migratesLegacyBalancedModeToRecommendedWithoutTouchingBanner() {
        let suiteName = "com.macoscleaner.tests.migration.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set("balanced", forKey: "settings_scanResourceMode")
        defaults.set(true, forKey: "settings_hasShownResourceModeBanner")

        let migratedM1 = AppSettings(defaults: defaults, hardware: .baseM1, policyCenter: nil)
        XCTAssertEqual(migratedM1.scanResourceMode, .economy)
        XCTAssertTrue(migratedM1.scanResourceModeAutoAssigned)
        XCTAssertTrue(migratedM1.hasShownResourceModeBanner, "Migration must preserve existing hasShownResourceModeBanner flag")

        let m2Pro = HardwareProfile(
            processorName: "Apple M2 Pro",
            isAppleSilicon: true,
            pCoreCount: 6,
            eCoreCount: 4,
            hasPerfLevels: true,
            physicalMemoryBytes: 16 * 1024 * 1024 * 1024
        )
        defaults.set("balanced", forKey: "settings_scanResourceMode")
        defaults.set(false, forKey: "settings_hasShownResourceModeBanner")

        let migratedPro = AppSettings(defaults: defaults, hardware: m2Pro, policyCenter: nil)
        XCTAssertEqual(migratedPro.scanResourceMode, .power)
        XCTAssertTrue(migratedPro.scanResourceModeAutoAssigned)
        XCTAssertFalse(migratedPro.hasShownResourceModeBanner)
    }

    @MainActor
    func testResourceModeBannerPolicy_visibilityMatrixAndIntelMessage() {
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

        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .economy, isAutoAssigned: true,
            hasShownBanner: false, isFDASheetPresented: true, isUpdateSheetPresented: false
        ))
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .economy, isAutoAssigned: true,
            hasShownBanner: false, isFDASheetPresented: false, isUpdateSheetPresented: true
        ))
        XCTAssertTrue(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .economy, isAutoAssigned: true,
            hasShownBanner: false, isFDASheetPresented: false, isUpdateSheetPresented: false
        ))
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .economy, isAutoAssigned: true,
            hasShownBanner: true, isFDASheetPresented: false, isUpdateSheetPresented: false
        ))
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .economy, isAutoAssigned: false,
            hasShownBanner: false, isFDASheetPresented: false, isUpdateSheetPresented: false
        ))
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup, mode: .power, isAutoAssigned: true,
            hasShownBanner: false, isFDASheetPresented: false, isUpdateSheetPresented: false
        ))

        LanguageManager.testingLock.lock()
        defer { LanguageManager.testingLock.unlock() }
        LanguageManager.shared.setLanguage(.english)

        let intelMessage = ResourceModeBannerPolicy.message(for: .intel)
        XCTAssertTrue(intelMessage.contains("Intel"))
        XCTAssertTrue(intelMessage.contains("Power"))
        let m1Message = ResourceModeBannerPolicy.message(for: .baseM1)
        XCTAssertTrue(m1Message.contains("Apple M1"))
        XCTAssertTrue(m1Message.contains("4"))
    }

    // MARK: - Identical Scan Quality Across Economy & Power

    func testScanQualityIdenticalAcrossEconomyAndPower() async throws {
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
        XCTAssertEqual(snapshotsByMode[.economy], snapshotsByMode[.power])
    }

    // MARK: - UserShellEnvironment & ProcessCleanupActor

    func testUserShellEnvironment_parsesNoisyProfileOutputAndSingleFlightDeduplicatesProbes() async {
        let probeCalls = OSAllocatedUnfairLock(initialState: 0)
        let payload = [
            "Welcome to oh-my-zsh!",
            "MOTD noise before marker",
            UserShellEnvironment.envStartMarker +
                "PATH=/custom/nvm/bin:/opt/homebrew/bin\0HOMEBREW_CACHE=/Volumes/Fast/brew-cache\0" +
                UserShellEnvironment.envEndMarker,
            UserShellEnvironment.fnStartMarker +
                "nvm\nmy_alias\n" +
                UserShellEnvironment.fnEndMarker,
            "Trailing profile noise"
        ].joined(separator: "\n")

        let shellEnv = UserShellEnvironment(
            baseEnvironment: ["SHELL": "/bin/zsh", "PATH": "/usr/bin:/bin"],
            homeDirectory: "/Users/test",
            probe: { _, _, _, qos, timeout in
                probeCalls.withLock { $0 += 1 }
                XCTAssertEqual(qos, .userInitiated)
                XCTAssertEqual(timeout, .seconds(10))
                try await Task.sleep(for: .milliseconds(30))
                return CommandResult(stdout: payload, stderr: "", exitCode: 0)
            }
        )

        async let e1 = shellEnv.resolvedEnvironment()
        async let e2 = shellEnv.resolvedEnvironment()
        async let e3 = shellEnv.resolvedEnvironment()
        let (env1, env2, env3) = await (e1, e2, e3)

        XCTAssertEqual(probeCalls.withLock { $0 }, 1, "Single-flight probe must share one execution across concurrent callers")
        XCTAssertEqual(env1, env2)
        XCTAssertEqual(env2, env3)
        XCTAssertEqual(env1["HOMEBREW_CACHE"], "/Volumes/Fast/brew-cache")
        XCTAssertTrue(env1["PATH"]?.contains("/custom/nvm/bin") ?? false)
    }

    func testUserShellEnvironment_timeoutFallbackIsNotCachedAndRetriesOnNextRequest() async {
        let probeCalls = OSAllocatedUnfairLock(initialState: 0)
        let shellEnv = UserShellEnvironment(
            baseEnvironment: ["SHELL": "/bin/zsh", "PATH": "/usr/bin"],
            homeDirectory: "/Users/test",
            fallbackRetryInterval: .zero,
            probe: { _, _, _, _, _ in
                let call = probeCalls.withLock { count -> Int in
                    count += 1
                    return count
                }
                if call == 1 {
                    throw CommandRunnerError.timeout
                }
                let out = UserShellEnvironment.envStartMarker +
                    "PATH=/recovered/bin\0GOCACHE=/tmp/go-cache\0" +
                    UserShellEnvironment.envEndMarker
                return CommandResult(stdout: out, stderr: "", exitCode: 0)
            }
        )

        let fallback = await shellEnv.resolvedEnvironment()
        XCTAssertTrue(fallback["PATH"]?.contains("/opt/homebrew/bin") ?? false)
        XCTAssertNil(fallback["GOCACHE"])

        // A zero retry interval expires the fallback immediately, so the next call probes again.
        let recovered = await shellEnv.resolvedEnvironment()
        XCTAssertEqual(probeCalls.withLock { $0 }, 2)
        XCTAssertEqual(recovered["GOCACHE"], "/tmp/go-cache")
        XCTAssertTrue(recovered["PATH"]?.contains("/recovered/bin") ?? false)

        // Third call hits session cache.
        _ = await shellEnv.resolvedEnvironment()
        XCTAssertEqual(probeCalls.withLock { $0 }, 2)
    }

    func testUserShellEnvironment_mergesHomebrewGoNpmVariablesIntoRunToolEnvironment() async throws {
        let tempBin = FileManager.default.temporaryDirectory.appendingPathComponent("mc_envbin_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempBin, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempBin) }

        for tool in ["brew", "go", "npm"] {
            let toolURL = tempBin.appendingPathComponent(tool)
            try "#!/bin/sh\nexit 0\n".write(to: toolURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: toolURL.path)
        }

        let envPayload = UserShellEnvironment.envStartMarker + [
            "PATH=\(tempBin.path):/usr/bin",
            "HOMEBREW_CACHE=/custom/hb-cache",
            "GOCACHE=/custom/go-build",
            "npm_config_cache=/custom/npm-cache"
        ].joined(separator: "\0") + "\0" + UserShellEnvironment.envEndMarker

        let shellEnv = UserShellEnvironment(
            baseEnvironment: ["SHELL": "/bin/zsh", "PATH": "/usr/bin", "LANG": "en_US.UTF-8"],
            homeDirectory: "/Users/test",
            probe: { _, _, _, _, _ in
                CommandResult(stdout: envPayload, stderr: "", exitCode: 0)
            }
        )

        let mock = MockCommandRunner()
        mock.runDelay = .zero
        let actor = ProcessCleanupActor(commandRunner: mock, shellEnvironment: shellEnv)

        _ = try await actor.runTool("brew", arguments: ["--cache"])

        let envCall = mock.recordedRunCalls.first { $0.command == "/usr/bin/env" }
        XCTAssertEqual(envCall?.environment?["HOMEBREW_CACHE"], "/custom/hb-cache")
        XCTAssertEqual(envCall?.environment?["GOCACHE"], "/custom/go-build")
        XCTAssertEqual(envCall?.environment?["npm_config_cache"], "/custom/npm-cache")
        XCTAssertEqual(envCall?.environment?["LANG"], "en_US.UTF-8")
        XCTAssertTrue(envCall?.environment?["PATH"]?.contains(tempBin.path) ?? false)
    }

    func testUserShellEnvironment_shellFunctionFallbackExecutesViaLoginShell() async throws {
        let payload =
            UserShellEnvironment.envStartMarker + "PATH=/usr/bin:/bin\0" + UserShellEnvironment.envEndMarker +
            UserShellEnvironment.fnStartMarker + "nvm\n" + UserShellEnvironment.fnEndMarker

        let shellEnv = UserShellEnvironment(
            baseEnvironment: ["SHELL": "/bin/zsh", "PATH": "/usr/bin:/bin"],
            homeDirectory: "/Users/test",
            probe: { _, _, _, _, _ in
                CommandResult(stdout: payload, stderr: "", exitCode: 0)
            }
        )

        let resolution = await shellEnv.resolveTool("nvm")
        XCTAssertEqual(resolution, .shellFunction)
        let exists = await shellEnv.commandExists("nvm")
        XCTAssertTrue(exists)

        let mock = MockCommandRunner()
        mock.runDelay = .zero
        let actor = ProcessCleanupActor(commandRunner: mock, shellEnvironment: shellEnv)

        _ = try await actor.runTool("nvm", arguments: ["cache", "clear"])

        let shellCall = mock.recordedRunCalls.first { $0.command == "/bin/zsh" && $0.arguments.first == "-ilc" }
        XCTAssertNotNil(shellCall, "Shell function tools should execute via $SHELL -ilc")
        XCTAssertTrue(shellCall?.arguments.last?.contains("'nvm'") ?? false)
        XCTAssertTrue(shellCall?.arguments.last?.contains("'clear'") ?? false)
    }

    func testUserShellEnvironment_fishAndNushellPaths() async throws {
        let fishEnv = UserShellEnvironment(
            baseEnvironment: ["SHELL": "/opt/homebrew/bin/fish", "PATH": "/usr/bin"],
            homeDirectory: "/Users/test",
            probe: { command, args, _, _, _ in
                XCTAssertEqual(command, "/opt/homebrew/bin/fish")
                XCTAssertEqual(args, ["-l", "-c", "command -v 'npm' >/dev/null 2>&1"])
                return CommandResult(stdout: "", stderr: "", exitCode: 0)
            }
        )
        let fishKind = await fishEnv.userShell.kind
        XCTAssertEqual(fishKind, .fish)
        let fishFound = await fishEnv.commandExists("npm")
        XCTAssertTrue(fishFound)

        let mockFish = MockCommandRunner()
        mockFish.runDelay = .zero
        let fishActor = ProcessCleanupActor(commandRunner: mockFish, shellEnvironment: fishEnv)
        _ = try await fishActor.runTool("npm", arguments: ["config", "get", "a'b\\c"])
        XCTAssertEqual(mockFish.recordedRunCalls.first?.command, "/opt/homebrew/bin/fish")
        XCTAssertEqual(mockFish.recordedRunCalls.first?.arguments, ["-l", "-c", "'npm' 'config' 'get' 'a\\'b\\\\c'"])

        let nuEnv = UserShellEnvironment(
            baseEnvironment: ["SHELL": "/opt/homebrew/bin/nu", "PATH": "/usr/bin"],
            homeDirectory: "/Users/test",
            probe: { command, args, _, _, _ in
                XCTAssertEqual(command, "/opt/homebrew/bin/nu")
                XCTAssertEqual(args, ["-l", "-c", "which \"pnpm\" | is-not-empty"])
                return CommandResult(stdout: "true\n", stderr: "", exitCode: 0)
            }
        )
        let nuKind = await nuEnv.userShell.kind
        XCTAssertEqual(nuKind, .nu)
        let nuFound = await nuEnv.commandExists("pnpm")
        XCTAssertTrue(nuFound)

        let mockNu = MockCommandRunner()
        mockNu.runDelay = .zero
        let nuActor = ProcessCleanupActor(commandRunner: mockNu, shellEnvironment: nuEnv)
        _ = try await nuActor.runTool("pnpm", arguments: ["store", "a\"b\\c"])
        XCTAssertEqual(mockNu.recordedRunCalls.first?.command, "/opt/homebrew/bin/nu")
        XCTAssertEqual(
            mockNu.recordedRunCalls.first?.arguments,
            ["-l", "-c", "pnpm \"store\" \"a\\\"b\\\\c\""]
        )

        do {
            _ = try await nuActor.runTool("pnpm;rm", arguments: [])
            XCTFail("Unsafe nushell command names must be rejected")
        } catch CommandRunnerError.invalidExecutable {
        }

        let nuMissing = UserShellEnvironment(
            baseEnvironment: ["SHELL": "/opt/homebrew/bin/nu", "PATH": "/usr/bin"],
            homeDirectory: "/Users/test",
            probe: { _, _, _, _, _ in
                CommandResult(stdout: "false\n", stderr: "", exitCode: 0)
            }
        )
        let missing = await nuMissing.resolveTool("nope")
        XCTAssertEqual(missing, .missing)
    }

    func testProcessCleanupActor_commandCacheDeduplicatesCommandExists() async {
        let mock = MockCommandRunner()
        mock.runDelay = .zero
        mock.availableCommands = ["brew"]

        let actor = ProcessCleanupActor(commandRunner: mock)

        let exists1 = await actor.commandExists("brew")
        let exists2 = await actor.commandExists("brew")
        let missing1 = await actor.commandExists("nonexistent_tool")
        let missing2 = await actor.commandExists("nonexistent_tool")
        XCTAssertTrue(exists1)
        XCTAssertTrue(exists2)
        XCTAssertFalse(missing1)
        XCTAssertFalse(missing2)
        XCTAssertEqual(mock.recordedCommandExistsCalls.filter { $0 == "brew" }.count, 1)
        XCTAssertEqual(mock.recordedCommandExistsCalls.filter { $0 == "nonexistent_tool" }.count, 2, "A missing tool must be rechecked")

        mock.availableCommands.insert("nonexistent_tool")
        let recovered = await actor.commandExists("nonexistent_tool")
        let cached = await actor.commandExists("nonexistent_tool")
        XCTAssertTrue(recovered)
        XCTAssertTrue(cached)
        XCTAssertEqual(mock.recordedCommandExistsCalls.filter { $0 == "nonexistent_tool" }.count, 3)
    }

    // MARK: - Concurrency & Race Guards

    func testDirectorySizeCache_idempotentWaiterReleasePreservesSecondWaiter() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let targetDir = ctx.homeDirectory.appendingPathComponent("Library/Caches/SharedWalk", isDirectory: true)
        try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)

        let cache = DirectorySizeCache { _, cancelFlag in
            let deadline = Date().addingTimeInterval(0.15)
            while Date() < deadline {
                if cancelFlag.isCancelled { return nil }
                Thread.sleep(forTimeInterval: 0.005)
            }
            return CachedDirectoryInfo(size: 7_654_321, fileCount: 3, timestamp: Date())
        }

        let cancelledTask = Task {
            await cache.getSizeIfCompleted(for: targetDir.path)
        }
        let survivingTask = Task {
            await cache.getSizeIfCompleted(for: targetDir.path)
        }

        // Wait briefly so both waiters attach to the single in-flight walk, then cancel the first waiter.
        try await Task.sleep(for: .milliseconds(30))
        cancelledTask.cancel()

        let firstResult = await cancelledTask.value
        let secondResult = await survivingTask.value

        XCTAssertNil(firstResult)
        XCTAssertEqual(secondResult, 7_654_321, "Cancelling one waiter must not double-release and abort the surviving waiter")
    }

    @MainActor
    func testCleanupCoordinator_cancelStopsFlushAndIgnoresStaleRun() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let suiteName = "com.macoscleaner.tests.coord.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults, hardware: .baseM1, policyCenter: nil)
        settings.emptyTrashDuringCleanup = false

        let cachesDir = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.example.slowcoord", isDirectory: true)
        try FileManager.default.createDirectory(at: cachesDir, withIntermediateDirectories: true)

        let sizingEntered = OSAllocatedUnfairLock(initialState: false)
        let sizeCache = DirectorySizeCache { _, cancelFlag in
            sizingEntered.withLock { $0 = true }
            let deadline = Date().addingTimeInterval(0.4)
            while Date() < deadline {
                if cancelFlag.isCancelled { return nil }
                Thread.sleep(forTimeInterval: 0.005)
            }
            return CachedDirectoryInfo(size: 10 * 1024 * 1024, fileCount: 1, timestamp: Date())
        }

        let engine = CleanupEngine(
            commandRunner: MockCommandRunner(),
            fileSystemContext: ctx,
            sizeCache: sizeCache
        )
        let itemManager = CleanupItemManager()
        let coordinator = CleanupCoordinator(
            engine: engine,
            journal: TransactionJournal(),
            settings: settings,
            itemManager: itemManager
        )

        var options = CleanupOptions()
        options.targetCategories = [.dynamicCacheDiscovery]
        coordinator.startScan(options: options)

        for _ in 0..<200 where coordinator.state != .scanning || !sizingEntered.withLock({ $0 }) {
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertEqual(coordinator.state, .scanning)
        coordinator.cancel()
        XCTAssertEqual(coordinator.state, .cancelled)

        // Wait past sizing and flush interval to ensure no late flush mutates state/logs/items.
        try await Task.sleep(for: .milliseconds(450))
        XCTAssertEqual(coordinator.state, .cancelled)
        XCTAssertTrue(itemManager.items.isEmpty)
        XCTAssertTrue(coordinator.scriptLogs.isEmpty)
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

    func testDynamicCacheDiscovery_selectedUnknownSizeDeletesWithoutUnboundedWalk() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let target = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.example.unknown", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try Data(repeating: 0xAB, count: 4096).write(to: target.appendingPathComponent("blob.bin"))

        let sizeCache = DirectorySizeCache { _, cancelFlag in
            while !cancelFlag.isCancelled {
                Thread.sleep(forTimeInterval: 0.01)
            }
            return nil
        }
        let engine = CleanupEngine(
            commandRunner: MockCommandRunner(),
            fileSystemContext: ctx,
            sizeCache: sizeCache,
            dynamicCacheSizeTimeout: .milliseconds(40)
        )
        var options = CleanupOptions()
        options.selectedPaths = [CleanupItemManager.selectionKey(target.path)]

        let events = CleanupEventBatcher()
        let started = Date()
        let results = try await engine.run(categories: [.dynamicCacheDiscovery], dryRun: false, options: options) { event in
            events.append(event)
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 3, "Deletion must stay inside the size timeout")
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        XCTAssertEqual(results.first?.removedCount, 1)
        XCTAssertEqual(results.first?.freedBytes, 0)

        let logs = events.drain().compactMap { event -> String? in
            if case .log(let message) = event { return message }
            return nil
        }
        XCTAssertTrue(logs.contains { $0.contains("size unknown") }, "Unknown-size removal must say so: \(logs)")
    }

    func testDynamicCacheDiscovery_skipsProtectedFontAndIconCaches() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let fontCache = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.apple.FontRegistry", isDirectory: true)
        try FileManager.default.createDirectory(at: fontCache, withIntermediateDirectories: true)
        try Data(repeating: 0xCC, count: 4096).write(to: fontCache.appendingPathComponent("font.bin"))

        let engine = CleanupEngine(commandRunner: MockCommandRunner(), fileSystemContext: ctx)
        let events = CleanupEventBatcher()
        _ = try await engine.scan(categories: [.dynamicCacheDiscovery]) { event in
            events.append(event)
        }
        let mentionsFont = events.drain().contains { event in
            switch event {
            case .fileItem(let path, _, _, _, _, _, _, _, _, _):
                return path.contains("FontRegistry")
            case .preview(let label, _, _, _, _):
                return label.contains("FontRegistry")
            default:
                return false
            }
        }
        XCTAssertFalse(mentionsFont)

        _ = try await engine.run(categories: [.dynamicCacheDiscovery], dryRun: false)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fontCache.path))
    }

    func testCleanupEngine_cancelReturnsCompletedCategoriesWithoutThrowing() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let logsDir = ctx.homeDirectory.appendingPathComponent("Library/Logs", isDirectory: true)
        let blocked = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.example.block", isDirectory: true)
        try FileManager.default.createDirectory(at: logsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: true)
        try Data(repeating: 0x11, count: 128).write(to: blocked.appendingPathComponent("blob.bin"))

        let sizingEntered = OSAllocatedUnfairLock(initialState: false)
        let sizeCache = DirectorySizeCache { path, cancelFlag in
            if path.contains("com.example.block") {
                sizingEntered.withLock { $0 = true }
                while !cancelFlag.isCancelled {
                    Thread.sleep(forTimeInterval: 0.01)
                }
                return nil
            }
            let size = FileManager.default.getPhysicalDirectorySize(url: URL(fileURLWithPath: path))
            return CachedDirectoryInfo(size: size, fileCount: 1, timestamp: Date())
        }
        let engine = CleanupEngine(
            commandRunner: MockCommandRunner(),
            fileSystemContext: ctx,
            sizeCache: sizeCache,
            dynamicCacheSizeTimeout: .seconds(30)
        )
        var options = CleanupOptions()
        options.selectedPaths = [CleanupItemManager.selectionKey(blocked.path)]

        let task = Task {
            try await engine.run(
                categories: [.userLogs, .dynamicCacheDiscovery, .crashReporter],
                dryRun: false,
                options: options
            )
        }
        for _ in 0..<400 where !sizingEntered.withLock({ $0 }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(sizingEntered.withLock { $0 }, "Cleanup should reach the blocked cache")
        task.cancel()

        let results = try await task.value
        XCTAssertTrue(results.contains { $0.category == .userLogs })
        XCTAssertFalse(results.contains { $0.category == .crashReporter })
        XCTAssertTrue(FileManager.default.fileExists(atPath: blocked.path))
    }

    func testCleanupEngine_cancelKeepsBytesRemovedByInFlightCategory() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let caches = ctx.homeDirectory.appendingPathComponent("Library/Caches", isDirectory: true)
        let first = caches.appendingPathComponent("com.example.first", isDirectory: true)
        let second = caches.appendingPathComponent("com.example.second", isDirectory: true)
        for dir in [first, second] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data(repeating: 0x44, count: 4096).write(to: dir.appendingPathComponent("blob.bin"))
        }

        // Whichever cache is measured first is removed; the second blocks until cancellation.
        let measuredCount = OSAllocatedUnfairLock(initialState: 0)
        let blockedEntered = OSAllocatedUnfairLock(initialState: false)
        let sizeCache = DirectorySizeCache { _, cancelFlag in
            let order = measuredCount.withLock { count -> Int in
                count += 1
                return count
            }
            guard order == 1 else {
                blockedEntered.withLock { $0 = true }
                while !cancelFlag.isCancelled {
                    Thread.sleep(forTimeInterval: 0.01)
                }
                return nil
            }
            return CachedDirectoryInfo(size: 4096, fileCount: 1, timestamp: Date())
        }
        let engine = CleanupEngine(
            commandRunner: MockCommandRunner(),
            fileSystemContext: ctx,
            sizeCache: sizeCache,
            dynamicCacheSizeTimeout: .seconds(30)
        )
        var options = CleanupOptions()
        options.selectedPaths = [
            CleanupItemManager.selectionKey(first.path),
            CleanupItemManager.selectionKey(second.path)
        ]
        options.bypassTrash = true

        let task = Task {
            try await engine.run(categories: [.dynamicCacheDiscovery], dryRun: false, options: options)
        }
        for _ in 0..<400 where !blockedEntered.withLock({ $0 }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(blockedEntered.withLock { $0 }, "Cleanup should reach the second cache")
        task.cancel()

        let results = try await task.value
        let partial = try XCTUnwrap(results.first { $0.category == .dynamicCacheDiscovery })
        XCTAssertEqual(partial.freedBytes, 4096, "Bytes removed before cancel must reach the journal")
        let remaining = [first, second].filter { FileManager.default.fileExists(atPath: $0.path) }
        XCTAssertEqual(remaining.count, 1)
    }

    @MainActor
    func testCleanupCoordinator_cancelJournalsTrashModeBeforeEmptyingTrash() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let suiteName = "com.macoscleaner.tests.journal.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let trashKey = "settings_emptyTrashDuringCleanup"
        let previousTrash = UserDefaults.standard.object(forKey: trashKey)
        defer {
            if let previousTrash {
                UserDefaults.standard.set(previousTrash, forKey: trashKey)
            } else {
                UserDefaults.standard.removeObject(forKey: trashKey)
            }
        }

        let settings = AppSettings(defaults: defaults, hardware: .baseM1, policyCenter: nil)

        let blocked = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.example.block", isDirectory: true)
        try FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: true)
        try Data(repeating: 0x22, count: 128).write(to: blocked.appendingPathComponent("blob.bin"))

        let sizingEntered = OSAllocatedUnfairLock(initialState: false)
        let sizeCache = DirectorySizeCache { path, cancelFlag in
            if path.contains("com.example.block") {
                sizingEntered.withLock { $0 = true }
                while !cancelFlag.isCancelled {
                    Thread.sleep(forTimeInterval: 0.01)
                }
                return nil
            }
            let size = FileManager.default.getPhysicalDirectorySize(url: URL(fileURLWithPath: path))
            return CachedDirectoryInfo(size: size, fileCount: 1, timestamp: Date())
        }
        let engine = CleanupEngine(
            commandRunner: MockCommandRunner(),
            fileSystemContext: ctx,
            sizeCache: sizeCache,
            dynamicCacheSizeTimeout: .seconds(30)
        )
        let journalURL = ctx.homeDirectory.appendingPathComponent("transactions.jsonl")
        let journal = TransactionJournal(journalURL: journalURL)
        let itemManager = CleanupItemManager()
        let coordinator = CleanupCoordinator(
            engine: engine,
            journal: journal,
            settings: settings,
            itemManager: itemManager
        )

        var scanOptions = CleanupOptions()
        scanOptions.targetCategories = [.dnsFlush]
        coordinator.startScan(options: scanOptions)
        for _ in 0..<200 where coordinator.state != .preview {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(coordinator.state, .preview, "Cleanup can only start from preview")
        settings.emptyTrashDuringCleanup = true

        itemManager.appendPreviewItem("User logs", size: 1, deletable: true, parentName: nil, description: nil)
        itemManager.appendFileItem(
            path: blocked.path,
            sizeBytes: 0,
            modificationDate: nil,
            isDirectory: true,
            category: "Dynamic cache discovery",
            parentName: "Dynamic cache discovery",
            isSelected: true,
            isSizeUnknown: true
        )

        var options = CleanupOptions()
        options.targetCategories = [.userLogs, .dynamicCacheDiscovery]
        coordinator.executeCleanup(options: options)

        for _ in 0..<400 where !sizingEntered.withLock({ $0 }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(sizingEntered.withLock { $0 })
        coordinator.cancel()

        var transactions: [CleanupTransaction] = []
        for _ in 0..<100 {
            transactions = (try? await journal.loadAll()) ?? []
            if !transactions.isEmpty { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let operations = try XCTUnwrap(transactions.first?.operations)
        XCTAssertFalse(operations.isEmpty)
        XCTAssertTrue(operations.allSatisfy { $0.deletionMode == OperationRecord.DeletionMode.trash.rawValue })
    }

    @MainActor
    func testCleanupCoordinator_unknownSizeReviewTargetDeletesWithinBound() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let suiteName = "com.macoscleaner.tests.review.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(defaults: defaults, hardware: .baseM1, policyCenter: nil)

        let target = ctx.homeDirectory.appendingPathComponent("Library/Application Support/ReviewSlow/payload", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try Data(repeating: 0x33, count: 2048).write(to: target.appendingPathComponent("data.bin"))

        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashManager = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)

        let sizeCache = DirectorySizeCache { _, cancelFlag in
            while !cancelFlag.isCancelled {
                Thread.sleep(forTimeInterval: 0.01)
            }
            return nil
        }
        let engine = CleanupEngine(
            commandRunner: MockCommandRunner(),
            fileSystemContext: ctx,
            sizeCache: sizeCache,
            dynamicCacheSizeTimeout: .milliseconds(40)
        )
        let itemManager = CleanupItemManager()
        let journal = TransactionJournal(journalURL: ctx.homeDirectory.appendingPathComponent("journal.jsonl"))
        let coordinator = CleanupCoordinator(
            engine: engine,
            journal: journal,
            settings: settings,
            trashManager: trashManager,
            itemManager: itemManager
        )

        var scanOptions = CleanupOptions()
        scanOptions.targetCategories = [.dnsFlush]
        coordinator.startScan(options: scanOptions)
        for _ in 0..<200 where coordinator.state != .preview {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(coordinator.state, .preview, "Cleanup can only start from preview")

        itemManager.appendFileItem(
            path: target.path,
            sizeBytes: 0,
            modificationDate: nil,
            isDirectory: true,
            category: "Large files",
            parentName: "Large files",
            isSelected: true,
            isSizeUnknown: true
        )

        var options = CleanupOptions()
        options.targetCategories = [.largeFiles]
        let started = Date()
        coordinator.executeCleanup(options: options)

        var removed = false
        for _ in 0..<100 {
            if !FileManager.default.fileExists(atPath: target.path) {
                removed = true
                break
            }
            try await Task.sleep(for: .milliseconds(30))
        }
        XCTAssertTrue(removed)
        XCTAssertLessThan(Date().timeIntervalSince(started), 3)

        let isUnknownSizeLog: (String) -> Bool = { $0.contains("payload") && $0.contains("size unknown") }
        for _ in 0..<50 where !coordinator.scriptLogs.contains(where: isUnknownSizeLog) {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(coordinator.scriptLogs.contains(where: isUnknownSizeLog), "Unknown-size removal must say so: \(coordinator.scriptLogs)")

        var operations: [OperationRecord] = []
        for _ in 0..<50 where operations.isEmpty {
            operations = ((try? await journal.loadAll()) ?? []).flatMap(\.operations)
            if operations.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        }
        XCTAssertEqual(
            operations.filter { $0.categoryCode == CleanupCategory.largeFiles.rawValue }.count,
            1,
            "Review category must be journaled exactly once"
        )
    }

    func testUserShellEnvironment_failedProbeIsSingleFlightAndExpires() async throws {
        let probeCalls = OSAllocatedUnfairLock(initialState: 0)
        let releaseProbe = OSAllocatedUnfairLock(initialState: false)
        let shellEnv = UserShellEnvironment(
            baseEnvironment: ["SHELL": "/bin/zsh", "PATH": "/usr/bin"],
            homeDirectory: "/Users/test",
            fallbackRetryInterval: .zero,
            probe: { _, _, _, _, _ in
                let call = probeCalls.withLock { count -> Int in
                    count += 1
                    return count
                }
                if call == 1 {
                    while !releaseProbe.withLock({ $0 }) {
                        try await Task.sleep(for: .milliseconds(5))
                    }
                    throw CommandRunnerError.timeout
                }
                let out = UserShellEnvironment.envStartMarker +
                    "PATH=/recovered/bin\0GOCACHE=/tmp/go-cache\0" +
                    UserShellEnvironment.envEndMarker
                return CommandResult(stdout: out, stderr: "", exitCode: 0)
            }
        )

        async let first = shellEnv.resolvedEnvironment()
        async let second = shellEnv.resolvedEnvironment()
        for _ in 0..<200 where probeCalls.withLock({ $0 }) == 0 {
            try? await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertEqual(probeCalls.withLock { $0 }, 1)
        try await Task.sleep(for: .milliseconds(50))
        releaseProbe.withLock { $0 = true }
        let (fallbackA, fallbackB) = await (first, second)
        XCTAssertEqual(probeCalls.withLock { $0 }, 1)
        XCTAssertNil(fallbackA["GOCACHE"])
        XCTAssertEqual(fallbackA, fallbackB)

        let recovered = await shellEnv.resolvedEnvironment()
        XCTAssertEqual(probeCalls.withLock { $0 }, 2)
        XCTAssertEqual(recovered["GOCACHE"], "/tmp/go-cache")
    }

    func testProcessCleanupActor_failedProbeRunsOncePerCooldown() async throws {
        let probeCalls = OSAllocatedUnfairLock(initialState: 0)
        let shellEnv = UserShellEnvironment(
            baseEnvironment: ["SHELL": "/bin/zsh", "PATH": "/usr/bin"],
            homeDirectory: "/Users/test",
            fallbackRetryInterval: .milliseconds(250),
            probe: { _, _, _, _, _ in
                probeCalls.withLock { $0 += 1 }
                throw CommandRunnerError.timeout
            }
        )
        let mock = MockCommandRunner()
        mock.runDelay = .zero
        let actor = ProcessCleanupActor(commandRunner: mock, shellEnvironment: shellEnv)

        _ = try await actor.runTool("brew", arguments: ["--cache"])
        _ = try await actor.runTool("brew", arguments: ["--cache"])
        XCTAssertEqual(probeCalls.withLock { $0 }, 1, "One run must probe once, and the cooldown must suppress the next probe")

        try await Task.sleep(for: .milliseconds(400))
        _ = try await actor.runTool("brew", arguments: ["--cache"])
        XCTAssertEqual(probeCalls.withLock { $0 }, 2)
    }

    func testCleanupItemManager_reviewChildDoesNotChangeParentSizeOrRisk() {
        let manager = CleanupItemManager()
        manager.appendPreviewItem("Keep", size: 10, deletable: true, parentName: "Caches", description: nil)
        let parentBefore = manager.items[0]
        let sizeBefore = parentBefore.sizeBytes
        let riskBefore = parentBefore.risk

        manager.appendPreviewItem("Review", size: 50, deletable: false, parentName: "Caches", description: nil)
        XCTAssertEqual(manager.items[0].sizeBytes, sizeBefore)
        XCTAssertEqual(manager.items[0].risk, riskBefore)
        XCTAssertEqual(manager.items[0].children.count, 2)
        XCTAssertEqual(manager.items[0].children[1].sizeMB, 50)

        let reviewFirst = CleanupItemManager()
        reviewFirst.appendPreviewItem("Review", size: 40, deletable: false, parentName: "Review manually", description: nil)
        XCTAssertEqual(reviewFirst.items[0].sizeBytes, 0)
        XCTAssertEqual(reviewFirst.items[0].risk, CleanupItemManager.determineRisk(for: "Review manually"))
        XCTAssertFalse(reviewFirst.items[0].isSelected)

        reviewFirst.appendPreviewItem("Safe", size: 12, deletable: true, parentName: "Review manually", description: nil)
        XCTAssertEqual(reviewFirst.items[0].risk, CleanupItemManager.determineRisk(for: "Review manually"))
    }
}
