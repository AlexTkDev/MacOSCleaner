import XCTest
@testable import MacOSCleaner

@MainActor
final class DashboardViewModelTests: XCTestCase {
    var viewModel: DashboardViewModel!
    var journal: TransactionJournal!
    var tempDir: URL!
    
    override func setUp() async throws {
        try await super.setUp()
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let journalURL = tempDir.appendingPathComponent("test.jsonl")
        journal = TransactionJournal(journalURL: journalURL)
        viewModel = DashboardViewModel(journal: journal)
    }
    
    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: tempDir)
        viewModel = nil
        journal = nil
        try await super.tearDown()
    }
    
    func testInitialState() {
        XCTAssertEqual(viewModel.totalFreedBytes, 0)
        XCTAssertEqual(viewModel.cleanupCount, 0)
        XCTAssertTrue(viewModel.recentTransactions.isEmpty)
    }
    
    func testFetchHistory() async throws {
        // Given
        let record = OperationRecord(id: UUID(), itemPath: "/tmp/test", status: "success", bytesFreed: 1024)
        let transaction = CleanupTransaction(id: UUID(), timestamp: Date(), operations: [record])
        try await journal.log(transaction: transaction)
        
        // When
        await viewModel.refresh()
        
        // Then
        XCTAssertEqual(viewModel.cleanupCount, 1)
        XCTAssertEqual(viewModel.totalFreedBytes, 1024)
        XCTAssertEqual(viewModel.recentTransactions.count, 1)
        XCTAssertEqual(viewModel.recentTransactions.first?.id, transaction.id)
    }
    
    func testDiskUsage() async {
        await viewModel.refresh()
        XCTAssertGreaterThan(viewModel.totalDiskSpace, 0)
        XCTAssertGreaterThan(viewModel.freeDiskSpace, 0)
        XCTAssertGreaterThanOrEqual(viewModel.availableDiskSpace, viewModel.freeDiskSpace)
        XCTAssertEqual(viewModel.purgeableDiskSpace, max(0, viewModel.availableDiskSpace - viewModel.freeDiskSpace))
        XCTAssertGreaterThanOrEqual(viewModel.usedDiskSpace, 0)
        XCTAssertFalse(viewModel.volumeName.isEmpty)
        XCTAssertFalse(viewModel.volumeSubtitle.isEmpty)
        XCTAssertTrue(viewModel.volumeSubtitle.contains(viewModel.volumeName))
    }

    func testDiskMetrics_availableFreePurgeableAndNegativeDeltaGuard() {
        let metrics = DiskSpaceMetrics.make(total: 500, availableCapacity: 80, importantUsage: 120)
        XCTAssertEqual(metrics.available, 120)
        XCTAssertEqual(metrics.free, 80)
        XCTAssertEqual(metrics.purgeable, 40)

        let inverted = DiskSpaceMetrics.make(total: 500, availableCapacity: 90, importantUsage: 40)
        XCTAssertEqual(inverted.purgeable, 0)

        let missingImportant = DiskSpaceMetrics.make(total: 500, availableCapacity: 70, importantUsage: nil)
        XCTAssertEqual(missingImportant.available, 70)
        XCTAssertEqual(missingImportant.purgeable, 0)
    }

    func testDiskPercent_guardsZeroTotalAndMatchesUsedShare() {
        XCTAssertEqual(DiskSpaceMetrics.percent(of: 312, total: 0), 0)
        XCTAssertEqual(DiskSpaceMetrics.percent(of: 312, total: 494), (312.0 / 494.0) * 100, accuracy: 0.0001)
        XCTAssertEqual(DiskSpaceMetrics.percent(of: -10, total: 100), 0)
    }

    func testVolumeSubtitle_joinsNameTotalAndFormat() {
        let info = DiskVolumeInfo(name: "Macintosh HD", formatDescription: "APFS")
        let subtitle = info.subtitle(totalBytes: 1_000_000_000)
        XCTAssertTrue(subtitle.hasPrefix("Macintosh HD · "))
        XCTAssertTrue(subtitle.hasSuffix(" · APFS"))

        let unnamed = DiskVolumeInfo(name: "", formatDescription: "APFS")
        XCTAssertEqual(unnamed.subtitle(totalBytes: 0), "APFS")
    }
    
    func testDiskCategoriesData() async {
        await viewModel.refresh()
        XCTAssertFalse(viewModel.isCategoriesLoading)
        XCTAssertEqual(viewModel.diskCategories.count, 6)
        
        let labels = Set(viewModel.diskCategories.map { $0.label })
        XCTAssertTrue(labels.contains("dashboard_radar_caches".localized))
        XCTAssertTrue(labels.contains("dashboard_radar_logs".localized))
        XCTAssertTrue(labels.contains("dashboard_radar_dev".localized))
        XCTAssertTrue(labels.contains("dashboard_radar_apps".localized))
        XCTAssertTrue(labels.contains("dashboard_radar_media".localized))
        XCTAssertTrue(labels.contains("dashboard_radar_other".localized))
    }

    func testCalculatePathSizeOffMain() async throws {
        let testDir = tempDir.appendingPathComponent("size_test_dir")
        try FileManager.default.createDirectory(at: testDir, withIntermediateDirectories: true)
        let file1 = testDir.appendingPathComponent("file1.dat")
        let file2 = testDir.appendingPathComponent("file2.dat")
        let data1 = Data(repeating: 0x41, count: 500)
        let data2 = Data(repeating: 0x42, count: 700)
        try data1.write(to: file1)
        try data2.write(to: file2)

        let dirSize = await DashboardViewModel.calculatePathSize(testDir.path)
        XCTAssertEqual(dirSize, 1200)

        let singleFileSize = await DashboardViewModel.calculatePathSize(file1.path)
        XCTAssertEqual(singleFileSize, 500)

        let nonexistentSize = await DashboardViewModel.calculatePathSize(testDir.appendingPathComponent("missing").path)
        XCTAssertEqual(nonexistentSize, 0)
    }

    func testRefresh_updatesCategoriesProgressivelyAndMarksComplete() async {
        await viewModel.refresh()

        XCTAssertFalse(viewModel.isCategoriesLoading)
        XCTAssertEqual(viewModel.completedCategoriesCount, viewModel.totalScanCategoriesCount)
        XCTAssertFalse(viewModel.diskCategories.isEmpty)
        XCTAssertTrue(viewModel.diskCategories.allSatisfy { !$0.isScanning })

        let ids = viewModel.diskCategories.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        let allowedIDs: Set<String> = ["caches", "logs", "dev", "apps", "media", "other"]
        XCTAssertTrue(Set(ids).isSubset(of: allowedIDs))
    }
}
