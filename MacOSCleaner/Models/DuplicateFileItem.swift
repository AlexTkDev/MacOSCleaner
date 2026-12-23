// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import Foundation

public struct DuplicateFileItem: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let url: URL
    public let path: String
    public let name: String
    public let sizeBytes: Int64
    public let allocatedSizeBytes: Int64
    public let deviceID: UInt64
    public let inode: UInt64
    public let linkCount: UInt32
    public let cloneID: UInt64
    public let privateSizeBytes: Int64
    public let cloneRefCount: UInt32
    public let modificationDate: Date?
    public var isSelected: Bool

    public var isHardlink: Bool { linkCount > 1 }
    public var isAPFSClone: Bool { cloneID != 0 && cloneRefCount > 1 }

    public var hardlinkKey: HardlinkIdentity {
        HardlinkIdentity(deviceID: deviceID, inode: inode)
    }

    public init(
        id: UUID = UUID(),
        url: URL,
        sizeBytes: Int64,
        allocatedSizeBytes: Int64? = nil,
        deviceID: UInt64 = 0,
        inode: UInt64 = 0,
        linkCount: UInt32 = 1,
        cloneID: UInt64 = 0,
        privateSizeBytes: Int64? = nil,
        cloneRefCount: UInt32 = 1,
        modificationDate: Date? = nil,
        isSelected: Bool = false
    ) {
        self.id = id
        self.url = url
        self.path = url.path
        self.name = url.lastPathComponent
        self.sizeBytes = sizeBytes
        self.allocatedSizeBytes = allocatedSizeBytes ?? sizeBytes
        self.deviceID = deviceID
        self.inode = inode
        self.linkCount = max(1, linkCount)
        self.cloneID = cloneID
        self.privateSizeBytes = privateSizeBytes ?? (allocatedSizeBytes ?? sizeBytes)
        self.cloneRefCount = max(1, cloneRefCount)
        self.modificationDate = modificationDate
        self.isSelected = isSelected
    }
}

public struct HardlinkIdentity: Hashable, Sendable {
    public let deviceID: UInt64
    public let inode: UInt64
}

public struct DuplicateGroup: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let fileSize: Int64
    public let hashValue: String
    public var items: [DuplicateFileItem]

    public var name: String {
        items.first?.name ?? "Duplicates"
    }

    public var selectedWastedBytes: Int64 {
        Self.reclaimBytes(deleting: items.filter(\.isSelected), in: items)
    }

    public var potentialWastedBytes: Int64 {
        guard items.count > 1 else { return 0 }
        let keep = items.min { ($0.modificationDate ?? .distantFuture) < ($1.modificationDate ?? .distantFuture) }
        let deleting = items.filter { $0.id != keep?.id }
        return Self.reclaimBytes(deleting: deleting, in: items)
    }

    /// Bytes actually freed if `deleting` items are removed from this duplicate set.
    public static func reclaimBytes(deleting: [DuplicateFileItem], in items: [DuplicateFileItem]) -> Int64 {
        guard !deleting.isEmpty else { return 0 }

        var remainingByInode: [HardlinkIdentity: Int] = [:]
        for item in items where item.inode != 0 && item.isHardlink {
            remainingByInode[item.hardlinkKey, default: 0] += 1
        }

        var deletingByInode: [HardlinkIdentity: [DuplicateFileItem]] = [:]
        var fullyRemovedInodes: [DuplicateFileItem] = []
        for item in deleting {
            guard item.inode != 0 && item.isHardlink else {
                fullyRemovedInodes.append(item)
                continue
            }
            deletingByInode[item.hardlinkKey, default: []].append(item)
        }

        for (key, selectedItems) in deletingByInode {
            let representative = selectedItems[0]
            let knownLinks = Int(representative.linkCount)
            let presentLinks = remainingByInode[key, default: selectedItems.count]
            // nlink counts every directory entry on the volume, including paths outside this scan.
            if selectedItems.count < knownLinks || selectedItems.count < presentLinks {
                continue
            }
            fullyRemovedInodes.append(representative)
        }

        var reclaim: Int64 = 0
        var cloneBuckets: [UInt64: [DuplicateFileItem]] = [:]
        for item in fullyRemovedInodes {
            if item.isAPFSClone {
                cloneBuckets[item.cloneID, default: []].append(item)
            } else {
                reclaim += item.allocatedSizeBytes
            }
        }

        for (_, clones) in cloneBuckets {
            let refCount = Int(clones.map(\.cloneRefCount).max() ?? 1)
            let privateSum = clones.reduce(Int64(0)) { $0 + max(0, $1.privateSizeBytes) }
            if clones.count < refCount {
                reclaim += privateSum
            } else {
                let shared = clones.map { max(0, $0.allocatedSizeBytes - $0.privateSizeBytes) }.max() ?? 0
                reclaim += privateSum + shared
            }
        }
        return reclaim
    }

    public func isOriginal(_ item: DuplicateFileItem) -> Bool {
        if item.isSelected { return false }
        let unselected = items.filter { !$0.isSelected }
        if unselected.count == 1 {
            return unselected.first?.id == item.id
        }
        let oldest = items.min { ($0.modificationDate ?? .distantFuture) < ($1.modificationDate ?? .distantFuture) }
        return oldest?.id == item.id
    }

    public init(
        id: UUID = UUID(),
        fileSize: Int64,
        hashValue: String,
        items: [DuplicateFileItem]
    ) {
        self.id = id
        self.fileSize = fileSize
        self.hashValue = hashValue
        self.items = items
    }
}

public enum SmartSelectStrategy: String, CaseIterable, Identifiable, Sendable {
    case keepOldest
    case keepNewest
    case selectAll
    case deselectAll

    public var id: String { rawValue }

    public var localizedTitle: String {
        switch self {
        case .keepOldest: return "duplicate_select_keep_oldest".localized
        case .keepNewest: return "duplicate_select_keep_newest".localized
        case .selectAll: return "duplicate_select_all".localized
        case .deselectAll: return "duplicate_deselect_all".localized
        }
    }
}
