import SwiftUI

struct DiskAnalyzerIdleView: View {
    @Bindable var viewModel: DiskAnalyzerViewModel
    @Bindable var permissionsManager: PermissionsManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !permissionsManager.hasFullDiskAccess {
                    FullDiskAccessBanner {
                        permissionsManager.openFullDiskAccessSettings()
                    }
                    .padding(.bottom, 16)
                }

                FolderDropZoneCard(
                    icon: "internaldrive",
                    title: "disk_analyzer_idle_title".localized,
                    subtitle: "disk_analyzer_idle_subtitle".localized,
                    chooseTitle: "duplicate_folder_custom".localized,
                    onChooseFolder: { viewModel.selectFolderAndScan() },
                    onDropURLs: { viewModel.handleDroppedURLs($0) }
                )

                if let error = viewModel.locationErrorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding(.top, 10)
                }

                Text("disk_analyzer_quick_locations".localized)
                    .font(.headline)
                    .padding(.top, 22)
                    .padding(.bottom, 12)

                QuickLocationsGrid(locations: viewModel.makeQuickLocations().map(\.asQuickLocation)) { location in
                    viewModel.startScanIfAvailable(for: location.url)
                }
            }
            .padding(20)
        }
        .task {
            await viewModel.refreshVolumeSummary()
        }
    }
}

private extension DiskAnalyzerQuickLocation {
    var asQuickLocation: QuickLocation {
        let badge: QuickLocation.Badge
        switch kind {
        case .volume: badge = .volume
        case .home: badge = .home
        case .downloads: badge = .downloads
        case .applications: badge = .applications
        }
        return QuickLocation(badge: badge, title: title, subtitle: subtitle, url: url)
    }
}
