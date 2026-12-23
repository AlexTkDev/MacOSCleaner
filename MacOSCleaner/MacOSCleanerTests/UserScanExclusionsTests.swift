import XCTest
@testable import MacOSCleaner

final class UserScanExclusionsTests: XCTestCase {
    override func tearDown() {
        UserScanExclusions.replace([])
        super.tearDown()
    }

    func testNormalizeAndDescendantMatch() {
        UserScanExclusions.replace(["/tmp/ExcludeRoot/", "/tmp/ExcludeRoot"])
        XCTAssertEqual(UserScanExclusions.paths(), ["/tmp/ExcludeRoot"])
        XCTAssertTrue(UserScanExclusions.isExcluded("/tmp/ExcludeRoot"))
        XCTAssertTrue(UserScanExclusions.isExcluded("/tmp/ExcludeRoot/nested/file.txt"))
        XCTAssertFalse(UserScanExclusions.isExcluded("/tmp/ExcludeRootOther"))
    }

    func testDiskScanner_skipsExcludedFolderAndCountsIt() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DiskExcl_\(UUID().uuidString)", isDirectory: true)
        let keep = root.appendingPathComponent("keep", isDirectory: true)
        let skip = root.appendingPathComponent("skip", isDirectory: true)
        try FileManager.default.createDirectory(at: keep, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: skip, withIntermediateDirectories: true)
        try Data(repeating: 0x11, count: 2048).write(to: keep.appendingPathComponent("a.bin"))
        try Data(repeating: 0x22, count: 4096).write(to: skip.appendingPathComponent("b.bin"))
        defer { try? FileManager.default.removeItem(at: root) }

        UserScanExclusions.replace([skip.path])
        let scanner = DiskScanner()
        let report = try await scanner.scan(directoryURL: root) { _ in }
        let item = report.rootItem
        let skipped = report.userExcludedCount
        XCTAssertGreaterThanOrEqual(skipped, 1)
        let names = Set((item.children ?? []).map(\.name))
        XCTAssertTrue(names.contains("keep"))
        XCTAssertFalse(names.contains("skip"))
    }

    func testDuplicateFinder_skipsExcludedFolder() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DupExcl_\(UUID().uuidString)", isDirectory: true)
        let skip = root.appendingPathComponent("skip", isDirectory: true)
        try FileManager.default.createDirectory(at: skip, withIntermediateDirectories: true)
        let payload = Data(repeating: 0x41, count: 8192)
        try payload.write(to: root.appendingPathComponent("copy1.bin"))
        try payload.write(to: skip.appendingPathComponent("copy2.bin"))
        defer { try? FileManager.default.removeItem(at: root) }

        UserScanExclusions.replace([skip.path])
        let groups = try await DuplicateFinderEngine().scan(directory: root, minSizeBytes: 1024)
        XCTAssertTrue(groups.isEmpty, "Excluded folder must not contribute duplicate matches")
    }

    func testCleanupEngine_skipsExcludedPathOnDryRunAndClean() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CleanExcl_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("junk.txt")
        try "junk".write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: dir) }

        UserScanExclusions.replace([dir.path])
        let engine = CleanupEngine()
        let dry = try await engine.cleanContents(of: dir.path, dryRun: true)
        XCTAssertEqual(dry.freed, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))

        let live = try await engine.cleanContents(of: dir.path, dryRun: false)
        XCTAssertEqual(live.freed, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testOrphanScanner_ignoresExcludedContainer() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let container = ctx.homeDirectory
            .appendingPathComponent("Library/Containers/com.unknown.excludedorphan", isDirectory: true)
        try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        try Data(repeating: 0xAA, count: 8192).write(to: container.appendingPathComponent("data.bin"))

        UserScanExclusions.replace([container.path])
        let scanner = OrphanScanner(
            safetyManager: SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx),
            commandRunner: CommandRunner(),
            fileSystemContext: ctx
        )
        let orphans = try await scanner.scanOrphans()
        XCTAssertFalse(orphans.contains { $0.url.path.contains("com.unknown.excludedorphan") })
    }

    @MainActor
    func testAppSettings_persistsAndResetsExcludedPaths() {
        let suite = "com.macoscleaner.test.exclusions"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = AppSettings(defaults: defaults, policyCenter: nil)
        settings.addUserExcludedPath("/tmp/UserSkip")
        XCTAssertEqual(settings.userExcludedPaths, ["/tmp/UserSkip"])

        let reloaded = AppSettings(defaults: defaults, policyCenter: nil)
        XCTAssertEqual(reloaded.userExcludedPaths, ["/tmp/UserSkip"])

        settings.resetAll()
        XCTAssertTrue(settings.userExcludedPaths.isEmpty)
    }
}
