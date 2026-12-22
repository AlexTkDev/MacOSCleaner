import XCTest
@testable import MacOSCleaner

@MainActor
final class CleanupCoordinatorTests: XCTestCase {
    func testExecuteCleanup_deletesOnlySelectedIOSBackup() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let backupRoot = ctx.homeDirectory.appendingPathComponent("Library/Application Support/MobileSync/Backup", isDirectory: true)
        let keep = backupRoot.appendingPathComponent("KEEP-UDID", isDirectory: true)
        let drop = backupRoot.appendingPathComponent("DROP-UDID", isDirectory: true)
        try FileManager.default.createDirectory(at: keep, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: drop, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 2048).write(to: keep.appendingPathComponent("payload.bin"))
        try Data(repeating: 2, count: 2048).write(to: drop.appendingPathComponent("payload.bin"))

        let trashDirectory = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDirectory, withIntermediateDirectories: true)
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let trashManager = TrashManager(safetyManager: safety, trashDirectoryURL: trashDirectory)
        let engine = CleanupEngine(safetyManager: safety, fileSystemContext: ctx)
        let journal = TransactionJournal(journalURL: ctx.homeDirectory.appendingPathComponent("transactions.jsonl"))
        let settings = AppSettings()
        let itemManager = CleanupItemManager()
        let coordinator = CleanupCoordinator(
            engine: engine,
            journal: journal,
            settings: settings,
            trashManager: trashManager,
            itemManager: itemManager,
            trashDirectoryURL: trashDirectory
        )

        coordinator.startScan(options: CleanupOptions(targetCategories: [.iosBackups]))
        try await wait(coordinator, for: .preview)

        guard let parent = itemManager.items.first(where: { item in
            item.children.contains { $0.path?.contains("DROP-UDID") == true }
        }) else {
            XCTFail("Expected iOS Backups group")
            return
        }
        XCTAssertFalse(parent.isSelected)
        XCTAssertEqual(parent.children.count, 2)
        guard let dropChild = parent.children.first(where: { $0.path?.contains("DROP-UDID") == true }) else {
            XCTFail("Expected DROP-UDID child")
            return
        }
        itemManager.toggleSelection(for: dropChild.id)

        coordinator.executeCleanup(options: CleanupOptions(targetCategories: [.iosBackups]))
        try await wait(coordinator, for: .completed)

        XCTAssertTrue(FileManager.default.fileExists(atPath: keep.path), "Unselected backup must stay")
        XCTAssertFalse(FileManager.default.fileExists(atPath: drop.path), "Selected backup must be removed")
    }

    private func wait(_ coordinator: CleanupCoordinator, for state: CleanupState, timeout: TimeInterval = 10) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if coordinator.state == state { return }
            if case .failed = coordinator.state {
                XCTFail("Coordinator failed: \(coordinator.lastError ?? "nil")")
                return
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("Timed out waiting for \(state), current: \(coordinator.state)")
    }
}
