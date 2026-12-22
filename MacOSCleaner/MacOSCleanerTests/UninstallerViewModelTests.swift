import XCTest
@testable import MacOSCleaner

@MainActor
final class UninstallerViewModelTests: XCTestCase {
    func testFilterUnusedAndIntelAndSortOptions() {
        let now = Date()
        let recent = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/Applications/Recent.app"),
            name: "Recent",
            size: 300,
            lastUsed: now.addingTimeInterval(-10 * 24 * 60 * 60),
            isIntelOnly: false
        )
        let unused4m = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/Applications/Unused4.app"),
            name: "Unused4",
            size: 100,
            lastUsed: Calendar.current.date(byAdding: .month, value: -4, to: now),
            isIntelOnly: true
        )
        let unused8m = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/Applications/Unused8.app"),
            name: "Alpha",
            size: 200,
            lastUsed: Calendar.current.date(byAdding: .month, value: -8, to: now),
            isIntelOnly: false
        )
        let neverUsed = UninstallerService.AppInfo(
            url: URL(fileURLWithPath: "/Applications/Never.app"),
            name: "Never",
            size: 50,
            lastUsed: nil,
            isIntelOnly: false
        )
        let apps = [recent, unused4m, unused8m, neverUsed]

        let unused3 = UninstallerViewModel.filtered(apps, by: .unused(months: 3), now: now)
        XCTAssertEqual(Set(unused3.map(\.name)), ["Unused4", "Alpha", "Never"])

        let unused6 = UninstallerViewModel.filtered(apps, by: .unused(months: 6), now: now)
        XCTAssertEqual(Set(unused6.map(\.name)), ["Alpha", "Never"])

        let unused12 = UninstallerViewModel.filtered(apps, by: .unused(months: 12), now: now)
        XCTAssertEqual(Set(unused12.map(\.name)), ["Never"])

        let intel = UninstallerViewModel.filtered(apps, by: .intelOnly, now: now)
        XCTAssertEqual(intel.map(\.name), ["Unused4"])

        XCTAssertEqual(UninstallerViewModel.sorted(apps, by: .sizeDescending).map(\.name), ["Recent", "Alpha", "Unused4", "Never"])
        XCTAssertEqual(UninstallerViewModel.sorted(apps, by: .nameAscending).map(\.name), ["Alpha", "Never", "Recent", "Unused4"])
        XCTAssertEqual(UninstallerViewModel.sorted(apps, by: .lastUsedOldest).first?.name, "Never")
    }
}
