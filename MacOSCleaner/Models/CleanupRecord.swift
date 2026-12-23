// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import Foundation

public struct CleanupRecord: Identifiable, Codable, Sendable, Equatable {
    public enum Trigger: String, Codable, CaseIterable, Sendable {
        case manual = "manual"
        case automatic = "automatic"
        
        public var localizedTitle: String {
            switch self {
            case .manual:
                return "history_trigger_manual".localized
            case .automatic:
                return "history_trigger_automatic".localized
            }
        }
    }

    public enum Category: String, Codable, CaseIterable, Sendable {
        case general = "general"
        case media = "media"
        case caches = "caches"
        case dev = "dev"
        
        public var iconName: String {
            switch self {
            case .general:
                return "paintbrush"
            case .media:
                return "photo.on.rectangle"
            case .caches:
                return "gearshape.2"
            case .dev:
                return "hammer"
            }
        }
        
        public var localizedTitle: String {
            switch self {
            case .general:
                return "history_category_general".localized
            case .media:
                return "history_category_media".localized
            case .caches:
                return "history_category_caches".localized
            case .dev:
                return "history_category_dev".localized
            }
        }
    }

    public let id: UUID
    public let date: Date
    public let freedBytes: Int64
    public let trigger: Trigger
    public let category: Category
    public let scannedBytes: Int64?
    public let scopeName: String?
    public let breakdown: [OperationBreakdownItem]?
    
    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        freedBytes: Int64,
        trigger: Trigger = .manual,
        category: Category = .general,
        scannedBytes: Int64? = nil,
        scopeName: String? = nil,
        breakdown: [OperationBreakdownItem]? = nil
    ) {
        self.id = id
        self.date = date
        self.freedBytes = freedBytes
        self.trigger = trigger
        self.category = category
        self.scannedBytes = scannedBytes
        self.scopeName = scopeName
        self.breakdown = breakdown
    }
    
    public var formattedSize: String {
        "+\(freedBytes.formattedByteCount())"
    }

    /// Share of the original scanned/selected size, clamped to 0...100.
    public var deletionPercent: Int? {
        Self.deletionPercent(freedBytes: freedBytes, scannedBytes: scannedBytes)
    }

    public static func deletionPercent(freedBytes: Int64, scannedBytes: Int64?) -> Int? {
        guard let scannedBytes, scannedBytes > 0 else { return nil }
        let raw = (Double(max(0, freedBytes)) / Double(scannedBytes)) * 100
        return min(100, max(0, Int(raw.rounded())))
    }

    public var localizedScopeName: String? {
        switch scopeName {
        case "cache": return "dashboard_scope_cache".localized
        case "total": return "dashboard_scope_total".localized
        case let value? where !value.isEmpty: return value
        default: return nil
        }
    }

    public var deletedStatusText: String {
        let size = freedBytes.formattedByteCount()
        if let percent = deletionPercent, let scope = localizedScopeName {
            return "dashboard_deleted_of_format".localizedWithArgs(size, Int64(percent), scope)
        }
        return "dashboard_deleted_format".localizedWithArgs(size)
    }

    public var sortedBreakdown: [OperationBreakdownItem] {
        (breakdown ?? []).filter { $0.bytes > 0 && !$0.name.isEmpty }.sorted { $0.bytes > $1.bytes }
    }
}

public extension CleanupRecord {
    init(transaction: CleanupTransaction) {
        self.id = transaction.id
        self.date = transaction.timestamp
        self.freedBytes = transaction.operations.reduce(0) { $0 + $1.bytesFreed }

        var inferredCategory: Category = .general
        for op in transaction.operations {
            if let code = op.categoryCode, let mapped = Self.historyCategory(forCode: code) {
                inferredCategory = mapped
                if mapped == .dev || mapped == .media { break }
                continue
            }
            let path = op.itemPath.lowercased()
            if path.contains("developer") || path.contains("xcode") || path.contains("android") || path.contains("gradle") || path.contains("deriveddata") {
                inferredCategory = .dev
                break
            } else if path.contains("music") || path.contains("movies") || path.contains("pictures") || path.contains("photos") {
                inferredCategory = .media
                break
            } else if path.contains("cache") || path.contains("logs") {
                inferredCategory = .caches
            }
        }
        self.category = inferredCategory
        self.trigger = transaction.trigger ?? .manual
        self.scannedBytes = transaction.scannedBytes
        self.scopeName = transaction.scopeName
        // Old journal rows have no stored breakdown; do not invent one from operations.
        if let stored = transaction.breakdown, !stored.isEmpty {
            self.breakdown = stored
        } else {
            self.breakdown = nil
        }
    }

    private static func historyCategory(forCode code: String) -> Category? {
        switch code {
        case "xcode", "package_managers", "gradle_maven", "flutter_dart", "ios_simulators",
             "android_caches", "android_sdk", "ide_caches", "language_caches",
             "swiftpm_cache", "carthage_cache", "project_build_artifacts", "docker":
            return .dev
        case "photos_cache", "messaging_media":
            return .media
        case "app_caches", "browser_caches", "system_caches", "app_containers",
             "dotfile_caches", "user_logs", "saved_app_state", "crash_reporter",
             "dynamic_cache_discovery", "assets_v2",
             "cloudkit_cache", "steam_cache", "teams_cache", "adobe_caches",
             "chrome_extra_caches", "shared_file_lists":
            return .caches
        default:
            return .general
        }
    }
}
