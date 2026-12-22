// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import AppKit
import SwiftUI

enum TriStateCheckboxValue: Sendable {
    case on
    case off
    case mixed

    static func from(selected: Int, total: Int) -> TriStateCheckboxValue {
        if total == 0 || selected == 0 { return .off }
        if selected == total { return .on }
        return .mixed
    }
}

struct TriStateCheckbox: View {
    let value: TriStateCheckboxValue
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(value == .off ? Color.secondary : Color.accentColor)
                .frame(width: 16, height: 16)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityTitle)
    }

    private var symbol: String {
        switch value {
        case .on: return "checkmark.square.fill"
        case .mixed: return "minus.square.fill"
        case .off: return "square"
        }
    }

    private var accessibilityTitle: String {
        switch value {
        case .on: return "deselect_all".localized
        case .mixed, .off: return "select_all".localized
        }
    }
}

struct UninstallerStickyBar<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            leading()
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.72))
        .overlay(alignment: .top) {
            Divider()
        }
    }
}

struct UninstallerCompactBanner: View {
    let icon: String
    let text: String
    var tint: Color = .secondary

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(tint)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

enum UninstallerLocalizedCount {
    static func items(_ count: Int) -> String {
        format(count, one: "uninstaller_item_count_one", few: "uninstaller_item_count_few", many: "uninstaller_item_count_other")
    }

    static func itemsSelected(_ count: Int) -> String {
        if count == 0 { return "uninstaller_items_selected_none".localized }
        return format(count, one: "uninstaller_items_selected_one", few: "uninstaller_items_selected_few", many: "uninstaller_items_selected_other")
    }

    static func apps(_ count: Int) -> String {
        format(count, one: "uninstaller_apps_count_one", few: "uninstaller_apps_count_few", many: "uninstaller_apps_count_other")
    }

    private static func format(_ count: Int, one: String, few: String, many: String) -> String {
        switch LocalizedPlural.form(for: count) {
        case .one: return one.localized
        case .few: return String(format: few.localized, Int64(count))
        case .many: return String(format: many.localized, Int64(count))
        }
    }
}
