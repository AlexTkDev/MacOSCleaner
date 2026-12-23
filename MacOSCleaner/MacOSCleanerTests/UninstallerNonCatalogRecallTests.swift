import XCTest
@testable import MacOSCleaner

final class UninstallerNonCatalogRecallTests: XCTestCase {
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

    func test_collect_findsEmbeddedAppexAndXPCContainers() async throws {
        let appURL = try makeApp(name: "EmbedApp", bundleID: "com.example.embed")
        writeNestedBundle(
            at: appURL.appendingPathComponent("Contents/PlugIns/Share.appex"),
            bundleID: "com.example.embed.share"
        )
        writeNestedBundle(
            at: appURL.appendingPathComponent("Contents/XPCServices/Worker.xpc"),
            bundleID: "com.example.embed.worker"
        )

        let appexContainer = url("Library/Containers/com.example.embed.share")
        let xpcSupport = url("Library/Application Support/com.example.embed.worker")
        try FileManager.default.createDirectory(at: appexContainer, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: xpcSupport, withIntermediateDirectories: true)

        let identity = await AppIdentity.resolve(from: appURL)
        let candidates = await makeCollector().collect(identity: identity)
        XCTAssertTrue(contains(candidates, appexContainer), "Must find container named after embedded appex bundle ID")
        XCTAssertTrue(contains(candidates, xpcSupport), "Must find Application Support named after embedded XPC bundle ID")
    }

    func test_collect_findsKebabAndCompactElectronLeftovers() async throws {
        let appURL = try makeApp(name: "OBS Studio", bundleID: "com.obsproject.obs-studio")
        let config = url(".config/obs-studio")
        let support = url("Library/Application Support/obsstudio")
        try FileManager.default.createDirectory(at: config, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)

        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertTrue(identity.productAliases.contains("obs-studio"))

        let unindexed = await makeCollector().collect(identity: identity)
        XCTAssertTrue(contains(unindexed, config), "Must find kebab-case ~/.config leftover")
        XCTAssertTrue(contains(unindexed, support), "Must find compact Application Support leftover")

        let index = await ResidualScanIndex.build(
            fileSystemContext: fileSystemContext,
            homebrewCellarDirectories: [],
            homebrewCaskroomDirectories: [],
            commandRunner: MockCommandRunner()
        )
        let indexed = await makeCollector(scanIndex: index).collect(identity: identity)
        XCTAssertTrue(contains(indexed, config))
        XCTAssertTrue(contains(indexed, support))
    }

    func test_collect_findsCustomLaunchAgentByProgramArguments() async throws {
        let appURL = try makeApp(name: "VendorApp", bundleID: "com.example.vendorapp")
        let binary = appURL.appendingPathComponent("Contents/MacOS/VendorApp")
        try FileManager.default.createDirectory(at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("bin".utf8).write(to: binary)

        let agents = url("Library/LaunchAgents")
        try FileManager.default.createDirectory(at: agents, withIntermediateDirectories: true)
        let plistURL = agents.appendingPathComponent("com.vendor.custom.updater.plist")
        let plist: [String: Any] = [
            "Label": "com.vendor.custom.updater",
            "ProgramArguments": [binary.path, "--update"],
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: plistURL)

        let identity = await AppIdentity.resolve(from: appURL)
        let candidates = await makeCollector().collect(identity: identity)
        XCTAssertTrue(contains(candidates, plistURL), "Custom LaunchAgent label must match via ProgramArguments")

        let probe = EvidenceProbe()
        let evidence = await probe.probe(url: plistURL, identity: identity)
        XCTAssertTrue(evidence.contains(.launchAgent))
        XCTAssertTrue(evidence.contains(.bundleIDExact))
        let assessment = ConfidenceEngine.assess(evidence, identity: identity)
        XCTAssertEqual(assessment.tier, .guaranteed)
    }

    func test_collect_findsCaskroomByExactBundleID() async throws {
        let caskroom = fileSystemContext.allowedRoots[0].appendingPathComponent("Caskroom", isDirectory: true)
        let appURL = caskroom
            .appendingPathComponent("obs/1.0.0/OBS Studio.app", isDirectory: true)
        try writeAppBundle(at: appURL, name: "OBS Studio", bundleID: "com.obsproject.obs-studio")

        let identity = AppIdentity(
            bundleID: "com.obsproject.obs-studio",
            appName: "OBS Studio",
            bundleName: "OBS Studio",
            bundleVersion: nil,
            executableName: "OBS",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: appURL,
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [], helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false, isJava: false, isQt: false, isDocker: false
        )
        let collector = makeCollector(homebrewCaskroomDirectories: [caskroom])
        let candidates = await collector.collect(identity: identity)
        let caskDir = caskroom.appendingPathComponent("obs")
        XCTAssertTrue(contains(candidates, caskDir), "Caskroom token folder must be a candidate on exact bundle ID match")
    }

    func test_collect_doesNotCaptureSiblingMegaVendorProduct() async throws {
        let chromeSupport = url("Library/Application Support/Google/Chrome")
        let driveSupport = url("Library/Application Support/Google/Drive")
        try FileManager.default.createDirectory(at: chromeSupport, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: driveSupport, withIntermediateDirectories: true)

        let drive = AppIdentity(
            bundleID: "com.google.drivefs",
            appName: "Google Drive",
            bundleName: "Google Drive",
            bundleVersion: nil,
            executableName: "Google Drive",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/Google Drive.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: ["Google"], helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            productAliases: AppIdentity.makeProductAliases(appName: "Google Drive", bundleName: "Google Drive", executableName: "Google Drive"),
            isElectron: false, isJetBrains: false, isFlutter: false, isJava: false, isQt: false, isDocker: false
        )
        let candidates = await makeCollector().collect(identity: drive)
        XCTAssertFalse(contains(candidates, chromeSupport), "Drive uninstall must not capture Chrome leftovers")
    }

    func test_indexedDeepScan_findsNestedContainerChild() async throws {
        let nested = url("Library/Containers/com.example.nested/Data/Library/Caches/com.example.nested")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)

        let identity = AppIdentity(
            bundleID: "com.example.nested",
            appName: "NestedApp",
            bundleName: "NestedApp",
            bundleVersion: nil,
            executableName: "NestedApp",
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/NestedApp.app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: [], helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: false, isFlutter: false, isJava: false, isQt: false, isDocker: false
        )
        let index = await ResidualScanIndex.build(
            fileSystemContext: fileSystemContext,
            homebrewCellarDirectories: [],
            homebrewCaskroomDirectories: [],
            commandRunner: MockCommandRunner()
        )
        let candidates = await makeCollector(scanIndex: index).collect(identity: identity)
        XCTAssertTrue(
            contains(candidates, url("Library/Containers/com.example.nested")),
            "Indexed deep scan must include Containers"
        )
    }

    // MARK: - Fixtures

    private func makeCollector(
        scanIndex: ResidualScanIndex? = nil,
        homebrewCaskroomDirectories: [URL] = []
    ) -> CandidateCollector {
        let runner = MockCommandRunner()
        runner.runDelay = .zero
        return CandidateCollector(
            commandRunner: runner,
            homebrewCellarDirectories: [],
            homebrewCaskroomDirectories: homebrewCaskroomDirectories,
            fileSystemContext: fileSystemContext,
            scanIndex: scanIndex
        )
    }

    private func url(_ relative: String) -> URL {
        URL(fileURLWithPath: home).appendingPathComponent(relative)
    }

    private func contains(_ candidates: Set<URL>, _ target: URL) -> Bool {
        let key = target.resolvingSymlinksInPath().standardizedFileURL.path
        return candidates.contains { $0.resolvingSymlinksInPath().standardizedFileURL.path == key }
    }

    private func makeApp(name: String, bundleID: String) throws -> URL {
        let appURL = fileSystemContext.allowedRoots[0]
            .appendingPathComponent("\(name).app", isDirectory: true)
        try writeAppBundle(at: appURL, name: name, bundleID: bundleID)
        return appURL
    }

    private func writeAppBundle(at appURL: URL, name: String, bundleID: String) throws {
        let contents = appURL.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleName": name,
            "CFBundleExecutable": name,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }

    private func writeNestedBundle(at url: URL, bundleID: String) {
        let contents = url.appendingPathComponent("Contents")
        try? FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = ["CFBundleIdentifier": bundleID]
        let data = try! PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try! data.write(to: contents.appendingPathComponent("Info.plist"))
    }
}
