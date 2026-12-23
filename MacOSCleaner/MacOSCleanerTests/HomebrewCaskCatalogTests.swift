import XCTest
@testable import MacOSCleaner

final class HomebrewCaskCatalogTests: XCTestCase {
    func test_parseEntries_supportsJWSWrapperAndDirectArray() throws {
        let payload = """
        [
          {
            "token": "demo-app",
            "artifacts": [
              {"app": ["DemoApp.app"]},
              {"zap": [{"trash": ["~/Library/Caches/com.example.demo", "~/Library/Preferences/com.example.demo.plist"]}]}
            ]
          },
          {
            "token": "target-app",
            "artifacts": [
              {"app": [{"target": "RenamedApp.app"}]},
              {"zap": [{"trash": "~/Library/Application Support/RenamedApp"}]}
            ]
          }
        ]
        """
        let wrappedObj: [String: Any] = ["payload": payload, "signature": "sig"]
        let wrappedData = try JSONSerialization.data(withJSONObject: wrappedObj)
        let directData = try XCTUnwrap(payload.data(using: .utf8))

        for data in [wrappedData, directData] {
            let entries = HomebrewCaskCatalog.parseEntries(from: data)
            XCTAssertEqual(entries.count, 2)
            let demo = entries.first { $0.token == "demo-app" }
            XCTAssertEqual(demo?.appNamesLower, ["demoapp.app"])
            XCTAssertEqual(demo?.zapTrashTemplates.count, 2)
            let target = entries.first { $0.token == "target-app" }
            XCTAssertEqual(target?.appNamesLower, ["renamedapp.app"])
            XCTAssertEqual(target?.zapTrashTemplates, ["~/Library/Application Support/RenamedApp"])
        }
    }

    func test_safeExistingZapURLs_filtersProtectedAndAdminPaths() throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let safeDir = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.example.demo", isDirectory: true)
        let protectedDir = ctx.homeDirectory.appendingPathComponent(".ssh/demo", isDirectory: true)
        try FileManager.default.createDirectory(at: safeDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: protectedDir, withIntermediateDirectories: true)

        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let urls = HomebrewCaskCatalog.safeExistingZapURLs(
            forTemplates: [
                "~/Library/Caches/com.example.demo",
                "~/.ssh/demo",
                "/Library/LaunchDaemons/com.example.demo.plist",
            ],
            home: ctx.homePath,
            policy: .uninstall,
            safetyManager: safety
        )

        XCTAssertEqual(urls.map { $0.standardizedFileURL.path }, [safeDir.standardizedFileURL.path])
    }

    func test_findOrphanedCaskrooms_detectsMissingAppAndSkipsInstalled() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaskTest-\(UUID().uuidString)")
        let caskroom = root.appendingPathComponent("Caskroom", isDirectory: true)
        let apps = root.appendingPathComponent("Applications", isDirectory: true)
        let orphanToken = caskroom.appendingPathComponent("ghost-app/1.0", isDirectory: true)
        let aliveToken = caskroom.appendingPathComponent("alive-app/2.0", isDirectory: true)
        let cliToken = caskroom.appendingPathComponent("cli-only/3.0", isDirectory: true)
        let aliveApp = apps.appendingPathComponent("Alive.app", isDirectory: true)
        try FileManager.default.createDirectory(at: orphanToken, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: aliveToken, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cliToken, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: aliveApp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let index: [String: HomebrewCaskZapEntry] = [
            "ghost-app": HomebrewCaskZapEntry(token: "ghost-app", appNamesLower: ["ghost.app"], zapTrashTemplates: ["~/Library/Caches/Ghost"]),
            "alive-app": HomebrewCaskZapEntry(token: "alive-app", appNamesLower: ["alive.app"], zapTrashTemplates: []),
        ]

        let orphans = HomebrewCaskCatalog.findOrphanedCaskrooms(
            in: [caskroom],
            installedAppURLs: [aliveApp],
            searchDirectories: [apps],
            caskIndex: index
        )

        XCTAssertEqual(orphans.map(\.token), ["ghost-app"])
        XCTAssertEqual(orphans.first?.zapTrashTemplates, ["~/Library/Caches/Ghost"])
    }
}
