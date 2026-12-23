// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import SwiftUI
import AppKit
import QuickLook

public struct DuplicatesView: View {
    let settings: AppSettings
    @Bindable var viewModel: DuplicatesViewModel
    @Bindable var permissionsManager: PermissionsManager
    @State private var selectedGroupId: UUID?
    @State private var quickLookURL: URL?

    public init(
        settings: AppSettings,
        viewModel: DuplicatesViewModel = DuplicatesViewModel(),
        permissionsManager: PermissionsManager = PermissionsManager()
    ) {
        self.settings = settings
        self.viewModel = viewModel
        self.permissionsManager = permissionsManager
    }

    private var selectedGroup: DuplicateGroup? {
        if let selectedGroupId, let group = viewModel.filteredGroups.first(where: { $0.id == selectedGroupId }) {
            return group
        }
        return viewModel.filteredGroups.first
    }

    public var body: some View {
        Group {
            if viewModel.isIdle {
                DuplicatesIdleView(
                    viewModel: viewModel,
                    permissionsManager: permissionsManager
                )
            } else if viewModel.isScanning {
                scanningWorkspace
            } else if viewModel.groups.isEmpty {
                emptyResultWorkspace
            } else {
                resultsWorkspace
            }
        }
        .quickLookPreview($quickLookURL)
        .onAppear {
            permissionsManager.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissionsManager.refresh()
        }
        .alert("duplicate_trash_confirm_title".localized, isPresented: $viewModel.showConfirmationAlert) {
            Button("duplicate_trash_confirm_action".localized, role: .destructive) {
                viewModel.trashSelected(bypassTrash: settings.bypassTrashOnUninstall)
            }
            Button("cancel".localized, role: .cancel) {}
        } message: {
            Text(String(format: "duplicate_trash_confirm_message".localized, viewModel.totalSelectedCount, FileCleanupActor.formatBytes(viewModel.totalSelectedBytes)))
        }
    }

    private var scanningWorkspace: some View {
        VStack(spacing: 0) {
            fdaBannerIfNeeded(compact: true, resultsCopy: false)
            scanningProgressView
        }
    }

    private var emptyResultWorkspace: some View {
        VStack(spacing: 0) {
            headerControlsView(showsFilter: false, showsSmartSelect: false)
            fdaBannerIfNeeded(compact: true, resultsCopy: true)
            Divider()
            emptyResultView
        }
    }

    private var resultsWorkspace: some View {
        VStack(spacing: 0) {
            headerControlsView(showsFilter: true, showsSmartSelect: true)
            fdaBannerIfNeeded(compact: true, resultsCopy: true)
            Divider()

            HSplitView {
                duplicateGroupsMasterView
                    .frame(minWidth: 260, idealWidth: 300, maxWidth: 380)
                duplicateGroupDetailContainer
                    .frame(minWidth: 420, maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            DuplicateActionBar(
                selectedCount: viewModel.totalSelectedCount,
                reclaimableBytes: viewModel.totalSelectedBytes,
                selectedCloneCount: viewModel.selectedAPFSCloneCount,
                isTrashing: viewModel.isTrashing,
                onClear: { viewModel.clearSelection() },
                onMoveToTrash: { viewModel.showConfirmationAlert = true }
            )
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.space) {
            guard !isTextInputFocused else { return .ignored }
            toggleQuickLook()
            return .handled
        }
    }

    @ViewBuilder
    private func fdaBannerIfNeeded(compact: Bool, resultsCopy: Bool) -> some View {
        if !permissionsManager.hasFullDiskAccess {
            FullDiskAccessBanner(
                subtitle: resultsCopy
                    ? "duplicate_fda_skipped_results".localized
                    : "disk_analyzer_fda_skipped".localized,
                compact: compact
            ) {
                permissionsManager.openFullDiskAccessSettings()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private func headerControlsView(showsFilter: Bool, showsSmartSelect: Bool) -> some View {
        GlassEffectContainer {
            WorkspaceHeaderBar {
                Menu {
                    Button(action: { viewModel.startScanIfAvailable(for: DuplicatesViewModel.homeDirectoryURL) }) {
                        Label("duplicate_folder_home".localized, systemImage: "house")
                    }
                    Button(action: { viewModel.startScanIfAvailable(for: DuplicatesViewModel.downloadsDirectoryURL) }) {
                        Label("duplicate_folder_downloads".localized, systemImage: "arrow.down.circle")
                    }
                    Button(action: { viewModel.startScanIfAvailable(for: DuplicatesViewModel.picturesDirectoryURL) }) {
                        Label("duplicate_folder_pictures".localized, systemImage: "photo")
                    }
                    Button(action: { viewModel.startScanIfAvailable(for: DuplicatesViewModel.documentsDirectoryURL) }) {
                        Label("duplicate_folder_documents".localized, systemImage: "doc")
                    }
                    Divider()
                    Button(action: { viewModel.selectFolderAndScan(startingAt: viewModel.selectedFolderURL) }) {
                        Label("duplicate_folder_custom".localized, systemImage: "folder.badge.plus")
                    }
                    Button(action: { viewModel.resetToIdle() }) {
                        Label("duplicate_new_search".localized, systemImage: "arrow.uturn.backward")
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder")
                        Text(viewModel.selectedFolderURL.lastPathComponent)
                            .lineLimit(1)
                    }
                }
                .secondaryGlassButtonStyle()

                if showsFilter {
                    CompactSearchField(
                        placeholder: "duplicate_search_placeholder".localized,
                        text: $viewModel.searchFilter,
                        width: 220
                    )
                }

                Spacer()

                if showsSmartSelect {
                    Menu {
                        ForEach(SmartSelectStrategy.allCases) { strategy in
                            Button(action: { viewModel.applyStrategy(strategy) }) {
                                HStack {
                                    Text(strategy.localizedTitle)
                                    if viewModel.currentStrategy == strategy {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        Label("duplicate_smart_select".localized, systemImage: "wand.and.stars")
                    }
                    .secondaryGlassButtonStyle()
                }

                Button {
                    viewModel.startScan()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.clockwise")
                        Text("duplicate_rescan".localized)
                    }
                }
                .secondaryGlassButtonStyle()
            }
        }
    }

    private var scanningProgressView: some View {
        VStack(spacing: 16) {
            Spacer()
            LiquidGlassLoaderView(size: 56)
            Text(viewModel.statusMessage)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text(FolderScanURL.abbreviatedPath(viewModel.selectedFolderURL))
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 40)
            Button("cancel".localized) {
                viewModel.cancelScan()
            }
            .secondaryGlassButtonStyle()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyResultView: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 42))
                .foregroundStyle(.green)
            Text("duplicate_empty_title".localized)
                .font(.title3.weight(.semibold))
            Text(String(format: "duplicate_empty_scanned".localized, FolderScanURL.abbreviatedPath(viewModel.selectedFolderURL)))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("duplicate_choose_another".localized) {
                viewModel.selectFolderAndScan(startingAt: viewModel.selectedFolderURL)
            }
            .secondaryGlassButtonStyle()
            .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var duplicateGroupsMasterView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(DuplicateLocalizedCount.groupsHeader(viewModel.filteredGroups.count))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(FileCleanupActor.formatBytes(headerBytes))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            if viewModel.filteredGroups.isEmpty && viewModel.isFilterActive {
                VStack(spacing: 10) {
                    Spacer()
                    Text("duplicate_filter_empty_title".localized)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button("duplicate_clear_filter".localized) {
                        viewModel.searchFilter = ""
                    }
                    .secondaryGlassButtonStyle()
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.filteredGroups) { group in
                            DuplicateGroupRow(
                                group: group,
                                isSelected: selectedGroup?.id == group.id
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedGroupId = group.id
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                }
            }
        }
    }

    private var headerBytes: Int64 {
        let wasted = viewModel.filteredGroups.reduce(Int64(0)) { $0 + $1.potentialWastedBytes }
        if wasted > 0 { return wasted }
        return viewModel.filteredGroups.reduce(Int64(0)) { $0 + $1.fileSize }
    }

    @ViewBuilder
    private var duplicateGroupDetailContainer: some View {
        if let group = selectedGroup {
            VStack(alignment: .leading, spacing: 14) {
                DuplicatePreviewCard(
                    group: group,
                    onQuickLook: { url in quickLookURL = url },
                    onReveal: { url in
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                )

                HStack {
                    Text(String(format: "duplicate_copies_header".localized, Int64(group.items.count)))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(String(format: "duplicate_copies_selected".localized, Int64(group.items.filter(\.isSelected).count)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(group.items) { item in
                            DuplicateCopyRow(
                                group: group,
                                item: item,
                                onToggle: { viewModel.toggleItemSelection(groupId: group.id, itemId: item.id) },
                                onQuickLook: { quickLookURL = item.url },
                                onReveal: {
                                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                                }
                            )
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
            .padding(16)
        } else {
            VStack(spacing: 12) {
                Spacer()
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 36))
                    .foregroundStyle(.secondary.opacity(0.6))
                Text("duplicate_no_selection".localized)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var isTextInputFocused: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }

    private func toggleQuickLook() {
        let url = previewURL
        if quickLookURL == url {
            quickLookURL = nil
        } else {
            quickLookURL = url
        }
    }

    private var previewURL: URL? {
        guard let group = selectedGroup else { return nil }
        return group.items.first(where: { group.isOriginal($0) })?.url ?? group.items.first?.url
    }
}

private struct DuplicateGroupRow: View {
    let group: DuplicateGroup
    let isSelected: Bool
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            if let url = group.items.first?.url {
                DuplicateThumbnailView(url: url, size: 42, cornerRadius: 8)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(group.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(DuplicateLocalizedCount.copiesAndSize(group.items.count, size: FileCleanupActor.formatBytes(group.fileSize)))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                if group.potentialWastedBytes > 0 {
                    Text(String(format: "duplicate_reclaimable".localized, FileCleanupActor.formatBytes(group.potentialWastedBytes)))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.green)
                        .monospacedDigit()
                } else if group.items.contains(where: \.isAPFSClone) {
                    cloneBadge
                }
            }

            Spacer(minLength: 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(rowFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(rowStroke, lineWidth: 1)
        )
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private var cloneBadge: some View {
        Text("duplicate_badge_clone".localized)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.blue)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.blue.opacity(0.14)))
    }

    private var rowFill: Color {
        if isSelected {
            return Color.accentColor.opacity(0.16)
        }
        if isHovered {
            return Color.primary.opacity(0.06)
        }
        return Color.primary.opacity(0.03)
    }

    private var rowStroke: Color {
        isSelected ? Color.accentColor.opacity(0.7) : Color.primary.opacity(0.08)
    }
}

private struct DuplicatePreviewCard: View {
    let group: DuplicateGroup
    let onQuickLook: (URL) -> Void
    let onReveal: (URL) -> Void

    @State private var metadata: DuplicatePreviewMetadata?

    private var previewItem: DuplicateFileItem? {
        group.items.first(where: { group.isOriginal($0) }) ?? group.items.first
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            if let item = previewItem {
                DuplicateThumbnailView(url: item.url, size: 108, cornerRadius: 12)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onQuickLook(item.url)
                    }
                    .help("disk_analyzer_quick_look".localized)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(previewItem?.name ?? group.name)
                    .font(.title3.weight(.bold))
                    .lineLimit(1)

                Text(metadata?.displayLine ?? FileCleanupActor.formatBytes(group.fileSize))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                if group.potentialWastedBytes == 0, group.items.contains(where: \.isAPFSClone) {
                    Text(String(format: "duplicate_clone_shared_blocks".localized, FileCleanupActor.formatBytes(0)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                } else if group.potentialWastedBytes > 0 {
                    Text(String(format: "duplicate_reclaimable".localized, FileCleanupActor.formatBytes(group.potentialWastedBytes)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                HStack(spacing: 8) {
                    Button("disk_analyzer_quick_look".localized) {
                        if let url = previewItem?.url {
                            onQuickLook(url)
                        }
                    }
                    .secondaryGlassButtonStyle()

                    Button("duplicate_reveal_in_finder".localized) {
                        if let url = previewItem?.url {
                            onReveal(url)
                        }
                    }
                    .secondaryGlassButtonStyle()
                }
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
        )
        .task(id: previewItem?.url) {
            guard let item = previewItem else {
                metadata = nil
                return
            }
            let url = item.url
            let size = group.fileSize
            metadata = await BlockingIO.run(qos: .utility) { _ in
                DuplicateFileKind.loadMetadata(for: url, fileSize: size)
            }
        }
    }
}

private struct DuplicateCopyRow: View {
    let group: DuplicateGroup
    let item: DuplicateFileItem
    let onToggle: () -> Void
    let onQuickLook: () -> Void
    let onReveal: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { item.isSelected },
                set: { _ in onToggle() }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()

            Button(action: onQuickLook) {
                CachedFileIconView(path: item.path, size: 20, cornerRadius: 4) {
                    Image(systemName: DuplicateFileKind.isImage(item.url) ? "photo" : "doc")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    fileBadge(isOriginal: group.isOriginal(item))
                    if item.isAPFSClone {
                        storageBadge(
                            title: "duplicate_badge_clone".localized,
                            help: "duplicate_clone_help".localized,
                            color: .blue
                        )
                    }
                    if item.isHardlink {
                        storageBadge(
                            title: "duplicate_badge_hardlink".localized,
                            help: "duplicate_hardlink_help".localized,
                            color: .purple
                        )
                    }
                }

                Text(FileCleanupActor.shortPath(item.path))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            if let date = item.modificationDate {
                Text(DuplicateDateFormat.string(from: date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }

            Button(action: onReveal) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("duplicate_reveal_in_finder".localized)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(item.isSelected ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    item.isSelected ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.08),
                    lineWidth: 1
                )
        )
    }

    private func storageBadge(title: String, help: String, color: Color) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
            .overlay(Capsule().strokeBorder(color.opacity(0.28), lineWidth: 1))
            .help(help)
    }

    @ViewBuilder
    private func fileBadge(isOriginal: Bool) -> some View {
        Text(isOriginal ? "duplicate_badge_original".localized : "duplicate_badge_duplicate".localized)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(isOriginal ? Color.green : Color.orange)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill((isOriginal ? Color.green : Color.orange).opacity(0.14))
            )
            .overlay(
                Capsule()
                    .strokeBorder((isOriginal ? Color.green : Color.orange).opacity(0.28), lineWidth: 1)
            )
    }
}

private struct DuplicateActionBar: View {
    let selectedCount: Int
    let reclaimableBytes: Int64
    let selectedCloneCount: Int
    let isTrashing: Bool
    let onClear: () -> Void
    let onMoveToTrash: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(DuplicateLocalizedCount.filesSelected(selectedCount))
                    .font(.system(size: 13, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Button("duplicate_clear_selection".localized, action: onClear)
                .secondaryGlassButtonStyle()
                .disabled(selectedCount == 0)

            Spacer()

            Button(action: onMoveToTrash) {
                HStack(spacing: 6) {
                    Image(systemName: "trash")
                    Text("duplicate_move_to_trash".localized)
                }
            }
            .prominentGlassButtonStyle(tint: .red)
            .disabled(selectedCount == 0 || isTrashing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.72))
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private var subtitle: String {
        if selectedCount == 0 {
            return "duplicate_select_copies_hint".localized
        }
        if reclaimableBytes > 0 {
            return String(format: "duplicate_reclaimable".localized, FileCleanupActor.formatBytes(reclaimableBytes))
        }
        if selectedCloneCount == 1 {
            return String(format: "duplicate_reclaimable_clone_one".localized, FileCleanupActor.formatBytes(0))
        }
        if selectedCloneCount > 1 {
            return String(format: "duplicate_reclaimable_clone_other".localized, FileCleanupActor.formatBytes(0))
        }
        return String(format: "duplicate_reclaimable".localized, FileCleanupActor.formatBytes(reclaimableBytes))
    }
}

#Preview {
    DuplicatesView(settings: AppSettings())
}
