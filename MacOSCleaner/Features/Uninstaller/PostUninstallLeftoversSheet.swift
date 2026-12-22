import SwiftUI
import AppKit

public struct PostUninstallLeftoversSheet: View {
    @Binding var report: VerificationReport?
    let onClean: ([LeftoverItem]) -> Void
    let onDismiss: () -> Void
    var onOpenAppManagement: (() -> Void)? = nil
    var onOpenFullDiskAccess: (() -> Void)? = nil

    @State private var items: [LeftoverItem] = []
    @State private var expandedItemIDs: Set<UUID> = []

    public init(
        report: Binding<VerificationReport?>,
        onClean: @escaping ([LeftoverItem]) -> Void,
        onDismiss: @escaping () -> Void,
        onOpenAppManagement: (() -> Void)? = nil,
        onOpenFullDiskAccess: (() -> Void)? = nil
    ) {
        self._report = report
        self.onClean = onClean
        self.onDismiss = onDismiss
        self.onOpenAppManagement = onOpenAppManagement
        self.onOpenFullDiskAccess = onOpenFullDiskAccess
    }

    private var showsPermissionHelp: Bool {
        report?.failedDeletions.contains(where: \.needsPermissionHelp) == true
    }

    private var selectedCount: Int {
        items.filter(\.isSelected).count
    }

    private var selectedSizeBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(.orange)

                VStack(alignment: .leading, spacing: 4) {
                    Text("uninstaller_post_leftovers_title".localized)
                        .font(.headline)
                        .fontWeight(.bold)

                    if let rep = report {
                        Text(String(format: "uninstaller_post_leftovers_subtitle".localized, rep.appName))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        if rep.checkedCandidateCount > 0 {
                            Text("uninstaller_post_checked_summary".localizedWithArgs(Int64(rep.checkedCandidateCount), Int64(rep.count)))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Spacer()

                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
            }
            .padding(20)

            Divider()

            // Leftover list
            ScrollView {
                VStack(spacing: 8) {
                    if let failed = report?.failedDeletions, !failed.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("uninstaller_post_failed_deletions_title".localized, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.orange)
                            ForEach(failed) { entry in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.url.lastPathComponent)
                                        .font(.caption.weight(.medium))
                                    Text(entry.reason)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if showsPermissionHelp {
                                Text("uninstaller_permission_hint".localized)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 8) {
                                    if let onOpenAppManagement {
                                        Button("uninstaller_open_app_management".localized, action: onOpenAppManagement)
                                            .buttonStyle(.plain)
                                            .foregroundColor(.accentColor)
                                    }
                                    if let onOpenFullDiskAccess {
                                        Button("uninstaller_open_full_disk_access".localized, action: onOpenFullDiskAccess)
                                            .buttonStyle(.plain)
                                            .foregroundColor(.accentColor)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.orange.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
                        )
                    }

                    ForEach($items) { $item in
                        leftoverRow(for: $item)
                    }
                }
                .padding(16)
            }
            .frame(maxHeight: 360)

            Divider()

            UninstallerStickyBar {
                Button(action: toggleSelectAll) {
                    Text(bulkSelectionIsComplete ? "deselect_all".localized : "select_all".localized)
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundColor(.accentColor)
            } trailing: {
                HStack(spacing: 10) {
                    Text(selectedSizeBytes.formattedByteCount())
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(.secondary)
                        .monospacedDigit()

                    Button("close".localized, action: onDismiss)
                        .glassButtonStyle()

                    Button(action: {
                        let selected = items.filter(\.isSelected)
                        onClean(selected)
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "trash")
                            Text("uninstaller_clean_selected".localized)
                        }
                    }
                    .rowButtonStyle(prominent: true, tint: .red)
                    .disabled(selectedCount == 0)
                }
            }
        }
        .frame(minWidth: 540, maxWidth: 640)
        .onAppear { reloadItems() }
        .onChange(of: report?.items) { _, _ in reloadItems() }
    }

    private func reloadItems() {
        guard let report else { return }
        items = report.items
    }

    /// Bulk selection never includes items that need an explicit decision.
    private var bulkSelectionIsComplete: Bool {
        let bulk = items.filter { $0.reviewReason == nil }
        return bulk.isEmpty ? selectedCount > 0 : bulk.allSatisfy(\.isSelected)
    }

    private func toggleSelectAll() {
        let select = !bulkSelectionIsComplete
        for i in items.indices {
            items[i].isSelected = select && items[i].reviewReason == nil
        }
    }

    @ViewBuilder
    private func leftoverRow(for itemBinding: Binding<LeftoverItem>) -> some View {
        let item = itemBinding.wrappedValue
        let isExpanded = expandedItemIDs.contains(item.id)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Toggle("", isOn: itemBinding.isSelected)
                    .toggleStyle(.checkbox)

                Image(systemName: iconForURL(item.url))
                    .foregroundColor(.secondary)
                    .font(.subheadline)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.url.lastPathComponent)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .lineLimit(1)

                        ConfidenceBadgeView(tier: item.confidence)
                        if let reason = item.reviewReason {
                            LeftoverReviewBadge(reason: reason)
                        }
                    }

                    Text(NormalizedPath.displayString(item.url))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                Text(ByteCountFormatter.localizedString(fromByteCount: item.sizeBytes, countStyle: .file))
                    .font(.caption)
                    .foregroundColor(.secondary)

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                } label: {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help("uninstaller_reveal_in_finder".localized)

                if !item.rawEvidence.isEmpty || !item.evidence.isEmpty {
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            if isExpanded {
                                expandedItemIDs.remove(item.id)
                            } else {
                                expandedItemIDs.insert(item.id)
                            }
                        }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.up.circle.fill" : "info.circle")
                            .foregroundColor(isExpanded ? .accentColor : .secondary)
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .help("uninstaller_evidence_why_flagged".localized)
                }
            }

            if isExpanded {
                EvidenceCardView(
                    appName: item.appName,
                    bundleID: item.bundleID,
                    evidence: item.rawEvidence,
                    artifactEvidence: item.evidence,
                    score: item.score,
                    tier: item.confidence
                )
                .padding(.leading, 28)
                .padding(.top, 2)
            }
        }
        .padding(10)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.4))
        .cornerRadius(8)
    }

    private func iconForURL(_ url: URL) -> String {
        let path = url.path
        if path.contains("/Preferences/") { return "gearshape.fill" }
        if path.contains("/Application Support/") { return "folder.fill" }
        if path.contains("/Caches/") { return "archivebox.fill" }
        if path.contains("/Containers/") || path.contains("/Group Containers/") { return "shippingbox.fill" }
        if path.contains("/LaunchAgents/") || path.contains("/LaunchDaemons/") { return "bolt.horizontal.fill" }
        if path.contains("/Logs/") { return "doc.text.fill" }
        return "doc.fill"
    }
}

struct LeftoverReviewBadge: View {
    let reason: LeftoverReviewReason

    var body: some View {
        Label(reason.localizedTitle, systemImage: "hand.raised.fill")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.orange)
            .lineLimit(1)
            .help("leftover_review_help".localized)
    }
}

public struct ConfidenceBadgeView: View {
    let tier: ConfidenceTier

    public init(tier: ConfidenceTier) {
        self.tier = tier
    }

    private var color: Color {
        switch tier {
        case .guaranteed: return .green
        case .veryLikely: return .blue
        case .possible: return .orange
        case .ignore: return .gray
        }
    }

    private var icon: String {
        switch tier {
        case .guaranteed: return "checkmark.shield.fill"
        case .veryLikely: return "shield.fill"
        case .possible: return "questionmark.circle.fill"
        case .ignore: return "slash.circle"
        }
    }

    public var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .bold))
            Text(tier.displayKey.localized)
                .font(.system(size: 9, weight: .semibold))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .foregroundStyle(color)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.35))
        )
        .overlay(
            Capsule().strokeBorder(color.opacity(0.35), lineWidth: 0.8)
        )
    }
}

public struct EvidenceCardView: View {
    let appName: String
    let bundleID: String?
    let evidence: Set<Evidence>
    let artifactEvidence: [ArtifactEvidence]
    let score: Int
    let tier: ConfidenceTier

    public init(
        appName: String,
        bundleID: String?,
        evidence: Set<Evidence>,
        artifactEvidence: [ArtifactEvidence] = [],
        score: Int = 0,
        tier: ConfidenceTier = .possible
    ) {
        self.appName = appName
        self.bundleID = bundleID
        self.evidence = evidence
        self.artifactEvidence = artifactEvidence
        self.score = score
        self.tier = tier
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass.circle.fill")
                    .foregroundColor(.accentColor)
                    .font(.caption)
                Text("uninstaller_evidence_card_title".localized)
                    .font(.caption)
                    .fontWeight(.bold)
                Spacer()
                Text(String(format: "uninstaller_evidence_score".localized, Int64(score)))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            if !evidence.isEmpty {
                let context = ExplanationContext(bundleID: bundleID, appName: appName, teamID: nil)
                let grouped = EvidenceExplanations.explanations(for: evidence, context: context)
                ForEach(Array(grouped.keys.sorted(by: { $0.rawValue < $1.rawValue })), id: \.self) { category in
                    if let items = grouped[category], !items.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(items, id: \.self) { expl in
                                HStack(alignment: .top, spacing: 4) {
                                    Text("•")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(expl.title)
                                            .font(.system(size: 10, weight: .semibold))
                                        Text(expl.description)
                                            .font(.system(size: 9))
                                            .foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            } else if !artifactEvidence.isEmpty {
                ForEach(artifactEvidence, id: \.self) { art in
                    HStack(spacing: 4) {
                        Text("•")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text("\(String(describing: art.source)) (+\(art.weight))")
                            .font(.system(size: 9))
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .padding(8)
        .background(Color.accentColor.opacity(0.06))
        .cornerRadius(6)
    }
}
