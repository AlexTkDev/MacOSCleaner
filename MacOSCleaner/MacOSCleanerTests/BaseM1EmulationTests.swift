import XCTest
import os
@testable import MacOSCleaner

/// End-to-end emulation tests for a base Apple M1 Mac (4P / 4E cores, 8 GB RAM)
/// verifying first-launch UX, policy enforcement, slow I/O resilience, and identical scan quality.
final class BaseM1EmulationTests: XCTestCase {

    // MARK: - 1. Base M1 First-Launch Integration Flow

    @MainActor
    func testBaseM1_firstLaunchFlowBannerAndSettingsContract() {
        LanguageManager.testingLock.lock()
        defer { LanguageManager.testingLock.unlock() }
        LanguageManager.shared.setLanguage(.russian)
        defer { LanguageManager.shared.setLanguage(.english) }

        let suiteName = "com.macoscleaner.tests.baseM1.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to allocate isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let hardware = HardwareProfile.baseM1
        XCTAssertEqual(hardware.processorName, "Apple M1")
        XCTAssertEqual(hardware.pCoreCount, 4)
        XCTAssertEqual(hardware.eCoreCount, 4)
        XCTAssertEqual(hardware.ramGB, 8)

        // Clean settings -> auto-assign Economy.
        let settings = AppSettings(defaults: defaults, hardware: hardware, policyCenter: nil)
        XCTAssertEqual(settings.scanResourceMode, .economy)
        XCTAssertTrue(settings.scanResourceModeAutoAssigned)
        XCTAssertFalse(settings.hasShownResourceModeBanner)
        XCTAssertEqual(settings.recommendedResourceMode, .economy)

        // Policy for base M1 under normal thermal/power state.
        let policy = ScanResourcePolicy(
            mode: settings.scanResourceMode,
            hardware: hardware,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .nominal)
        )
        XCTAssertEqual(policy.effectiveMode, .economy)
        XCTAssertEqual(policy.taskPriority, .utility)
        XCTAssertEqual(policy.dispatchQoS, .utility)
        XCTAssertEqual(policy.qualityOfService, .utility)
        XCTAssertEqual(policy.activityOptions, .userInitiatedAllowingIdleSystemSleep)
        XCTAssertEqual(policy.maxParallelCategories, 2)

        // Banner message substitutes Apple M1 & 4 P-cores.
        let bannerText = ResourceModeBannerPolicy.message(for: hardware)
        XCTAssertTrue(bannerText.contains("Apple M1"), "Banner must substitute chip name: \(bannerText)")
        XCTAssertTrue(bannerText.contains("4"), "Banner must substitute P-core count: \(bannerText)")

        // Dashboard ignored.
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .dashboard,
            mode: settings.scanResourceMode,
            isAutoAssigned: settings.scanResourceModeAutoAssigned,
            hasShownBanner: settings.hasShownResourceModeBanner,
            isFDASheetPresented: false,
            isUpdateSheetPresented: false
        ))

        // Heavy section with FDA or Update sheet open -> suppressed.
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup,
            mode: settings.scanResourceMode,
            isAutoAssigned: settings.scanResourceModeAutoAssigned,
            hasShownBanner: settings.hasShownResourceModeBanner,
            isFDASheetPresented: true,
            isUpdateSheetPresented: false
        ))
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup,
            mode: settings.scanResourceMode,
            isAutoAssigned: settings.scanResourceModeAutoAssigned,
            hasShownBanner: settings.hasShownResourceModeBanner,
            isFDASheetPresented: false,
            isUpdateSheetPresented: true
        ))

        // Sheets close -> banner appears immediately.
        XCTAssertTrue(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .cleanup,
            mode: settings.scanResourceMode,
            isAutoAssigned: settings.scanResourceModeAutoAssigned,
            hasShownBanner: settings.hasShownResourceModeBanner,
            isFDASheetPresented: false,
            isUpdateSheetPresented: false
        ))

        // Dismiss -> never appears again.
        settings.hasShownResourceModeBanner = true
        XCTAssertFalse(ResourceModeBannerPolicy.shouldShow(
            selectedItem: .uninstaller,
            mode: settings.scanResourceMode,
            isAutoAssigned: settings.scanResourceModeAutoAssigned,
            hasShownBanner: settings.hasShownResourceModeBanner,
            isFDASheetPresented: false,
            isUpdateSheetPresented: false
        ))

        // Switching to Power on M1 triggers Settings warning condition (recommended == .economy, selected == .power).
        settings.selectScanResourceMode(.power)
        XCTAssertEqual(settings.scanResourceMode, .power)
        XCTAssertEqual(settings.recommendedResourceMode, .economy)
        XCTAssertFalse(settings.scanResourceModeAutoAssigned)
    }

    // MARK: - 2. Slow I/O & Load Emulation Under Base M1 Economy

    func testBaseM1_slowIOEmulation_enforcesSingleWorkerNoTimeoutsAndIdenticalFindings() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let fm = FileManager.default
        let pathsToPopulate = [
            ctx.homeDirectory.appendingPathComponent("Library/Logs/M1App", isDirectory: true),
            ctx.homeDirectory.appendingPathComponent("Library/Caches/com.m1.cacheA", isDirectory: true),
            ctx.homeDirectory.appendingPathComponent("Library/Caches/com.m1.cacheB", isDirectory: true),
            ctx.homeDirectory.appendingPathComponent("Library/Application Support/CrashReporter", isDirectory: true),
        ]
        for (i, dir) in pathsToPopulate.enumerated() {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let bytes = i == 1 || i == 2 ? 6 * 1024 * 1024 : 8 * 1024
            try Data(repeating: UInt8(0x30 + i), count: bytes).write(to: dir.appendingPathComponent("data.bin"))
        }

        final class ConcurrencyTracker: Sendable {
            private let state = OSAllocatedUnfairLock(initialState: (active: 0, peak: 0))
            func enter() {
                state.withLock {
                    $0.active += 1
                    $0.peak = max($0.peak, $0.active)
                }
            }
            func leave() {
                state.withLock { $0.active = max(0, $0.active - 1) }
            }
            var peak: Int { state.withLock { $0.peak } }
        }

        let categories: [CleanupCategory] = [.userLogs, .dynamicCacheDiscovery, .crashReporter, .appCaches]
        let baseTimeouts = CleanupTimeouts(
            fast: .seconds(2),
            system: .seconds(3),
            full: .seconds(4),
            scatteredJunk: .seconds(5)
        )

        var modeFindings: [ScanResourceMode: [String: Int64]] = [:]

        for mode in ScanResourceMode.allCases {
            let tracker = ConcurrencyTracker()
            let sizeCache = DirectorySizeCache { path, cancelFlag in
                tracker.enter()
                defer { tracker.leave() }
                // Simulated slow SSD latency on base M1.
                let deadline = Date().addingTimeInterval(0.03)
                while Date() < deadline {
                    if cancelFlag.isCancelled { return nil }
                    Thread.sleep(forTimeInterval: 0.005)
                }
                let size = FileManager.default.getPhysicalDirectorySize(url: URL(fileURLWithPath: path))
                return CachedDirectoryInfo(size: size, fileCount: 1, timestamp: Date())
            }

            let policy = ScanResourcePolicy(
                mode: mode,
                hardware: .baseM1,
                powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .nominal)
            )
            let engine = CleanupEngine(
                commandRunner: MockCommandRunner(),
                timeouts: baseTimeouts,
                fileSystemContext: ctx,
                sizeCache: sizeCache,
                policyProvider: { policy },
                dynamicCacheSizeTimeout: .seconds(2)
            )

            let batcher = CleanupEventBatcher()
            let results = try await engine.scan(categories: categories) { event in
                batcher.append(event)
            }
            let events = batcher.drain()

            // Verify no category timed out or was skipped due to slow I/O.
            let timeoutLogs = events.compactMap { event -> String? in
                if case .log(let msg) = event, msg.contains("timed out") {
                    return msg
                }
                return nil
            }
            XCTAssertTrue(timeoutLogs.isEmpty, "Mode \(mode) must not time out under slow I/O: \(timeoutLogs)")
            XCTAssertTrue(results.allSatisfy { $0.failedCount == 0 })

            if mode == .economy {
                XCTAssertLessThanOrEqual(tracker.peak, 2, "Economy mode on base M1 must not exceed 2 concurrent workers")
            }

            var findings: [String: Int64] = [:]
            for event in events {
                if case .fileItem(let path, let sizeBytes, _, _, _, _, _, _, _, _) = event {
                    findings[path] = sizeBytes
                }
            }
            modeFindings[mode] = findings
        }

        XCTAssertFalse(modeFindings[.economy]?.isEmpty ?? true)
        XCTAssertEqual(modeFindings[.economy], modeFindings[.power], "Economy and Power must produce identical findings on base M1")
    }

    // MARK: - 3. Thermal & Low Power Transitions on Base M1

    func testBaseM1_thermalAndLowPowerTransitions() {
        let powerNormal = ScanResourcePolicy(
            mode: .power,
            hardware: .baseM1,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .nominal)
        )
        XCTAssertEqual(powerNormal.effectiveMode, .power)

        let powerLowPower = ScanResourcePolicy(
            mode: .power,
            hardware: .baseM1,
            powerState: SystemPowerState(isLowPowerModeEnabled: true, thermalState: .nominal)
        )
        XCTAssertEqual(powerLowPower.effectiveMode, .economy)
        XCTAssertEqual(powerLowPower.maxParallelCategories, 2)

        let powerSerious = ScanResourcePolicy(
            mode: .power,
            hardware: .baseM1,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .serious)
        )
        XCTAssertEqual(powerSerious.effectiveMode, .economy)

        let powerCritical = ScanResourcePolicy(
            mode: .power,
            hardware: .baseM1,
            powerState: SystemPowerState(isLowPowerModeEnabled: false, thermalState: .critical)
        )
        XCTAssertEqual(powerCritical.effectiveMode, .economy)
    }

    // MARK: - 4. DEBUG Launch Argument Simulation

    #if DEBUG
    func testDebugSimulateHardwareArgument_parsesBaseM1AndIntel() {
        let profile = HardwareSimulation.activeProfile(arguments: ["MacOSCleaner", "-simulateHardware", "baseM1"])
        XCTAssertEqual(profile, .baseM1)

        let intelProfile = HardwareSimulation.activeProfile(arguments: ["MacOSCleaner", "-simulateHardware", "intel"])
        XCTAssertEqual(intelProfile, .intel)
        XCTAssertFalse(intelProfile?.isAppleSilicon ?? true)

        let none = HardwareSimulation.activeProfile(arguments: ["MacOSCleaner"])
        XCTAssertNil(none)
    }
    #endif
}
