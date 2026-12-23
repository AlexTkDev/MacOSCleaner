import XCTest
@testable import MacOSCleaner

/// Guards against deleting data that belongs to installed apps, or that the user did not agree to delete.
final class DataSafetyRegressionTests: XCTestCase {
    private var ctx: FileSystemContext!
    private var home: URL!
    private var trashDir: URL!
    private var safety: SafetyManager!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        ctx = try FileSystemContext.isolatedTestRoot()
        home = ctx.homeDirectory
        trashDir = home.appendingPathComponent(".Trash", isDirectory: true)
        try fm.createDirectory(at: trashDir, withIntermediateDirectories: true)
        safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
    }

    override func tearDownWithError() throws {
        if let root = ctx?.allowedRoots.first { try? fm.removeItem(at: root) }
    }

    // MARK: - Helpers

    @discardableResult
    private func write(_ relative: String, _ text: String = String(repeating: "x", count: 8192)) throws -> URL {
        let url = home.appendingPathComponent(relative)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func writePlist(_ plist: [String: Any], to url: URL) throws {
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: url)
    }

    @discardableResult
    private func writeApp(at url: URL, id: String, version: String = "1.0", extra: [String: Any] = [:]) throws -> URL {
        let name = url.deletingPathExtension().lastPathComponent
        var plist: [String: Any] = [
            "CFBundleIdentifier": id, "CFBundleName": name, "CFBundleExecutable": name,
            "CFBundleShortVersionString": version,
        ]
        plist.merge(extra) { _, new in new }
        try writePlist(plist, to: url.appendingPathComponent("Contents/Info.plist"))
        return url
    }

    // MARK: - Admin fallback

    private func lockedPair() throws -> (urls: [URL], dirs: [URL]) {
        let urls = [
            try write("Library/Application Support/LockA/com.contoso.plist", "AAA"),
            try write("Library/Application Support/LockB/com.contoso.plist", "BBB"),
        ]
        let dirs = urls.map { $0.deletingLastPathComponent() }
        for dir in dirs { try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path) }
        return (urls, dirs)
    }

    func testAdminMove_sameNamesDoNotOverwriteEachOther() async throws {
        let (urls, dirs) = try lockedPair()
        let recorder = PrivilegedRecorder()
        recorder.unlockDirectories = dirs
        recorder.executeShell = true
        let manager = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir, privilegedRunner: recorder.runner)
        let result = try await manager.removeBatch(urls: urls, bypassTrash: false, policy: .uninstall)
        XCTAssertEqual(result.trashed.count, 2)
        let contents = try Set(fm.contentsOfDirectory(at: trashDir, includingPropertiesForKeys: nil)
            .map { try String(contentsOf: $0, encoding: .utf8) })
        XCTAssertEqual(contents, ["AAA", "BBB"])
    }

    func testAdminMove_partialFailureReportsBothOutcomes() async throws {
        let (urls, dirs) = try lockedPair()
        let first = urls[0], trash = trashDir!
        let manager = TrashManager(safetyManager: safety, trashDirectoryURL: trashDir, privilegedRunner: { _ in
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dirs[0].path)
            try FileManager.default.moveItem(at: first, to: trash.appendingPathComponent("com.contoso.plist"))
            throw PrivilegedTaskRunner.PrivilegedError.executionFailed
        })
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dirs[1].path) }
        let result = try await manager.removeBatch(urls: urls, bypassTrash: false, policy: .uninstall)
        XCTAssertEqual(result.trashed.map(\.lastPathComponent), ["com.contoso.plist"])
        XCTAssertNotNil(result.failure(for: urls[1]))
        XCTAssertNil(result.failure(for: urls[0]))
    }

    // MARK: - Leftovers

    private var appsDir: URL { ctx.allowedRoots[0].appendingPathComponent("Applications", isDirectory: true) }

    private func scanOrphans(isBundleIDInstalled: (@Sendable (String) -> Bool)? = nil) async throws -> [OrphanItem] {
        let cellar = ctx.allowedRoots[0].appendingPathComponent("EmptyCellar", isDirectory: true)
        for dir in [appsDir, cellar] { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
        let scanner = OrphanScanner(
            safetyManager: safety,
            fileSystemContext: ctx,
            appDiscovery: AppDiscovery(homebrewCellarDirectories: [cellar], searchDirectories: [appsDir]),
            homebrewCellarDirectories: [cellar],
            homebrewCaskroomDirectories: [],
            isBundleIDInstalled: isBundleIDInstalled
        )
        return try await scanner.scanOrphans()
    }

    func testOrphans_embeddedLoginItemOfInstalledAppIsOwned() async throws {
        let app = try writeApp(at: appsDir.appendingPathComponent("Host.app"), id: "com.contoso.host")
        try writeApp(at: app.appendingPathComponent("Contents/Library/LoginItems/Agent.app"), id: "net.fabrikam.agent")
        try write("Library/Application Support/net.fabrikam.agent/state.bin")
        let orphans = try await scanOrphans()
        XCTAssertFalse(orphans.contains { $0.url.lastPathComponent == "net.fabrikam.agent" })
    }

    func testOrphans_nestedFrameworkXPCAndLaunchdLabelAreOwned() async throws {
        let app = try writeApp(at: appsDir.appendingPathComponent("Host.app"), id: "com.contoso.host")
        try writeApp(
            at: app.appendingPathComponent("Contents/Frameworks/Core.framework/Versions/Current/XPCServices/Sync.xpc"),
            id: "org.fabrikam.sync"
        )
        try writePlist(
            ["Label": "org.fabrikam.daemon"],
            to: app.appendingPathComponent("Contents/Library/LaunchDaemons/job.plist")
        )
        try write("Library/Application Support/org.fabrikam.sync/state.bin")
        try write("Library/Application Support/org.fabrikam.daemon/state.bin")
        let names = try await scanOrphans().map(\.url.lastPathComponent)
        XCTAssertFalse(names.contains("org.fabrikam.sync"))
        XCTAssertFalse(names.contains("org.fabrikam.daemon"))
    }

    func testOrphans_privilegedHelperOfInstalledAppIsOwned() async throws {
        try writeApp(
            at: appsDir.appendingPathComponent("Host.app"), id: "com.contoso.host",
            extra: ["SMPrivilegedExecutables": ["net.fabrikam.helper": "anchor apple"]]
        )
        try write("Library/Application Support/net.fabrikam.helper/state.bin")
        let orphans = try await scanOrphans()
        XCTAssertFalse(orphans.contains { $0.url.lastPathComponent == "net.fabrikam.helper" })
    }

    func testOrphans_sharedVendorFileIsShownButNotPreselected() async throws {
        try writeApp(at: appsDir.appendingPathComponent("Word.app"), id: "com.contoso.Word")
        try write("Library/Application Support/com.contoso.office/state.bin")
        let orphans = try await scanOrphans()
        let item = try XCTUnwrap(orphans.first { $0.url.lastPathComponent == "com.contoso.office" })
        XCTAssertEqual(item.reviewReason, .vendorStillInstalled)
        XCTAssertFalse(item.isSelected)
    }

    func testOrphans_codeHostAccountsAreDifferentVendors() async throws {
        try writeApp(at: appsDir.appendingPathComponent("Foo.app"), id: "io.github.foo.App")
        try write("Library/Application Support/io.github.bar.Other/state.bin")
        let orphans = try await scanOrphans()
        let item = try XCTUnwrap(orphans.first { $0.url.lastPathComponent == "io.github.bar.Other" })
        XCTAssertNil(item.reviewReason)
        XCTAssertTrue(item.isSelected)
    }

    func testOrphans_appKnownOnlyToLaunchServicesIsOwned() async throws {
        try write("Library/Application Support/com.contoso.elsewhere/state.bin")
        let orphans = try await scanOrphans { $0 == "com.contoso.elsewhere" }
        XCTAssertFalse(orphans.contains { $0.url.lastPathComponent == "com.contoso.elsewhere" })
    }

    func testOrphans_userDataIsShownButNotPreselectedWhileCacheIs() async throws {
        try write("Library/Application Support/com.contoso.game/Saves/slot1.bin")
        try write("Library/Application Support/com.contoso.studio/owner.lic")
        try write("Library/Caches/com.contoso.game/blob.bin")
        let orphans = try await scanOrphans()
        func item(_ suffix: String) throws -> OrphanItem {
            try XCTUnwrap(orphans.first { $0.url.path.hasSuffix(suffix) })
        }
        XCTAssertEqual(try item("Application Support/com.contoso.game").reviewReason, .saves)
        XCTAssertFalse(try item("Application Support/com.contoso.game").isSelected)
        XCTAssertEqual(try item("Application Support/com.contoso.studio").reviewReason, .license)
        XCTAssertFalse(try item("Application Support/com.contoso.studio").isSelected)
        XCTAssertTrue(try item("Caches/com.contoso.game").isSelected)
    }

    func testClassifier_reasons() throws {
        func reason(_ relative: String) throws -> LeftoverReviewReason? {
            let url = try write("Library/Application Support/\(UUID().uuidString)/\(relative)")
            return LeftoverReviewClassifier.reason(for: url)
        }
        XCTAssertEqual(try reason("disk.vmdk"), .virtualMachine)
        XCTAssertEqual(try reason("vault.kdbx"), .credentials)
        XCTAssertEqual(try reason("Plan.docx"), .documents)
        XCTAssertEqual(try reason("notes.sqlite"), .database)
        XCTAssertEqual(try reason("activation.dat"), .license)
        XCTAssertNil(try reason("LICENSE.txt"))
        XCTAssertNil(try reason("Cache.db"))
        XCTAssertNil(try reason("blob.bin"))
    }

    func testClassifier_licenseKeyInsidePreferences() throws {
        let licensed = home.appendingPathComponent("Library/Preferences/com.contoso.a.plist")
        let plain = home.appendingPathComponent("Library/Preferences/com.contoso.b.plist")
        try writePlist(["LicenseKey": "AAAA"], to: licensed)
        try writePlist(["WindowFrame": "0 0 1 1"], to: plain)
        XCTAssertEqual(LeftoverReviewClassifier.reason(for: licensed), .license)
        XCTAssertNil(LeftoverReviewClassifier.reason(for: plain))

        let container = home.appendingPathComponent("Library/Containers/com.contoso.c", isDirectory: true)
        try writePlist(["LicenseKey": "AAAA"], to: container.appendingPathComponent("Data/Library/Preferences/com.contoso.c.plist"))
        XCTAssertEqual(LeftoverReviewClassifier.reason(for: container), .license)
    }

    func testClassifier_gameProgressAndUnreadablePreferences() throws {
        let unity = home.appendingPathComponent("Library/Preferences/unity.Contoso.Game.plist")
        try writePlist(["Level": 7], to: unity)
        let broken = try write("Library/Preferences/com.contoso.broken.plist", "not a plist")
        XCTAssertEqual(LeftoverReviewClassifier.reason(for: unity), .saves)
        XCTAssertEqual(LeftoverReviewClassifier.reason(for: broken), .unverified)
    }

    func testVerify_virtualMachineIsNotPreselected() async throws {
        let bundle = try writeApp(at: home.appendingPathComponent("Applications/Docker.app"), id: "com.docker.docker")
        let identity = await AppIdentity.resolve(from: bundle)
        try write("Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw")
        try fm.removeItem(at: bundle)
        let report = await VerificationEngine(fileSystemContext: ctx, safetyManager: safety).verify(identity: identity)
        let item = try XCTUnwrap(report.items.first { $0.url.path.hasSuffix("Containers/com.docker.docker") })
        XCTAssertEqual(item.reviewReason, .virtualMachine)
        XCTAssertFalse(item.isSelected)
    }

    func testVerify_onlySharedVendorDataLosesPreselection() async throws {
        let bundle = try writeApp(at: appsDir.appendingPathComponent("Word.app"), id: "com.contoso.Word")
        let sibling = try writeApp(at: appsDir.appendingPathComponent("Excel.app"), id: "com.contoso.Excel")
        let identity = await AppIdentity.resolve(from: bundle)
        try fm.removeItem(at: bundle)

        let resolved = await VendorSharedData.resolve(for: identity, installedApps: [sibling])
        let shared = try XCTUnwrap(resolved)
        func isShared(_ relative: String) -> Bool { shared.contains(home.appendingPathComponent(relative)) }
        XCTAssertTrue(isShared("Library/Application Support/Contoso"))
        XCTAssertTrue(isShared("Library/Preferences/com.contoso.office.plist"))
        XCTAssertTrue(isShared("Library/Preferences/com.contoso.Excel.plist"))
        XCTAssertFalse(isShared("Library/Preferences/com.contoso.Word.plist"))
        XCTAssertFalse(isShared("Library/Application Support/Contoso/Word"))
        XCTAssertFalse(isShared("Library/Caches/com.contoso.office"))
        let alone = await VendorSharedData.resolve(for: identity, installedApps: [])
        XCTAssertNil(alone)

        // The app's own leftovers are selected exactly as when no sibling is installed.
        try write("Library/Application Support/com.contoso.Word/state.bin")
        try write("Library/Caches/com.contoso.Word/a.bin")
        let before = await VerificationEngine(fileSystemContext: ctx, safetyManager: safety).verify(identity: identity)
        let after = await VerificationEngine(
            fileSystemContext: ctx, safetyManager: safety, installedApps: { [sibling] }
        ).verify(identity: identity)
        func selected(_ report: VerificationReport) -> Set<String> {
            Set(report.items.filter(\.isSelected).map(\.url.path))
        }
        XCTAssertFalse(selected(before).isEmpty)
        XCTAssertEqual(selected(before), selected(after))
    }

    // MARK: - Uninstall

    private func makeService() -> UninstallerService {
        UninstallerService(
            safetyManager: safety,
            trashManager: TrashManager(safetyManager: safety, trashDirectoryURL: trashDir),
            fileSystemContext: ctx
        )
    }

    private func related(_ url: URL, selected: Bool) -> UninstallerService.RelatedFile {
        UninstallerService.RelatedFile(url: url, isSelected: selected, size: 1, confidence: .guaranteed)
    }

    func testGroupedUninstall_respectsSelectionOnTheGroup() async throws {
        let v1 = try writeApp(at: home.appendingPathComponent("Applications/Demo.app"), id: "com.contoso.demo", version: "2.0")
        let v2 = try writeApp(at: home.appendingPathComponent("Applications/Old/Demo.app"), id: "com.contoso.demo")
        let keep = try write("Library/Application Support/com.contoso.demo/save.dat").deletingLastPathComponent()
        let drop = try write("Library/Caches/com.contoso.demo/a.bin").deletingLastPathComponent()
        let versions = [v1, v2].map {
            UninstallerService.AppInfo(
                url: $0, bundleID: "com.contoso.demo", name: "Demo",
                relatedFiles: [related(keep, selected: true), related(drop, selected: true)]
            )
        }
        let group = UninstallerService.AppInfo(
            url: v1, bundleID: "com.contoso.demo", name: "Demo",
            relatedFiles: [related(keep, selected: false), related(drop, selected: true)], versions: versions
        )
        _ = try await makeService().uninstall(app: group)
        XCTAssertFalse(fm.fileExists(atPath: v1.path))
        XCTAssertFalse(fm.fileExists(atPath: v2.path))
        XCTAssertTrue(fm.fileExists(atPath: keep.path), "Unchecked data must survive")
        XCTAssertFalse(fm.fileExists(atPath: drop.path))
    }

    func testGroupedUninstall_keepsDataWhenOneBundleSurvives() async throws {
        let locked = home.appendingPathComponent("Locked", isDirectory: true)
        let v1 = try writeApp(at: locked.appendingPathComponent("Demo.app"), id: "com.contoso.demo")
        let v2 = try writeApp(at: home.appendingPathComponent("Applications/Demo.app"), id: "com.contoso.demo")
        let data = try write("Library/Application Support/com.contoso.demo/save.dat").deletingLastPathComponent()
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        let versions = [v1, v2].map { UninstallerService.AppInfo(url: $0, bundleID: "com.contoso.demo", name: "Demo") }
        let group = UninstallerService.AppInfo(
            url: v1, bundleID: "com.contoso.demo", name: "Demo",
            relatedFiles: [related(data, selected: true)], versions: versions
        )
        _ = try await makeService().uninstall(app: group)
        XCTAssertTrue(fm.fileExists(atPath: v1.path))
        XCTAssertTrue(fm.fileExists(atPath: data.path), "A surviving version still needs its data")
    }

    func testBundleOnlyTarget_keepsSharedData() async throws {
        let v1 = try writeApp(at: home.appendingPathComponent("Applications/Demo.app"), id: "com.contoso.demo", version: "2.0")
        let v2 = try writeApp(at: home.appendingPathComponent("Applications/Old/Demo.app"), id: "com.contoso.demo")
        let data = try write("Library/Application Support/com.contoso.demo/save.dat").deletingLastPathComponent()
        let service = makeService()
        let scanned = try await service.deepScan(try await service.scan(appURL: v2), mode: .balanced)
        XCTAssertTrue(scanned.relatedFiles.contains { $0.url.lastPathComponent == "com.contoso.demo" })
        let report = try await service.uninstall(app: scanned.bundleOnlyTarget)
        XCTAssertNil(report)
        XCTAssertFalse(fm.fileExists(atPath: v2.path))
        XCTAssertTrue(fm.fileExists(atPath: v1.path))
        XCTAssertTrue(fm.fileExists(atPath: data.path))
    }

    func testRemoveLeftovers_reportsWhatStayed() async throws {
        let ok = try write("Library/Caches/com.contoso.gone/a.bin").deletingLastPathComponent()
        let stuck = try write("Library/Application Support/Locked/com.contoso.gone/a.bin").deletingLastPathComponent()
        let parent = stuck.deletingLastPathComponent()
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: parent.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent.path) }
        let items = [ok, stuck].map { LeftoverItem(url: $0, appName: "Gone", bundleID: nil, sizeBytes: 10, score: 1) }
        let result = try await makeService().removeLeftovers(items)
        XCTAssertEqual(result.removed.map(\.url.lastPathComponent), ["com.contoso.gone"])
        XCTAssertEqual(result.failed.count, 1)
        XCTAssertEqual(result.freedBytes, 10)
        XCTAssertTrue(fm.fileExists(atPath: stuck.path))
    }

    func testRemoveLeftovers_cancelledPasswordKeepsItemsInReport() async throws {
        let (urls, dirs) = try lockedPair()
        defer { for dir in dirs { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path) } }
        let service = UninstallerService(
            safetyManager: safety,
            trashManager: TrashManager(
                safetyManager: safety, trashDirectoryURL: trashDir,
                privilegedRunner: { _ in throw TrashError.adminCancelled }
            ),
            fileSystemContext: ctx
        )
        let items = urls.map { LeftoverItem(url: $0, appName: "Gone", bundleID: nil, sizeBytes: 10, score: 1) }
        let result = try await service.removeLeftovers(items)
        XCTAssertTrue(result.removed.isEmpty)
        XCTAssertEqual(result.failed.count, 2)
    }

    // MARK: - Large files

    func testReviewPolicy_onlyUserFoldersGetUserSelected() {
        func policy(_ relative: String, _ category: CleanupCategory = .largeFiles) -> DeletionPolicy {
            .forReviewItem(category: category, path: ctx.homePath + "/" + relative, home: ctx.homePath)
        }
        XCTAssertEqual(policy("Movies/trip.mov"), .userSelected)
        XCTAssertEqual(policy("Documents/work/dump.sql"), .userSelected)
        XCTAssertEqual(policy("Movies"), .cleanup)
        XCTAssertEqual(policy(".ssh/big.bin"), .cleanup)
        XCTAssertEqual(policy("Documents/../.ssh/big.bin"), .cleanup)
        XCTAssertEqual(policy("Movies/trip.mov", .aiModels), .cleanup)
    }

    // MARK: - Duplicates

    private func duplicateGroup(_ urls: [URL]) async throws -> DuplicateGroup {
        let groups = try await DuplicateFinderEngine().scan(directory: urls[0].deletingLastPathComponent(), minSizeBytes: 1)
        return try XCTUnwrap(groups.first)
    }

    private func makeDuplicateFolder() throws -> URL {
        let dir = fm.temporaryDirectory.appendingPathComponent("DataSafety-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    func testDuplicates_lastCopySurvivesSelectAll() async throws {
        let dir = try makeDuplicateFolder()
        let urls = ["a.bin", "b.bin"].map { dir.appendingPathComponent($0) }
        for url in urls { try Data(repeating: 7, count: 8192).write(to: url) }
        var group = try await duplicateGroup(urls)
        for i in group.items.indices { group.items[i].isSelected = true }
        let result = try await DuplicateFinderEngine().trashSelectedFiles(groups: [group], bypassTrash: true)
        XCTAssertEqual(result.removedCount, 1)
        XCTAssertEqual(result.keptIDs.count, 1)
        XCTAssertEqual(urls.filter { fm.fileExists(atPath: $0.path) }.count, 1)
    }

    func testDuplicates_changedFileIsNotDeleted() async throws {
        let dir = try makeDuplicateFolder()
        let urls = ["a.bin", "b.bin"].map { dir.appendingPathComponent($0) }
        for url in urls { try Data(repeating: 7, count: 8192).write(to: url) }
        let group = try await duplicateGroup(urls)
        let selected = try XCTUnwrap(group.items.first(where: \.isSelected))
        try Data(repeating: 9, count: 8192).write(to: selected.url)
        let result = try await DuplicateFinderEngine().trashSelectedFiles(groups: [group], bypassTrash: true)
        XCTAssertEqual(result.removedCount, 0)
        XCTAssertEqual(result.keptIDs, [selected.id])
        XCTAssertTrue(fm.fileExists(atPath: selected.url.path))
    }

    @MainActor
    func testDuplicates_filterLimitsSelectionTotals() {
        let items = ["alpha.bin", "beta.bin", "gamma.bin"].map {
            DuplicateFileItem(url: URL(fileURLWithPath: "/tmp/\($0)"), sizeBytes: 10, isSelected: $0 != "alpha.bin")
        }
        let viewModel = DuplicatesViewModel()
        viewModel.groups = [DuplicateGroup(fileSize: 10, hashValue: "h", items: items)]
        XCTAssertEqual(viewModel.totalSelectedCount, 2)
        viewModel.searchFilter = "beta"
        XCTAssertEqual(viewModel.totalSelectedCount, 1)
    }

    // MARK: - Processes

    func testMachTime_busyLoopMatchesWallClock() {
        var before = rusage_info_v4(), after = rusage_info_v4()
        func read(_ info: inout rusage_info_v4) {
            withUnsafeMutablePointer(to: &info) { pointer in
                pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    _ = proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0)
                }
            }
        }
        read(&before)
        let end = Date().addingTimeInterval(0.3)
        var sink = 0.0
        while Date() < end { sink += 1 }
        read(&after)
        let ticks = (after.ri_user_time + after.ri_system_time) - (before.ri_user_time + before.ri_system_time)
        XCTAssertGreaterThan(MachTime.nanoseconds(fromTicks: ticks), 100_000_000)
        XCTAssertGreaterThan(sink, 0)
    }

    func testLaunchdManagedProcesses() {
        let pids = AIProcessScanner.parseLaunchctlPIDs("PID\tStatus\tLabel\n501\t0\tcom.contoso.mcp\n-\t0\tcom.contoso.idle\n")
        XCTAssertEqual(pids, [501])
        XCTAssertTrue(AIProcessScanner.isManagedByLaunchd(pid: 501, ppid: 1, launchdPIDs: pids))
        XCTAssertFalse(AIProcessScanner.isManagedByLaunchd(pid: 777, ppid: 1, launchdPIDs: pids))
        XCTAssertTrue(AIProcessScanner.isManagedByLaunchd(pid: 777, ppid: 1, launchdPIDs: nil))
        XCTAssertFalse(AIProcessScanner.isManagedByLaunchd(pid: 501, ppid: 300, launchdPIDs: pids))
    }

    func testProcessLists_surviveRelaunch() throws {
        let suite = "DataSafety-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var policy = ProcessSafetyPolicy()
        policy.addToWhitelist("postgres")
        policy.addToBlacklist("Docker")
        policy.store(in: defaults)
        let restored = ProcessSafetyPolicy.stored(in: defaults)
        XCTAssertEqual(restored.whitelist, ["postgres"])
        XCTAssertEqual(restored.blacklist, ["Docker"])
    }

    func testSignature_ownMCPFolderAndFlagAreNotServers() {
        for argv in [["node", "/Users/me/mcp/train.js"], ["python3", "run.py", "--mcp-config", "a.json"]] {
            XCTAssertNil(ProcessSignatureRegistry.match(executableName: argv[0], argv: argv, ppid: 1))
        }
    }

    func testProcessList_cpuIsARate() async throws {
        let processes = try await ProcessInfoProvider().listAllProcesses()
        let limit = Double(ProcessInfo.processInfo.processorCount) * 100 + 50
        XCTAssertFalse(processes.isEmpty)
        XCTAssertTrue(processes.allSatisfy { $0.cpuPercent >= 0 && $0.cpuPercent <= limit })
    }

    // MARK: - Language

    func test_categoryLabels_resolveAfterLanguageSwitch() {
        LanguageManager.testingLock.lock()
        let previous = LanguageManager.shared.currentLanguage
        defer {
            LanguageManager.shared.setLanguage(previous)
            LanguageManager.testingLock.unlock()
        }

        for language in AppLanguage.allCases {
            LanguageManager.shared.setLanguage(language)
            let scanned = CleanupCategory.allCases.map { ($0, $0.localizedTitle) }
            LanguageManager.shared.setLanguage(language == .english ? .russian : .english)
            for (category, title) in scanned {
                XCTAssertEqual(
                    CleanupCategory.from(previewLabel: title), category,
                    "\(language.rawValue): \(title)"
                )
            }
        }
    }
}
