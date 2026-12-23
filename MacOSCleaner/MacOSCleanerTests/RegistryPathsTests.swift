import XCTest
import CryptoKit
@testable import MacOSCleaner

final class RegistryPathsTests: XCTestCase {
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

    private func makeCollector() -> CandidateCollector {
        let runner = MockCommandRunner()
        runner.runDelay = .zero
        return CandidateCollector(commandRunner: runner, fileSystemContext: fileSystemContext)
    }

    private struct CatalogSnapshot: Decodable {
        struct Entry: Decodable {
            let name: String
            let bundleIDs: [String]
            let bundleIDPrefixes: [String]
            let pathTemplates: [String]
        }

        let entries: [Entry]
    }

    private func identity(
        bundleID: String,
        appName: String,
        vendorNames: Set<String> = [],
        isDocker: Bool = false,
        isJetBrains: Bool = false
    ) -> AppIdentity {
        AppIdentity(
            bundleID: bundleID,
            appName: appName,
            bundleName: appName,
            bundleVersion: nil,
            executableName: appName,
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/\(appName).app"),
            isAppStore: false, isSandboxed: false, isAdHocSigned: false,
            vendorNames: vendorNames,
            helperNames: [], frameworkNames: [], xpcServiceNames: [], plugInNames: [],
            isElectron: false, isJetBrains: isJetBrains, isFlutter: false,
            isJava: false, isQt: false, isDocker: isDocker
        )
    }

    private func allRegistryTemplates() -> Set<String> {
        var templates = Set<String>()
        for appPaths in GeneratedCleanupPaths.registry.values {
            for path in appPaths.paths {
                templates.insert(RegistryPathTemplates.tildeTemplate(path.template))
            }
        }
        return templates
    }

    // MARK: - Registry lookup (migrated from KnownResidualCatalogTests)

    func test_chromeHasRegistryTemplates() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let templates = RegistryPathTemplates.uninstallTemplates(forBundleID: "com.google.Chrome")
        XCTAssertFalse(templates.isEmpty)
        XCTAssertTrue(templates.contains { $0.contains("Application Support/Google/Chrome") })
        XCTAssertTrue(templates.contains { $0.contains("Library/Caches") })
        XCTAssertFalse(templates.contains { $0.lowercased().contains("keystone") })
        XCTAssertFalse(templates.contains { $0.lowercased().contains("googlesoftwareupdate") })
    }

    func test_dockerHasRegistryTemplates() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let templates = RegistryPathTemplates.uninstallTemplates(forBundleID: "com.docker.docker")
        XCTAssertFalse(templates.isEmpty)
        XCTAssertTrue(templates.contains { $0.contains("group.com.docker") })
        XCTAssertTrue(templates.contains { $0.contains("com.docker.docker") })
        XCTAssertTrue(templates.contains("/Library/LaunchDaemons/com.docker.vmnetd.plist") == false,
                      "Admin paths must not appear in uninstall templates")
    }

    func test_privateCatalogPurposeRoutingInvariants() throws {
        try CatalogTestSupport.requirePrivateCatalog()

        let allCaches = Set(
            [
                CleanupCategory.browserCaches, .ideCaches, .appCaches, .dotfileCaches,
                .messagingMedia, .languageCaches, .systemCaches,
            ].flatMap { GeneratedCleanupPaths.cachePaths(for: $0).map(\.path) }
        )

        let allEntries = Array(GeneratedCleanupPaths.registry.values) + Array(GeneratedCleanupPaths.toolchains.values)
        for entry in allEntries {
            for item in entry.paths where item.purpose != .cache {
                let expanded = RegistryPathTemplates.tildeTemplate(item.template)
                XCTAssertFalse(
                    allCaches.contains(expanded),
                    "Non-cache path (\(item.purpose)) must not enter auto-cleanup: \(expanded)"
                )
            }
        }

        for bundleID in GeneratedCleanupPaths.registry.keys {
            let entry = try XCTUnwrap(GeneratedCleanupPaths.appPaths(forBundleID: bundleID))
            let uninstall = Set(RegistryPathTemplates.uninstallTemplates(forBundleID: bundleID))
            for item in entry.paths where item.purpose == .shared {
                let expanded = RegistryPathTemplates.tildeTemplate(item.template)
                XCTAssertFalse(
                    uninstall.contains(expanded),
                    "Shared path must not enter uninstallTemplates for \(bundleID): \(expanded)"
                )
            }
        }

        let dockerEntry = try XCTUnwrap(GeneratedCleanupPaths.appPaths(forBundleID: "com.docker.docker"))
        let dockerHome = dockerEntry.paths.first { $0.template == "<HOME>/.docker" }
        XCTAssertEqual(dockerHome?.purpose, .shared)
        let dockerTemplates = Set(RegistryPathTemplates.uninstallTemplates(forBundleID: "com.docker.docker"))
        XCTAssertFalse(dockerTemplates.contains("~/.kube/config"))

        XCTAssertFalse(allCaches.contains("~/.cache/torch"))
        XCTAssertFalse(allCaches.contains("~/.cache/mlx"))
        XCTAssertFalse(allCaches.contains("~/.cache/huggingface"))
    }

    func test_jetbrainsPrefixMatchesFamily() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let templates = RegistryPathTemplates.uninstallTemplates(forBundleID: "com.jetbrains.intellij")
        XCTAssertFalse(templates.isEmpty)
        XCTAssertTrue(templates.contains { $0.contains("JetBrains") })
    }

    func test_antigravityIncludesVerifiedDotDirectories() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let templates = Set(RegistryPathTemplates.uninstallTemplates(forBundleID: "com.google.antigravity-ide"))
        XCTAssertTrue(templates.contains("~/.antigravity"))
        XCTAssertTrue(templates.contains("~/.antigravity-ide"))
        XCTAssertTrue(templates.contains("~/Library/Application Support/com.google.antigravity-ide"))
    }

    func test_openCodeIncludesAppSpecificDataButNotSharedCLIConfig() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let templates = RegistryPathTemplates.uninstallTemplates(forBundleID: "ai.opencode.desktop")
        XCTAssertTrue(templates.contains("~/Library/Application Support/ai.opencode.desktop"))
        XCTAssertTrue(templates.contains("~/Library/Caches/ai.opencode.desktop.ShipIt"))
        XCTAssertFalse(templates.contains { $0.hasPrefix("~/.config/opencode") })
    }

    func test_safariExcludedFromUninstallRegistry() {
        XCTAssertTrue(RegistryPathTemplates.uninstallTemplates(forBundleID: "com.apple.Safari").isEmpty)
    }

    func test_unknownBundleReturnsEmpty() {
        XCTAssertTrue(RegistryPathTemplates.uninstallTemplates(forBundleID: "unknown.com.foo").isEmpty)
        XCTAssertTrue(RegistryPathTemplates.uninstallTemplates(forBundleID: "").isEmpty)
    }

    func test_expandFindsExistingExactPath() throws {
        let home = NSTemporaryDirectory() + "RegistryPathsTests-\(UUID().uuidString)"
        let target = home + "/Library/Caches/com.google.Chrome"
        try FileManager.default.createDirectory(atPath: target, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: home) }

        let found = CleanupPathExpander.expand(
            "~/Library/Caches/com.google.Chrome",
            home: home
        )
        XCTAssertEqual(found, [target])
    }

    func test_collectorIncludesCatalogPath() async throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let cachePath = "\(home)/Library/Caches/com.google.Chrome"
        let created: Bool
        if FileManager.default.fileExists(atPath: cachePath) {
            created = false
        } else {
            try FileManager.default.createDirectory(atPath: cachePath, withIntermediateDirectories: true)
            created = true
        }
        defer {
            if created { try? FileManager.default.removeItem(atPath: cachePath) }
        }

        let collection = await makeCollector().collectDetailed(
            identity: identity(bundleID: "com.google.Chrome", appName: "Google Chrome", vendorNames: ["Google"]),
            mode: .safe
        )
        XCTAssertTrue(
            collection.catalogPaths.contains { $0.path == cachePath },
            "Registry must surface ~/Library/Caches/com.google.Chrome"
        )
        XCTAssertTrue(collection.candidates.contains { $0.path == cachePath })
    }

    func test_registryOwnershipIsBundleSpecific() async throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let chromeCache = URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/com.google.Chrome")
        let googleUpdater = URL(fileURLWithPath: home).appendingPathComponent("Library/Google/GoogleSoftwareUpdate")
        try FileManager.default.createDirectory(at: chromeCache, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: googleUpdater, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: home).appendingPathComponent("Library")) }

        let collection = await makeCollector().collectDetailed(
            identity: identity(bundleID: "com.google.Chrome", appName: "Google Chrome", vendorNames: ["Google"]),
            mode: .safe
        )

        XCTAssertTrue(collection.candidates.contains { $0.path == chromeCache.path })
        XCTAssertTrue(collection.catalogPaths.contains { $0.path == chromeCache.path })
        XCTAssertTrue(collection.sharedPaths.contains { $0.path == googleUpdater.path })

        let appPaths = try XCTUnwrap(GeneratedCleanupPaths.appPaths(forBundleID: "com.google.Chrome"))
        let adminPaths = appPaths.paths.filter(\.requiresAdmin)
        XCTAssertFalse(adminPaths.isEmpty)
        for entry in adminPaths {
            let resolved = PathToken.home.resolveTemplate(entry.template, home: home)
            XCTAssertFalse(collection.catalogPaths.contains(URL(fileURLWithPath: resolved).standardizedFileURL))
        }
    }

    func test_confidenceKnownCatalogIsGuaranteed() {
        let assessment = ConfidenceEngine.assess(
            [.knownCatalog],
            identity: identity(bundleID: "com.google.Chrome", appName: "Google Chrome")
        )
        XCTAssertEqual(assessment.tier, .guaranteed)
        XCTAssertGreaterThanOrEqual(assessment.score, 100)
    }

    func test_browserRuleMatchesOpera() {
        let rule = BrowserRule()
        XCTAssertTrue(rule.matches(identity: identity(bundleID: "com.operasoftware.Opera", appName: "Opera")))
    }

    func test_embeddedBrowserPathsIncludeAppSupportCaches() {
        let paths = EmbeddedCleanupPaths.paths(for: .browserCaches).map(\.path)
        XCTAssertTrue(paths.contains { $0.contains("Google/Chrome") && $0.contains("Cache") })
        XCTAssertTrue(paths.contains { $0.contains("com.operasoftware.Opera") || $0.contains("Opera") })
    }

    func test_generatedCleanupPathsMerged() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let paths = EmbeddedCleanupPaths.paths(for: .browserCaches).map(\.path)
        let generated = GeneratedCleanupPaths.cachePaths(for: .browserCaches).map(\.path)
        XCTAssertFalse(generated.isEmpty)
        for g in generated.prefix(5) {
            XCTAssertTrue(paths.contains(g), "Missing merged path \(g)")
        }
    }

    func test_embeddedPathsExcludeSharedAndAppData() {
        let forbiddenFragments = [
            "GoogleSoftwareUpdate",
            "Application Support/Google/GoogleUpdater",
            "HTTPStorages/com.google.GoogleUpdater",
            "Caches/com.google.SoftwareUpdate",
            "Caches/com.google.GoogleUpdater",
            "Safari/LocalStorage",
            "Safari/Databases",
            "WebKit/com.apple.Safari",
            "Messages/Attachments",
            "JetBrains/Toolbox/apps",
            ".m2/repository",
            "Session Storage",
        ]
        let forbiddenExact = [
            "~/Library/Caches/Google",
            "~/Library/Application Support/Google/Chrome/Default/Service Worker",
            "~/Library/Application Support/Cursor/Service Worker",
            "~/Library/Application Support/Code/Service Worker",
            "~/Library/Application Support/Windsurf/Service Worker",
            "~/Library/Application Support/Claude/Service Worker",
            "~/Library/Application Support/ChatGPT/Service Worker",
            "~/Library/Application Support/Slack/Service Worker",
            "~/Library/Application Support/ai.opencode.desktop/Service Worker",
            "~/Library/Application Support/Cursor/Session Storage",
            "~/Library/Application Support/Code/Session Storage",
            "~/Library/Application Support/Slack/Session Storage",
        ]
        let categories: [CleanupCategory] = [
            .appCaches, .browserCaches, .messagingMedia, .ideCaches, .languageCaches,
            .dotfileCaches, .systemCaches,
        ]
        for category in categories {
            let paths = EmbeddedCleanupPaths.paths(for: category).map(\.path)
            for fragment in forbiddenFragments {
                XCTAssertFalse(
                    paths.contains { $0.contains(fragment) },
                    "\(fragment) must not appear in \(category) cleanup paths"
                )
            }
            for exact in forbiddenExact {
                XCTAssertFalse(
                    paths.contains(exact),
                    "\(exact) must not be an exact cleanup path in \(category)"
                )
            }
        }
    }

    func test_cachePathsSubsetOfEmbeddedMerge() {
        for category in [
            CleanupCategory.browserCaches, .ideCaches, .appCaches, .dotfileCaches,
            .messagingMedia, .languageCaches, .systemCaches,
        ] {
            let merged = Set(EmbeddedCleanupPaths.paths(for: category).map(\.path))
            let generated = Set(GeneratedCleanupPaths.cachePaths(for: category).map(\.path))
            XCTAssertTrue(generated.isSubset(of: merged), "Generated cache paths must merge into \(category)")
        }
    }

    func test_generatedSourceHashMatchesSoTIfAvailable() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        guard let url = Self.testResourceURL(name: "engine_paths", extension: "json") else {
            // Asset present but JSON may be absent in some hosts — verify non-empty hash instead.
            XCTAssertFalse(GeneratedCleanupPaths.sourceHash.isEmpty)
            return
        }
        let digest = SHA256.hash(data: try Data(contentsOf: url))
            .map { String(format: "%02x", $0) }
            .joined()
        XCTAssertEqual(GeneratedCleanupPaths.sourceHash, digest)
    }

    // MARK: - Superset coverage (legacy KnownResidualCatalog snapshot)

    func test_registryCoversLegacyCatalogPathsPerBundle() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let url = try XCTUnwrap(
            Self.testResourceURL(name: "known_residual_catalog_snapshot", extension: "json"),
            "known_residual_catalog_snapshot.json missing from test bundle"
        )
        let snapshot = try JSONDecoder().decode(CatalogSnapshot.self, from: Data(contentsOf: url))
        XCTAssertEqual(snapshot.entries.count, 114)

        var missing: [(entry: String, bundleID: String, path: String)] = []
        for entry in snapshot.entries {
            for bundleID in entry.bundleIDs {
                guard let appPaths = GeneratedCleanupPaths.appPaths(forBundleID: bundleID) else {
                    missing.append((entry.name, bundleID, "<missing registry entry>"))
                    continue
                }
                let registry = Set(appPaths.paths.map { RegistryPathTemplates.tildeTemplate($0.template) })
                for template in entry.pathTemplates where !registry.contains(template) {
                    missing.append((entry.name, bundleID, template))
                }
            }
        }

        XCTAssertTrue(
            missing.isEmpty,
            "Registry missing \(missing.count) bundle-owned path(s): " +
            missing.prefix(10).map { "\($0.entry) [\($0.bundleID)]: \($0.path)" }.joined(separator: "; ")
        )
    }

    func test_publicFallbackAPISurvivesEmptyCatalog() {
        PrivateCatalogStore.setOverrideForTesting(.empty)
        defer { PrivateCatalogStore.resetForTesting() }

        XCTAssertEqual(GeneratedCleanupPaths.catalogSource, .publicFallback)
        XCTAssertTrue(GeneratedCleanupPaths.registry.isEmpty)
        XCTAssertNil(GeneratedCleanupPaths.appPaths(forBundleID: "com.google.Chrome"))
        XCTAssertTrue(GeneratedCleanupPaths.cachePaths(for: .browserCaches).isEmpty)
        XCTAssertFalse(EmbeddedCleanupPaths.paths(for: .browserCaches).isEmpty)
        XCTAssertTrue(RegistryPathTemplates.uninstallTemplates(forBundleID: "com.google.Chrome").isEmpty)
    }

    func test_chromePWAShimDoesNotMatchParentPrefixIndex() {
        let wire = PrivateCatalogWire(
            formatVersion: PrivateCatalogFormat.formatVersion,
            engineHash: "fixture",
            uiHash: "fixture-ui",
            watermarks: [],
            apps: [
                PrivateCatalogWireApp(
                    key: "com.google.Chrome",
                    bundleIDs: ["com.google.Chrome"],
                    bundleIDPrefixes: ["com.google.Chrome."],
                    category: CleanupCategory.browserCaches.rawValue,
                    paths: [
                        PrivateCatalogWirePath(template: "<APP_SUPPORT>/Google/Chrome", purpose: "app_data", isGlob: false, requiresAdmin: false),
                    ]
                ),
            ],
            toolchains: [],
            uiApps: [],
            uiToolchains: []
        )
        PrivateCatalogStore.setOverrideForTesting(PrivateCatalogCodec.snapshot(from: wire, source: .privateAsset))
        defer { PrivateCatalogStore.resetForTesting() }

        XCTAssertNotNil(GeneratedCleanupPaths.appPaths(forBundleID: "com.google.Chrome"))
        XCTAssertNil(GeneratedCleanupPaths.appPaths(forBundleID: "com.google.Chrome.app.aghbiahbpaij"))
    }

    func test_watermarksNeverBecomeCleanupPaths() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let marks = GeneratedCleanupPaths.watermarks
        XCTAssertGreaterThanOrEqual(marks.count, 10)
        for mark in marks {
            XCTAssertNil(GeneratedCleanupPaths.appPaths(forBundleID: mark))
            XCTAssertFalse(GeneratedCleanupPaths.registry.keys.contains(mark))
            for category in [
                CleanupCategory.browserCaches, .ideCaches, .appCaches, .dotfileCaches,
                .messagingMedia, .languageCaches, .systemCaches,
            ] {
                let paths = GeneratedCleanupPaths.cachePaths(for: category).map(\.path)
                XCTAssertFalse(paths.contains { $0.localizedCaseInsensitiveContains(mark) })
            }
        }
    }

    private static func testResourceURL(name: String, extension ext: String) -> URL? {
        let testBundle = Bundle(for: RegistryPathsTests.self)
        if let url = testBundle.url(forResource: name, withExtension: ext) {
            return url
        }
        if let url = Bundle.main.url(forResource: name, withExtension: ext) {
            return url
        }
        let candidates = [
            testBundle.resourceURL?.appendingPathComponent("\(name).\(ext)"),
            testBundle.bundleURL.appendingPathComponent("Contents/Resources/\(name).\(ext)"),
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .appendingPathComponent("Fixtures/\(name).\(ext)"),
        ]
        for url in candidates {
            if let url, FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }
}
