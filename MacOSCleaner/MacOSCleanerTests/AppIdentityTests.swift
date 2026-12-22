import XCTest
@testable import MacOSCleaner

final class AppIdentityTests: XCTestCase {
    private var tempDir: URL!

    override func setUp() {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AppIdentityTests_\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func makeAppBundle(named name: String, bundleID: String) -> URL {
        let appURL = tempDir.appendingPathComponent("\(name).app")
        let contentsDir = appURL.appendingPathComponent("Contents")
        try? FileManager.default.createDirectory(at: contentsDir, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleName": name,
            "CFBundleExecutable": name,
            "CFBundleShortVersionString": "1.0.0",
        ]
        let plistData = try! PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try! plistData.write(to: contentsDir.appendingPathComponent("Info.plist"))
        return appURL
    }

    func test_resolve_postman_identity() async {
        let appURL = makeAppBundle(named: "Postman", bundleID: "com.postmanlabs.mac")
        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertEqual(identity.appName, "Postman")
        XCTAssertEqual(identity.bundleID, "com.postmanlabs.mac")
    }

    func test_resolve_intellij_identity() async {
        let appURL = makeAppBundle(named: "IntelliJ IDEA", bundleID: "com.jetbrains.intellij")
        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertEqual(identity.appName, "IntelliJ IDEA")
        XCTAssertEqual(identity.bundleID, "com.jetbrains.intellij")
    }

    func test_resolve_discord_identity() async {
        let appURL = makeAppBundle(named: "Discord", bundleID: "com.hnc.Discord")
        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertEqual(identity.appName, "Discord")
        XCTAssertEqual(identity.bundleID, "com.hnc.Discord")
    }

    func test_resolve_docker_identity() async {
        let appURL = makeAppBundle(named: "Docker", bundleID: "com.docker.docker")
        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertEqual(identity.appName, "Docker")
        XCTAssertEqual(identity.bundleID, "com.docker.docker")
    }

    func test_resolve_postman_includes_bundleName_and_version() async {
        let appURL = makeAppBundle(named: "Postman", bundleID: "com.postmanlabs.mac")
        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertEqual(identity.bundleName, "Postman")
        XCTAssertEqual(identity.bundleVersion, "1.0.0")
    }

    func test_resolve_vendorNames_excludeProductToken() async {
        // Product token "desktop" from ai.opencode.desktop must not become a vendor name
        let appURL = makeAppBundle(named: "OpenCode", bundleID: "ai.opencode.desktop")
        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertFalse(identity.vendorNames.contains { $0.lowercased() == "desktop" })
        XCTAssertTrue(identity.vendorNames.contains { $0.lowercased() == "opencode" })
    }

    func test_resolve_appGroups_empty_whenUnsigned() async {
        let appURL = makeAppBundle(named: "PlainApp", bundleID: "com.plain.app")
        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertTrue(identity.appGroups.isEmpty)
    }

    func test_resolve_teamID_isNil_whenUnsigned() async {
        let appURL = makeAppBundle(named: "UnsignedApp", bundleID: "com.unsigned.app")
        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertNil(identity.teamID)
    }

    func test_resolve_embeddedBundleIDs_fromAppexAndXPC() async {
        let appURL = makeAppBundle(named: "EmbedApp", bundleID: "com.example.embed")
        writeNestedBundle(
            at: appURL.appendingPathComponent("Contents/PlugIns/Share.appex"),
            bundleID: "com.example.embed.share"
        )
        writeNestedBundle(
            at: appURL.appendingPathComponent("Contents/XPCServices/Worker.xpc"),
            bundleID: "com.example.embed.worker"
        )
        writeNestedBundle(
            at: appURL.appendingPathComponent("Contents/Library/LoginItems/LaunchAtLogin.app"),
            bundleID: "com.example.embed.login"
        )

        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertTrue(identity.embeddedBundleIDs.contains("com.example.embed.share"))
        XCTAssertTrue(identity.embeddedBundleIDs.contains("com.example.embed.worker"))
        XCTAssertTrue(identity.embeddedBundleIDs.contains("com.example.embed.login"))
        XCTAssertTrue(identity.plugInNames.contains("Share"))
        XCTAssertTrue(identity.xpcServiceNames.contains("Worker"))
    }

    func test_resolve_privilegedHelperLabels_fromInfoPlist() async {
        let appURL = makeAppBundle(named: "HelperApp", bundleID: "com.example.helperapp")
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        var plist = NSDictionary(contentsOf: plistURL) as? [String: Any] ?? [:]
        plist["SMPrivilegedExecutables"] = [
            "com.example.helperapp.helper": "identifier \"com.example.helperapp.helper\""
        ]
        let data = try! PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try! data.write(to: plistURL)

        let identity = await AppIdentity.resolve(from: appURL)
        XCTAssertTrue(identity.privilegedHelperLabels.contains("com.example.helperapp.helper"))
    }

    func test_productAliases_kebabCompactAndVersionStrip() {
        let aliases = AppIdentity.makeProductAliases(
            appName: "OBS Studio",
            bundleName: "OBS Studio",
            executableName: "OBS"
        )
        XCTAssertTrue(aliases.contains("obs-studio"))
        XCTAssertTrue(aliases.contains("obs_studio"))
        XCTAssertTrue(aliases.contains("obsstudio"))
        XCTAssertFalse(aliases.contains("obs"), "Short tokens under 4 chars must be dropped")
        XCTAssertFalse(aliases.contains("studio"), "Generic stop-words must be dropped")

        let versioned = AppIdentity.aliasesForProductName("Sublime Text 3")
        XCTAssertTrue(versioned.contains("sublime-text"))
        XCTAssertTrue(versioned.contains("sublimetext"))
    }

    private func writeNestedBundle(at url: URL, bundleID: String) {
        let contents = url.appendingPathComponent("Contents")
        try? FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleName": url.deletingPathExtension().lastPathComponent,
        ]
        let data = try! PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try! data.write(to: contents.appendingPathComponent("Info.plist"))
    }
}
