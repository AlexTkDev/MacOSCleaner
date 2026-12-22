// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import SwiftUI

struct DuplicatesIdleView: View {
    @Bindable var viewModel: DuplicatesViewModel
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
                    icon: "square.on.square",
                    title: "duplicate_idle_title".localized,
                    subtitle: "duplicate_idle_subtitle".localized,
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

                QuickLocationsGrid(locations: viewModel.makeQuickLocations()) { location in
                    viewModel.startScanIfAvailable(for: location.url)
                }
            }
            .padding(20)
        }
    }
}
