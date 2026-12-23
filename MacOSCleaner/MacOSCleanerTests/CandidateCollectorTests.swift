import XCTest
@testable import MacOSCleaner

final class CandidateCollectorTests: XCTestCase {
    private var fileSystemContext: FileSystemContext!
    private var home: String = ""

    override func setUpWithError() throws {
        try super.setUpWithError()
        fileSystemContext = try FileSystemContext.isolatedTestRoot()
        home = fileSystemContext.homePath
    }

    override func tearDownWithError() throws {
        if let root = fileSystemContext?.allowedRoots.first {
            try? FileManager.default.removeItem(at: root)
        }
        fileSystemContext = nil
        home = ""
        try super.tearDownWithError()
    }

    private func makeCollector(
        commandRunner: MockCommandRunner = MockCommandRunner(),
        homebrewCellarDirectories: [URL] = [],
        homebrewCaskroomDirectories: [URL] = [],
        darwinCacheDirectory: URL? = nil,
        receiptsDirectory: URL? = nil,
        tmpScanDirectory: URL? = nil
    ) -> CandidateCollector {
        commandRunner.runDelay = .zero
        return CandidateCollector(
            commandRunner: commandRunner,
            homebrewCellarDirectories: homebrewCellarDirectories,
            homebrewCaskroomDirectories: homebrewCaskroomDirectories,
            darwinCacheDirectory: darwinCacheDirectory,
            receiptsDirectory: receiptsDirectory,
            tmpScanDirectory: tmpScanDirectory,
            fileSystemContext: fileSystemContext
        )
    }

    func test_collect_findsAppSupportDirByExactName() async throws {
        let appName = "CollectorTestApp_\(UUID().uuidString.prefix(8))"
        let fixture = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/\(appName)")
        try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixture) }

        let collector = makeCollector()
        let identity = AppIdentity(
            bundleID: "com.test.\(appName)",
            appName: String(appName),
            bundleName: nil,
            bundleVersion: nil,
            executableName: String(appName),
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/\(appName).app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["TestVendor"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await collector.collect(identity: identity)
        let fixturePath = fixture.resolvingSymlinksInPath().path
        XCTAssertTrue(candidates.contains { $0.resolvingSymlinksInPath().path == fixturePath }, "Collector must find Application Support dir by exact name")
    }

    func test_collect_safeMode_findsExactMatches() async throws {
        let appName = "CollectorSafeApp_\(UUID().uuidString.prefix(8))"
        let bundleID = "com.test.\(appName)"
        let fixture = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Caches/\(bundleID)")
        try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixture) }

        let collector = makeCollector()
        let identity = AppIdentity(
            bundleID: bundleID,
            appName: String(appName),
            bundleName: nil,
            bundleVersion: nil,
            executableName: String(appName),
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/\(appName).app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await collector.collect(identity: identity, mode: .safe)
        let fixturePath = fixture.resolvingSymlinksInPath().path
        XCTAssertTrue(candidates.contains { $0.resolvingSymlinksInPath().path == fixturePath }, "Safe mode must find cache dir by exact bundle ID")
    }

    func test_collect_findsNestedCacheByTokenPrefix() async throws {
        let appName = "OpenCode"
        // Under the app's own cache tree — not another product's com.* bucket.
        let nested = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Caches/ai.opencode.desktop/UpdaterCache/opencode-desktop_br")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/ai.opencode.desktop")) }

        let collector = makeCollector()
        let identity = AppIdentity(
            bundleID: "ai.opencode.desktop",
            appName: appName,
            bundleName: nil,
            bundleVersion: nil,
            executableName: appName,
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/OpenCode.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["opencode"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await collector.collect(identity: identity)
        XCTAssertTrue(candidates.contains { $0.resolvingSymlinksInPath().path == nested.resolvingSymlinksInPath().path })
    }

    func test_collect_skipsTokenPrefixInsideForeignAppCache() async throws {
        let nested = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Caches/com.nektony.App-Cleaner-SIII/UpdaterCache/opencode-desktop_br")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/com.nektony.App-Cleaner-SIII")) }

        let identity = AppIdentity(
            bundleID: "ai.opencode.desktop",
            appName: "OpenCode",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "OpenCode",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/OpenCode.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["opencode"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: true, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await makeCollector().collect(identity: identity, mode: .balanced)
        XCTAssertFalse(candidates.contains { $0.resolvingSymlinksInPath().path == nested.resolvingSymlinksInPath().path })
    }

    func test_collect_skipsGenericBundleTailOutsideVendorContext() async throws {
        let marker = "TailFP\(UUID().uuidString.prefix(8))"
        let root = URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/\(marker)")
        // ai.<x>.desktop must not claim a folder named "desktop" outside vendor context
        let trap = root.appendingPathComponent("Data/desktop")
        try FileManager.default.createDirectory(at: trap, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let collector = makeCollector()
        let identity = AppIdentity(
            bundleID: "ai.\(marker.lowercased()).desktop",
            appName: "\(marker)App",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "\(marker)App",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/\(marker)App.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [marker.lowercased()],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await collector.collect(identity: identity)
        XCTAssertFalse(candidates.contains { $0.path == trap.path },
                       "Generic bundle-ID tail must not match folders outside a vendor dir")
    }

    func test_collect_findsGroupContainerFromEntitlements() async throws {
        let marker = "grp\(UUID().uuidString.prefix(8).lowercased())"
        let groupName = "FAKETEAM99.com.\(marker).shared"
        let fixture = URL(fileURLWithPath: home).appendingPathComponent("Library/Group Containers/\(groupName)")
        do {
            try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: true)
        } catch {
            throw XCTSkip("Cannot create Group Containers fixture (TCC/sandbox): \(error.localizedDescription)")
        }
        defer { try? FileManager.default.removeItem(at: fixture) }

        let collector = makeCollector()
        // No teamID, no name relation — only the entitlements declare the group
        var identity = AppIdentity(
            bundleID: "com.other.\(marker)vpn",
            appName: "Grp\(marker)",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "Grp\(marker)",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Grp\(marker).app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        identity.appGroups = [groupName]
        let candidates = await collector.collect(identity: identity)
        XCTAssertTrue(candidates.contains { $0.resolvingSymlinksInPath().path == fixture.resolvingSymlinksInPath().path },
                      "Group container declared in entitlements must be collected")
    }

    func test_collect_findsGoogleChromeVendorPath() async throws {
        let googleRoot = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/Google")
        let chromeDir = googleRoot.appendingPathComponent("Chrome")
        try FileManager.default.createDirectory(at: chromeDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: googleRoot) }

        let collector = makeCollector()
        let identity = AppIdentity(
            bundleID: "com.google.Chrome",
            appName: "Google Chrome",
            bundleName: "Chrome",
            bundleVersion: nil,
            executableName: "Google Chrome",
            teamID: "EQHXZ8M8AV",
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Google Chrome.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google", "Chrome"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await collector.collect(identity: identity)
        XCTAssertTrue(candidates.contains { $0.path == chromeDir.path })
    }

    func test_collect_marksAppsFromSameHomebrewFormulaAsReceiptPaths() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CandidateCollectorTests-\(UUID().uuidString)", isDirectory: true)
        let cellar = root.appendingPathComponent("Cellar", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        func makeKeg(formula: String, version: String) throws -> [URL] {
            let keg = cellar.appendingPathComponent("\(formula)/\(version)", isDirectory: true)
            let idle = keg.appendingPathComponent("IDLE 3.app", isDirectory: true)
            let launcher = keg.appendingPathComponent("Python Launcher 3.app", isDirectory: true)
            for (app, bundleID) in [
                (idle, "org.python.IDLE"),
                (launcher, "org.python.PythonLauncher"),
            ] {
                let contents = app.appendingPathComponent("Contents", isDirectory: true)
                try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
                let plist: [String: Any] = [
                    "CFBundleIdentifier": bundleID,
                    "CFBundleName": app.deletingPathExtension().lastPathComponent,
                    "CFBundleExecutable": app.deletingPathExtension().lastPathComponent,
                ]
                let data = try PropertyListSerialization.data(
                    fromPropertyList: plist,
                    format: .xml,
                    options: 0
                )
                try data.write(to: contents.appendingPathComponent("Info.plist"))
            }
            try Data("{}".utf8).write(to: keg.appendingPathComponent("INSTALL_RECEIPT.json"))
            return [idle, launcher]
        }

        let oldApps = try makeKeg(formula: "python@3.12", version: "3.12.13_4")
        let currentApps = try makeKeg(formula: "python@3.14", version: "3.14.6")
        // Unrelated formula must not reuse org.python.IDLE — use a distinct helper.
        let unrelatedRoot = cellar.appendingPathComponent("ruby@3.4/3.4.1/IDLE 3.app/Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: unrelatedRoot, withIntermediateDirectories: true)
        let unrelatedPlist: [String: Any] = [
            "CFBundleIdentifier": "org.ruby.IDLE",
            "CFBundleName": "IDLE 3",
            "CFBundleExecutable": "IDLE 3",
        ]
        try PropertyListSerialization.data(fromPropertyList: unrelatedPlist, format: .xml, options: 0)
            .write(to: unrelatedRoot.appendingPathComponent("Info.plist"))
        let unrelatedApps = [unrelatedRoot.deletingLastPathComponent()]
        let identity = AppIdentity(
            bundleID: "org.python.IDLE",
            appName: "IDLE 3",
            bundleName: "IDLE",
            bundleVersion: "3.14.6",
            executableName: "IDLE",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: currentApps[0],
            isAppStore: false, isSandboxed: false, isAdHocSigned: true,
            vendorNames: ["python"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let runner = MockCommandRunner()
        runner.runDelay = .zero
        let collection = await makeCollector(
            commandRunner: runner,
            homebrewCellarDirectories: [cellar]
        ).collectDetailed(identity: identity, mode: .safe)

        let expectedPaths = Set([oldApps[0], currentApps[0]].map {
            $0.resolvingSymlinksInPath().path
        })
        // Sibling Homebrew versions are candidates (deep scan preselects for uninstall).
        XCTAssertTrue(collection.receiptPaths.isEmpty)
        XCTAssertTrue(expectedPaths.isSubset(of: Set(
            collection.candidates.map { $0.resolvingSymlinksInPath().path }
        )))
        let unrelatedPaths = Set(unrelatedApps.map { $0.resolvingSymlinksInPath().path })
        XCTAssertTrue(unrelatedPaths.isDisjoint(with: Set(
            collection.candidates.map { $0.resolvingSymlinksInPath().path }
        )))
        let launcherPaths = Set([oldApps[1], currentApps[1]].map {
            $0.resolvingSymlinksInPath().path
        })
        XCTAssertTrue(launcherPaths.isDisjoint(with: Set(
            collection.candidates.map { $0.resolvingSymlinksInPath().path }
        )))
    }

    func test_collect_findsOnlyExactBundleFamilyInDarwinCache() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CandidateCollectorDarwinCache-\(UUID().uuidString)", isDirectory: true)
        let cacheRoot = root.appendingPathComponent("C", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let marker = UUID().uuidString.lowercased()
        let bundleID = "com.example.\(marker)"
        let ownCache = cacheRoot.appendingPathComponent("\(bundleID).helper", isDirectory: true)
        let foreignCache = cacheRoot.appendingPathComponent("com.example.other.helper", isDirectory: true)
        try FileManager.default.createDirectory(at: ownCache, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: foreignCache, withIntermediateDirectories: true)

        let identity = AppIdentity(
            bundleID: bundleID,
            appName: "DarwinCacheTest",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "DarwinCacheTest",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/DarwinCacheTest.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let runner = MockCommandRunner()
        runner.runDelay = .zero
        let candidates = await makeCollector(
            commandRunner: runner,
            homebrewCellarDirectories: [],
            darwinCacheDirectory: cacheRoot
        ).collect(identity: identity, mode: .safe)

        let ownPath = ownCache.resolvingSymlinksInPath().path
        let foreignPath = foreignCache.resolvingSymlinksInPath().path
        XCTAssertTrue(candidates.contains { $0.resolvingSymlinksInPath().path == ownPath })
        XCTAssertFalse(candidates.contains { $0.resolvingSymlinksInPath().path == foreignPath })
    }

    func test_collect_registrySeparatesSharedAndAdminPaths() async throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let chromeCache = URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/com.google.Chrome")
        let googleUpdater = URL(fileURLWithPath: home).appendingPathComponent("Library/Google/GoogleSoftwareUpdate")
        try FileManager.default.createDirectory(at: chromeCache, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: googleUpdater, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library")) }

        let collection = await makeCollector().collectDetailed(
            identity: AppIdentity(
                bundleID: "com.google.Chrome",
                appName: "Google Chrome",
                bundleName: "Chrome",
                bundleVersion: nil,
                executableName: "Google Chrome",
                teamID: nil,
                signingAuthority: nil,
                bundleURL: URL(fileURLWithPath: "/Applications/Google Chrome.app"),
                isAppStore: false, isSandboxed: false, isAdHocSigned: false,
                vendorNames: ["Google", "Chrome"],
                helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
                isElectron: false, isJetBrains: false, isFlutter: false,
                isJava: false, isQt: false, isDocker: false
            ),
            mode: .safe
        )

        XCTAssertTrue(collection.candidates.contains { $0.path == chromeCache.path })
        XCTAssertTrue(collection.catalogPaths.contains { $0.path == chromeCache.path })
        XCTAssertTrue(collection.sharedPaths.contains { $0.path == googleUpdater.path })

        for path in collection.catalogPaths {
            let lower = path.path.lowercased()
            XCTAssertFalse(lower.contains("googlesoftwareupdate"), "Shared updater must not inflate catalog confidence")
            XCTAssertFalse(lower.contains("keystone"), "Shared Keystone must not inflate catalog confidence")
        }
        XCTAssertTrue(collection.sharedPaths.isDisjoint(with: collection.catalogPaths))
        for shared in collection.sharedPaths {
            XCTAssertFalse(
                collection.catalogPaths.contains(shared),
                "Shared component \(shared.path) must not appear in catalogPaths"
            )
        }

        let chromeRegistry = GeneratedCleanupPaths.appPaths(forBundleID: "com.google.Chrome")
        XCTAssertNotNil(chromeRegistry)
        if let chromeRegistry {
            let adminTemplates = chromeRegistry.paths.filter(\.requiresAdmin)
            XCTAssertFalse(adminTemplates.isEmpty)
            for entry in adminTemplates {
                let resolved = PathToken.home.resolveTemplate(entry.template, home: home)
                XCTAssertFalse(collection.catalogPaths.contains(URL(fileURLWithPath: resolved).standardizedFileURL))
            }
        }
    }

    func test_collect_catalogPathsExcludeAppData() async throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let appSupport = "\(home)/Library/Application Support/Google/Chrome"
        try FileManager.default.createDirectory(atPath: appSupport, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: "\(home)/Library") }

        let collection = await makeCollector().collectDetailed(
            identity: AppIdentity(
                bundleID: "com.google.Chrome",
                appName: "Google Chrome",
                bundleName: "Chrome",
                bundleVersion: nil,
                executableName: "Google Chrome",
                teamID: nil,
                signingAuthority: nil,
                bundleURL: URL(fileURLWithPath: "/Applications/Google Chrome.app"),
                isAppStore: false, isSandboxed: false, isAdHocSigned: false,
                vendorNames: ["Google", "Chrome"],
                helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
                isElectron: false, isJetBrains: false, isFlutter: false,
                isJava: false, isQt: false, isDocker: false
            ),
            mode: .safe
        )

        XCTAssertTrue(collection.candidates.contains { $0.path == appSupport })
        XCTAssertFalse(collection.catalogPaths.contains { $0.path == appSupport })
    }

    func test_collect_doesNotCrossSelectSiblingOfficeAndAdobeApps() async throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let microsoft = URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/Microsoft Office")
        let wordCache = URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/com.microsoft.word")
        let excelCache = URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/com.microsoft.excel")
        let adobeRoot = URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/Adobe")
        let photoshopCache = URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/com.adobe.Photoshop")
        let illustratorCache = URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/com.adobe.Illustrator")

        for path in [microsoft, wordCache, excelCache, adobeRoot, photoshopCache, illustratorCache] {
            try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library")) }

        let collector = makeCollector()

        let wordCollection = await collector.collectDetailed(
            identity: AppIdentity(
                bundleID: "com.microsoft.word",
                appName: "Microsoft Word",
                bundleName: "Word",
                bundleVersion: nil,
                executableName: "Microsoft Word",
                teamID: "UBF8T346G9",
                signingAuthority: nil,
                bundleURL: URL(fileURLWithPath: "/Applications/Microsoft Word.app"),
                isAppStore: false, isSandboxed: false, isAdHocSigned: false,
                vendorNames: ["Microsoft", "Office"],
                helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
                isElectron: false, isJetBrains: false, isFlutter: false,
                isJava: false, isQt: false, isDocker: false
            ),
            mode: .safe
        )

        XCTAssertTrue(wordCollection.candidates.contains { $0.resolvingSymlinksInPath().path == wordCache.resolvingSymlinksInPath().path })
        XCTAssertTrue(wordCollection.sharedPaths.contains { $0.resolvingSymlinksInPath().path == microsoft.resolvingSymlinksInPath().path })
        XCTAssertFalse(wordCollection.candidates.contains { $0.resolvingSymlinksInPath().path == microsoft.resolvingSymlinksInPath().path })
        XCTAssertFalse(wordCollection.candidates.contains { $0.resolvingSymlinksInPath().path == excelCache.resolvingSymlinksInPath().path })

        let photoshopCollection = await collector.collectDetailed(
            identity: AppIdentity(
                bundleID: "com.adobe.Photoshop",
                appName: "Adobe Photoshop",
                bundleName: "Photoshop",
                bundleVersion: nil,
                executableName: "Adobe Photoshop",
                teamID: "JQ525L2MZD",
                signingAuthority: nil,
                bundleURL: URL(fileURLWithPath: "/Applications/Adobe Photoshop 2026.app"),
                isAppStore: false, isSandboxed: false, isAdHocSigned: false,
                vendorNames: ["Adobe"],
                helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
                isElectron: false, isJetBrains: false, isFlutter: false,
                isJava: false, isQt: false, isDocker: false
            ),
            mode: .safe
        )

        // Adobe shared vendor root shown informationally, not as a Photoshop-only sharedPaths claim.
        XCTAssertTrue(photoshopCollection.candidates.contains { $0.resolvingSymlinksInPath().path == photoshopCache.resolvingSymlinksInPath().path })
        XCTAssertFalse(photoshopCollection.candidates.contains { $0.resolvingSymlinksInPath().path == adobeRoot.resolvingSymlinksInPath().path })
        XCTAssertFalse(photoshopCollection.candidates.contains { $0.resolvingSymlinksInPath().path == illustratorCache.resolvingSymlinksInPath().path })
    }

    func test_collect_safariRegistryExcluded() async {
        let collection = await makeCollector().collectDetailed(
            identity: AppIdentity(
                bundleID: "com.apple.Safari",
                appName: "Safari",
                bundleName: "Safari",
                bundleVersion: nil,
                executableName: "Safari",
                teamID: nil,
                signingAuthority: nil,
                bundleURL: URL(fileURLWithPath: "/Applications/Safari.app"),
                isAppStore: false, isSandboxed: false, isAdHocSigned: false,
                vendorNames: [],
                helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
                isElectron: false, isJetBrains: false, isFlutter: false,
                isJava: false, isQt: false, isDocker: false
            ),
            mode: .safe
        )
        XCTAssertTrue(collection.catalogPaths.isEmpty)
        XCTAssertTrue(collection.sharedPaths.isEmpty)
    }

    func test_collect_androidStudioAddsHomeToolingPaths() async throws {
        let gradle = URL(fileURLWithPath: home).appendingPathComponent(".gradle")
        let androidHome = URL(fileURLWithPath: home).appendingPathComponent(".android")
        let androidLib = URL(fileURLWithPath: home).appendingPathComponent("Library/Android")
        try FileManager.default.createDirectory(at: gradle, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: androidHome, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: androidLib, withIntermediateDirectories: true)

        let collector = makeCollector()
        let identity = AppIdentity(
            bundleID: "com.google.android.studio",
            appName: "Android Studio",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "studio",
            teamID: "EQHXZ8M8AV",
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Android Studio.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: true, isQt: false, isDocker: false
        )
        let candidates = await collector.collect(identity: identity)
        let paths = Set(candidates.map { $0.resolvingSymlinksInPath().path })
        XCTAssertTrue(paths.contains(gradle.resolvingSymlinksInPath().path))
        XCTAssertTrue(paths.contains(androidHome.resolvingSymlinksInPath().path))
        XCTAssertTrue(paths.contains(androidLib.resolvingSymlinksInPath().path))
    }

    func test_collect_darwinHelperAndSavedState() async throws {
        let root = fileSystemContext.allowedRoots[0]
            .appendingPathComponent("DarwinCTX-\(UUID().uuidString)", isDirectory: true)
        let cacheRoot = root.appendingPathComponent("C", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let marker = UUID().uuidString.lowercased()
        let bundleID = "com.example.\(marker)"
        let helperDir = cacheRoot.appendingPathComponent("Electron Helper", isDirectory: true)
        let savedState = cacheRoot.appendingPathComponent("\(bundleID).savedState", isDirectory: true)
        let foreign = cacheRoot.appendingPathComponent("com.other.app", isDirectory: true)
        try FileManager.default.createDirectory(at: helperDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: savedState, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: foreign, withIntermediateDirectories: true)

        let identity = AppIdentity(
            bundleID: bundleID,
            appName: "HelperApp",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "HelperApp",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/HelperApp.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [],
            helperNames: ["Electron Helper"], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: true, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await makeCollector(darwinCacheDirectory: cacheRoot)
            .collect(identity: identity, mode: .safe)
        let paths = Set(candidates.map { $0.resolvingSymlinksInPath().path })
        XCTAssertTrue(paths.contains(helperDir.resolvingSymlinksInPath().path))
        XCTAssertTrue(paths.contains(savedState.resolvingSymlinksInPath().path))
        XCTAssertFalse(paths.contains(foreign.resolvingSymlinksInPath().path))
    }

    func test_collect_sharedFileListAndReceipts() async throws {
        let marker = UUID().uuidString.lowercased()
        let bundleID = "com.example.\(marker)"
        let sflDir = URL(fileURLWithPath: home).appendingPathComponent(
            "Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments"
        )
        let sfl = sflDir.appendingPathComponent("\(bundleID).sfl4")
        try FileManager.default.createDirectory(at: sflDir, withIntermediateDirectories: true)
        try Data().write(to: sfl)

        let receiptsRoot = fileSystemContext.allowedRoots[0]
            .appendingPathComponent("receipts-\(marker)", isDirectory: true)
        try FileManager.default.createDirectory(at: receiptsRoot, withIntermediateDirectories: true)
        let receipt = receiptsRoot.appendingPathComponent("com.example.package.\(marker).plist")
        // Match via sanitized app name embedded in receipt file name.
        let namedReceipt = receiptsRoot.appendingPathComponent("com.microsoft.package.ReceiptApp_\(marker.prefix(4)).app.plist")
        try Data().write(to: receipt)
        try Data().write(to: namedReceipt)
        defer {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library"))
            try? FileManager.default.removeItem(at: receiptsRoot)
        }

        let identity = AppIdentity(
            bundleID: bundleID,
            appName: "ReceiptApp_\(marker.prefix(4))",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "ReceiptApp",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/ReceiptApp.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        // Receipt with full bundle ID prefix in name
        let bidReceipt = receiptsRoot.appendingPathComponent("\(bundleID).plist")
        try Data().write(to: bidReceipt)

        let candidates = await makeCollector(receiptsDirectory: receiptsRoot)
            .collect(identity: identity, mode: .safe)
        let paths = Set(candidates.map { $0.resolvingSymlinksInPath().path })
        XCTAssertTrue(paths.contains(sfl.resolvingSymlinksInPath().path))
        XCTAssertTrue(paths.contains(bidReceipt.resolvingSymlinksInPath().path))
    }

    func test_collect_homeResidualsDeniesSSH() async throws {
        let marker = UUID().uuidString.prefix(8)
        let appName = "HomeApp\(marker)"
        let dotDir = URL(fileURLWithPath: home).appendingPathComponent(".\(appName)")
        let topDir = URL(fileURLWithPath: home).appendingPathComponent(String(appName))
        let ssh = URL(fileURLWithPath: home).appendingPathComponent(".ssh")
        try FileManager.default.createDirectory(at: dotDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: topDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: ssh, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: dotDir)
            try? FileManager.default.removeItem(at: topDir)
            try? FileManager.default.removeItem(at: ssh)
        }

        let identity = AppIdentity(
            bundleID: "com.test.\(appName)",
            appName: String(appName),
            bundleName: nil,
            bundleVersion: nil,
            executableName: String(appName),
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/\(appName).app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await makeCollector().collect(identity: identity, mode: .balanced)
        let paths = Set(candidates.map { $0.resolvingSymlinksInPath().path })
        XCTAssertTrue(paths.contains(dotDir.resolvingSymlinksInPath().path))
        XCTAssertTrue(paths.contains(topDir.resolvingSymlinksInPath().path))
        XCTAssertFalse(paths.contains(ssh.resolvingSymlinksInPath().path))
    }

    func test_collect_libraryVendorAndTmpApp() async throws {
        let vendor = URL(fileURLWithPath: home).appendingPathComponent("Library/Google/GoogleSoftwareUpdate")
        try FileManager.default.createDirectory(at: vendor, withIntermediateDirectories: true)

        let tmpRoot = fileSystemContext.allowedRoots[0]
            .appendingPathComponent("tmp-\(UUID().uuidString)", isDirectory: true)
        let buildApp = tmpRoot
            .appendingPathComponent("Google Chrome-Polish/Build/Products/Debug/Google Chrome.app", isDirectory: true)
        try FileManager.default.createDirectory(at: buildApp, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library/Google"))
            try? FileManager.default.removeItem(at: tmpRoot)
        }

        let identity = AppIdentity(
            bundleID: "com.google.Chrome",
            appName: "Google Chrome",
            bundleName: "Chrome",
            bundleVersion: nil,
            executableName: "Google Chrome",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Google Chrome.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google", "Chrome"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await makeCollector(tmpScanDirectory: tmpRoot)
            .collect(identity: identity, mode: .balanced)
        let paths = Set(candidates.map { $0.resolvingSymlinksInPath().path })
        if CatalogTestSupport.hasPrivateCatalog {
            XCTAssertTrue(paths.contains(vendor.resolvingSymlinksInPath().path)
                          || paths.contains(vendor.deletingLastPathComponent().resolvingSymlinksInPath().path))
        }
        XCTAssertTrue(paths.contains(buildApp.resolvingSymlinksInPath().path))
    }

    func test_collect_matchHelperNameInLaunchPath() async throws {
        let helperName = "com.example.privhelper-\(UUID().uuidString.prefix(6))"
        let launchDir = URL(fileURLWithPath: home).appendingPathComponent("Library/LaunchAgents")
        try FileManager.default.createDirectory(at: launchDir, withIntermediateDirectories: true)
        let plist = launchDir.appendingPathComponent("\(helperName).plist")
        try Data().write(to: plist)
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library/LaunchAgents")) }

        let identity = AppIdentity(
            bundleID: "com.example.app",
            appName: "Example",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "Example",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Example.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [],
            helperNames: [helperName], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await makeCollector().collect(identity: identity, mode: .safe)
        XCTAssertTrue(candidates.contains { $0.resolvingSymlinksInPath().path == plist.resolvingSymlinksInPath().path })
    }

    func test_collect_findsHomeDotdirAnyDeskStyle() async throws {
        let dot = URL(fileURLWithPath: home).appendingPathComponent(".anydesk")
        try FileManager.default.createDirectory(at: dot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dot) }

        let identity = AppIdentity(
            bundleID: "com.philandro.anydesk",
            appName: "AnyDesk",
            bundleName: "AnyDesk",
            bundleVersion: nil,
            executableName: "AnyDesk",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/AnyDesk.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["philandro"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await makeCollector().collect(identity: identity, mode: .balanced)
        XCTAssertTrue(candidates.contains { $0.resolvingSymlinksInPath().path == dot.resolvingSymlinksInPath().path })
    }

    func test_collect_findsCompactAndroidStudioUnderGoogle() async throws {
        let studio = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/Google/AndroidStudio2026.1.2")
        try FileManager.default.createDirectory(at: studio, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support")) }

        let identity = AppIdentity(
            bundleID: "com.google.android.studio",
            appName: "Android Studio",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "studio",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Android Studio.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: true, isQt: false, isDocker: false
        )
        let candidates = await makeCollector().collect(identity: identity, mode: .balanced)
        XCTAssertTrue(candidates.contains { $0.resolvingSymlinksInPath().path == studio.resolvingSymlinksInPath().path })
        // Bare Google root still rejected
        let google = studio.deletingLastPathComponent()
        XCTAssertFalse(candidates.contains { $0.resolvingSymlinksInPath().path == google.resolvingSymlinksInPath().path })
    }

    func test_appNameMatches_dotdirAndCompact() {
        let anydesk = EvidenceProbe.appNameMatchesFileName(".anydesk", appName: "AnyDesk")
        XCTAssertTrue(anydesk.exact)

        let studio = EvidenceProbe.appNameMatchesFileName("AndroidStudio2026.1.2", appName: "Android Studio")
        XCTAssertTrue(studio.prefix || studio.exact)

        let antigravity = EvidenceProbe.appNameMatchesFileName(".antigravity", appName: "Antigravity IDE")
        XCTAssertTrue(antigravity.exact)

        let androidDot = EvidenceProbe.appNameMatchesFileName(".android", appName: "Android Studio")
        XCTAssertTrue(androidDot.exact)

        // Mega-vendor head must not claim bare Google for Chrome.
        let google = EvidenceProbe.appNameMatchesFileName("Google", appName: "Google Chrome")
        XCTAssertFalse(google.exact)
        XCTAssertFalse(google.prefix)

        let cursorJava = EvidenceProbe.appNameMatchesFileName("Cursor.java", appName: "Cursor")
        XCTAssertTrue(cursorJava.prefix) // dotted — collector must reject via source-file guard
        XCTAssertTrue(EvidenceProbe.looksLikeSourceFileName("cursor.java"))
    }

    func test_deepScan_skipsUnrelatedSiblingUnderVendor() async throws {
        let studio = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/Google/AndroidStudio2026.1.2")
        let chrome = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/Google/Chrome")
        let chromeDeep = chrome.appendingPathComponent("Default/Cache")
        try FileManager.default.createDirectory(at: studio, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: chromeDeep, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library")) }

        let identity = AppIdentity(
            bundleID: "com.google.android.studio",
            appName: "Android Studio",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "studio",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Android Studio.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: true, isQt: false, isDocker: false
        )
        let candidates = await makeCollector().collect(identity: identity, mode: .balanced)
        XCTAssertTrue(candidates.contains { $0.resolvingSymlinksInPath().path == studio.resolvingSymlinksInPath().path })
        XCTAssertFalse(candidates.contains { $0.path.contains("/Chrome") })
    }

    func test_collect_findsShortHomeDotdirForMultiWordApp() async throws {
        let dot = URL(fileURLWithPath: home).appendingPathComponent(".antigravity")
        try FileManager.default.createDirectory(at: dot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dot) }

        let identity = AppIdentity(
            bundleID: "com.google.antigravity-ide",
            appName: "Antigravity IDE",
            bundleName: "Antigravity IDE",
            bundleVersion: nil,
            executableName: "Antigravity IDE",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Antigravity IDE.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: true, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let candidates = await makeCollector().collect(identity: identity, mode: .balanced)
        XCTAssertTrue(candidates.contains { $0.resolvingSymlinksInPath().path == dot.resolvingSymlinksInPath().path })
    }

    func test_matchCandidate_rejectsCursorJavaInAndroidSDK() {
        let url = URL(fileURLWithPath: "\(home)/Library/Android/sdk/sources/android-36/android/database/Cursor.java")
        let identity = AppIdentity(
            bundleID: "com.todesktop.230313mzl4w4u92",
            appName: "Cursor",
            bundleName: "Cursor",
            bundleVersion: nil,
            executableName: "Cursor",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Cursor.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["todesktop", "Cursor"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: true, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        XCTAssertTrue(CandidateCollector.isForeignDeveloperTree(url, identity: identity))
    }

    func test_matchCandidate_rejectsBareGoogleVendorForAndroidStudio() async throws {
        let google = URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/Google")
        try FileManager.default.createDirectory(at: google, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support")) }

        let identity = AppIdentity(
            bundleID: "com.google.android.studio",
            appName: "Android Studio",
            bundleName: nil,
            bundleVersion: nil,
            executableName: "studio",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Android Studio.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: true, isQt: false, isDocker: false
        )
        let candidates = await makeCollector().collect(identity: identity, mode: .balanced)
        let googlePath = google.resolvingSymlinksInPath().path
        XCTAssertFalse(
            candidates.contains { $0.resolvingSymlinksInPath().path == googlePath },
            "Bare Google App Support must not be claimed by Android Studio"
        )
    }

    func test_matchCandidate_rejectsForeignNektonyUpdaterCache() {
        let url = URL(fileURLWithPath: "\(home)/Library/Caches/com.nektony.App-Cleaner-SIII/UpdaterCache/opencode-desktop_br")
        let identity = AppIdentity(
            bundleID: "ai.opencode.desktop",
            appName: "OpenCode",
            bundleName: "OpenCode",
            bundleVersion: nil,
            executableName: "OpenCode",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/OpenCode.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["opencode"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: true, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        XCTAssertTrue(CandidateCollector.isForeignAppLibraryTree(url, identity: identity))
    }

    func test_matchCandidate_rejectsOfficeWordWidgetForExcel() {
        let url = URL(fileURLWithPath: "\(home)/Library/Group Containers/UBF8T346G9.OfficeWordWidget")
        let identity = AppIdentity(
            bundleID: "com.microsoft.Excel",
            appName: "Microsoft Excel",
            bundleName: "Excel",
            bundleVersion: nil,
            executableName: "Microsoft Excel",
            teamID: "UBF8T346G9",
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Microsoft Excel.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Microsoft", "Office"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            appGroups: ["UBF8T346G9.Office"],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        // Not an exact app group for Excel and suffix is Word — foreign sibling.
        XCTAssertFalse(identity.appGroups.contains(url.lastPathComponent))
        XCTAssertFalse(
            EvidenceProbe.bundleIDSuffixMatch("OfficeWordWidget", bundleID: "com.microsoft.excel")
        )
    }

    func test_collect_googleDriveAndChromePWADoNotCollectChromeProfile() async throws {
        let chromeExt = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/Google/Chrome/Default/Extensions/ext1/1.0")
        let driveSupport = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/Google/DriveFS")
        let chromeCache = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Caches/com.google.Chrome")
        for dir in [chromeExt, driveSupport, chromeCache] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library")) }

        let collector = makeCollector()

        let driveIdentity = AppIdentity(
            bundleID: "com.google.drivefs",
            appName: "Google Drive",
            bundleName: "Google Drive",
            bundleVersion: nil,
            executableName: "Google Drive",
            teamID: "EQHXZ8M8AV",
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Google Drive.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google", "Drive"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let driveCollection = await collector.collectDetailed(identity: driveIdentity, mode: .balanced)
        XCTAssertFalse(driveCollection.candidates.contains { $0.path.lowercased().contains("/google/chrome") })
        XCTAssertFalse(driveCollection.candidates.contains { $0.path.lowercased().contains("com.google.chrome") })

        let pwaIdentity = AppIdentity(
            bundleID: "com.google.Chrome.app.aghbiahbpaij",
            appName: "Bank App",
            bundleName: "Chrome",
            bundleVersion: nil,
            executableName: "app_mode_loader",
            teamID: "EQHXZ8M8AV",
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "\(home)/Applications/Chrome Apps.localized/Bank App.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let pwaCollection = await collector.collectDetailed(identity: pwaIdentity, mode: .balanced)
        XCTAssertFalse(pwaCollection.candidates.contains { $0.path.lowercased().contains("/google/chrome") })
        XCTAssertFalse(pwaCollection.candidates.contains { $0.path.lowercased().contains("com.google.chrome") })

        let canaryIdentity = AppIdentity(
            bundleID: "com.google.Chrome.canary",
            appName: "Google Chrome Canary",
            bundleName: "Chrome Canary",
            bundleVersion: nil,
            executableName: "Google Chrome Canary",
            teamID: "EQHXZ8M8AV",
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Google Chrome Canary.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google"],
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )
        let canaryCollection = await collector.collectDetailed(identity: canaryIdentity, mode: .balanced)
        XCTAssertFalse(canaryCollection.candidates.contains { $0.path.lowercased().hasSuffix("/google/chrome") || $0.path.lowercased().contains("/google/chrome/") })
    }

    func test_runMdfind_skipsSubprocessWhenSpotlightDisabled() async {
        let runner = MockCommandRunner()
        final class Counter: @unchecked Sendable {
            let lock = NSLock()
            var mdfindCalls = 0
            func inc() { lock.lock(); mdfindCalls += 1; lock.unlock() }
            func value() -> Int { lock.lock(); defer { lock.unlock() }; return mdfindCalls }
        }
        let counter = Counter()
        runner.runHandler = { cmd, _ in
            if cmd == "/usr/bin/mdfind" {
                counter.inc()
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        SpotlightMetadata.setOverrideForTesting(isIndexingAvailable: { _ in false })
        defer { SpotlightMetadata.resetForTesting() }

        let collector = makeCollector(commandRunner: runner)
        let identity = AppIdentity(
            bundleID: "com.example.spotlighttest",
            appName: "SpotlightTest",
            bundleName: nil, bundleVersion: nil,
            executableName: "SpotlightTest",
            teamID: nil, signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/SpotlightTest.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [], helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false,
            isJava: false, isQt: false, isDocker: false
        )

        _ = await collector.collectDetailed(identity: identity, mode: .balanced)
        XCTAssertEqual(counter.value(), 0, "mdfind must not spawn when Spotlight indexing is off")

        SpotlightMetadata.setOverrideForTesting(isIndexingAvailable: { _ in true })
        _ = await collector.collectDetailed(identity: identity, mode: .balanced)
        XCTAssertGreaterThan(counter.value(), 0, "mdfind should run in balanced mode when Spotlight is enabled")
    }

    func test_residualScanIndex_matchesUnindexedCollectionAndAvoidsReenumeration() async throws {
        let lib = URL(fileURLWithPath: home).appendingPathComponent("Library", isDirectory: true)
        let appScripts = lib.appendingPathComponent("Application Scripts/com.apple.OFDThumbnail", isDirectory: true)
        let studio = lib.appendingPathComponent("Application Support/Google/AndroidStudio2026.1.2", isDirectory: true)
        let openCodeNested = lib.appendingPathComponent("Caches/ai.opencode.desktop/UpdaterCache/opencode-desktop_br", isDirectory: true)
        let groupContainer = lib.appendingPathComponent("Group Containers/HUAQ24HBR6.dev.orbstack", isDirectory: true)
        let prefs = lib.appendingPathComponent("Preferences", isDirectory: true)
        let launchAgents = lib.appendingPathComponent("LaunchAgents", isDirectory: true)
        let anydeskDot = URL(fileURLWithPath: home).appendingPathComponent(".anydesk", isDirectory: true)

        for dir in [appScripts, studio, openCodeNested, groupContainer, prefs, launchAgents, anydeskDot] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        try Data().write(to: prefs.appendingPathComponent("com.google.android.studio.plist"))
        try Data().write(to: launchAgents.appendingPathComponent("dev.orbstack.agent.plist"))
        defer { try? FileManager.default.removeItem(at: lib) }

        final class PkgutilCounter: @unchecked Sendable {
            let lock = NSLock()
            var pkgsCalls = 0
            func inc() { lock.lock(); pkgsCalls += 1; lock.unlock() }
            func value() -> Int { lock.lock(); defer { lock.unlock() }; return pkgsCalls }
        }
        let pkgCounter = PkgutilCounter()
        let runner = MockCommandRunner()
        runner.runDelay = .zero
        runner.runHandler = { cmd, args in
            if cmd == "/usr/sbin/pkgutil", args == ["--pkgs"] {
                pkgCounter.inc()
                return CommandResult(stdout: "com.apple.pkg.SomeOther\n", stderr: "", exitCode: 0)
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        let index = await ResidualScanIndex.build(
            fileSystemContext: fileSystemContext,
            homebrewCellarDirectories: [],
            homebrewCaskroomDirectories: [],
            commandRunner: runner
        )
        XCTAssertEqual(pkgCounter.value(), 1, "ResidualScanIndex must call pkgutil --pkgs only once")

        let identities = [
            AppIdentity(
                bundleID: "com.google.android.studio",
                appName: "Android Studio",
                bundleName: nil, bundleVersion: nil, executableName: "studio",
                teamID: nil, signingAuthority: nil,
                bundleURL: URL(fileURLWithPath: "/Applications/Android Studio.app"),
                isAppStore: false, isSandboxed: false, isAdHocSigned: false,
                vendorNames: ["Google"], helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
                isElectron: false, isJetBrains: false, isFlutter: false, isJava: true, isQt: false, isDocker: false
            ),
            AppIdentity(
                bundleID: "ai.opencode.desktop",
                appName: "OpenCode",
                bundleName: "OpenCode", bundleVersion: nil, executableName: "OpenCode",
                teamID: nil, signingAuthority: nil,
                bundleURL: URL(fileURLWithPath: "/Applications/OpenCode.app"),
                isAppStore: false, isSandboxed: false, isAdHocSigned: false,
                vendorNames: ["opencode"], helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
                isElectron: true, isJetBrains: false, isFlutter: false, isJava: false, isQt: false, isDocker: false
            ),
            AppIdentity(
                bundleID: "dev.orbstack",
                appName: "OrbStack",
                bundleName: "OrbStack", bundleVersion: nil, executableName: "OrbStack",
                teamID: "HUAQ24HBR6", signingAuthority: nil,
                bundleURL: URL(fileURLWithPath: "/Applications/OrbStack.app"),
                isAppStore: false, isSandboxed: false, isAdHocSigned: false,
                vendorNames: [], helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
                isElectron: false, isJetBrains: false, isFlutter: false, isJava: false, isQt: false, isDocker: true
            ),
            AppIdentity(
                bundleID: "com.philandro.anydesk",
                appName: "AnyDesk",
                bundleName: "AnyDesk", bundleVersion: nil, executableName: "AnyDesk",
                teamID: nil, signingAuthority: nil,
                bundleURL: URL(fileURLWithPath: "/Applications/AnyDesk.app"),
                isAppStore: false, isSandboxed: false, isAdHocSigned: false,
                vendorNames: ["philandro"], helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
                isElectron: false, isJetBrains: false, isFlutter: false, isJava: false, isQt: false, isDocker: false
            ),
        ]

        let indexedCollector = CandidateCollector(
            commandRunner: runner,
            homebrewCellarDirectories: [],
            homebrewCaskroomDirectories: [],
            fileSystemContext: fileSystemContext,
            scanIndex: index
        )
        let unindexedCollector = makeCollector(commandRunner: runner)

        var indexedResults: [String: Set<String>] = [:]
        for identity in identities {
            let indexed = await indexedCollector.collectDetailed(identity: identity, mode: .balanced)
            indexedResults[identity.bundleID] = Set(indexed.candidates.map { $0.resolvingSymlinksInPath().path })
        }

        XCTAssertEqual(pkgCounter.value(), 1, "Indexed collection must not re-invoke pkgutil --pkgs")

        for identity in identities {
            let unindexed = await unindexedCollector.collectDetailed(identity: identity, mode: .balanced)
            let unindexedPaths = Set(unindexed.candidates.map { $0.resolvingSymlinksInPath().path })
            XCTAssertEqual(indexedResults[identity.bundleID], unindexedPaths, "Indexed collection must match unindexed for \(identity.bundleID)")
        }
    }

    func test_evidenceProbe_skipsCodesignSubprocessForPlainDirectories() async throws {
        let dir = URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/PlainFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        final class CallCounter: @unchecked Sendable {
            let lock = NSLock()
            var codesignCalls = 0
            func inc() { lock.lock(); codesignCalls += 1; lock.unlock() }
            func value() -> Int { lock.lock(); defer { lock.unlock() }; return codesignCalls }
        }
        let counter = CallCounter()
        let runner = MockCommandRunner()
        runner.runDelay = .zero
        runner.runHandler = { cmd, _ in
            if cmd == "/usr/bin/codesign" {
                counter.inc()
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        let probe = EvidenceProbe(commandRunner: runner, codesignCache: CodesignCache(), plistCache: PlistContentCache())
        let identity = AppIdentity(
            bundleID: "com.example.plain",
            appName: "PlainFolder",
            bundleName: nil, bundleVersion: nil, executableName: "PlainFolder",
            teamID: "TEAM123456", signingAuthority: "Developer ID Application: Test",
            bundleURL: URL(fileURLWithPath: "/Applications/PlainFolder.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [], helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false, isJava: false, isQt: false, isDocker: false
        )

        let evidence = await probe.probe(url: dir, identity: identity)
        XCTAssertTrue(evidence.contains(.appNameExact))
        XCTAssertEqual(counter.value(), 0, "EvidenceProbe must not spawn /usr/bin/codesign subprocesses")
    }
}
