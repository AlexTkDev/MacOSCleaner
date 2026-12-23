import XCTest
@testable import MacOSCleaner

final class FileSystemIsolationTests: XCTestCase {
    var fileSystemContext: FileSystemContext!

    override func setUpWithError() throws {
        try super.setUpWithError()
        fileSystemContext = try FileSystemContext.isolatedTestRoot()
    }

    override func tearDownWithError() throws {
        if let root = fileSystemContext?.allowedRoots.first {
            try? FileManager.default.removeItem(at: root)
        }
        fileSystemContext = nil
        try super.tearDownWithError()
    }

    func test_mutationOutsideIsolatedRootFailsClosed() async throws {
        let safety = SafetyManager(
            homeDirectory: fileSystemContext.homePath,
            fileSystemContext: fileSystemContext
        )
        let actor = FileCleanupActor(
            safetyManager: safety,
            fileSystemContext: fileSystemContext
        )

        let outside = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacOSCleaner-Outside-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outside) }
        let file = outside.appendingPathComponent("probe.txt")
        try Data("x".utf8).write(to: file)

        do {
            _ = try await actor.cleanContents(of: file.path, dryRun: false)
            XCTFail("Expected fail-closed guard outside test root")
        } catch let error as SafetyError {
            if case .protectedPath = error {
                // ok
            } else {
                XCTFail("Expected protectedPath, got \(error)")
            }
        } catch {
            XCTFail("Expected SafetyError, got \(error)")
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "Real/outside home must not be mutated")
    }

    func test_globExpansionRespectsMaxMatchesAndSkipsSymlinkDirs() throws {
        let home = fileSystemContext.homeDirectory
        let caches = home.appendingPathComponent("Library/Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)

        for i in 0..<40 {
            let dir = caches.appendingPathComponent("app-\(i)", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let link = caches.appendingPathComponent("link-dir", isDirectory: false)
        try FileManager.default.createSymbolicLink(
            at: link,
            withDestinationURL: caches.appendingPathComponent("app-0")
        )

        let matches = CleanupPathExpander.expand(
            "~/Library/Caches/app-*",
            home: fileSystemContext.homePath,
            maxMatches: 10
        )
        XCTAssertEqual(matches.count, 10)

        let withLink = CleanupPathExpander.expand(
            "~/Library/Caches/*",
            home: fileSystemContext.homePath,
            maxMatches: 100
        )
        XCTAssertFalse(withLink.contains(link.path), "Symlink directories must not expand as glob bases")
    }

    func test_registryLookupPerformanceBudget() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        let ids = Array(GeneratedCleanupPaths.registry.keys.prefix(50))
        XCTAssertFalse(ids.isEmpty)

        let start = ContinuousClock.now
        for _ in 0..<200 {
            for id in ids {
                _ = GeneratedCleanupPaths.appPaths(forBundleID: id)
            }
        }
        let elapsed = ContinuousClock.now - start
        XCTAssertLessThan(elapsed, .milliseconds(200), "Registry lookup budget exceeded: \(elapsed)")
    }

    func test_cleanupEngineResultPartialFailureFlag() {
        let ok = CleanupEngineResult(label: "ok", freedMB: 1, removedCount: 2, skippedCount: 1, failedCount: 0)
        XCTAssertTrue(ok.isSuccess)
        XCTAssertFalse(ok.isPartialFailure)

        let partial = CleanupEngineResult(label: "partial", freedMB: 1, removedCount: 1, skippedCount: 0, failedCount: 3)
        XCTAssertTrue(partial.isPartialFailure)
        XCTAssertFalse(partial.isSuccess)
    }

    func test_oldBackupsReviewScanDoesNotTouchBackupsRoot() async throws {
        let home = fileSystemContext.homeDirectory
        let backupsRoot = home.appendingPathComponent("Backups", isDirectory: true)
        let desktop = home.appendingPathComponent("Desktop", isDirectory: true)
        try FileManager.default.createDirectory(at: backupsRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)

        let keep = backupsRoot.appendingPathComponent("keep.backup")
        try Data(repeating: 2, count: 2048).write(to: keep)

        let old = desktop.appendingPathComponent("project.backup")
        try Data(repeating: 3, count: 4096).write(to: old)
        let oldDate = Date().addingTimeInterval(-40 * 24 * 60 * 60)
        try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: old.path)

        final class PathBox: @unchecked Sendable {
            private let lock = NSLock()
            private var values: [String] = []
            func append(_ value: String) {
                lock.lock(); defer { lock.unlock() }
                values.append(value)
            }
            func snapshot() -> [String] {
                lock.lock(); defer { lock.unlock() }
                return values
            }
        }
        let previewPaths = PathBox()
        let engine = CleanupEngine(fileSystemContext: fileSystemContext)
        _ = try await engine.run(categories: [.oldBackups], dryRun: true) { event in
            if case .fileItem(let path, _, _, _, _, _, _, _, _, _) = event {
                previewPaths.append(path)
            }
        }

        let paths = previewPaths.snapshot().map { ($0 as NSString).standardizingPath }
        let expected = (old.path as NSString).standardizingPath
        XCTAssertTrue(paths.contains(expected), "preview=\(paths)")
        let backupsPrefix = (backupsRoot.path as NSString).standardizingPath
        XCTAssertFalse(paths.contains(where: { $0.hasPrefix(backupsPrefix) }))
        XCTAssertTrue(FileManager.default.fileExists(atPath: keep.path))
    }

    func test_productionEnforcesAllowedRoots() throws {
        let prod = FileSystemContext.production
        XCTAssertTrue(prod.enforceAllowedRoots)
        XCTAssertFalse(prod.isIsolatedTest)
        let isolated = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = isolated.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        XCTAssertTrue(isolated.isIsolatedTest)
        let allowedPaths = prod.allowedRoots.map(\.path)
        XCTAssertFalse(allowedPaths.contains("/Users"), "Allowed roots must never include wholesale /Users")
        XCTAssertTrue(allowedPaths.contains(FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath().path))
        XCTAssertTrue(allowedPaths.contains("/Applications"))

        let prodSafety = SafetyManager(homeDirectory: prod.homePath, fileSystemContext: prod)
        XCTAssertNoThrow(
            try prodSafety.validate(url: URL(fileURLWithPath: "/Applications/Sample.app"), policy: .uninstall),
            "Production uninstaller safety check must allow /Applications/*.app"
        )
        XCTAssertThrowsError(
            try prodSafety.validate(url: URL(fileURLWithPath: "/Applications"), policy: .uninstall),
            "Wholesale /Applications must stay protected"
        )
    }

    func test_productionAllowsCurrentUserDarwinCacheChildrenButProtectsRoots() throws {
        let prod = FileSystemContext.production
        let prodSafety = SafetyManager(homeDirectory: prod.homePath, fileSystemContext: prod)
        let darwin = DarwinUserDirectories.current()
        guard let cacheRoot = darwin.cacheURL, let xpcRoot = darwin.xpcURL, let darwinParent = darwin.parentURL else {
            throw XCTSkip("Unexpected temporary directory layout: \(darwin.tempURL.path)")
        }

        XCTAssertNoThrow(
            try prodSafety.validate(
                url: cacheRoot.appendingPathComponent("com.example.App", isDirectory: true),
                policy: .uninstall
            )
        )
        XCTAssertNoThrow(
            try prodSafety.validate(
                url: xpcRoot.appendingPathComponent("com.example.App", isDirectory: true),
                policy: .uninstall
            )
        )

        // Cleanup and userSelected must never mutate C/ or X/; uninstall must never touch com.apple.* under C/ or X/.
        XCTAssertThrowsError(
            try prodSafety.validate(
                url: cacheRoot.appendingPathComponent("com.example.App", isDirectory: true),
                policy: .cleanup
            )
        )
        XCTAssertThrowsError(
            try prodSafety.validate(
                url: xpcRoot.appendingPathComponent("com.example.App", isDirectory: true),
                policy: .cleanup
            )
        )
        XCTAssertThrowsError(
            try prodSafety.validate(
                url: cacheRoot.appendingPathComponent("com.example.App", isDirectory: true),
                policy: .userSelected
            )
        )
        XCTAssertThrowsError(
            try prodSafety.validate(
                url: cacheRoot.appendingPathComponent("com.apple.Safari", isDirectory: true),
                policy: .uninstall
            )
        )
        XCTAssertThrowsError(
            try prodSafety.validate(
                url: xpcRoot.appendingPathComponent("com.apple.metadata", isDirectory: true),
                policy: .uninstall
            )
        )

        if cacheRoot.path.hasPrefix("/private/var/folders/") {
            let varAliasPath = cacheRoot.path.replacingOccurrences(of: "/private/var/folders/", with: "/var/folders/")
            XCTAssertNoThrow(
                try prodSafety.validate(
                    url: URL(fileURLWithPath: varAliasPath).appendingPathComponent("com.example.App", isDirectory: true),
                    policy: .uninstall
                )
            )
            XCTAssertThrowsError(
                try prodSafety.validate(
                    url: URL(fileURLWithPath: varAliasPath).appendingPathComponent("com.example.App", isDirectory: true),
                    policy: .cleanup
                )
            )
        }

        XCTAssertNoThrow(
            try prodSafety.validate(
                url: darwin.tempURL.appendingPathComponent("com.example.TempChild", isDirectory: true),
                policy: .cleanup
            )
        )
        XCTAssertThrowsError(try prodSafety.validate(url: cacheRoot, policy: .uninstall))
        XCTAssertThrowsError(try prodSafety.validate(url: xpcRoot, policy: .uninstall))
        XCTAssertThrowsError(try prodSafety.validate(url: darwin.tempURL, policy: .uninstall))
        XCTAssertThrowsError(try prodSafety.validate(url: darwinParent, policy: .uninstall))
        XCTAssertThrowsError(
            try prodSafety.validate(
                url: URL(fileURLWithPath: "/private/var/folders/zz/foreign_user/C/com.example.App"),
                policy: .uninstall
            )
        )
    }

    func test_fontAndIconCachesAreProtectedAcrossAllPolicies() throws {
        let prod = FileSystemContext.production
        let prodSafety = SafetyManager(homeDirectory: prod.homePath, fileSystemContext: prod)
        let home = prod.homePath
        let darwin = DarwinUserDirectories.current()

        var protectedPaths = [
            "\(home)/Library/Caches/com.apple.fontd",
            "\(home)/Library/Caches/com.apple.FontRegistry",
            "\(home)/Library/Caches/com.apple.ATS",
            "\(home)/Library/Caches/com.apple.iconservices",
            "\(home)/Library/Caches/com.apple.iconservices.store",
            "\(home)/Library/Fonts",
            "\(home)/Library/Fonts/CustomFont.ttf",
            "/Library/Caches/com.apple.ATS",
            "/Library/Caches/com.apple.iconservices.store",
            "/Library/Fonts",
        ]
        if let cacheRoot = darwin.cacheURL {
            protectedPaths.append(cacheRoot.appendingPathComponent("com.apple.ATS/cache").path)
            protectedPaths.append(cacheRoot.appendingPathComponent("com.apple.iconservices").path)
        }

        let policies: [DeletionPolicy] = [.cleanup, .uninstall, .uninstallApp(bundleID: "com.apple.FontBook"), .userSelected]
        for path in protectedPaths {
            for policy in policies {
                XCTAssertThrowsError(
                    try prodSafety.validate(url: URL(fileURLWithPath: path), policy: policy),
                    "Font/icon path must stay protected under \(policy): \(path)"
                )
            }
        }
    }

    func test_privateCatalogContainsNoProtectedFontOrIconPaths() throws {
        try CatalogTestSupport.requirePrivateCatalog()
        for category in CleanupCategory.allCases {
            for item in GeneratedCleanupPaths.cachePaths(for: category) {
                XCTAssertFalse(
                    SafetyManager.isProtectedFontOrIconPath(item.path),
                    "Catalog auto-cleanup path must not target font/icon caches: \(item.path)"
                )
            }
        }
        for (_, appPaths) in GeneratedCleanupPaths.registry {
            for entry in appPaths.paths {
                let expanded = PrivateCatalogCodec.tildePath(entry.template)
                XCTAssertFalse(
                    SafetyManager.isProtectedFontOrIconPath(expanded),
                    "Catalog registry path must not target font/icon caches: \(expanded)"
                )
            }
        }
    }

    func test_cleanupPathExpanderDoesNotExpandForeignUsers() throws {
        let home = fileSystemContext.homePath
        let matches = CleanupPathExpander.expand("/Users/*", home: home)
        for match in matches {
            XCTAssertEqual(match, NormalizedPath.string(home), "Glob on /Users/* must never expand to foreign user profiles")
        }
    }
}
