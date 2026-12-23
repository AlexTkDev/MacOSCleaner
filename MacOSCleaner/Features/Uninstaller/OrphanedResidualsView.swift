import SwiftUI
import AppKit
import OSLog

private extension Logger {
    static let orphanView = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "OrphanedResidualsView")
}

private enum LeftoverSortMode: String, CaseIterable, Identifiable {
    case confidence
    case size

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .confidence: return "uninstaller_sort_confidence".localized
        case .size: return "uninstaller_sort_size".localized
        }
    }
}

public struct OrphanedResidualsView: View {
    @Bindable var viewModel: UninstallerViewModel
    let settings: AppSettings

    @State private var showingConfirmation = false
    @State private var sortMode: LeftoverSortMode = .confidence
    @State private var contentWidth: CGFloat = 900

    public init(viewModel: UninstallerViewModel, settings: AppSettings) {
        self.viewModel = viewModel
        self.settings = settings
    }

    private var filteredItems: [OrphanItem] {
        viewModel.orphanItems.filter { item in
            let matchesSearch = viewModel.orphanSearchText.isEmpty
                || item.name.localizedCaseInsensitiveContains(viewModel.orphanSearchText)
                || (item.bundleID?.localizedCaseInsensitiveContains(viewModel.orphanSearchText) ?? false)
                || item.url.path.localizedCaseInsensitiveContains(viewModel.orphanSearchText)

            let matchesTier: Bool
            if let filterTier = viewModel.orphanFilterTier {
                matchesTier = item.confidence == filterTier
            } else {
                matchesTier = true
            }

            return matchesSearch && matchesTier
        }
    }

    private var selectedItems: [OrphanItem] {
        viewModel.orphanItems.filter(\.isSelected)
    }

    private var groupedItems: [OrphanGroup] {
        let groups = OrphanGroup.grouping(filteredItems)
        switch sortMode {
        case .size:
            return groups.sorted { $0.totalSizeBytes > $1.totalSizeBytes }
        case .confidence:
            return groups.sorted { lhs, rhs in
                if lhs.maxConfidence != rhs.maxConfidence {
                    return lhs.maxConfidence > rhs.maxConfidence
                }
                return lhs.totalSizeBytes > rhs.totalSizeBytes
            }
        }
    }

    private var selectedSizeBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.sizeBytes }
    }

    public var body: some View {
        VStack(spacing: 0) {
            if viewModel.isLoadingOrphans {
                scanningStateView
            } else if !viewModel.hasScannedOrphans {
                idleStateView
            } else if viewModel.orphanItems.isEmpty {
                emptyStateView
            } else {
                resultsView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confirmationDialog(
            settings.bypassTrashOnUninstall
                ? "uninstaller_confirm_perm_delete".localized
                : "uninstaller_confirm_trash_leftovers_title".localized,
            isPresented: $showingConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                settings.bypassTrashOnUninstall
                    ? "uninstaller_delete_permanently".localized
                    : "uninstaller_move_trash".localized,
                role: .destructive
            ) {
                viewModel.cleanSelectedOrphans(selectedItems, settings: settings)
            }
            Button("cancel".localized, role: .cancel) { }
        } message: {
            Text(String(
                format: "uninstaller_confirm_trash_leftovers_message".localized,
                Int64(selectedItems.count),
                ByteCountFormatter.localizedString(fromByteCount: selectedSizeBytes, countStyle: .file)
            ))
        }
        .alert("error".localized, isPresented: $viewModel.showingOrphanErrorAlert) {
            Button("ok".localized, role: .cancel) { }
        } message: {
            if let errorMessage = viewModel.orphanErrorMessage {
                Text(errorMessage)
            }
        }
    }

    private var idleStateView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                leftoversHeroCard(
                    icon: "shippingbox.and.arrow.backward",
                    iconColor: .accentColor,
                    title: "uninstaller_leftovers_hero_title".localized,
                    subtitle: "uninstaller_leftovers_hero_subtitle".localized,
                    buttonTitle: "uninstaller_start_leftover_scan".localized,
                    buttonIcon: "magnifyingglass",
                    prominent: true,
                    showsButton: false
                )

                Text("uninstaller_confidence_levels".localized)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: confidenceColumns, spacing: 12) {
                    confidenceLegendCard(
                        tier: .guaranteed,
                        subtitle: "uninstaller_confidence_guaranteed_sub".localized
                    )
                    confidenceLegendCard(
                        tier: .veryLikely,
                        subtitle: "uninstaller_confidence_likely_sub".localized
                    )
                    confidenceLegendCard(
                        tier: .possible,
                        subtitle: "uninstaller_confidence_possible_sub".localized
                    )
                }

                HStack {
                    Spacer()
                    Button {
                        viewModel.startOrphanScan()
                    } label: {
                        Label("uninstaller_start_leftover_scan".localized, systemImage: "magnifyingglass")
                            .heroActionButtonLabel()
                    }
                    .heroProminentButtonStyle(tint: .accentColor)
                    Spacer()
                }
                .padding(.top, 4)
            }
            .padding(22)
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: LeftoverIdleWidthKey.self, value: proxy.size.width)
                }
            )
        }
        .onPreferenceChange(LeftoverIdleWidthKey.self) { contentWidth = $0 }
    }

    private var scanningStateView: some View {
        VStack {
            Spacer()
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                Text("uninstaller_scanning_leftovers".localized)
                    .font(.headline)
                Text(viewModel.orphanScanProgressMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
            .frame(maxWidth: 460)
            .glassCard(cornerRadius: 14)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyStateView: some View {
        VStack {
            Spacer()
            leftoversHeroCard(
                icon: "checkmark.circle.fill",
                iconColor: .green,
                title: "uninstaller_no_leftovers_title".localized,
                subtitle: "uninstaller_no_leftovers_subtitle".localized,
                buttonTitle: "uninstaller_rescan".localized,
                buttonIcon: "arrow.clockwise",
                prominent: false
            )
            .padding(22)
            Spacer()
        }
    }

    private var resultsView: some View {
        VStack(spacing: 0) {
            resultsToolbar
            Divider()
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(groupedItems) { group in
                        leftoverGroupCard(group)
                    }
                }
                .padding(16)
            }
            leftoversStickyBar
        }
    }

    private var resultsToolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                CompactSearchField(
                    placeholder: "uninstaller_leftovers_search".localized,
                    text: $viewModel.orphanSearchText,
                    width: nil
                )
                .frame(minWidth: 220, maxWidth: 460)

                Spacer(minLength: 8)

                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        Menu {
                            ForEach(LeftoverSortMode.allCases) { mode in
                                Button(mode.localizedTitle) { sortMode = mode }
                            }
                        } label: {
                            Label(sortMode.localizedTitle, systemImage: "arrow.up.arrow.down")
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .secondaryGlassButtonStyle()
                        .fixedSize(horizontal: true, vertical: false)

                        Button {
                            viewModel.startOrphanScan()
                        } label: {
                            Label("uninstaller_rescan".localized, systemImage: "arrow.clockwise")
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .secondaryGlassButtonStyle()
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    leftoverFilterChip(title: "\("uninstaller_filter_all".localized) (\(viewModel.orphanItems.count))", tier: nil, count: viewModel.orphanItems.count)
                    leftoverFilterChip(title: "\(ConfidenceTier.guaranteed.displayKey.localized) (\(tierCount(.guaranteed)))", tier: .guaranteed, count: tierCount(.guaranteed))
                    leftoverFilterChip(title: "\(ConfidenceTier.veryLikely.displayKey.localized) (\(tierCount(.veryLikely)))", tier: .veryLikely, count: tierCount(.veryLikely))
                    leftoverFilterChip(title: "\(ConfidenceTier.possible.displayKey.localized) (\(tierCount(.possible)))", tier: .possible, count: tierCount(.possible))
                }
                .padding(.vertical, 1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var leftoversStickyBar: some View {
        UninstallerStickyBar {
            HStack(spacing: 12) {
                Button(action: toggleSelectAll) {
                    Text(allTargetItemsSelected ? "deselect_all".localized : "select_all".localized)
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedSummary)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                    Text(foundSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } trailing: {
            Button {
                showingConfirmation = true
            } label: {
                Label(
                    settings.bypassTrashOnUninstall
                        ? "uninstaller_delete_permanently".localized
                        : "uninstaller_move_trash".localized,
                    systemImage: "trash"
                )
            }
            .rowButtonStyle(prominent: true, tint: .red)
            .disabled(selectedItems.isEmpty || viewModel.isCleaningOrphans)
        }
    }

    private var selectedSummary: String {
        if selectedItems.isEmpty {
            return "uninstaller_items_selected_none".localized
        }
        return "\(UninstallerLocalizedCount.itemsSelected(selectedItems.count)) · \(selectedSizeBytes.formattedByteCount())"
    }

    private var foundSummary: String {
        var text = String(format: "uninstaller_leftovers_found_count".localized, Int64(viewModel.orphanItems.count))
        if settings.bypassTrashOnUninstall {
            text += " · " + "uninstaller_bypasses_trash".localized
        }
        return text
    }

    private func leftoverGroupCard(_ group: OrphanGroup) -> some View {
        let isExpanded = viewModel.expandedOrphanGroupIDs.contains(group.id)
        let selectedCount = group.items.filter(\.isSelected).count
        let triState = TriStateCheckboxValue.from(selected: selectedCount, total: group.items.count)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                TriStateCheckbox(value: triState) {
                    setGroupSelection(group, selected: selectedCount != group.items.count)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(tierColor(group.maxConfidence).opacity(0.18))
                        .frame(width: 34, height: 34)
                    Image(systemName: "shippingbox")
                        .foregroundStyle(tierColor(group.maxConfidence))
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(group.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if let bid = group.bundleID, bid.lowercased() != group.title.lowercased() {
                            Text(bid)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.secondary.opacity(0.12)))
                        }
                        ConfidenceBadgeView(tier: group.maxConfidence)
                    }
                    Text(UninstallerLocalizedCount.items(group.items.count))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(group.totalSizeBytes.formattedByteCount())
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()

                Button {
                    if isExpanded {
                        viewModel.expandedOrphanGroupIDs.remove(group.id)
                    } else {
                        viewModel.expandedOrphanGroupIDs.insert(group.id)
                    }
                } label: {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.forward")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(12)

            if isExpanded {
                Divider()
                ForEach(group.items) { item in
                    leftoverFileRow(item, groupTier: group.maxConfidence)
                    if item.id != group.items.last?.id {
                        Divider().padding(.leading, 36)
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selectedCount > 0 ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(selectedCount > 0 ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.10), lineWidth: 1)
        )
    }

    private func leftoverFileRow(_ item: OrphanItem, groupTier: ConfidenceTier) -> some View {
        let index = viewModel.orphanItems.firstIndex(where: { $0.id == item.id })
        return HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { item.isSelected },
                set: { val in
                    if let idx = index {
                        viewModel.orphanItems[idx].isSelected = val
                    }
                }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()

            Image(systemName: iconForCategory(item.category))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.subheadline)
                        .lineLimit(1)
                    if item.confidence != groupTier {
                        ConfidenceBadgeView(tier: item.confidence)
                    }
                    if let reason = item.reviewReason {
                        LeftoverReviewBadge(reason: reason)
                    }
                }
                Text(NormalizedPath.displayString(item.url))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("uninstaller_reveal_in_finder".localized)

            Text(item.sizeBytes.formattedByteCount())
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .padding(.leading, 18)
    }

    private func leftoversHeroCard(
        icon: String,
        iconColor: Color,
        title: String,
        subtitle: String,
        buttonTitle: String,
        buttonIcon: String,
        prominent: Bool,
        showsButton: Bool = true
    ) -> some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(iconColor)
                    .frame(width: 60, height: 60)
                    .shadow(color: iconColor.opacity(0.45), radius: 12, x: 0, y: 4)
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(title)
                .font(.title2.weight(.bold))
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
            if showsButton {
                Button {
                    viewModel.startOrphanScan()
                } label: {
                    Label(buttonTitle, systemImage: buttonIcon)
                        .heroActionButtonLabel()
                }
                .modifier(LeftoverHeroButtonStyle(prominent: prominent))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color(NSColor.controlBackgroundColor).opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.secondary.opacity(0.28), lineWidth: 1)
        )
    }

    private func confidenceLegendCard(tier: ConfidenceTier, subtitle: String) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tierColor(tier))
                    .frame(width: 34, height: 34)
                Image(systemName: tier == .possible ? "questionmark.circle.fill" : "checkmark.shield.fill")
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(tier.displayKey.localized)
                    .font(.body.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .glassCard(cornerRadius: 12)
    }

    private func leftoverFilterChip(title: String, tier: ConfidenceTier?, count: Int) -> some View {
        let selected = viewModel.orphanFilterTier == tier
        return Button {
            viewModel.orphanFilterTier = tier
        } label: {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .medium))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(selected ? Color.accentColor : Color.secondary.opacity(0.12)))
                .foregroundStyle(selected ? Color.white : Color.primary)
                .opacity(count == 0 && tier != nil ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .disabled(count == 0 && tier != nil)
    }

    private func tierCount(_ tier: ConfidenceTier) -> Int {
        viewModel.orphanItems.filter { $0.confidence == tier }.count
    }

    private func tierColor(_ tier: ConfidenceTier) -> Color {
        switch tier {
        case .guaranteed: return .green
        case .veryLikely: return .blue
        case .possible: return .orange
        case .ignore: return .gray
        }
    }

    private var confidenceColumns: [GridItem] {
        if contentWidth < 720 {
            return [GridItem(.flexible(), spacing: 12)]
        }
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)
    }

    private var selectableAllItems: [OrphanItem] {
        let visible = filteredItems
        if viewModel.orphanFilterTier == nil {
            return visible.filter { $0.confidence >= .veryLikely && $0.reviewReason == nil }
        }
        return visible.filter { $0.reviewReason == nil }
    }

    private var allTargetItemsSelected: Bool {
        let targets = selectableAllItems
        return !targets.isEmpty && targets.allSatisfy(\.isSelected)
    }

    private func toggleSelectAll() {
        let visibleIDs = Set(filteredItems.map(\.id))
        if allTargetItemsSelected {
            for i in viewModel.orphanItems.indices where visibleIDs.contains(viewModel.orphanItems[i].id) {
                viewModel.orphanItems[i].isSelected = false
            }
            return
        }
        let targetIDs = Set(selectableAllItems.map(\.id))
        for i in viewModel.orphanItems.indices where targetIDs.contains(viewModel.orphanItems[i].id) {
            viewModel.orphanItems[i].isSelected = true
        }
    }

    private func setGroupSelection(_ group: OrphanGroup, selected: Bool) {
        // A group checkbox must not silently pick up saves or licenses; those are ticked one by one.
        let bulk = group.items.filter { !selected || $0.reviewReason == nil }
        let ids = Set((bulk.isEmpty ? group.items : bulk).map(\.id))
        for i in viewModel.orphanItems.indices where ids.contains(viewModel.orphanItems[i].id) {
            viewModel.orphanItems[i].isSelected = selected
        }
    }

    private func iconForCategory(_ category: String) -> String {
        switch category {
        case "Preferences": return "gearshape.fill"
        case "Application Support": return "folder.fill"
        case "Caches": return "archivebox.fill"
        case "Containers": return "shippingbox.fill"
        case "Logs": return "doc.text.fill"
        case "Launch Agents", "LaunchAgents": return "bolt.horizontal.fill"
        case "Developer": return "wrench.and.screwdriver.fill"
        default: return "doc.fill"
        }
    }
}

private struct LeftoverHeroButtonStyle: ViewModifier {
    let prominent: Bool

    func body(content: Content) -> some View {
        if prominent {
            content.heroProminentButtonStyle(tint: .accentColor)
        } else {
            content.heroSecondaryButtonStyle()
        }
    }
}

private struct LeftoverIdleWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 900
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
