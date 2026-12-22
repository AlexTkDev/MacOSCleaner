// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import AppKit
import SwiftUI

struct BaseCleanupCategory: Identifiable, Sendable, Hashable {
    enum Kind: String, Sendable, Hashable {
        case systemCache
        case appLogs
        case browserCache
        case trash
    }

    let kind: Kind
    var id: Kind { kind }

    var titleKey: String {
        switch kind {
        case .systemCache: return "cleanup_base_system_cache"
        case .appLogs: return "cleanup_base_app_logs"
        case .browserCache: return "cleanup_base_browser_cache"
        case .trash: return "cleanup_base_trash"
        }
    }

    var subtitleKey: String {
        switch kind {
        case .systemCache: return "cleanup_base_system_cache_sub"
        case .appLogs: return "cleanup_base_app_logs_sub"
        case .browserCache: return "cleanup_base_browser_cache_sub"
        case .trash: return "cleanup_base_trash_enabled"
        }
    }

    var symbol: String {
        switch kind {
        case .systemCache: return "internaldrive"
        case .appLogs: return "doc.text"
        case .browserCache: return "globe"
        case .trash: return "trash"
        }
    }

    static let all: [BaseCleanupCategory] = [
        BaseCleanupCategory(kind: .systemCache),
        BaseCleanupCategory(kind: .appLogs),
        BaseCleanupCategory(kind: .browserCache),
        BaseCleanupCategory(kind: .trash),
    ]
}

enum CleanupLocalizedCount {
    static func categoriesSummary(active: Int, total: Int) -> String {
        if active == total {
            return format(total, one: "cleanup_categories_count_one", few: "cleanup_categories_count_few", many: "cleanup_categories_count_other")
        }
        return String(format: "cleanup_categories_active_of".localized, Int64(active), Int64(total))
    }

    private static func format(_ count: Int, one: String, few: String, many: String) -> String {
        switch LocalizedPlural.form(for: count) {
        case .one: return one.localized
        case .few: return String(format: few.localized, Int64(count))
        case .many: return String(format: many.localized, Int64(count))
        }
    }
}

struct CleanupIdleView: View {
    @Bindable var viewModel: CleanupViewModel
    @Bindable var permissionsManager: PermissionsManager
    var onOpenTrashSettings: (() -> Void)?

    @State private var contentWidth: CGFloat = 900

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !permissionsManager.hasFullDiskAccess {
                    FullDiskAccessBanner {
                        permissionsManager.openFullDiskAccessSettings()
                    }
                }

                CleanupHeroCard()

                baseCleanupSection
                additionalOptionsSection

                HStack {
                    Spacer()
                    Button {
                        viewModel.startScan()
                    } label: {
                        Label("cleanup_start_scan".localized, systemImage: "sparkles")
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
                    Color.clear.preference(key: CleanupIdleWidthKey.self, value: proxy.size.width)
                }
            )
        }
        .onPreferenceChange(CleanupIdleWidthKey.self) { width in
            contentWidth = width
        }
    }

    private var trashEnabled: Bool {
        viewModel.settings.emptyTrashDuringCleanup
    }

    private var activeBaseCount: Int {
        trashEnabled ? 4 : 3
    }

    private var baseCleanupSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("cleanup_base_section_title".localized)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(CleanupLocalizedCount.categoriesSummary(active: activeBaseCount, total: 4))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            LazyVGrid(columns: baseColumns, spacing: 12) {
                ForEach(BaseCleanupCategory.all) { category in
                    BaseCleanupCategoryCard(
                        category: category,
                        isActive: category.kind != .trash || trashEnabled,
                        trashEnabled: trashEnabled,
                        onOpenTrashSettings: category.kind == .trash ? onOpenTrashSettings : nil
                    )
                }
            }
        }
    }

    private var additionalOptionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("cleanup_additional_options".localized)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: optionColumns, spacing: 12) {
                CleanupOptionToggleCard(
                    title: "cleanup_option_ds_store".localized,
                    subtitle: "cleanup_option_ds_store_sub".localized,
                    symbol: "doc",
                    badgeColor: Color(red: 0.45, green: 0.55, blue: 0.72),
                    accent: Color.accentColor,
                    requiresPassword: false,
                    isOn: $viewModel.options.cleanDSStore
                )
                CleanupOptionToggleCard(
                    title: "cleanup_option_tm_snapshots".localized,
                    subtitle: "cleanup_option_tm_snapshots_sub".localized,
                    symbol: "clock.arrow.circlepath",
                    badgeColor: Color.orange.opacity(0.85),
                    accent: Color.orange,
                    requiresPassword: true,
                    isOn: $viewModel.options.cleanTimeMachineSnapshots
                )
            }
        }
    }

    private var baseColumns: [GridItem] {
        let count = contentWidth < 760 ? 2 : 4
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
    }

    private var optionColumns: [GridItem] {
        let count = contentWidth < 560 ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
    }
}

private struct CleanupHeroCard: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.accentColor)
                    .frame(width: 60, height: 60)
                    .shadow(color: Color.accentColor.opacity(0.45), radius: 12, x: 0, y: 4)
                Image(systemName: "sparkles")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
            }

            Text("cleanup_ready".localized)
                .font(.title2.weight(.bold))

            Text("cleanup_ready_sub".localized)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(
                    colorScheme == .dark
                        ? Color(NSColor.controlBackgroundColor).opacity(0.55)
                        : Color(NSColor.controlBackgroundColor).opacity(0.85)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.secondary.opacity(0.28), lineWidth: 1)
        )
    }
}

private struct BaseCleanupCategoryCard: View {
    let category: BaseCleanupCategory
    let isActive: Bool
    let trashEnabled: Bool
    var onOpenTrashSettings: (() -> Void)?

    @State private var isHovered = false

    var body: some View {
        let card = HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(badgeColor.opacity(isActive ? 1 : 0.45))
                    .frame(width: 36, height: 36)
                Image(systemName: category.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(isActive ? 1 : 0.8))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(category.titleKey.localized)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isActive ? .primary : .secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Image(systemName: isActive ? "checkmark.circle.fill" : "minus.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(isActive ? Color.green : Color.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 12)
        .overlay {
            if isHovered && onOpenTrashSettings != nil {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            }
        }

        if let onOpenTrashSettings {
            Button(action: onOpenTrashSettings) {
                card
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isHovered = hovering
            }
            .help("cleanup_base_trash_help".localized)
        } else {
            card
                .help(category.kind == .trash ? trashHelp : category.titleKey.localized)
        }
    }

    private var badgeColor: Color {
        switch category.kind {
        case .systemCache: return .blue
        case .appLogs: return .orange
        case .browserCache: return .cyan
        case .trash: return .purple
        }
    }

    private var subtitle: String {
        if category.kind == .trash {
            return trashEnabled
                ? "cleanup_base_trash_enabled".localized
                : "cleanup_base_trash_disabled".localized
        }
        return category.subtitleKey.localized
    }

    private var trashHelp: String {
        trashEnabled
            ? "cleanup_base_trash_enabled".localized
            : "cleanup_base_trash_disabled".localized
    }
}

private struct CleanupOptionToggleCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    let badgeColor: Color
    let accent: Color
    let requiresPassword: Bool
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(badgeColor)
                    .frame(width: 36, height: 36)
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    if requiresPassword {
                        passwordBadge
                            .layoutPriority(1)
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .accessibilityLabel(title)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 12)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isOn ? accent.opacity(0.45) : Color.clear, lineWidth: 1)
        )
    }

    private var passwordBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "lock.fill")
                .font(.system(size: 8, weight: .bold))
            Text("cleanup_badge_password".localized)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(.orange)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.orange.opacity(0.14)))
        .overlay(Capsule().strokeBorder(Color.orange.opacity(0.30), lineWidth: 1))
    }
}

private struct CleanupIdleWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 900
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
