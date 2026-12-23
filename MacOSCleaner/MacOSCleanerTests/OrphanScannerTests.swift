import XCTest
@testable import MacOSCleaner

final class OrphanScannerTests: XCTestCase {
    var fileSystemContext: FileSystemContext!
    var testRoot: URL!
    var safetyManager: SafetyManager!
    var mockRunner: MockCommandRunner!
    var plistCache: PlistContentCache!
    var codesignCache: CodesignCache!
    var scanner: OrphanScanner!

    override func setUpWithError() throws {
        try super.setUpWithError()
        fileSystemContext = try FileSystemContext.isolatedTestRoot()
        testRoot = fileSystemContext.homeDirectory
        safetyManager = SafetyManager(homeDirectory: fileSystemContext.homePath, fileSystemContext: fileSystemContext)
        mockRunner = MockCommandRunner()
        plistCache = PlistContentCache()
        codesignCache = CodesignCache()
        scanner = try makeScanner()
    }

    private func makeScanner(
        installedApps: [(name: String, bundleID: String)] = [],
        cellarDirectories: [URL]? = nil,
        isUserCLICommandInstalled: (@Sendable (String) async -> Bool)? = nil
    ) throws -> OrphanScanner {
        let appsDir = fileSystemContext.allowedRoots[0].appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: appsDir, withIntermediateDirectories: true)
        for app in installedApps {
            try writeAppBundle(named: app.name, bundleID: app.bundleID, in: appsDir)
        }
        let cellar = cellarDirectories ?? [
            fileSystemContext.allowedRoots[0].appendingPathComponent("EmptyCellar", isDirectory: true)
        ]
        for dir in cellar {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let discovery = AppDiscovery(
            commandRunner: CommandRunner(),
            homebrewCellarDirectories: cellar,
            searchDirectories: [appsDir]
        )
        return OrphanScanner(
            safetyManager: safetyManager,
            commandRunner: CommandRunner(),
            fileSystemContext: fileSystemContext,
            codesignCache: codesignCache,
            plistCache: plistCache,
            appDiscovery: discovery,
            homebrewCellarDirectories: cellar,
            isUserCLICommandInstalled: isUserCLICommandInstalled
        )
    }

    @discardableResult
    private func writeAppBundle(named name: String, bundleID: String, in directory: URL) throws -> URL {
        let appURL = directory.appendingPathComponent("\(name).app", isDirectory: true)
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleName": name,
            "CFBundleExecutable": name,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        return appURL
    }

    private func writePayload(at url: URL, bytes: Int = 8192) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0xAB, count: bytes).write(to: url)
    }

    override func tearDownWithError() throws {
        if let root = fileSystemContext?.allowedRoots.first {
            try? FileManager.default.removeItem(at: root)
        }
        scanner = nil
        safetyManager = nil
        fileSystemContext = nil
        testRoot = nil
        try super.tearDownWithError()
    }

    func testOrphanScannerInitialization() {
        XCTAssertNotNil(scanner)
    }

    func testOrphanItemModel_calculatesProperties() {
        let dummyURL = URL(fileURLWithPath: "/Users/test/Library/Preferences/com.example.orphan.plist")
        let item = OrphanItem(
            url: dummyURL,
            name: "Orphan",
            bundleID: "com.example.orphan",
            sizeBytes: 1024,
            category: "Preferences",
            evidence: [.bundleIDExact, .plistContent],
            confidence: .veryLikely,
            score: 80,
            isSelected: true
        )

        XCTAssertEqual(item.name, "Orphan")
        XCTAssertEqual(item.bundleID, "com.example.orphan")
        XCTAssertEqual(item.sizeBytes, 1024)
        XCTAssertEqual(item.category, "Preferences")
        XCTAssertEqual(item.confidence, .veryLikely)
        XCTAssertEqual(item.score, 80)
        XCTAssertTrue(item.isSelected)
        XCTAssertTrue(item.evidence.contains(.bundleIDExact))
    }

    func testOrphanScanner_scanOrphans_findsUnownedContainer() async throws {
        let containerDir = testRoot
            .appendingPathComponent("Library/Containers", isDirectory: true)
            .appendingPathComponent("com.unknown.orphanapp", isDirectory: true)
        try FileManager.default.createDirectory(at: containerDir, withIntermediateDirectories: true)
        let sampleFile = containerDir.appendingPathComponent("data.bin")
        try Data(repeating: 0xAA, count: 8192).write(to: sampleFile)

        let orphans = try await scanner.scanOrphans()
        XCTAssertFalse(orphans.isEmpty, "Should find unowned container orphan")

        if let found = orphans.first(where: { $0.bundleID == "com.unknown.orphanapp" || $0.name == "Orphanapp" }) {
            XCTAssertEqual(found.category, "Containers")
            XCTAssertGreaterThanOrEqual(found.sizeBytes, 8192)
            XCTAssertTrue(found.evidence.contains(.container) || found.evidence.contains(.bundleIDExact))
            XCTAssertGreaterThanOrEqual(found.confidence, .possible)
        }
    }

    func testOrphanScanner_homebrewFormulaInstalledInCellar_notFlaggedAsOrphan() async throws {
        let cellar = fileSystemContext.allowedRoots[0].appendingPathComponent("Homebrew/Cellar", isDirectory: true)
        let formulaVersionDir = cellar.appendingPathComponent("languagetool/6.5", isDirectory: true)
        try FileManager.default.createDirectory(at: formulaVersionDir, withIntermediateDirectories: true)

        let launchAgents = testRoot.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        try FileManager.default.createDirectory(at: launchAgents, withIntermediateDirectories: true)
        let plistURL = launchAgents.appendingPathComponent("homebrew.mxcl.languagetool.plist")
        let plistData = try PropertyListSerialization.data(
            fromPropertyList: [
                "Label": "homebrew.mxcl.languagetool",
                "ProgramArguments": ["/opt/homebrew/opt/languagetool/bin/languagetool-server"]
            ],
            format: .xml,
            options: 0
        )
        try plistData.write(to: plistURL)

        let customScanner = try makeScanner(cellarDirectories: [cellar])

        let orphans = try await customScanner.scanOrphans()
        XCTAssertFalse(
            orphans.contains { $0.url.lastPathComponent == "homebrew.mxcl.languagetool.plist" },
            "Installed Homebrew formula LaunchAgent must not be flagged as orphan"
        )
    }

    func testOrphanScanner_homebrewLaunchAgentWithExistingBinary_notFlaggedAsOrphan() async throws {
        let emptyCellar = fileSystemContext.allowedRoots[0].appendingPathComponent("EmptyCellar", isDirectory: true)
        try FileManager.default.createDirectory(at: emptyCellar, withIntermediateDirectories: true)

        let customBinDir = fileSystemContext.allowedRoots[0].appendingPathComponent("custom-brew/opt/myservice/bin", isDirectory: true)
        try FileManager.default.createDirectory(at: customBinDir, withIntermediateDirectories: true)
        let binaryURL = customBinDir.appendingPathComponent("myservice")
        try Data("#!/bin/sh\n".utf8).write(to: binaryURL)

        let launchAgents = testRoot.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        try FileManager.default.createDirectory(at: launchAgents, withIntermediateDirectories: true)
        let plistURL = launchAgents.appendingPathComponent("homebrew.mxcl.myservice.plist")
        let plistData = try PropertyListSerialization.data(
            fromPropertyList: [
                "Label": "homebrew.mxcl.myservice",
                "ProgramArguments": [binaryURL.path, "--daemon"]
            ],
            format: .xml,
            options: 0
        )
        try plistData.write(to: plistURL)

        let customScanner = try makeScanner(cellarDirectories: [emptyCellar])

        let orphans = try await customScanner.scanOrphans()
        XCTAssertFalse(
            orphans.contains { $0.url.lastPathComponent == "homebrew.mxcl.myservice.plist" },
            "Homebrew LaunchAgent whose binary exists on disk must not be flagged as orphan"
        )
    }

    func testOrphanScanner_homebrewFormulaUninstalled_neverMarkedGuaranteed() async throws {
        let emptyCellar = fileSystemContext.allowedRoots[0].appendingPathComponent("EmptyCellar", isDirectory: true)
        try FileManager.default.createDirectory(at: emptyCellar, withIntermediateDirectories: true)

        let launchAgents = testRoot.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        try FileManager.default.createDirectory(at: launchAgents, withIntermediateDirectories: true)
        let plistURL = launchAgents.appendingPathComponent("homebrew.mxcl.removedtool.plist")
        let missingBin = fileSystemContext.allowedRoots[0].appendingPathComponent("missing-opt/removedtool/bin/removedtool").path
        let plistData = try PropertyListSerialization.data(
            fromPropertyList: [
                "Label": "homebrew.mxcl.removedtool",
                "ProgramArguments": [missingBin]
            ],
            format: .xml,
            options: 0
        )
        try plistData.write(to: plistURL)

        let customScanner = try makeScanner(cellarDirectories: [emptyCellar])

        let orphans = try await customScanner.scanOrphans()
        let found = try XCTUnwrap(orphans.first { $0.url.lastPathComponent == "homebrew.mxcl.removedtool.plist" })
        XCTAssertLessThan(found.confidence, .guaranteed, "Uninstalled Homebrew service plist must never be marked Guaranteed")
        XCTAssertEqual(found.confidence, .veryLikely)
        XCTAssertEqual(found.category, "Launch Agents")
    }

    func testExtractBundleIDAndName_versionedPlistAndReverseDNS() {
        let py38 = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Preferences/python3.8.plist"))
        XCTAssertEqual(py38.bundleID, "python3.8")
        XCTAssertEqual(py38.name, "python3.8")

        let py312 = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Preferences/python3.12.plist"))
        XCTAssertEqual(py312.name, "python3.12")

        let orgPy38 = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Preferences/org.python.python3.8.plist"))
        XCTAssertEqual(orgPy38.name, "python3.8")

        let photoshop = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Preferences/com.adobe.Photoshop.2024.plist"))
        XCTAssertEqual(photoshop.name, "Photoshop 2024")

        let oneDrive = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Preferences/com.microsoft.OneDrive.plist"))
        XCTAssertEqual(oneDrive.name, "OneDrive")

        let container = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Containers/com.unknown.orphanapp"))
        XCTAssertEqual(container.bundleID, "com.unknown.orphanapp")
        XCTAssertEqual(container.name, "Orphanapp")

        let cacheFolder = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Caches/com.example.MyApp"))
        XCTAssertEqual(cacheFolder.bundleID, "com.example.MyApp")
        XCTAssertEqual(cacheFolder.name, "MyApp")

        let zoom = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Caches/us.zoom.xos"))
        XCTAssertEqual(zoom.bundleID, "us.zoom.xos")
        XCTAssertEqual(zoom.name, "Zoom")

        let arc = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/HTTPStorages/company.thebrowser.Browser"))
        XCTAssertEqual(arc.bundleID, "company.thebrowser.Browser")
        XCTAssertEqual(arc.name, "Browser")

        let byHost = OrphanScanner.extractBundleIDAndName(
            from: URL(fileURLWithPath: "/Users/test/Library/Preferences/ByHost/us.zoom.xos.A1B2C3D4-E5F6-7890-ABCD-EF1234567890.plist")
        )
        XCTAssertEqual(byHost.bundleID, "us.zoom.xos")
        XCTAssertEqual(byHost.name, "Zoom")

        let sfl = OrphanScanner.extractBundleIDAndName(
            from: URL(fileURLWithPath: "/Users/test/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/com.example.widget.sfl3")
        )
        XCTAssertEqual(sfl.bundleID, "com.example.widget")

        let cookies = OrphanScanner.extractBundleIDAndName(
            from: URL(fileURLWithPath: "/Users/test/Library/Cookies/com.example.widget.binarycookies")
        )
        XCTAssertEqual(cookies.bundleID, "com.example.widget")
    }

    func testOrphanItem_localizedCategory_spanish() {
        LanguageManager.testingLock.lock()
        defer {
            LanguageManager.shared.setLanguage(.english)
            LanguageManager.testingLock.unlock()
        }

        LanguageManager.shared.setLanguage(.spanish)
        XCTAssertEqual(OrphanItem.localizedCategoryName(for: "Preferences"), "Preferencias")
        XCTAssertEqual(OrphanItem.localizedCategoryName(for: "Other"), "Otros")
        XCTAssertEqual(OrphanItem.localizedCategoryName(for: "Launch Agents"), "Agentes de inicio")
    }

    func testScanOrphans_ignoresSystemTVAppServicesAndSharedSentrySDK() async throws {
        let fm = FileManager.default
        let payload = Data(repeating: 0xAA, count: 8192)

        let protectedDirs = [
            testRoot.appendingPathComponent("Library/Group Containers/group.tvappservices.container", isDirectory: true),
            testRoot.appendingPathComponent("Library/Containers/tvappservices.container", isDirectory: true),
            testRoot.appendingPathComponent("Library/Caches/io.sentry", isDirectory: true),
            testRoot.appendingPathComponent("Library/Caches/com.plausiblelabs.crashreporter.data", isDirectory: true),
        ]
        for dir in protectedDirs {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try payload.write(to: dir.appendingPathComponent("blob.bin"))
        }

        let realOrphan = testRoot.appendingPathComponent("Library/Containers/com.unknown.deletedtool", isDirectory: true)
        try fm.createDirectory(at: realOrphan, withIntermediateDirectories: true)
        try payload.write(to: realOrphan.appendingPathComponent("blob.bin"))

        let orphans = try await scanner.scanOrphans()
        let paths = Set(orphans.map { $0.url.lastPathComponent.lowercased() })

        XCTAssertFalse(paths.contains("group.tvappservices.container"))
        XCTAssertFalse(paths.contains("tvappservices.container"))
        XCTAssertFalse(paths.contains("io.sentry"))
        XCTAssertFalse(paths.contains("com.plausiblelabs.crashreporter.data"))
        XCTAssertTrue(paths.contains("com.unknown.deletedtool"))
    }

    func testScanOrphans_megaVendorSiblingLeftoversAreNotHidden() async throws {
        let scanner = try makeScanner(installedApps: [("Google Chrome", "com.google.Chrome")])
        let prefs = testRoot.appendingPathComponent("Library/Preferences/com.google.GoogleEarthPro.plist")
        try writePayload(at: prefs, bytes: 256)
        let support = testRoot.appendingPathComponent("Library/Application Support/Google/Google Earth", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try writePayload(at: support.appendingPathComponent("data.bin"))

        let orphans = try await scanner.scanOrphans()
        XCTAssertTrue(
            orphans.contains { $0.bundleID == "com.google.GoogleEarthPro" || $0.url.lastPathComponent == "com.google.GoogleEarthPro.plist" },
            "Uninstalled Google Earth leftovers must remain visible when Chrome is installed"
        )
        XCTAssertFalse(
            orphans.contains { $0.url.lastPathComponent == "Google" },
            "Vendor hub Google must not be offered while sibling products remain"
        )
    }

    func testScanOrphans_githubPrefixDoesNotHideSiblingOrphans() async throws {
        let scanner = try makeScanner(installedApps: [("Foo", "io.github.foo.App")])
        let leftover = testRoot.appendingPathComponent("Library/Preferences/io.github.bar.Other.plist")
        try writePayload(at: leftover, bytes: 256)

        let orphans = try await scanner.scanOrphans()
        XCTAssertTrue(orphans.contains { $0.bundleID == "io.github.bar.Other" })
    }

    func testScanOrphans_genericNameTokensDoNotClaimForeignLeftovers() async throws {
        let scanner = try makeScanner(installedApps: [
            ("Telegram Desktop", "com.tdesktop.Telegram"),
            ("Visual Studio Code", "com.microsoft.VSCode"),
        ])
        let desktop = testRoot.appendingPathComponent("Library/Application Support/Claude Desktop", isDirectory: true)
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
        try writePayload(at: desktop.appendingPathComponent("data.bin"))
        let studio = testRoot.appendingPathComponent("Library/Application Support/OBS Studio", isDirectory: true)
        try FileManager.default.createDirectory(at: studio, withIntermediateDirectories: true)
        try writePayload(at: studio.appendingPathComponent("data.bin"))

        let orphans = try await scanner.scanOrphans()
        XCTAssertTrue(orphans.contains { $0.url.lastPathComponent == "Claude Desktop" })
        XCTAssertTrue(orphans.contains { $0.url.lastPathComponent == "OBS Studio" })
    }

    func testScanOrphans_brokenLaunchAgentIsOrphanLiveAgentIsNot() async throws {
        let liveBin = fileSystemContext.allowedRoots[0].appendingPathComponent("bin/live-agent")
        try FileManager.default.createDirectory(at: liveBin.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: liveBin)

        let agents = testRoot.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        try FileManager.default.createDirectory(at: agents, withIntermediateDirectories: true)

        let livePlist = agents.appendingPathComponent("com.example.liveagent.plist")
        try PropertyListSerialization.data(
            fromPropertyList: ["Label": "com.example.liveagent", "Program": liveBin.path],
            format: .xml,
            options: 0
        ).write(to: livePlist)

        let missingApp = "/Applications/DeletedOrphanApp.app/Contents/MacOS/DeletedOrphanApp"
        let brokenPlist = agents.appendingPathComponent("com.example.deletedagent.plist")
        try PropertyListSerialization.data(
            fromPropertyList: ["Label": "com.example.deletedagent", "Program": missingApp],
            format: .xml,
            options: 0
        ).write(to: brokenPlist)

        let orphans = try await scanner.scanOrphans()
        XCTAssertFalse(orphans.contains { $0.url.lastPathComponent == "com.example.liveagent.plist" })
        let broken = try XCTUnwrap(orphans.first { $0.url.lastPathComponent == "com.example.deletedagent.plist" })
        XCTAssertGreaterThanOrEqual(broken.confidence, .veryLikely)
        XCTAssertTrue(broken.isSelected)
    }

    func testScanOrphans_linksNamedSupportFolderToOrphanBundle() async throws {
        let prefs = testRoot.appendingPathComponent("Library/Preferences/com.vendor.Widget.plist")
        try writePayload(at: prefs, bytes: 256)
        let support = testRoot.appendingPathComponent("Library/Application Support/Widget", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try writePayload(at: support.appendingPathComponent("data.bin"))

        let orphans = try await scanner.scanOrphans()
        let named = try XCTUnwrap(orphans.first { $0.url.lastPathComponent == "Widget" })
        XCTAssertEqual(named.bundleID, "com.vendor.Widget")
        XCTAssertGreaterThanOrEqual(named.confidence, .veryLikely)
        XCTAssertTrue(named.isSelected)
    }

    func testScanOrphans_possibleNamedFolderIsUnselectedByDefault() async throws {
        let support = testRoot.appendingPathComponent("Library/Application Support/Figma", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try writePayload(at: support.appendingPathComponent("data.bin"))

        let orphans = try await scanner.scanOrphans()
        let named = try XCTUnwrap(orphans.first { $0.url.lastPathComponent == "Figma" })
        XCTAssertEqual(named.confidence, .possible)
        XCTAssertFalse(named.isSelected)
    }

    func testOrphanGroup_groupsByBundleIDAndSumsSize() {
        let a = OrphanItem(
            url: URL(fileURLWithPath: "/tmp/a/Library/Preferences/com.example.widget.plist"),
            name: "Widget",
            bundleID: "com.example.widget",
            sizeBytes: 100,
            category: "Preferences",
            confidence: .veryLikely,
            isSelected: true
        )
        let b = OrphanItem(
            url: URL(fileURLWithPath: "/tmp/a/Library/Application Support/Widget"),
            name: "Widget",
            bundleID: "com.example.widget",
            sizeBytes: 50,
            category: "Application Support",
            confidence: .possible,
            isSelected: false
        )
        let groups = OrphanGroup.grouping([a, b])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].totalSizeBytes, 150)
        XCTAssertEqual(groups[0].maxConfidence, .veryLikely)
        XCTAssertFalse(groups[0].allSelected)
    }

    func testExtractBundleIDAndName_rejectsNonReverseDNSVersionedPlist() {
        let result = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/tmp/Notes 1.2.plist"))
        XCTAssertNil(result.bundleID)
    }

    func testScanOrphans_ignoresUnlinkedDotAndXDGDirs() async throws {
        let aws = testRoot.appendingPathComponent(".aws", isDirectory: true)
        try FileManager.default.createDirectory(at: aws, withIntermediateDirectories: true)
        try writePayload(at: aws.appendingPathComponent("credentials"))

        let nvim = testRoot.appendingPathComponent(".config/nvim", isDirectory: true)
        try FileManager.default.createDirectory(at: nvim, withIntermediateDirectories: true)
        try writePayload(at: nvim.appendingPathComponent("init.lua"))

        let orphans = try await scanner.scanOrphans()
        XCTAssertFalse(orphans.contains { $0.url.lastPathComponent == ".aws" })
        XCTAssertFalse(orphans.contains { $0.url.lastPathComponent == "nvim" })
    }

    func testScanOrphans_doesNotFlagCLIReceiptWithoutMissingAppOrCluster() async throws {
        let receiptsDir = testRoot.appendingPathComponent("receipts", isDirectory: true)
        try FileManager.default.createDirectory(at: receiptsDir, withIntermediateDirectories: true)
        let receipt = receiptsDir.appendingPathComponent("org.nodejs.node.pkg.plist")
        try PropertyListSerialization.data(
            fromPropertyList: [
                "PackageIdentifier": "org.nodejs.node.pkg",
                "InstallPrefixPath": "/usr/local",
            ],
            format: .xml,
            options: 0
        ).write(to: receipt)

        let emptyApps = fileSystemContext.allowedRoots[0].appendingPathComponent("EmptyApps", isDirectory: true)
        try FileManager.default.createDirectory(at: emptyApps, withIntermediateDirectories: true)
        let localScanner = OrphanScanner(
            safetyManager: safetyManager,
            commandRunner: CommandRunner(),
            fileSystemContext: fileSystemContext,
            codesignCache: codesignCache,
            plistCache: plistCache,
            appDiscovery: AppDiscovery(
                commandRunner: CommandRunner(),
                homebrewCellarDirectories: [],
                searchDirectories: [emptyApps]
            ),
            homebrewCellarDirectories: [],
            darwinCacheDirectories: [],
            receiptsDirectory: receiptsDir
        )

        let orphans = try await localScanner.scanOrphans()
        XCTAssertFalse(orphans.contains { $0.url.lastPathComponent == "org.nodejs.node.pkg.plist" })
    }

    func testScanOrphans_respectsUserScanExclusionsInSecondPass() async throws {
        let defaults = UserDefaults.standard
        let previous = UserScanExclusions.paths()
        defer { UserScanExclusions.replace(previous, defaults: defaults) }

        let prefs = testRoot.appendingPathComponent("Library/Preferences/com.vendor.Widget.plist")
        try writePayload(at: prefs, bytes: 256)
        let support = testRoot.appendingPathComponent("Library/Application Support/Widget", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try writePayload(at: support.appendingPathComponent("data.bin"))

        UserScanExclusions.replace([support.path], defaults: defaults)
        let orphans = try await scanner.scanOrphans()
        XCTAssertFalse(orphans.contains { $0.url.standardizedFileURL.path == support.standardizedFileURL.path })
    }

    func testExtractBundleIDAndName_rejectsKotlinScriptCacheAndTechnicalNames() {
        let kts = OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Caches/main.kts.compiled.cache"))
        XCTAssertNil(kts.bundleID)
        XCTAssertFalse(OrphanScanner.isValidReverseDNSTLD("main"))
        XCTAssertFalse(OrphanScanner.isValidReverseDNSTLD("cache"))
        XCTAssertFalse(OrphanScanner.isValidReverseDNSTLD("menkaure"))
        XCTAssertTrue(OrphanScanner.isValidReverseDNSTLD("com"))
        XCTAssertTrue(OrphanScanner.isValidReverseDNSTLD("io"))
        XCTAssertTrue(OrphanScanner.isValidReverseDNSTLD("company"))

        XCTAssertEqual(OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Caches/com.example.MyApp")).bundleID, "com.example.MyApp")
        XCTAssertEqual(OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/Caches/us.zoom.xos")).bundleID, "us.zoom.xos")
        XCTAssertEqual(OrphanScanner.extractBundleIDAndName(from: URL(fileURLWithPath: "/Users/test/Library/HTTPStorages/company.thebrowser.Browser")).bundleID, "company.thebrowser.Browser")
    }

    func testScanOrphans_mainKtsCompiledCacheDoesNotHijackVSCodeCache() async throws {
        let ktsDir = testRoot.appendingPathComponent("Library/Caches/main.kts.compiled.cache", isDirectory: true)
        try writePayload(at: ktsDir.appendingPathComponent("script.jar"))
        let codeCache = testRoot.appendingPathComponent("Library/Application Support/Code/Cache", isDirectory: true)
        try writePayload(at: codeCache.appendingPathComponent("data.bin"))

        let orphansNoVSCode = try await scanner.scanOrphans()
        XCTAssertFalse(orphansNoVSCode.contains { $0.url.lastPathComponent == "main.kts.compiled.cache" })
        XCTAssertFalse(orphansNoVSCode.contains { $0.url.path.hasSuffix("/Code/Cache") })

        let scannerWithVSCode = try makeScanner(installedApps: [("Visual Studio Code", "com.microsoft.VSCode")])
        let orphansWithVSCode = try await scannerWithVSCode.scanOrphans()
        XCTAssertFalse(orphansWithVSCode.contains { $0.url.lastPathComponent == "main.kts.compiled.cache" })
        XCTAssertFalse(orphansWithVSCode.contains { $0.url.path.hasSuffix("/Code/Cache") })
    }

    func testScanOrphans_ignoresNonApplePrefixSystemFolders() async throws {
        let systemCaches = [
            "GeoServices", "CloudKit", "PassKit", "familycircled",
            "SiriEntityCache", "menkaure.enabled", "ColorSync"
        ]
        for name in systemCaches {
            let dir = testRoot.appendingPathComponent("Library/Caches/\(name)", isDirectory: true)
            try writePayload(at: dir.appendingPathComponent("blob.bin"))
        }
        let systemSupport = ["networkserviceproxy", "icdd", "DiskImages", "Categories"]
        for name in systemSupport {
            let dir = testRoot.appendingPathComponent("Library/Application Support/\(name)", isDirectory: true)
            try writePayload(at: dir.appendingPathComponent("blob.bin"))
        }
        let systemLogs = ["CoreSimulator"]
        for name in systemLogs {
            let dir = testRoot.appendingPathComponent("Library/Logs/\(name)", isDirectory: true)
            try writePayload(at: dir.appendingPathComponent("blob.bin"))
        }

        let orphans = try await scanner.scanOrphans()
        let foundNames = Set(orphans.map { $0.url.lastPathComponent })
        for name in systemCaches + systemSupport + systemLogs {
            XCTAssertFalse(foundNames.contains(name), "System folder \(name) must not be flagged as orphan")
        }
    }

    func testScanOrphans_ignoresSystemLibraryPathProtection() {
        XCTAssertTrue(OrphanScanner.isSystemOrProtected(file: URL(fileURLWithPath: "/Library/Caches/ColorSync")))
        XCTAssertTrue(OrphanScanner.isSystemOrProtected(file: URL(fileURLWithPath: "/Library/Caches/Desktop Pictures")))
        XCTAssertTrue(OrphanScanner.isSystemOrProtected(file: URL(fileURLWithPath: "/Users/test/Library/Application Support/networkserviceproxy")))
        XCTAssertFalse(OrphanScanner.isSystemOrProtected(file: URL(fileURLWithPath: "/Users/test/Library/Application Support/Figma")))
    }

    func testScanOrphans_vsCodeOwnsExtensionsAndSupportFolderWithoutHidingForeignApps() async throws {
        let customScanner = try makeScanner(installedApps: [("Visual Studio Code", "com.microsoft.VSCode")])
        let vsCodeOwned: [URL] = [
            testRoot.appendingPathComponent("Library/Application Support/Code", isDirectory: true),
            testRoot.appendingPathComponent("Library/Application Support/google-vscode-extension", isDirectory: true),
            testRoot.appendingPathComponent("Library/Application Support/vscode-sqltools", isDirectory: true),
            testRoot.appendingPathComponent("Library/Caches/copilot", isDirectory: true),
        ]
        for dir in vsCodeOwned {
            try writePayload(at: dir.appendingPathComponent("data.bin"))
        }
        let foreign = [
            testRoot.appendingPathComponent("Library/Application Support/OBS Studio", isDirectory: true),
            testRoot.appendingPathComponent("Library/Application Support/Claude Desktop", isDirectory: true),
        ]
        for dir in foreign {
            try writePayload(at: dir.appendingPathComponent("data.bin"))
        }

        let orphans = try await customScanner.scanOrphans()
        let found = Set(orphans.map { $0.url.lastPathComponent })
        XCTAssertFalse(found.contains("Code"))
        XCTAssertFalse(found.contains("google-vscode-extension"))
        XCTAssertFalse(found.contains("vscode-sqltools"))
        XCTAssertFalse(found.contains("copilot"))
        XCTAssertTrue(found.contains("OBS Studio"))
        XCTAssertTrue(found.contains("Claude Desktop"))
    }

    func testScanOrphans_installedCLIToolsAndHomebrewFormulaeNotFlaggedAsOrphans() async throws {
        let cellar = fileSystemContext.allowedRoots[0].appendingPathComponent("Homebrew/Cellar", isDirectory: true)
        try FileManager.default.createDirectory(
            at: cellar.appendingPathComponent("gitkraken-cli/3.0.0", isDirectory: true),
            withIntermediateDirectories: true
        )
        let cliScanner = try makeScanner(
            cellarDirectories: [cellar],
            isUserCLICommandInstalled: { tool in
                ["ngrok", "rtk", "dart", "brew"].contains(tool)
            }
        )
        let cliDirs = ["ngrok", "rtk", "Dart", "GitKrakenCLI"]
        for name in cliDirs {
            try writePayload(at: testRoot.appendingPathComponent("Library/Application Support/\(name)/state.bin"))
        }
        try writePayload(at: testRoot.appendingPathComponent("Library/Caches/Homebrew/formula.tar.gz"))
        let unownedApps = ["Paste", "Figma"]
        for name in unownedApps {
            try writePayload(at: testRoot.appendingPathComponent("Library/Application Support/\(name)/state.bin"))
        }

        let orphans = try await cliScanner.scanOrphans()
        let found = Set(orphans.map { $0.url.lastPathComponent })
        for name in cliDirs + ["Homebrew"] {
            XCTAssertFalse(found.contains(name), "Installed CLI tool folder \(name) must not be flagged as orphan")
        }
        XCTAssertTrue(found.contains("Paste"))
        XCTAssertTrue(found.contains("Figma"))
    }

    func testScanOrphans_gitKrakenCLIOwnedByInstalledGitLensExtension() async throws {
        let gitLens = testRoot.appendingPathComponent(".vscode/extensions/eamodio.gitlens-15.0.0", isDirectory: true)
        try FileManager.default.createDirectory(at: gitLens, withIntermediateDirectories: true)
        let gkDir = testRoot.appendingPathComponent("Library/Application Support/GitKrakenCLI", isDirectory: true)
        try writePayload(at: gkDir.appendingPathComponent("data.bin"))

        let orphans = try await scanner.scanOrphans()
        XCTAssertFalse(orphans.contains { $0.url.lastPathComponent == "GitKrakenCLI" })
    }

    func testScanOrphans_installedOpenJDKOwnsJavaPreferences() async throws {
        let cellar = fileSystemContext.allowedRoots[0].appendingPathComponent("Homebrew/Cellar", isDirectory: true)
        try FileManager.default.createDirectory(
            at: cellar.appendingPathComponent("openjdk@17/17.0.21", isDirectory: true),
            withIntermediateDirectories: true
        )
        let javaPlist = testRoot.appendingPathComponent("Library/Preferences/net.java.openjdk.java.plist")
        try writePayload(at: javaPlist, bytes: 256)

        let javaScanner = try makeScanner(cellarDirectories: [cellar])
        let orphans = try await javaScanner.scanOrphans()
        XCTAssertFalse(orphans.contains { $0.url.lastPathComponent == "net.java.openjdk.java.plist" })
    }
}

