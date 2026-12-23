import Foundation
import OSLog

private extension Logger {
    static let itemManager = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "CleanupItemManager")
}

@Observable
public final class CleanupItemManager {
    public var items: [CleanupPreviewItem] = []
    public var selectedItemId: UUID? = nil
    public var expandedCategoryIds: Set<UUID> = []
    public var showingAllIds: Set<UUID> = []

    private let maxVisibleItems = 50
    private var parentIndexByLabel: [String: Int] = [:]
    private var childPathsByParent: [String: Set<String>] = [:]

    public init() {}

    public var selectedItem: CleanupPreviewItem? {
        guard let id = selectedItemId else { return nil }
        for item in items {
            if item.id == id { return item }
            if let child = item.children.first(where: { $0.id == id }) {
                return child
            }
        }
        return nil
    }

    public var selectedSizeBytes: Int64 {
        var seenPaths = Set<String>()
        return items.reduce(0) { $0 + Self.selectedSizeBytes(for: $1, seenPaths: &seenPaths) }
    }

    public var hasSelectedItems: Bool {
        items.contains { item in
            if item.children.isEmpty {
                return item.isSelected && item.isDeletable
            }
            return item.children.contains { $0.isSelected && $0.isDeletable }
        }
    }

    // MARK: - File Item Append (new hierarchical flow)

    public func appendFileItem(
        path: String,
        sizeBytes: Int64,
        modificationDate: Date?,
        isDirectory: Bool,
        category: String,
        parentName: String?,
        isSelected: Bool = true,
        isCommandBacked: Bool = false,
        description: String? = nil,
        isSizeUnknown: Bool = false
    ) {
        let normalizedPath = Self.normalizePath(path)
        let sizeMB = Int(sizeBytes / (1024 * 1024))
        let risk = Self.combinedRisk(path: normalizedPath, category: category, parentName: parentName)

        let newItem = CleanupPreviewItem(
            label: Self.shortLabel(from: normalizedPath),
            sizeMB: sizeMB,
            sizeBytes: sizeBytes,
            risk: risk,
            isSelected: isSelected,
            isDeletable: true,
            description: description,
            path: normalizedPath,
            modificationDate: modificationDate,
            category: category,
            isCommandBacked: isCommandBacked,
            isSizeUnknown: isSizeUnknown
        )

        let targetParent = parentName ?? category

        if let idx = parentIndex(for: targetParent) {
            guard childPathsByParent[targetParent, default: []].insert(normalizedPath).inserted else {
                return
            }
            items[idx].children.append(newItem)
            items[idx].sizeMB += sizeMB
            items[idx].sizeBytes += sizeBytes
            if isSelected {
                items[idx].isSelected = true
            }
        } else {
            childPathsByParent[targetParent] = [normalizedPath]
            let parent = CleanupPreviewItem(
                label: targetParent,
                sizeMB: sizeMB,
                sizeBytes: sizeBytes,
                risk: Self.determineRisk(for: targetParent),
                isSelected: isSelected,
                isDeletable: true,
                children: [newItem]
            )
            parentIndexByLabel[targetParent] = items.count
            items.append(parent)
        }
    }

    public func selectedLeafEntries(underParentLabel label: String) -> [(url: URL, sizeBytes: Int64, isSizeUnknown: Bool)] {
        guard let idx = parentIndex(for: label) else { return [] }
        return items[idx].children.compactMap { child in
            guard child.isSelected, let path = child.path else { return nil }
            let url = NormalizedPath.url((path as NSString).expandingTildeInPath)
            return (url: url, sizeBytes: child.sizeBytes, isSizeUnknown: child.isSizeUnknown)
        }
    }

    /// Selected leaf paths under a parent preview group (Trash, Old Backups, …).
    public func selectedLeafURLs(underParentLabel label: String) -> [URL] {
        guard let parent = items.first(where: { $0.label == label }) else { return [] }
        return parent.children.compactMap { child in
            guard child.isSelected, let path = child.path else { return nil }
            return NormalizedPath.url((path as NSString).expandingTildeInPath)
        }
    }

    public func allSelectedPaths() -> Set<String> {
        var paths = Set<String>()
        for parent in items {
            for child in parent.children {
                if child.isSelected, let p = child.path {
                    paths.insert(Self.selectionKey(p))
                }
            }
        }
        return paths
    }

    public func setSelection(underParentLabel label: String, isSelected: Bool) {
        guard let idx = items.firstIndex(where: { $0.label == label }) else { return }
        updateItemSelection(&items[idx], isSelected: isSelected)
    }

    // MARK: - Legacy Preview Item Append (backward compatibility)

    public func appendPreviewItem(_ label: String, size: Int, deletable: Bool, parentName: String?, description: String?) {
        let risk = deletable ? Self.determineRisk(for: label) : .protected
        let sizeBytes = Int64(size) * 1024 * 1024
        let newItem = CleanupPreviewItem(
            label: label,
            sizeMB: size,
            sizeBytes: sizeBytes,
            risk: risk,
            isSelected: deletable,
            isDeletable: deletable,
            description: description
        )

        if let parentName = parentName, !parentName.isEmpty {
            if let idx = parentIndex(for: parentName) {
                if !items[idx].children.contains(where: { $0.label == label }) {
                    if deletable && !items[idx].children.isEmpty {
                        items[idx].sizeMB = max(items[idx].sizeMB, size)
                        items[idx].sizeBytes = max(items[idx].sizeBytes, sizeBytes)
                    } else {
                        items[idx].children.append(newItem)
                        if deletable {
                            let deletableChildren = items[idx].children.filter(\.isDeletable)
                            items[idx].sizeMB = deletableChildren.reduce(0) { $0 + $1.sizeMB }
                            items[idx].sizeBytes = deletableChildren.reduce(0) { $0 + $1.sizeBytes }
                            items[idx].isSelected = true
                        }
                    }
                }
            } else {
                let parent = CleanupPreviewItem(
                    label: parentName,
                    sizeMB: deletable ? size : 0,
                    sizeBytes: deletable ? sizeBytes : 0,
                    risk: Self.determineRisk(for: parentName),
                    isSelected: deletable,
                    isDeletable: true,
                    children: [newItem]
                )
                parentIndexByLabel[parentName] = items.count
                items.append(parent)
            }
        } else {
            if let idx = items.firstIndex(where: { $0.label == label }) {
                if items[idx].children.isEmpty {
                    items[idx].sizeMB = max(items[idx].sizeMB, size)
                    items[idx].sizeBytes = max(items[idx].sizeBytes, sizeBytes)
                }
            } else {
                items.append(newItem)
            }
        }
    }

    // MARK: - Selection

    public func toggleSelection(for itemId: UUID) {
        if let idx = items.firstIndex(where: { $0.id == itemId }) {
            if Self.requiresIndividualSelection(items[idx]) {
                let anySelected = items[idx].isSelected || items[idx].children.contains(where: \.isSelected)
                updateItemSelection(&items[idx], isSelected: false)
                if !anySelected {
                    // Parent click must not mass-select irreplaceable user data.
                    items[idx].isSelected = false
                }
                return
            }
            let newValue = !items[idx].isSelected
            updateItemSelection(&items[idx], isSelected: newValue)
        } else {
            for i in items.indices {
                if let childIdx = items[i].children.firstIndex(where: { $0.id == itemId }) {
                    items[i].children[childIdx].isSelected.toggle()
                    let allSelected = items[i].children.allSatisfy { $0.isSelected }
                    let noneSelected = items[i].children.allSatisfy { !$0.isSelected }
                    items[i].isSelected = allSelected || !noneSelected
                    return
                }
            }
        }
    }

    public func updateAllSelection(isSelected: Bool) {
        for i in items.indices {
            if isSelected {
                selectSafeItems(&items[i])
            } else {
                updateItemSelection(&items[i], isSelected: false)
            }
        }
    }

    private func selectSafeItems(_ item: inout CleanupPreviewItem) {
        guard item.isDeletable else { return }
        if item.children.isEmpty {
            item.isSelected = item.risk == .safe || item.risk == .rebuildable
            return
        }
        for i in item.children.indices {
            selectSafeItems(&item.children[i])
        }
        item.isSelected = item.children.contains(where: \.isSelected)
    }

    private static func requiresIndividualSelection(_ item: CleanupPreviewItem) -> Bool {
        let category = CleanupCategory.from(previewLabel: item.label)
        if category == .iosBackups || category == .largeFiles {
            return true
        }
        let label = item.label.lowercased()
        return label.contains("ios backup") || label.contains("mobilesync")
    }

    public func selectedCleanupCategories(from categories: [CleanupCategory]) -> [CleanupCategory] {
        let selectedLabels = Set(items.filter { item in
            if item.children.isEmpty {
                return item.isSelected
            } else {
                return item.children.contains(where: \.isSelected)
            }
        }.map(\.label))

        return categories.filter { category in
            !category.previewLabels.isDisjoint(with: selectedLabels)
        }
    }

    // MARK: - Expansion

    public func toggleCategoryExpansion(_ categoryId: UUID) {
        if expandedCategoryIds.contains(categoryId) {
            expandedCategoryIds.remove(categoryId)
        } else {
            expandedCategoryIds.insert(categoryId)
        }
    }

    public func showAllItems(_ categoryId: UUID) {
        showingAllIds.insert(categoryId)
    }

    public func visibleItems(for categoryId: UUID) -> [CleanupPreviewItem] {
        guard let idx = items.firstIndex(where: { $0.id == categoryId }) else { return [] }
        if showingAllIds.contains(categoryId) {
            return items[idx].children
        }
        return Array(items[idx].children.prefix(maxVisibleItems))
    }

    public func hasMoreItems(_ categoryId: UUID) -> Bool {
        guard let idx = items.firstIndex(where: { $0.id == categoryId }) else { return false }
        return items[idx].children.count > maxVisibleItems && !showingAllIds.contains(categoryId)
    }

    public func remainingCount(_ categoryId: UUID) -> Int {
        guard let idx = items.firstIndex(where: { $0.id == categoryId }) else { return 0 }
        return max(0, items[idx].children.count - maxVisibleItems)
    }

    // MARK: - Clear

    public func clear() {
        items = []
        parentIndexByLabel = [:]
        childPathsByParent = [:]
        selectedItemId = nil
        expandedCategoryIds = []
        showingAllIds = []
    }

    // MARK: - Private

    private func parentIndex(for label: String) -> Int? {
        if let idx = parentIndexByLabel[label], items.indices.contains(idx), items[idx].label == label {
            return idx
        }
        if let idx = items.firstIndex(where: { $0.label == label }) {
            parentIndexByLabel[label] = idx
            return idx
        }
        return nil
    }

    private func updateItemSelection(_ item: inout CleanupPreviewItem, isSelected: Bool) {
        guard item.isDeletable else { return }
        item.isSelected = isSelected
        for i in item.children.indices {
            updateItemSelection(&item.children[i], isSelected: isSelected)
        }
    }

    private static func selectedSizeBytes(for item: CleanupPreviewItem, seenPaths: inout Set<String>) -> Int64 {
        if item.children.isEmpty {
            guard item.isSelected else { return 0 }
            if let path = item.path {
                let normalized = normalizePath(path)
                guard seenPaths.insert(normalized).inserted else { return 0 }
            }
            return item.sizeBytes
        }

        return item.children.reduce(0) { $0 + selectedSizeBytes(for: $1, seenPaths: &seenPaths) }
    }

    static func selectionKey(_ path: String) -> String {
        if path.hasPrefix("command://") {
            return path
        }
        return NormalizedPath.key(NormalizedPath.url((path as NSString).expandingTildeInPath))
    }

    private static func normalizePath(_ path: String) -> String {
        selectionKey(path)
    }

    static func shortLabel(from path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let expanded = path.replacingOccurrences(of: "~", with: home)
        let components = (expanded as NSString).pathComponents
        if components.count >= 2 {
            return components.suffix(2).joined(separator: "/")
        }
        return (path as NSString).lastPathComponent
    }

    static func combinedRisk(path: String, category: String, parentName: String?) -> OperationRisk {
        let risks = [determineRisk(for: path), determineRisk(for: category), parentName.map(determineRisk(for:))].compactMap { $0 }
        if risks.contains(.userData) { return .userData }
        if risks.contains(.protected) { return .protected }
        if risks.contains(.rebuildable) { return .rebuildable }
        return .safe
    }

    static func determineRisk(for label: String) -> OperationRisk {
        if let category = CleanupCategory.from(previewLabel: label) {
            if CleanupCategory.reviewOnly.contains(category) || category == .timeMachineSnapshots {
                return .userData
            }
            if category == .xcode || category == .androidCaches || category == .androidSDK || category == .gradleMaven {
                return .rebuildable
            }
        }

        let l = label.lowercased()

        // Time Machine / iOS backups / AI models / installers / large files — user data (opt-in)
        if l.contains("time machine") || l.contains("tmutil") { return .userData }
        if l.contains("ios backup") || l.contains("mobilesync") { return .userData }
        if l.contains("ollama") || l.contains("huggingface") || l.contains("lm studio")
            || l.contains("lm-studio") || l.contains("/jan") || l.hasSuffix("/jan")
            || l.contains("ai models") || l.contains("mlx") || l.contains("whisper")
            || l.contains("vllm") || l.contains("torch") || l.contains("diffusionbee") {
            return .userData
        }
        if l.contains("installer") || l.hasSuffix(".dmg") || l.hasSuffix(".pkg")
            || l.hasSuffix(".iso") || l.hasSuffix(".ipsw") || l.contains("large file") {
            return .userData
        }
        // Xcode / Android / Gradle / CocoaPods specs / Deno deps — rebuildable caches
        if l.contains("xcode") || l.contains("android") || l.contains("gradle")
            || l.contains("cocoapods/repos") || l.contains(".deno/deps") {
            return .rebuildable
        }

        // All others — safe (auto-regenerated caches)
        return .safe
    }
}
