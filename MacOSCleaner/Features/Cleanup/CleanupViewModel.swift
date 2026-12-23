import Foundation
import Observation
import OSLog
import AppKit

@MainActor
@Observable
public final class CleanupViewModel {
    public let coordinator: CleanupCoordinator
    public let itemManager: CleanupItemManager
    public var options = CleanupOptions()

    public var state: CleanupState { coordinator.state }
    public var currentStep: Int { coordinator.currentStep }
    public var totalSteps: Int { coordinator.totalSteps }
    public var stepTitle: String { coordinator.stepTitle }
    public var items: [CleanupPreviewItem] { itemManager.items }
    public var totalFreedBytes: Int64 { coordinator.totalFreedBytes }
    public var apfsDeltaBytes: Int64? { coordinator.apfsDeltaBytes }
    public var usedPermanentDeletion: Bool { coordinator.usedPermanentDeletion }
    public var cleanedItems: [CleanupResultItem] { coordinator.cleanedItems }
    public var skippedItems: [SkippedCleanupItem] { coordinator.skippedItems }
    public var lastError: String? { coordinator.lastError }
    public var scriptLogs: [String] { coordinator.scriptLogs }
    public var showStarHint = false
    public var selectedItemId: UUID? {
        get { itemManager.selectedItemId }
        set { itemManager.selectedItemId = newValue }
    }
    public var selectedSizeBytes: Int64 { itemManager.selectedSizeBytes }
    public var hasSelectedItems: Bool { itemManager.hasSelectedItems }
    public var selectedItem: CleanupPreviewItem? { itemManager.selectedItem }

    public let settings: AppSettings

    public init(engine: CleanupEngine, journal: TransactionJournal, settings: AppSettings, trashManager: TrashManager = TrashManager()) {
        self.settings = settings
        let itemManager = CleanupItemManager()
        self.itemManager = itemManager
        self.coordinator = CleanupCoordinator(
            engine: engine,
            journal: journal,
            settings: settings,
            trashManager: trashManager,
            itemManager: itemManager
        )
    }

    @MainActor
    public func cancel() {
        coordinator.cancel()
    }

    @MainActor
    public func startScan() {
        showStarHint = false
        var scanOptions = options
        scanOptions.projectArtifactsOlderThanDays = settings.projectArtifactsOlderThanDays
        scanOptions.largeFileMinBytes = settings.largeFileSizeThreshold.rawValue
        coordinator.startScan(options: scanOptions)
    }

    @MainActor
    public func executeCleanup() {
        var cleanupOptions = options
        cleanupOptions.projectArtifactsOlderThanDays = settings.projectArtifactsOlderThanDays
        coordinator.executeCleanup(options: cleanupOptions)
    }

    @MainActor
    public func reset() {
        showStarHint = false
        coordinator.reset()
        options = CleanupOptions()
    }

    /// Shown once after the first cleanup that freed items; survives sidebar tab switches while on `.completed`.
    public func presentStarHintIfFirstCleanup() {
        guard state == .completed,
              !cleanedItems.isEmpty,
              !settings.hasShownStarHint else { return }
        settings.hasShownStarHint = true
        showStarHint = true
    }

    public func dismissStarHint() {
        showStarHint = false
    }

    public func toggleSelection(for itemId: UUID) {
        itemManager.toggleSelection(for: itemId)
    }

    public func updateAllSelection(isSelected: Bool) {
        itemManager.updateAllSelection(isSelected: isSelected)
    }

    public func toggleCategoryExpansion(_ categoryId: UUID) {
        itemManager.toggleCategoryExpansion(categoryId)
    }

    public func showAllItems(_ categoryId: UUID) {
        itemManager.showAllItems(categoryId)
    }

    public func visibleItems(for categoryId: UUID) -> [CleanupPreviewItem] {
        itemManager.visibleItems(for: categoryId)
    }

    public func hasMoreItems(_ categoryId: UUID) -> Bool {
        itemManager.hasMoreItems(categoryId)
    }

    public func remainingCount(_ categoryId: UUID) -> Int {
        itemManager.remainingCount(categoryId)
    }

    public func isExpanded(_ categoryId: UUID) -> Bool {
        itemManager.expandedCategoryIds.contains(categoryId)
    }
}
