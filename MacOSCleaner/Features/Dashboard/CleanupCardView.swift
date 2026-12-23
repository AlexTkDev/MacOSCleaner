// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import SwiftUI

public struct CleanupCardView: View {
    public let record: CleanupRecord
    private let usedDiskBytes: Int64
    private let deletionModeKey: String?
    private let onTap: (() -> Void)?

    @State private var isHovering = false
    @Environment(\.colorScheme) private var colorScheme

    private var dateString: String {
        record.date.formatted(.dateTime.day().month(.abbreviated).year().locale(LanguageManager.shared.currentLocale))
    }

    private var timeString: String {
        record.date.formatted(.dateTime.hour().minute().locale(LanguageManager.shared.currentLocale))
    }

    private var relativeDateString: String {
        record.date.formatted(
            Date.RelativeFormatStyle(
                presentation: .numeric,
                unitsStyle: .abbreviated,
                locale: LanguageManager.shared.currentLocale
            )
        )
    }

    private var categoryColor: Color {
        switch record.category {
        case .dev: return Color(red: 0.15, green: 0.55, blue: 1.0)
        case .caches: return Color(red: 0.0, green: 0.75, blue: 0.95)
        case .media: return Color(red: 0.95, green: 0.30, blue: 0.55)
        case .general: return .accentColor
        }
    }

    private var barProgress: Double {
        if let scannedBytes = record.scannedBytes, scannedBytes > 0 {
            return min(1.0, max(0.0, Double(record.freedBytes) / Double(scannedBytes)))
        }
        guard usedDiskBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(record.freedBytes) / Double(usedDiskBytes)))
    }

    private var barPercent: Int? {
        if let percent = record.deletionPercent {
            return percent
        }
        guard usedDiskBytes > 0 else { return nil }
        let raw = (Double(max(0, record.freedBytes)) / Double(usedDiskBytes)) * 100
        return min(100, max(0, Int(raw.rounded())))
    }

    private var barCaption: String? {
        guard let percent = barPercent else { return nil }
        if let scannedBytes = record.scannedBytes, scannedBytes > 0 {
            if let scope = record.localizedScopeName {
                return "dashboard_bar_percent_of_scope".localizedWithArgs(Int64(percent), scope)
            }
            return "dashboard_bar_percent_of_scanned".localizedWithArgs(Int64(percent))
        }
        return "dashboard_bar_percent_of_used".localizedWithArgs(Int64(percent))
    }

    private var visibleBreakdown: [OperationBreakdownItem] {
        Array(record.sortedBreakdown.prefix(2))
    }

    private var breakdownHelp: String? {
        let items = record.sortedBreakdown
        guard items.count > 2 else { return nil }
        return items.map { item in
            "dashboard_breakdown_line".localizedWithArgs(item.bytes.formattedByteCount(), item.name)
        }.joined(separator: "\n")
    }

    public init(
        record: CleanupRecord,
        usedDiskBytes: Int64 = 0,
        deletionModeKey: String? = nil,
        onTap: (() -> Void)? = nil
    ) {
        self.record = record
        self.usedDiskBytes = usedDiskBytes
        self.deletionModeKey = deletionModeKey
        self.onTap = onTap
    }

    public var body: some View {
        Group {
            if let onTap {
                Button(action: onTap) {
                    cardContent
                }
                .buttonStyle(.plain)
                .onHover { isHovering = $0 }
            } else {
                cardContent
            }
        }
    }

    private var cardContent: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let baseOpacity = colorScheme == .dark ? 0.04 : 0.03
        let hoverOpacity = colorScheme == .dark ? 0.07 : 0.055

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: record.category.iconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(categoryColor)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(categoryColor.opacity(0.14))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(categoryColor.opacity(0.24), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(record.category.localizedTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(relativeDateString)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Text(record.formattedSize)
                    .font(.callout.weight(.bold).monospacedDigit())
                    .foregroundStyle(.green)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(Color.green.opacity(0.12))
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.green.opacity(0.22), lineWidth: 1)
                    )
            }

            detailsBlock

            HStack(spacing: 6) {
                Text("\(dateString) · \(timeString)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 6)

                chip(record.trigger.localizedTitle)

                if let deletionModeKey {
                    chip(deletionModeKey.localized)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(shape.fill(Color.primary.opacity(isHovering ? hoverOpacity : baseOpacity)))
        .overlay(
            shape.strokeBorder(
                isHovering ? categoryColor.opacity(0.35) : Color.primary.opacity(0.07),
                lineWidth: 1
            )
        )
        .contentShape(shape)
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }

    private var detailsBlock: some View {
        let content = Group {
            if visibleBreakdown.isEmpty {
                statusColumn(fixedWidth: false)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 12) {
                        statusColumn(fixedWidth: true)
                        breakdownColumn
                    }
                    statusColumn(fixedWidth: false)
                }
            }
        }

        return Group {
            if let breakdownHelp {
                content.help(breakdownHelp)
            } else {
                content
            }
        }
    }

    private func statusColumn(fixedWidth: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(record.deletedStatusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: fixedWidth, vertical: false)

                Spacer(minLength: 4)

                if let barCaption {
                    Text(barCaption)
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.green.opacity(0.9))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }

            progressBar
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityBarLabel)
    }

    private var accessibilityBarLabel: String {
        if let barCaption {
            return "\(record.deletedStatusText), \(barCaption)"
        }
        return record.deletedStatusText
    }

    private var progressBar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.18, green: 0.72, blue: 0.32),
                                Color(red: 0.45, green: 0.90, blue: 0.62),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(record.freedBytes > 0 ? 6 : 0, proxy.size.width * barProgress))
                    .help(barCaption ?? record.deletedStatusText)
            }
        }
        .frame(height: 5)
    }

    private var breakdownColumn: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(visibleBreakdown.enumerated()), id: \.offset) { _, item in
                Text("dashboard_breakdown_line".localizedWithArgs(item.bytes.formattedByteCount(), item.name))
                    .font(.caption)
                    .foregroundStyle(.secondary.opacity(0.9))
                    .monospacedDigit()
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func chip(_ title: String) -> some View {
        Text(title)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.primary.opacity(0.06)))
    }
}

#Preview {
    CleanupCardView(
        record: CleanupRecord(
            freedBytes: 17_280_000_000,
            trigger: .manual,
            category: .dev
        ),
        usedDiskBytes: 320_000_000_000,
        deletionModeKey: "history_mode_trash",
        onTap: {}
    )
    .frame(width: 300)
    .padding()
}
