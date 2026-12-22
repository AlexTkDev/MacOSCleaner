// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import AppKit
import Foundation
import ImageIO
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct DuplicatePreviewMetadata: Sendable, Equatable {
    var pixelWidth: Int?
    var pixelHeight: Int?
    var typeLabel: String
    var fileSize: Int64

    var displayLine: String {
        var parts: [String] = []
        if let pixelWidth, let pixelHeight {
            parts.append("\(pixelWidth) × \(pixelHeight)")
        }
        if !typeLabel.isEmpty {
            parts.append(typeLabel)
        }
        parts.append(FileCleanupActor.formatBytes(fileSize))
        return parts.joined(separator: " · ")
    }
}

enum DuplicateFileKind {
    nonisolated static func isImage(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) {
            return true
        }
        if let uti = UTType(filenameExtension: ext) {
            return uti.conforms(to: .image)
        }
        return false
    }

    nonisolated static func loadMetadata(for url: URL, fileSize: Int64) -> DuplicatePreviewMetadata {
        var width: Int?
        var height: Int?
        if isImage(url),
           let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue
            height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
        }
        let ext = url.pathExtension.uppercased()
        let typeLabel: String
        if !ext.isEmpty {
            typeLabel = ext
        } else if let uti = UTType(filenameExtension: url.pathExtension), let description = uti.localizedDescription {
            typeLabel = description
        } else {
            typeLabel = ""
        }
        return DuplicatePreviewMetadata(
            pixelWidth: width,
            pixelHeight: height,
            typeLabel: typeLabel,
            fileSize: fileSize
        )
    }

    private static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "gif", "tiff", "tif", "bmp", "heic", "heif",
        "webp", "raw", "cr2", "nef", "arw", "dng", "svg", "ico"
    ]
}

enum DuplicateLocalizedCount {
    static func groupsHeader(_ count: Int) -> String {
        format(count, one: "duplicate_groups_header_one", few: "duplicate_groups_header_few", many: "duplicate_groups_header_other")
    }

    static func filesSelected(_ count: Int) -> String {
        if count == 0 {
            return "duplicate_files_selected_none".localized
        }
        return format(count, one: "duplicate_files_selected_one", few: "duplicate_files_selected_few", many: "duplicate_files_selected_other")
    }

    static func copiesAndSize(_ count: Int, size: String) -> String {
        let key: String
        switch LocalizedPlural.form(for: count) {
        case .one: key = "duplicate_copy_size_one"
        case .few: key = "duplicate_copy_size_few"
        case .many: key = "duplicate_copy_size_other"
        }
        if LocalizedPlural.form(for: count) == .one {
            return String(format: key.localized, size)
        }
        return String(format: key.localized, Int64(count), size)
    }

    private static func format(_ count: Int, one: String, few: String, many: String) -> String {
        switch LocalizedPlural.form(for: count) {
        case .one:
            return one.localized
        case .few:
            return String(format: few.localized, Int64(count))
        case .many:
            return String(format: many.localized, Int64(count))
        }
    }
}

enum DuplicateDateFormat {
    static func string(from date: Date) -> String {
        date.formatted(
            Date.FormatStyle()
                .year()
                .month(.abbreviated)
                .day()
                .hour()
                .minute()
                .locale(LanguageManager.shared.currentLocale)
        )
    }
}

@MainActor
final class DuplicateThumbnailCache {
    static let shared = DuplicateThumbnailCache()

    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 256
        cache.totalCostLimit = 32 * 1024 * 1024
    }

    func image(for url: URL, size: CGSize) -> NSImage? {
        cache.object(forKey: key(url: url, size: size))
    }

    func store(_ image: NSImage, for url: URL, size: CGSize) {
        cache.setObject(image, forKey: key(url: url, size: size))
    }

    private func key(url: URL, size: CGSize) -> NSString {
        "\(url.path)#\(Int(size.width))x\(Int(size.height))" as NSString
    }
}

struct DuplicateThumbnailView: View {
    let url: URL
    var size: CGFloat = 42
    var cornerRadius: CGFloat = 8

    @State private var thumbnail: NSImage?

    var body: some View {
        Group {
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                CachedFileIconView(path: url.path, size: size, cornerRadius: cornerRadius) {
                    Image(systemName: DuplicateFileKind.isImage(url) ? "photo" : "doc")
                        .font(.system(size: size * 0.42))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
        )
        .task(id: url) {
            await loadThumbnail()
        }
    }

    private func loadThumbnail() async {
        let target = CGSize(width: size * 2, height: size * 2)
        if let cached = DuplicateThumbnailCache.shared.image(for: url, size: target) {
            thumbnail = cached
            return
        }
        thumbnail = nil
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: target,
            scale: scale,
            representationTypes: .all
        )
        do {
            let representation = try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
            let image = representation.nsImage
            DuplicateThumbnailCache.shared.store(image, for: url, size: target)
            if !Task.isCancelled {
                thumbnail = image
            }
        } catch {
            // Fallback icon already shown.
        }
    }
}
