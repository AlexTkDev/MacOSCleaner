import XCTest
@testable import MacOSCleaner

final class UninstallerServiceTests: XCTestCase {
    var service: UninstallerService!

    override func setUp() async throws {
        service = UninstallerService()
    }

    func testScanState_initiallyDiscovered() {
        let app = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/Applications/Test.app"),
            bundleID: "com.test.app",
            name: "TestApp"
        )
        XCTAssertEqual(app.scanState, .discovered)
    }

    func testAppInfo_totalSize_withRelatedFiles() {
        var app = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/Applications/Test.app"),
            bundleID: "com.test.app",
            name: "TestApp",
            size: 100
        )
        app.relatedFiles = [
            UninstallerService.RelatedFile(url: URL(fileURLWithPath: "/Library/Caches/test.cache"), size: 50),
            UninstallerService.RelatedFile(url: URL(fileURLWithPath: "/Library/Preferences/test.plist"), size: 30),
        ]
        XCTAssertEqual(app.totalSize, 180)
    }

    func testAppInfo_totalSize_ignoresDeselected() {
        var app = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/Applications/Test.app"),
            bundleID: "com.test.app",
            name: "TestApp",
            size: 100
        )
        app.relatedFiles = [
            UninstallerService.RelatedFile(url: URL(fileURLWithPath: "/Library/Caches/test.cache"), isSelected: false, size: 50),
            UninstallerService.RelatedFile(url: URL(fileURLWithPath: "/Library/Preferences/test.plist"), size: 30),
        ]
        XCTAssertEqual(app.totalSize, 130)
    }

    func testConfidenceTier_comparable() {
        XCTAssertTrue(ConfidenceTier.possible < ConfidenceTier.veryLikely)
        XCTAssertTrue(ConfidenceTier.veryLikely < ConfidenceTier.guaranteed)
        XCTAssertTrue(ConfidenceTier.ignore < ConfidenceTier.possible)
    }

    func testRelatedFile_evidenceAndConfidence() {
        let file = UninstallerService.RelatedFile(
            url: URL(fileURLWithPath: "/Library/Caches/test.cache"),
            evidence: [.bundleIDExact, .teamID],
            confidence: .guaranteed
        )
        XCTAssertTrue(file.evidence.contains(.bundleIDExact))
        XCTAssertEqual(file.confidence, .guaranteed)
    }

    func testProtectedMailPaths() {
        let home = "/Users/test-fixture-home"
        XCTAssertTrue(UninstallerService.isProtectedMailPath("\(home)/Library/Mail", homeDirectory: home))
        XCTAssertTrue(UninstallerService.isProtectedMailPath("\(home)/Library/Mail/V10/INBOX.mbox", homeDirectory: home))
        XCTAssertTrue(UninstallerService.isProtectedMailPath("\(home)/Library/Containers/com.apple.mail/Data", homeDirectory: home))
        // Mail plugins are legitimate residuals
        XCTAssertFalse(UninstallerService.isProtectedMailPath("\(home)/Library/Mail/Bundles/SomePlugin.mailbundle", homeDirectory: home))
        XCTAssertFalse(UninstallerService.isProtectedMailPath("\(home)/Library/Application Support/SomeApp", homeDirectory: home))
    }

    func testPhysicalSize_sparseFile_reportsAllocatedNotLogical() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SparseSizeTest_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        // 1 GB logical, ~0 allocated (APFS sparse file, like OrbStack data.img.raw)
        let sparse = dir.appendingPathComponent("data.img.raw")
        FileManager.default.createFile(atPath: sparse.path, contents: nil)
        let handle = try FileHandle(forWritingTo: sparse)
        try handle.truncate(atOffset: 1_073_741_824)
        try handle.close()

        let logical = (try? sparse.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        XCTAssertEqual(logical, 1_073_741_824)

        let physical = FileManager.default.getPhysicalDirectorySize(url: dir, excludedPaths: [])
        XCTAssertLessThan(physical, 50 * 1024 * 1024,
                          "Sparse file must be counted by allocated size, got \(physical)")

        let filePhysical = FileManager.default.getPhysicalDirectorySize(url: sparse, excludedPaths: [])
        XCTAssertLessThan(filePhysical, 50 * 1024 * 1024)
    }

    func testEvidence_category_mapping() {
        XCTAssertEqual(Evidence.bundleIDExact.category, .identity)
        XCTAssertEqual(Evidence.teamID.category, .signature)
        XCTAssertEqual(Evidence.launchAgent.category, .system)
        XCTAssertEqual(Evidence.packageReceipt.category, .metadata)
        XCTAssertEqual(Evidence.spotlight.category, .content)
        XCTAssertEqual(Evidence.parentDirectory.category, .graph)
        XCTAssertEqual(Evidence.launchServicesRegistered.category, .launchServices)
    }

    func testGroupKey_andMultiVersionAppInfo() {
        let app1 = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/opt/homebrew/Cellar/python@3.14/3.14.6/IDLE 3.app"),
            bundleID: "org.python.IDLE",
            name: "IDLE 3",
            size: 200,
            version: "3.14.6"
        )
        let app2 = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/opt/homebrew/Cellar/python@3.12/3.12.13/IDLE 3.app"),
            bundleID: "org.python.IDLE",
            name: "IDLE 3",
            size: 150,
            version: "3.12.13"
        )

        XCTAssertEqual(UninstallerService.groupKey(for: app1), UninstallerService.groupKey(for: app2))

        let grouped = UninstallerService.AppInfo(
            url: app1.url,
            bundleID: app1.bundleID,
            name: app1.name,
            size: 350,
            version: "3.14.6, 3.12.13",
            versions: [app1, app2]
        )

        XCTAssertTrue(grouped.isGrouped)
        XCTAssertEqual(grouped.versions.count, 2)
        XCTAssertEqual(grouped.totalSize, 350)
    }

    // MARK: - Trash & Bypass Trash Behavior

    func testResetApplicationData_removesSelectedRelatedFiles_keepsAppBundle() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let trash = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)
        let testService = UninstallerService(safetyManager: safety, trashManager: trash)

        let appDir = ctx.homeDirectory.appendingPathComponent("Applications/ResetDemo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        try "binary".data(using: .utf8)!.write(to: appDir.appendingPathComponent("ResetDemo"))

        let selectedCache = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.reset.demo", isDirectory: true)
        try FileManager.default.createDirectory(at: selectedCache, withIntermediateDirectories: true)
        try "cache".data(using: .utf8)!.write(to: selectedCache.appendingPathComponent("cache.db"))

        let keptPrefs = ctx.homeDirectory.appendingPathComponent("Library/Preferences/com.reset.demo.plist")
        try FileManager.default.createDirectory(at: keptPrefs.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "prefs".data(using: .utf8)!.write(to: keptPrefs)

        var app = UninstallerService.AppInfo(url: appDir, bundleID: "com.reset.demo", name: "ResetDemo")
        app.relatedFiles = [
            UninstallerService.RelatedFile(url: selectedCache, isSelected: true, size: 5),
            UninstallerService.RelatedFile(url: keptPrefs, isSelected: false, size: 5),
        ]

        let result = try await testService.resetApplicationData(app, bypassTrash: true)
        XCTAssertGreaterThanOrEqual(result.removedCount, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: appDir.path), "Reset must leave the .app bundle")
        XCTAssertFalse(FileManager.default.fileExists(atPath: selectedCache.path), "Selected related files must be removed")
        XCTAssertTrue(FileManager.default.fileExists(atPath: keptPrefs.path), "Unselected related files must stay")
    }

    func testUninstall_bypassTrash_deletesDirectly_preservesThirdPartyTrash() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let trash = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)
        let testService = UninstallerService(safetyManager: safety, trashManager: trash)

        // Setup app & related files
        let appDir = ctx.homeDirectory.appendingPathComponent("Applications/Demo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        let appBinary = appDir.appendingPathComponent("Demo")
        try "binary".data(using: .utf8)!.write(to: appBinary)

        let cacheDir = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.demo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let cacheFile = cacheDir.appendingPathComponent("cache.db")
        try "cache".data(using: .utf8)!.write(to: cacheFile)

        // Setup third-party file in trash
        let finderTrashFile = trashDir.appendingPathComponent("user_important_doc.pdf")
        try "important".data(using: .utf8)!.write(to: finderTrashFile)

        var app = UninstallerService.AppInfo(
            url: appDir,
            bundleID: "com.demo.app",
            name: "Demo"
        )
        app.relatedFiles = [
            UninstallerService.RelatedFile(url: cacheFile, isSelected: true, size: 5)
        ]

        _ = try await testService.uninstall(app: app, bypassTrash: true, emptyTrashImmediately: false)

        XCTAssertFalse(FileManager.default.fileExists(atPath: appDir.path), "App should be removed directly")
        XCTAssertFalse(FileManager.default.fileExists(atPath: cacheFile.path), "Related file should be removed directly")
        XCTAssertTrue(FileManager.default.fileExists(atPath: finderTrashFile.path), "Finder trash files must never be touched")
        XCTAssertFalse(FileManager.default.fileExists(atPath: trashDir.appendingPathComponent("Demo.app").path), "Should not be moved to trash")
    }

    func testUninstall_emptyTrashImmediately_deletesOwnFiles_preservesThirdPartyTrash() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let trash = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)
        let testService = UninstallerService(safetyManager: safety, trashManager: trash)

        let appDir = ctx.homeDirectory.appendingPathComponent("Applications/Demo2.app", isDirectory: true)
        try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        let appBinary = appDir.appendingPathComponent("Demo2")
        try "binary".data(using: .utf8)!.write(to: appBinary)

        let finderTrashFile = trashDir.appendingPathComponent("existing_trash_file.txt")
        try "dont_delete_me".data(using: .utf8)!.write(to: finderTrashFile)

        let app = UninstallerService.AppInfo(
            url: appDir,
            bundleID: "com.demo2.app",
            name: "Demo2"
        )

        _ = try await testService.uninstall(app: app, bypassTrash: false, emptyTrashImmediately: true)

        XCTAssertFalse(FileManager.default.fileExists(atPath: appDir.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: trashDir.appendingPathComponent("Demo2.app").path),
                       "App should be removed immediately from Trash")
        XCTAssertTrue(FileManager.default.fileExists(atPath: finderTrashFile.path),
                      "Finder trash files must never be touched by emptyTrashImmediately")
    }

    func testUninstall_defaultTrash_movesToTrash_preservesThirdPartyTrash() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let trash = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)
        let testService = UninstallerService(safetyManager: safety, trashManager: trash)

        let appDir = ctx.homeDirectory.appendingPathComponent("Applications/Demo3.app", isDirectory: true)
        try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        let appBinary = appDir.appendingPathComponent("Demo3")
        try "binary".data(using: .utf8)!.write(to: appBinary)

        let finderTrashFile = trashDir.appendingPathComponent("existing_trash_file.txt")
        try "dont_delete_me".data(using: .utf8)!.write(to: finderTrashFile)

        let app = UninstallerService.AppInfo(
            url: appDir,
            bundleID: "com.demo3.app",
            name: "Demo3"
        )

        _ = try await testService.uninstall(app: app, bypassTrash: false, emptyTrashImmediately: false)

        XCTAssertFalse(FileManager.default.fileExists(atPath: appDir.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: trashDir.appendingPathComponent("Demo3.app").path),
                      "App should remain in Trash when emptyTrashImmediately is false")
        XCTAssertTrue(FileManager.default.fileExists(atPath: finderTrashFile.path),
                      "Finder trash files must never be touched")
    }

    func testUninstall_appBundleFailureDoesNotDeleteRelatedFiles() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let trash = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)
        let testService = UninstallerService(safetyManager: safety, trashManager: trash, fileSystemContext: ctx)

        let locked = ctx.homeDirectory.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        let appDir = locked.appendingPathComponent("Locked.app", isDirectory: true)
        try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        try "binary".write(to: appDir.appendingPathComponent("Locked"), atomically: true, encoding: .utf8)

        let cacheFile = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.locked.app/cache.db")
        try FileManager.default.createDirectory(at: cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "cache".write(to: cacheFile, atomically: true, encoding: .utf8)

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }

        var app = UninstallerService.AppInfo(url: appDir, bundleID: "com.locked.app", name: "Locked")
        app.relatedFiles = [UninstallerService.RelatedFile(url: cacheFile, isSelected: true, size: 5)]

        do {
            _ = try await testService.uninstall(app: app, bypassTrash: false, emptyTrashImmediately: false, removeFromDock: true)
            XCTFail("Expected uninstall to fail when the app bundle cannot be removed")
        } catch {
            let text = error.localizedDescription
            XCTAssertFalse(text.contains("TrashError error 0"), text)
            XCTAssertNotEqual(text, "cleanup_skip_reason_permission".localized)
            XCTAssertFalse(text.isEmpty)
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: appDir.path), "App bundle must remain when removal fails")
        XCTAssertTrue(FileManager.default.fileExists(atPath: cacheFile.path), "Related files must stay if the app bundle was not removed")
    }

    func testUninstall_protectedRelatedPathDoesNotAbortAppRemoval() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let trash = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)
        let testService = UninstallerService(safetyManager: safety, trashManager: trash, fileSystemContext: ctx)

        let appDir = ctx.homeDirectory.appendingPathComponent("Applications/Safe.app", isDirectory: true)
        try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        try "binary".write(to: appDir.appendingPathComponent("Safe"), atomically: true, encoding: .utf8)

        let protected = ctx.homeDirectory.appendingPathComponent("Library", isDirectory: true)
        try FileManager.default.createDirectory(at: protected, withIntermediateDirectories: true)
        var app = UninstallerService.AppInfo(url: appDir, bundleID: "com.safe.app", name: "Safe")
        app.relatedFiles = [
            UninstallerService.RelatedFile(url: protected, isSelected: true, size: 1)
        ]
        app.developerComponents = [
            UninstallerService.RelatedCleanupComponent(
                title: "CLT",
                category: .xcode,
                sizeBytes: 1,
                url: URL(fileURLWithPath: "/Library/Developer/CommandLineTools"),
                isSelected: true
            )
        ]

        let report = try await testService.uninstall(app: app, bypassTrash: false, emptyTrashImmediately: false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: appDir.path), "Protected related path must not abort app removal")
        XCTAssertTrue(FileManager.default.fileExists(atPath: protected.path))
        let failed = report?.failedDeletions ?? []
        XCTAssertTrue(failed.contains(where: { $0.url.standardizedFileURL.path == protected.standardizedFileURL.path }))
        XCTAssertFalse(failed.contains(where: { $0.reason == "cleanup_skip_reason_permission".localized }))
    }

    func testUninstall_multiVersionContinuesAfterFirstFailure() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let trash = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)
        let testService = UninstallerService(safetyManager: safety, trashManager: trash, fileSystemContext: ctx)

        let locked = ctx.homeDirectory.appendingPathComponent("LockedApps", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        let app1 = locked.appendingPathComponent("Demo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app1, withIntermediateDirectories: true)
        try "v1".write(to: app1.appendingPathComponent("Demo"), atomically: true, encoding: .utf8)

        let openDir = ctx.homeDirectory.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: openDir, withIntermediateDirectories: true)
        let app2 = openDir.appendingPathComponent("Demo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app2, withIntermediateDirectories: true)
        try "v2".write(to: app2.appendingPathComponent("Demo"), atomically: true, encoding: .utf8)

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }

        let version1 = UninstallerService.AppInfo(url: app1, bundleID: "com.demo.app", name: "Demo", version: "1.0")
        let version2 = UninstallerService.AppInfo(url: app2, bundleID: "com.demo.app", name: "Demo", version: "2.0")
        let grouped = UninstallerService.AppInfo(
            url: app1,
            bundleID: "com.demo.app",
            name: "Demo",
            versions: [version1, version2]
        )

        let report = try await testService.uninstall(app: grouped, bypassTrash: false, emptyTrashImmediately: false)
        XCTAssertTrue(FileManager.default.fileExists(atPath: app1.path), "Failed first version must remain")
        XCTAssertFalse(FileManager.default.fileExists(atPath: app2.path), "Second version must still be uninstalled")
        XCTAssertFalse(report?.failedDeletions.isEmpty ?? true)
        XCTAssertTrue(report?.failedDeletions.contains(where: { $0.url.standardizedFileURL.path == app1.standardizedFileURL.path }) ?? false)
    }

    func testIsApplicationConfigurationPath() {
        XCTAssertTrue(UninstallerService.isApplicationConfigurationPath("/Users/alex/Library/Preferences/com.example.app.plist"))
        XCTAssertTrue(UninstallerService.isApplicationConfigurationPath("/Users/alex/.config/nvim/init.vim"))
        XCTAssertTrue(UninstallerService.isApplicationConfigurationPath("/Users/alex/Library/Application Support/JetBrains/IntelliJIdea2024.1/options/other.xml"))
        XCTAssertTrue(UninstallerService.isApplicationConfigurationPath("/Users/alex/Library/Application Support/Code/User/settings.json"))
        XCTAssertTrue(UninstallerService.isApplicationConfigurationPath("/Users/alex/Library/Application Support/Cursor/User/settings.json"))
        // Caches and logs are NOT configurations
        XCTAssertFalse(UninstallerService.isApplicationConfigurationPath("/Users/alex/Library/Caches/com.example.app"))
        XCTAssertFalse(UninstallerService.isApplicationConfigurationPath("/Users/alex/Library/Logs/com.example.app.log"))
    }

    func testRemoveOrphanedResiduals_returnsStructuredResult() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let trash = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)
        let testService = UninstallerService(safetyManager: safety, trashManager: trash)

        let orphanFile = ctx.homeDirectory.appendingPathComponent("Library/Caches/orphan.cache")
        try FileManager.default.createDirectory(at: orphanFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "orphan_data".data(using: .utf8)!.write(to: orphanFile)

        let orphanItem = OrphanItem(
            url: orphanFile,
            name: "Orphan",
            bundleID: "com.example.orphan",
            sizeBytes: 11,
            category: "Caches",
            isSelected: true
        )

        let result = try await testService.removeOrphanedResiduals([orphanItem], bypassTrash: false)
        XCTAssertEqual(result.succeededItems.count, 1)
        XCTAssertEqual(result.failedItems.count, 0)
        XCTAssertEqual(result.freed, 11)
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphanFile.path))
    }

    func testRemoveOrphanedResiduals_continuesAfterSingleFailure() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashDir = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)
        let trash = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir)
        let testService = UninstallerService(
            safetyManager: safety,
            trashManager: trash,
            fileSystemContext: ctx
        )

        let goodFile = ctx.homeDirectory.appendingPathComponent("Library/Caches/good.orphan")
        try FileManager.default.createDirectory(at: goodFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("good".utf8).write(to: goodFile)

        let missing = ctx.homeDirectory.appendingPathComponent("Library/Caches/missing.orphan")
        let items = [
            OrphanItem(url: missing, name: "Missing", bundleID: "com.example.missing", sizeBytes: 4, category: "Caches"),
            OrphanItem(url: goodFile, name: "Good", bundleID: "com.example.good", sizeBytes: 4, category: "Caches"),
        ]

        let result = try await testService.removeOrphanedResiduals(items, bypassTrash: false)
        XCTAssertEqual(result.succeededItems.count, 1)
        XCTAssertEqual(result.failedItems.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: goodFile.path))
    }

    func testOrphanRemovalFailureReason_systemPathRequiresAdmin() {
        let item = OrphanItem(
            url: URL(fileURLWithPath: "/Library/LaunchDaemons/com.example.helper.plist"),
            name: "Helper",
            bundleID: "com.example.helper",
            sizeBytes: 10,
            category: "Launch Agents"
        )
        let reason = UninstallerService.orphanRemovalFailureReason(for: item, error: TrashError.permissionDenied("com.example.helper.plist"))
        XCTAssertTrue(reason.localizedCaseInsensitiveContains("administrator") || reason.contains("администратор") || reason.contains("com.example.helper.plist"))
    }

    func testOrphanRemovalFailureReason_preservesCancelledAndProtectedErrorsOnSystemPaths() {
        let item = OrphanItem(
            url: URL(fileURLWithPath: "/Library/LaunchDaemons/com.example.helper.plist"),
            name: "Helper",
            bundleID: "com.example.helper",
            sizeBytes: 10,
            category: "Launch Agents"
        )
        let cancelled = UninstallerService.orphanRemovalFailureReason(for: item, error: TrashError.adminCancelled)
        XCTAssertEqual(cancelled, "com.example.helper.plist: \(TrashError.adminCancelled.localizedDescription)")

        let protected = SafetyError.protectedPath("/Library/LaunchDaemons/com.example.helper.plist")
        let protectedReason = UninstallerService.orphanRemovalFailureReason(for: item, error: protected)
        XCTAssertEqual(protectedReason, "com.example.helper.plist: \(protected.localizedDescription)")
    }

    func testRemoveOrphanedResiduals_batchesPermissionFailuresIntoOnePrivilegedCall() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let lockedDir = ctx.homeDirectory.appendingPathComponent("Library/Caches/LockedOrphans", isDirectory: true)
        try FileManager.default.createDirectory(at: lockedDir, withIntermediateDirectories: true)
        let fileA = lockedDir.appendingPathComponent("a.cache")
        let fileB = lockedDir.appendingPathComponent("b.cache")
        try Data("aaa".utf8).write(to: fileA)
        try Data("bbb".utf8).write(to: fileB)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: lockedDir.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: lockedDir.path)
        }

        final class CallCounter: @unchecked Sendable {
            private let lock = NSLock()
            var count = 0
            func bump() { lock.withLock { count += 1 } }
        }
        let counter = CallCounter()
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trash = TrashManager(
            safetyManager: safety,
            privilegedRunner: { _ in
                counter.bump()
                throw PrivilegedTaskRunner.PrivilegedError.cancelled
            }
        )
        let service = UninstallerService(
            safetyManager: safety,
            trashManager: trash,
            fileSystemContext: ctx
        )

        let items = [
            OrphanItem(url: fileA, name: "A", bundleID: "com.example.a", sizeBytes: 3, category: "Caches"),
            OrphanItem(url: fileB, name: "B", bundleID: "com.example.b", sizeBytes: 3, category: "Caches"),
        ]

        let result = try await service.removeOrphanedResiduals(items, bypassTrash: false)
        XCTAssertEqual(counter.count, 1)
        XCTAssertEqual(result.failedItems.count, 2)
    }

    func testAppNameMatchesFileName_twoLetterNames() {
        // VLC (3 chars)
        let vlcMatch = EvidenceProbe.appNameMatchesFileName("VLC", appName: "VLC")
        XCTAssertTrue(vlcMatch.exact)

        // Arc (3 chars)
        let arcMatch = EvidenceProbe.appNameMatchesFileName("Arc", appName: "Arc")
        XCTAssertTrue(arcMatch.exact)

        // Go (2 chars)
        let goMatch = EvidenceProbe.appNameMatchesFileName("Go", appName: "Go")
        XCTAssertTrue(goMatch.exact)

        // Zed (3 chars)
        let zedMatch = EvidenceProbe.appNameMatchesFileName("zed", appName: "Zed")
        XCTAssertTrue(zedMatch.exact)

        // 1 char name like "R" should NOT match via appNameMatchesFileName
        let rMatch = EvidenceProbe.appNameMatchesFileName("R", appName: "R")
        XCTAssertFalse(rMatch.exact)
    }

    func testIsCLIConfigPath_detectsProtectedTools() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let cursorConfig = URL(fileURLWithPath: "\(home)/.config/cursor")
        let claudeConfig = URL(fileURLWithPath: "\(home)/.config/claude")
        let openCodeLocal = URL(fileURLWithPath: "\(home)/.local/share/opencode")
        let regularConfig = URL(fileURLWithPath: "\(home)/.config/myapp_unique_123")
        let randomFile = URL(fileURLWithPath: "/Library/Caches/cursor")

        XCTAssertTrue(UninstallerService.isCLIConfigPath(cursorConfig))
        XCTAssertTrue(UninstallerService.isCLIConfigPath(claudeConfig))
        XCTAssertTrue(UninstallerService.isCLIConfigPath(openCodeLocal))
        XCTAssertFalse(UninstallerService.isCLIConfigPath(regularConfig))
        XCTAssertFalse(UninstallerService.isCLIConfigPath(randomFile))
    }

    func testAppInfo_isIntelOnlyDefaultFalse() {
        let app = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/Applications/Test.app"),
            bundleID: "com.test.app",
            name: "TestApp"
        )
        XCTAssertFalse(app.isIntelOnly)
    }

    func testDeepScan_chromeProfileNeverPreselectedAndDriveDoesNotTouchChrome() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let appsDir = ctx.homeDirectory.appendingPathComponent("Applications", isDirectory: true)
        let chromeApp = appsDir.appendingPathComponent("Google Chrome.app", isDirectory: true)
        let driveApp = appsDir.appendingPathComponent("Google Drive.app", isDirectory: true)
        let chromeProfile = ctx.homeDirectory.appendingPathComponent("Library/Application Support/Google/Chrome", isDirectory: true)
        let chromeDefault = chromeProfile.appendingPathComponent("Default/Extensions/ext1", isDirectory: true)
        let chromeCache = ctx.homeDirectory.appendingPathComponent("Library/Caches/com.google.Chrome", isDirectory: true)

        for (app, bid, name) in [
            (chromeApp, "com.google.Chrome", "Google Chrome"),
            (driveApp, "com.google.drivefs", "Google Drive"),
        ] {
            let contents = app.appendingPathComponent("Contents", isDirectory: true)
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let plist: [String: Any] = [
                "CFBundleIdentifier": bid,
                "CFBundleName": name,
                "CFBundleExecutable": name,
                "CFBundleShortVersionString": "1.0",
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
        }
        try FileManager.default.createDirectory(at: chromeDefault, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: chromeCache, withIntermediateDirectories: true)

        let isolatedService = UninstallerService(
            fileSystemContext: ctx
        )

        let scannedChrome = try await isolatedService.scan(appURL: chromeApp)
        let deepChrome = try await isolatedService.deepScan(scannedChrome, mode: .balanced)
        let browserItems = deepChrome.relatedFiles.filter { $0.isBrowserData }
        XCTAssertFalse(browserItems.isEmpty)
        XCTAssertTrue(browserItems.allSatisfy { !$0.isSelected && $0.deletionRisk == .normal })

        let scannedDrive = try await isolatedService.scan(appURL: driveApp)
        let deepDrive = try await isolatedService.deepScan(scannedDrive, mode: .balanced)
        XCTAssertFalse(deepDrive.relatedFiles.contains { $0.url.path.lowercased().contains("/google/chrome") })
    }

    func testSpotlightDisabled_doesNotCrashAndFallsBackSafely() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let appURL = ctx.homeDirectory.appendingPathComponent("Applications/NoSpotlight.app", isDirectory: true)
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.example.nospotlight",
            "CFBundleName": "NoSpotlight",
            "CFBundleExecutable": "NoSpotlight",
            "CFBundleShortVersionString": "1.0",
        ]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))

        SpotlightMetadata.setOverrideForTesting(
            isIndexingAvailable: { _ in false },
            lastUsedDate: { _ in nil }
        )
        defer { SpotlightMetadata.resetForTesting() }

        XCTAssertFalse(SpotlightMetadata.isIndexingAvailable(at: ctx.homePath))
        let missingURL = ctx.homeDirectory.appendingPathComponent("Missing.app")
        XCTAssertNil(SpotlightMetadata.lastUsedDate(for: missingURL))

        let isolatedService = UninstallerService(
            fileSystemContext: ctx
        )
        let info = try await isolatedService.scan(appURL: appURL)
        XCTAssertEqual(info.bundleID, "com.example.nospotlight")
    }

    func testCrashSignalHandler_installsResethandSigaction() {
        var previous = sigaction()
        sigaction(SIGWINCH, nil, &previous)
        defer { sigaction(SIGWINCH, &previous, nil) }

        CrashSignalHandler.install(signals: [SIGWINCH], installExceptionHandler: false)

        var installed = sigaction()
        let rc = sigaction(SIGWINCH, nil, &installed)
        XCTAssertEqual(rc, 0)
        XCTAssertNotEqual(installed.sa_flags & SA_NODEFER, 0)
        XCTAssertNotNil(installed.__sigaction_u.__sa_handler)

        // Raising a harmless signal (default disposition: ignore) exercises the async-signal-safe
        // handler end-to-end and verifies disposition resets to SIG_DFL.
        Darwin.raise(SIGWINCH)

        var after = sigaction()
        XCTAssertEqual(sigaction(SIGWINCH, nil, &after), 0)
        XCTAssertNil(after.__sigaction_u.__sa_handler)
    }

    func testAppIconCache_downsamplesCachesAndRunsOffMainThread() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let dummyFile = ctx.homeDirectory.appendingPathComponent("DummyApp.app")
        try FileManager.default.createDirectory(at: dummyFile, withIntermediateDirectories: true)

        final class Box: @unchecked Sendable {
            let lock = NSLock()
            var renderCount = 0
            var ranOnMain = false
        }
        let box = Box()

        let cache = AppIconCache(
            countLimit: 10,
            totalCostLimit: 4 * 1024 * 1024,
            maxConcurrentRenders: 2,
            iconRenderer: { _, _ in
                box.lock.lock()
                box.renderCount += 1
                box.ranOnMain = box.ranOnMain || Thread.isMainThread
                box.lock.unlock()

                // Create a large 512x512 bitmap image to verify downsampling.
                let colorSpace = CGColorSpaceCreateDeviceRGB()
                let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGImageByteOrderInfo.order32Host.rawValue
                guard let cgCtx = CGContext(
                    data: nil,
                    width: 512,
                    height: 512,
                    bitsPerComponent: 8,
                    bytesPerRow: 512 * 4,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo
                ), let cg = cgCtx.makeImage() else {
                    return nil
                }
                return NSImage(cgImage: cg, size: NSSize(width: 256, height: 256))
            }
        )

        let firstIcon = await cache.icon(forPath: dummyFile.path, pixelSize: 64)
        let first = try XCTUnwrap(firstIcon)
        XCTAssertFalse(box.ranOnMain, "Icon rasterization must happen off MainThread")
        let rep = try XCTUnwrap(first.representations.first)
        XCTAssertLessThanOrEqual(rep.pixelsWide, 64)
        XCTAssertLessThanOrEqual(rep.pixelsHigh, 64)

        let second = await cache.icon(forPath: dummyFile.path, pixelSize: 64)
        XCTAssertNotNil(second)
        XCTAssertEqual(box.renderCount, 1, "Second lookup must hit NSCache")

        let missing = await cache.icon(forPath: ctx.homeDirectory.appendingPathComponent("Missing.app").path, pixelSize: 64)
        XCTAssertNil(missing)
    }

    func testBoundedConcurrency_capsActiveWorkers() async throws {
        final class Tracker: @unchecked Sendable {
            let lock = NSLock()
            var active = 0
            var peak = 0
            func enter() {
                lock.lock()
                active += 1
                peak = max(peak, active)
                lock.unlock()
            }
            func exit() {
                lock.lock()
                active -= 1
                lock.unlock()
            }
        }
        let tracker = Tracker()
        let inputs = Array(0..<30)
        let results = try await BoundedConcurrency.map(
            inputs,
            maxConcurrent: 6
        ) { value in
            tracker.enter()
            try await Task.sleep(for: .milliseconds(15))
            tracker.exit()
            return value * 2
        }

        XCTAssertEqual(results.count, 30)
        XCTAssertLessThanOrEqual(tracker.peak, 6)
        XCTAssertGreaterThan(tracker.peak, 1)
    }

    @MainActor
    func testUninstallerViewModel_loadAppsIfNeededCachesAcrossTabSwitches() async throws {
        final class Counter: @unchecked Sendable {
            let lock = NSLock()
            var count = 0
            func inc() { lock.lock(); count += 1; lock.unlock() }
            func value() -> Int { lock.lock(); defer { lock.unlock() }; return count }
        }
        let counter = Counter()
        let stubApp = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/Applications/StubApp.app"),
            bundleID: "com.example.stub",
            name: "StubApp",
            scanState: .deepScanned
        )

        let vm = UninstallerViewModel(
            discoverAppsHandler: {
                counter.inc()
                return [stubApp]
            },
            deepScanHandler: { app, _ in
                var copy = app
                copy.scanState = .deepScanned
                return copy
            }
        )

        vm.loadAppsIfNeeded(mode: .safe)
        for _ in 0..<100 where vm.isLoading || vm.lastUpdatedAt == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(counter.value(), 1)
        XCTAssertNotNil(vm.lastUpdatedAt)
        XCTAssertEqual(vm.allApps.count, 1)

        // Repeated calls (tab switches) must not rescan.
        for _ in 0..<5 {
            vm.loadAppsIfNeeded(mode: .safe)
        }
        await Task.yield()
        XCTAssertEqual(counter.value(), 1)

        // Explicit refresh reloads.
        vm.loadApps(mode: .safe)
        for _ in 0..<100 where vm.isLoading || counter.value() < 2 {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(counter.value(), 2)
    }

    @MainActor
    func testWorkspaceStore_diskAnalyzerStartsIdleAndViewModelsCache() async {
        let store = WorkspaceStore(journal: TransactionJournal())
        XCTAssertNil(store.diskAnalyzerViewModel.rootURL)
        XCTAssertFalse(store.diskAnalyzerViewModel.isScanning)
        XCTAssertNil(store.diskAnalyzerViewModel.lastUpdatedAt)

        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        store.processesViewModel.lastUpdatedAt = fixedDate
        await store.processesViewModel.scanIfNeeded()
        XCTAssertEqual(store.processesViewModel.lastUpdatedAt, fixedDate)

        store.startupServicesViewModel.lastUpdatedAt = fixedDate
        await store.startupServicesViewModel.scanIfNeeded()
        XCTAssertEqual(store.startupServicesViewModel.lastUpdatedAt, fixedDate)
    }

    func testRequiresRestartForRemovedPaths() {
        XCTAssertTrue(UninstallerService.requiresRestartForRemovedPaths([
            URL(fileURLWithPath: "/Library/LaunchDaemons/com.example.helper.plist")
        ]))
        XCTAssertTrue(UninstallerService.requiresRestartForRemovedPaths([
            URL(fileURLWithPath: "/Library/SystemExtensions/1234/com.example.ext.systemextension")
        ]))
        XCTAssertTrue(UninstallerService.requiresRestartForRemovedPaths([
            URL(fileURLWithPath: "/Library/Extensions/ExampleDriver.kext")
        ]))
        XCTAssertTrue(UninstallerService.requiresRestartForRemovedPaths([
            URL(fileURLWithPath: "/Library/PrivilegedHelperTools/com.example.tool")
        ]))
        XCTAssertTrue(UninstallerService.requiresRestartForRemovedPaths([
            URL(fileURLWithPath: "/Library/Audio/Plug-Ins/HAL/ExampleAudio.driver")
        ]))
        XCTAssertTrue(UninstallerService.requiresRestartForRemovedPaths([
            URL(fileURLWithPath: "/Applications/Example.app"),
            URL(fileURLWithPath: "/tmp/Custom.kext")
        ]))

        XCTAssertFalse(UninstallerService.requiresRestartForRemovedPaths([
            URL(fileURLWithPath: "/Applications/Example.app"),
            URL(fileURLWithPath: "/Users/test/Library/LaunchAgents/com.example.agent.plist"),
            URL(fileURLWithPath: "/Users/test/Library/Caches/com.example.app"),
            URL(fileURLWithPath: "/Users/test/Library/Preferences/com.example.app.plist")
        ]))
    }

    func testPhysicalSize_symlinkRoot_nestedSymlink_andCancellation() async throws {
        FileManager.clearSizeCache()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("POSIXSizeTest-\(UUID().uuidString)", isDirectory: true)
        let realApp = root.appendingPathComponent("External/RealApp.app", isDirectory: true)
        let contents = realApp.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        // 16 KB payload file
        let payload = contents.appendingPathComponent("payload.bin")
        try Data(repeating: 0x5A, count: 16_384).write(to: payload)

        // Nested symlink pointing back to root (cycle) — must not loop or double-count
        let nestedLink = contents.appendingPathComponent("LoopLink")
        try FileManager.default.createSymbolicLink(at: nestedLink, withDestinationURL: realApp)

        // Symlinked root `.app` (like an app offloaded to an external SSD)
        let symlinkedApp = root.appendingPathComponent("LinkedApp.app", isDirectory: false)
        try FileManager.default.createSymbolicLink(at: symlinkedApp, withDestinationURL: realApp)

        let directSize = FileManager.default.getPhysicalDirectorySize(url: realApp, excludedPaths: [])
        let symlinkSize = FileManager.default.getPhysicalDirectorySize(url: symlinkedApp, excludedPaths: [])
        XCTAssertGreaterThanOrEqual(directSize, 16_384)
        XCTAssertEqual(directSize, symlinkSize, "Symlinked root app must report same physical size without following nested symlink cycles")

        // Cancelled task must not cache a partial zero/incomplete result
        let cancelDir = root.appendingPathComponent("CancelDir", isDirectory: true)
        try FileManager.default.createDirectory(at: cancelDir, withIntermediateDirectories: true)
        try Data(repeating: 0x3C, count: 8192).write(to: cancelDir.appendingPathComponent("data.bin"))

        let cancelledTask = Task.detached {
            while !Task.isCancelled {
                await Task.yield()
            }
            return FileManager.default.getPhysicalDirectorySize(url: cancelDir, excludedPaths: [])
        }
        cancelledTask.cancel()
        _ = await cancelledTask.value

        let measured = FileManager.default.getPhysicalDirectorySize(url: cancelDir, excludedPaths: [])
        XCTAssertGreaterThanOrEqual(measured, 8192)
    }

    func testLSRegisterCache_coalescesConcurrentDumpCalls() async {
        let cache = LSRegisterCache()
        async let first = cache.paths(matching: "com.apple.finder")
        async let second = cache.paths(matching: "com.apple.finder")
        async let third = cache.paths(matching: "com.apple.safari")
        let (r1, r2, r3) = await (first, second, third)
        XCTAssertEqual(r1, r2)
        _ = r3
    }

    @MainActor
    func testAppQuitter_isRunningUnderTests_blocksLiveAppTermination() {
        XCTAssertTrue(AppQuitter.isRunningUnderTests)
        XCTAssertTrue(AppQuitter.cleanupTargets().isEmpty)
    }

    func testDeepScan_findsOrbStackVMDataUnderDocumentsAsUnselectedRelatedFile() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let fm = FileManager.default
        let projectDir = ctx.homeDirectory.appendingPathComponent("Documents/my_project", isDirectory: true)
        let vmDir = projectDir.appendingPathComponent("Orbstack_files", isDirectory: true)
        try fm.createDirectory(at: vmDir, withIntermediateDirectories: true)
        try Data(repeating: 0x11, count: 4096).write(to: vmDir.appendingPathComponent("data.img.raw"))
        let sourceFile = projectDir.appendingPathComponent("source.swift")
        try Data("print(1)".utf8).write(to: sourceFile)

        let appURL = ctx.allowedRoots[0].appendingPathComponent("OrbStack.app", isDirectory: true)
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try fm.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": "dev.kdrag0n.MacVirt",
            "CFBundleName": "OrbStack",
            "CFBundleExecutable": "OrbStack",
        ]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))

        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let localService = UninstallerService(safetyManager: safety, fileSystemContext: ctx)
        let app = UninstallerService.AppInfo(
            url: appURL,
            bundleID: "dev.kdrag0n.MacVirt",
            name: "OrbStack"
        )

        let scanned = try await localService.deepScan(app, mode: .balanced)
        let vmEntry = try XCTUnwrap(scanned.relatedFiles.first {
            $0.url.standardizedFileURL.path == vmDir.standardizedFileURL.path
        })
        XCTAssertFalse(vmEntry.isSelected)
        XCTAssertEqual(vmEntry.deletionRisk, .normal)
        XCTAssertFalse(scanned.relatedFiles.contains {
            $0.url.standardizedFileURL.path == sourceFile.standardizedFileURL.path
        })
    }

    func testDeepScan_virtualizationAppsFindOnlyOwnVMDataUnselected() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let fm = FileManager.default
        let docs = ctx.homeDirectory.appendingPathComponent("Documents", isDirectory: true)
        let vms = docs.appendingPathComponent("VMs", isDirectory: true)
        let dockerSource = docs.appendingPathComponent("my_project/docker", isDirectory: true)
        try fm.createDirectory(at: vms, withIntermediateDirectories: true)
        try fm.createDirectory(at: dockerSource, withIntermediateDirectories: true)
        try Data("FROM alpine".utf8).write(to: dockerSource.appendingPathComponent("Dockerfile"))

        func makeDir(_ url: URL) throws -> URL {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
            try Data(repeating: 0x22, count: 1024).write(to: url.appendingPathComponent("disk.bin"))
            return url
        }
        func makeFile(_ url: URL) throws -> URL {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 0x33, count: 1024).write(to: url)
            return url
        }

        let orbHome = try makeDir(ctx.homeDirectory.appendingPathComponent("OrbStack", isDirectory: true))
        let orbDocs = try makeDir(docs.appendingPathComponent("my_project/Orbstack_files", isDirectory: true))
        let dockerRaw = try makeFile(vms.appendingPathComponent("Docker.raw"))
        let utmPkg = try makeDir(vms.appendingPathComponent("Ubuntu.utm", isDirectory: true))
        let parallelsHome = try makeDir(ctx.homeDirectory.appendingPathComponent("Parallels/Win11.pvm", isDirectory: true))
        let parallelsDocs = try makeDir(docs.appendingPathComponent("Win.pvm", isDirectory: true))
        let vmwareHome = try makeDir(ctx.homeDirectory.appendingPathComponent("Virtual Machines.localized", isDirectory: true))
        let vmwareDocs = try makeDir(docs.appendingPathComponent("Linux.vmwarevm", isDirectory: true))
        let vboxHome = try makeDir(ctx.homeDirectory.appendingPathComponent("VirtualBox VMs", isDirectory: true))
        let vboxDocs = try makeDir(docs.appendingPathComponent("VirtualBox VMs", isDirectory: true))
        let podmanDocs = try makeDir(docs.appendingPathComponent("podman-machine", isDirectory: true))
        let rancherDocs = try makeDir(docs.appendingPathComponent("rancher-desktop", isDirectory: true))

        struct Case {
            let name: String
            let bundleID: String
            let expected: [URL]
            let forbidden: [URL]
        }
        let cases: [Case] = [
            Case(name: "OrbStack", bundleID: "dev.kdrag0n.MacVirt", expected: [orbHome, orbDocs], forbidden: [parallelsDocs, utmPkg]),
            Case(name: "Docker Desktop", bundleID: "com.docker.docker", expected: [dockerRaw], forbidden: [dockerSource, dockerSource.appendingPathComponent("Dockerfile")]),
            Case(name: "UTM", bundleID: "com.utmapp.UTM", expected: [utmPkg], forbidden: [parallelsDocs, orbDocs]),
            Case(name: "Parallels Desktop", bundleID: "com.parallels.desktop.console", expected: [parallelsHome.deletingLastPathComponent(), parallelsDocs], forbidden: [orbDocs, utmPkg]),
            Case(name: "VMware Fusion", bundleID: "com.vmware.fusion", expected: [vmwareHome, vmwareDocs], forbidden: [parallelsDocs, orbDocs]),
            Case(name: "VirtualBox", bundleID: "org.virtualbox.app.VirtualBox", expected: [vboxHome, vboxDocs], forbidden: [vmwareDocs, utmPkg]),
            Case(name: "Podman Desktop", bundleID: "io.podmandesktop.PodmanDesktop", expected: [podmanDocs], forbidden: [rancherDocs, dockerRaw]),
            Case(name: "Podman Desktop Legacy", bundleID: "io.podman_desktop.PodmanDesktop", expected: [podmanDocs], forbidden: [rancherDocs, dockerRaw]),
            Case(name: "Rancher Desktop", bundleID: "io.rancherdesktop.app", expected: [rancherDocs], forbidden: [podmanDocs, dockerRaw]),
            Case(name: "Rancher Desktop Legacy", bundleID: "io.rancher.desktop", expected: [rancherDocs], forbidden: [podmanDocs, dockerRaw]),
        ]

        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let localService = UninstallerService(safetyManager: safety, fileSystemContext: ctx)

        for testCase in cases {
            let appURL = ctx.allowedRoots[0].appendingPathComponent("\(testCase.name).app", isDirectory: true)
            let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
            try fm.createDirectory(at: contents, withIntermediateDirectories: true)
            try PropertyListSerialization.data(
                fromPropertyList: [
                    "CFBundleIdentifier": testCase.bundleID,
                    "CFBundleName": testCase.name,
                    "CFBundleExecutable": testCase.name,
                ],
                format: .xml,
                options: 0
            ).write(to: contents.appendingPathComponent("Info.plist"))

            let app = UninstallerService.AppInfo(url: appURL, bundleID: testCase.bundleID, name: testCase.name)
            let scanned = try await localService.deepScan(app, mode: .balanced)
            let foundPaths = Set(scanned.relatedFiles.map { $0.url.standardizedFileURL.path })

            for url in testCase.expected {
                let entry = scanned.relatedFiles.first { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }
                XCTAssertNotNil(entry, "\(testCase.name) should find \(url.path); found=\(foundPaths)")
                XCTAssertEqual(entry?.isSelected, false, "\(testCase.name) VM data must not be auto-selected: \(url.path)")
                XCTAssertEqual(entry?.deletionRisk, .normal, "\(testCase.name) VM data must be .normal risk: \(url.path)")
            }
            for url in testCase.forbidden {
                XCTAssertFalse(
                    foundPaths.contains(url.standardizedFileURL.path),
                    "\(testCase.name) must not include \(url.path)"
                )
            }
        }
    }
}
