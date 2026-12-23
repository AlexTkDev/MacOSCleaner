import Foundation

public struct CleanupFileItem: Sendable {
    public let path: String
    public let sizeBytes: Int64
    public let modificationDate: Date?
    public let isDirectory: Bool
    public let description: String?
    public let isSizeUnknown: Bool

    public init(
        path: String,
        sizeBytes: Int64,
        modificationDate: Date?,
        isDirectory: Bool,
        description: String? = nil,
        isSizeUnknown: Bool = false
    ) {
        self.path = path
        self.sizeBytes = sizeBytes
        self.modificationDate = modificationDate
        self.isDirectory = isDirectory
        self.description = description
        self.isSizeUnknown = isSizeUnknown
    }
}

public struct CleanupPreviewItem: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let label: String
    public var sizeMB: Int
    public var sizeBytes: Int64
    public let risk: OperationRisk
    public var isSelected: Bool
    public let isDeletable: Bool
    public let description: String?
    public var children: [CleanupPreviewItem]
    public var path: String?
    public var modificationDate: Date?
    public var category: String?
    public var isCommandBacked: Bool
    public var isSizeUnknown: Bool

    public init(
        id: UUID = UUID(),
        label: String,
        sizeMB: Int,
        sizeBytes: Int64 = 0,
        risk: OperationRisk,
        isSelected: Bool = true,
        isDeletable: Bool,
        description: String? = nil,
        children: [CleanupPreviewItem] = [],
        path: String? = nil,
        modificationDate: Date? = nil,
        category: String? = nil,
        isCommandBacked: Bool = false,
        isSizeUnknown: Bool = false
    ) {
        self.id = id
        self.label = label
        self.sizeMB = sizeMB
        self.sizeBytes = sizeBytes == 0 ? Int64(sizeMB) * 1024 * 1024 : sizeBytes
        self.risk = risk
        self.isSelected = isSelected
        self.isDeletable = isDeletable
        self.description = description
        self.children = children
        self.path = path
        self.modificationDate = modificationDate
        self.category = category
        self.isCommandBacked = isCommandBacked
        self.isSizeUnknown = isSizeUnknown
    }

    /// Category titles are stored in the scan language; remap so a later language switch still displays correctly.
    public var displayLabel: String {
        CleanupCategory.localizedGroupTitle(for: label)
    }

    public static func == (lhs: CleanupPreviewItem, rhs: CleanupPreviewItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.sizeMB == rhs.sizeMB &&
        lhs.sizeBytes == rhs.sizeBytes &&
        lhs.isSelected == rhs.isSelected &&
        lhs.children == rhs.children &&
        lhs.description == rhs.description &&
        lhs.path == rhs.path &&
        lhs.isSizeUnknown == rhs.isSizeUnknown
    }
}

public struct CleanupResultItem: Identifiable, Sendable {
    public let id: UUID = UUID()
    public let label: String
    public let freedMB: Int
    public let freedBytes: Int64
    public let iconName: String

    public init(label: String, freedMB: Int, freedBytes: Int64? = nil, iconName: String = "sparkles") {
        self.label = label
        self.freedMB = freedMB
        self.freedBytes = freedBytes ?? Int64(freedMB) * 1024 * 1024
        self.iconName = iconName
    }

    public var displayLabel: String {
        CleanupCategory.localizedGroupTitle(for: label)
    }
}

public struct SkippedCleanupItem: Identifiable, Sendable {
    public let id: UUID = UUID()
    public let label: String
    public let reason: String

    public var displayLabel: String {
        CleanupCategory.localizedGroupTitle(for: label)
    }
}
