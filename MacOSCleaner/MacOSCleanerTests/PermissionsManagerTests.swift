import XCTest
@testable import MacOSCleaner

final class PermissionsManagerTests: XCTestCase {
    private var testDefaults: UserDefaults!
    private let suiteName = "com.macoscleaner.test.permissions"

    override func setUp() {
        super.setUp()
        testDefaults = UserDefaults(suiteName: suiteName)!
        testDefaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        testDefaults.removePersistentDomain(forName: suiteName)
        testDefaults = nil
        super.tearDown()
    }

    func testInitialState_whenNotGranted_showsGuidanceOnDemand() {
        let manager = PermissionsManager(userDefaults: testDefaults, fdaCheck: { false })
        
        XCTAssertFalse(manager.hasFullDiskAccess)
        XCTAssertFalse(manager.fdaEverGranted)
        XCTAssertFalse(manager.showGuidance)

        manager.showGuidanceIfNeeded()
        XCTAssertTrue(manager.showGuidance, "If FDA is not obtained, guidance must be shown continuously on launch")
    }

    func testInitialState_whenGrantedLive_remembersAndSuppressesGuidance() {
        let manager = PermissionsManager(userDefaults: testDefaults, fdaCheck: { true })
        
        XCTAssertTrue(manager.hasFullDiskAccess)
        XCTAssertTrue(manager.fdaEverGranted)
        XCTAssertTrue(testDefaults.bool(forKey: "com.macoscleaner.fdaGranted"))

        manager.showGuidanceIfNeeded()
        XCTAssertFalse(manager.showGuidance, "If FDA is granted, guidance must NOT be shown")
    }

    func testSubsequentLaunch_whenPreviouslyGranted_showsGuidanceIfRevoked() {
        testDefaults.set(true, forKey: "com.macoscleaner.fdaGranted")

        let manager = PermissionsManager(userDefaults: testDefaults, fdaCheck: { false })

        XCTAssertFalse(manager.hasFullDiskAccess, "Revoked or unavailable FDA must not stay granted from memory")
        XCTAssertTrue(manager.fdaEverGranted)

        manager.showGuidanceIfNeeded()
        XCTAssertTrue(manager.showGuidance, "If FDA is revoked, guidance must be shown even if previously granted")
    }

    func testGuidanceDismissTemporarily_promptsAgainOnNextLaunchUntilGranted() {
        var manager = PermissionsManager(userDefaults: testDefaults, fdaCheck: { false })
        manager.showGuidanceIfNeeded()
        XCTAssertTrue(manager.showGuidance)

        // User temporarily dismisses ("Пропустить пока")
        manager.dismissGuidanceTemporarily()
        XCTAssertFalse(manager.showGuidance)

        // Next launch without grant: must prompt again
        manager = PermissionsManager(userDefaults: testDefaults, fdaCheck: { false })
        manager.showGuidanceIfNeeded()
        XCTAssertTrue(manager.showGuidance, "If permission not granted, app should keep asking on launch")
    }

    private final class MockFDABox: @unchecked Sendable {
        var isGranted: Bool = false
    }

    func testRefresh_whenUserGrantsPermission_updatesStateAndDismissesGuidance() {
        let box = MockFDABox()
        let manager = PermissionsManager(userDefaults: testDefaults, fdaCheck: { box.isGranted })
        manager.showGuidanceIfNeeded()
        XCTAssertTrue(manager.showGuidance)

        // User enables FDA in System Settings and returns to app
        box.isGranted = true
        manager.refresh()

        XCTAssertTrue(manager.hasFullDiskAccess)
        XCTAssertTrue(manager.fdaEverGranted)
        XCTAssertFalse(manager.showGuidance, "Guidance sheet must automatically dismiss once FDA is granted")
        XCTAssertTrue(testDefaults.bool(forKey: "com.macoscleaner.fdaGranted"))

        // Next check should never show guidance
        manager.showGuidanceIfNeeded()
        XCTAssertFalse(manager.showGuidance)
    }

    func testRequestGuidanceAgain_resetsAndShowsGuidance() {
        testDefaults.set(true, forKey: "com.macoscleaner.guidanceDismissed")
        testDefaults.set(true, forKey: "com.macoscleaner.fdaGranted")

        let manager = PermissionsManager(userDefaults: testDefaults, fdaCheck: { false })
        XCTAssertFalse(manager.showGuidance)

        manager.requestGuidanceAgain()
        XCTAssertTrue(manager.showGuidance)
        XCTAssertFalse(manager.guidanceDismissed)
    }

    func testFDAProbeTargets_excludeWorldReadableTimeMachinePlist() {
        let targets = PermissionsManager.fdaProbeTargets(homeDirectory: "/Users/test")
        XCTAssertFalse(
            targets.files.contains("/Library/Preferences/com.apple.TimeMachine.plist"),
            "World-readable TimeMachine.plist causes false-positive FDA detection"
        )
        XCTAssertTrue(targets.files.contains("/Library/Application Support/com.apple.TCC/TCC.db"))
        XCTAssertTrue(targets.directories.contains("/Users/test/Library/Mail"))
        XCTAssertTrue(targets.directories.contains("/Users/test/Library/Safari"))
    }

    func testPrivacySettingsURLs_prefersLegacyAnchorFirstForDirectDeepLink() {
        let urls = PermissionsManager.privacySettingsURLs(anchor: "Privacy_AllFiles")
        XCTAssertEqual(urls.first, "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
        XCTAssertTrue(urls.contains("x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles"))
        XCTAssertTrue(urls.contains("x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"))
        XCTAssertTrue(urls.contains("x-apple.systempreferences:com.apple.preference.security"))
    }

    func testPrivacySettingsURLs_appManagementUsesPrivacyAppBundlesAnchor() {
        let urls = PermissionsManager.privacySettingsURLs(anchor: "Privacy_AppBundles")
        XCTAssertEqual(urls.first, "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles")
        XCTAssertTrue(urls.contains("x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AppBundles"))
        XCTAssertEqual(TCCPermissionService.appManagement.systemSettingsAnchor, "Privacy_AppBundles")
        XCTAssertEqual(TCCPermissionService.appManagement.rawService, "kTCCServiceSystemPolicyAppBundles")
        XCTAssertEqual(TCCPermissionService(rawService: "kTCCServiceSystemPolicyAppBundles"), .appManagement)
    }

    func testFDAAccessMatrix_nonePartialAndFull() {
        let none = FDAAccessMatrix.evaluate(homeDirectory: "/Users/test", excludedPaths: []) { _, _ in .denied }
        XCTAssertEqual(none, .none)

        let full = FDAAccessMatrix.evaluate(homeDirectory: "/Users/test", excludedPaths: []) { _, _ in .granted }
        XCTAssertEqual(full, .full)

        let partial = FDAAccessMatrix.evaluate(homeDirectory: "/Users/test", excludedPaths: []) { scope, _ in
            scope == .safari ? .granted : .denied
        }
        guard case .partial(let granted, let denied) = partial else {
            return XCTFail("Expected partial FDA, got \(partial)")
        }
        XCTAssertEqual(granted, [.safari])
        XCTAssertTrue(denied.contains(.mail))
        XCTAssertFalse(partial.isFull)
    }

    func testFDAAccessMatrix_userExcludedDeniedScopeDoesNotBlockFull() {
        let mail = FDAScope.mail.rootPath(homeDirectory: "/Users/test")
        let status = FDAAccessMatrix.evaluate(homeDirectory: "/Users/test", excludedPaths: [mail]) { scope, _ in
            scope == .mail ? .denied : .granted
        }
        XCTAssertEqual(status, .full)
    }

    func testRevokedFDAAfterUpdate_resetsPermanentDismissalAndShowsGuidance() {
        testDefaults.set(true, forKey: "com.macoscleaner.guidanceDismissed")
        testDefaults.set(true, forKey: "com.macoscleaner.fdaGranted")

        let manager = PermissionsManager(userDefaults: testDefaults, fdaCheck: { false })
        XCTAssertTrue(manager.guidanceDismissed)

        manager.showGuidanceIfNeeded()
        XCTAssertFalse(manager.guidanceDismissed)
        XCTAssertTrue(manager.showGuidance, "Revoked FDA after a previous grant must ask again even if guidance was dismissed")
    }

    func testPartialFDA_isNotReportedAsFullAccess() {
        let manager = PermissionsManager(
            userDefaults: testDefaults,
            statusCheck: { .partial(granted: [.safari], denied: [.mail]) }
        )
        XCTAssertFalse(manager.hasFullDiskAccess)
        XCTAssertEqual(manager.deniedScopes, [.mail])
        manager.showGuidanceIfNeeded()
        XCTAssertFalse(manager.showGuidance, "Initial partial FDA without previous full grant should not force modal")
    }

    func testPartialFDA_afterPreviousGrant_showsGuidanceAgain() {
        testDefaults.set(true, forKey: "com.macoscleaner.guidanceDismissed")
        testDefaults.set(true, forKey: "com.macoscleaner.fdaGranted")

        let manager = PermissionsManager(
            userDefaults: testDefaults,
            statusCheck: { .partial(granted: [.safari], denied: [.mail]) }
        )
        XCTAssertFalse(manager.hasFullDiskAccess)
        manager.showGuidanceIfNeeded()
        XCTAssertTrue(manager.showGuidance)
        XCTAssertFalse(manager.guidanceDismissed)
    }

    func testAppContainersProbeTargets_useProtectedSubcontainers() {
        let targets = FDAScope.appContainers.probeTargets(homeDirectory: "/Users/test")
        XCTAssertFalse(targets.directories.contains("/Users/test/Library/Containers"))
        XCTAssertTrue(targets.directories.contains { $0.contains("/Library/Containers/com.apple.") })
    }
}
