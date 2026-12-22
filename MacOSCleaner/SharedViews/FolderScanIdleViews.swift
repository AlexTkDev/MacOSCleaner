// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import AppKit
import SwiftUI
import UniformTypeIdentifiers

public struct QuickLocation: Identifiable, Sendable, Hashable {
    public enum Badge: String, Sendable, Hashable {
        case volume
        case home
        case downloads
        case applications
        case pictures
        case documents
    }

    public let id: String
    public let badge: Badge
    public let title: String
    public let subtitle: String
    public let url: URL

    public init(id: String? = nil, badge: Badge, title: String, subtitle: String, url: URL) {
        self.id = id ?? badge.rawValue
        self.badge = badge
        self.title = title
        self.subtitle = subtitle
        self.url = url
    }
}

struct FullDiskAccessBanner: View {
    var subtitle: String = "disk_analyzer_fda_skipped".localized
    var compact: Bool = false
    let onOpenSettings: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.body)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("disk_analyzer_fda_disabled".localized)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .foregroundStyle(Color.orange.opacity(0.85))
            }
            .font(compact ? .caption : .callout)
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            Button(action: onOpenSettings) {
                HStack(spacing: 4) {
                    Text("disk_analyzer_open_settings".localized)
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, compact ? 4 : 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(isHovered ? 0.14 : 0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isHovered = hovering
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, compact ? 8 : 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.orange.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
        )
    }
}

struct FolderDropZoneCard: View {
    let icon: String
    let title: String
    let subtitle: String
    let chooseTitle: String
    let onChooseFolder: () -> Void
    let onDropURLs: ([URL]) -> Bool

    @State private var isTargeted = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.accentColor)
                    .frame(width: 60, height: 60)
                    .shadow(color: Color.accentColor.opacity(0.45), radius: 12, x: 0, y: 4)
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
            }

            Text(title)
                .font(.title2.weight(.bold))

            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)

            HStack(spacing: 12) {
                Button(action: onChooseFolder) {
                    Label(chooseTitle, systemImage: "folder")
                        .heroActionButtonLabel()
                }
                .heroProminentButtonStyle(tint: .accentColor)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(dropZoneFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(
                    isTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                    style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                )
        )
        .dropDestination(for: URL.self) { urls, _ in
            onDropURLs(urls)
        } isTargeted: { targeted in
            isTargeted = targeted
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            loadDroppedFileURLs(providers)
        }
    }

    private func loadDroppedFileURLs(_ providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty else { return false }
        Task { @MainActor in
            var urls: [URL] = []
            for provider in providers {
                if let url = await Self.loadFileURL(from: provider) {
                    urls.append(url)
                }
            }
            _ = onDropURLs(urls)
        }
        return true
    }

    private static func loadFileURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { object, _ in
                continuation.resume(returning: object)
            }
        }
    }

    private var dropZoneFill: Color {
        if isTargeted {
            return Color.accentColor.opacity(0.08)
        }
        return colorScheme == .dark
            ? Color(NSColor.controlBackgroundColor).opacity(0.55)
            : Color(NSColor.controlBackgroundColor).opacity(0.85)
    }
}

struct QuickLocationCard: View {
    let location: QuickLocation
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(badgeColor)
                        .frame(width: 38, height: 38)
                    Image(systemName: badgeSymbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(location.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(location.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .monospacedDigit()
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .glassCard(cornerRadius: 12)
            .overlay {
                if isHovered {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(location.title), \(location.subtitle)")
    }

    private var badgeColor: Color {
        switch location.badge {
        case .volume: return .blue
        case .home: return .purple
        case .downloads: return .green
        case .applications: return .cyan
        case .pictures: return .pink
        case .documents: return .blue
        }
    }

    private var badgeSymbol: String {
        switch location.badge {
        case .volume: return "internaldrive"
        case .home: return "house"
        case .downloads: return "arrow.down.circle"
        case .applications: return "square.grid.2x2"
        case .pictures: return "photo"
        case .documents: return "doc"
        }
    }
}

struct QuickLocationsGrid: View {
    let locations: [QuickLocation]
    let onSelect: (QuickLocation) -> Void

    @State private var gridWidth: CGFloat = 800

    var body: some View {
        LazyVGrid(columns: gridColumns, spacing: 12) {
            ForEach(locations) { location in
                QuickLocationCard(location: location) {
                    onSelect(location)
                }
            }
        }
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: QuickLocationsWidthKey.self, value: proxy.size.width)
            }
        )
        .onPreferenceChange(QuickLocationsWidthKey.self) { width in
            gridWidth = width
        }
    }

    private var gridColumns: [GridItem] {
        if gridWidth < 520 {
            return [GridItem(.flexible(), spacing: 12)]
        }
        return [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12),
        ]
    }
}

private struct QuickLocationsWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 800
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
