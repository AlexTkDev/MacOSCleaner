import Foundation
import Observation
import OSLog
import AppKit
import os

private extension Logger {
    static let coordinator = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "CleanupCoordinator")
}

/// Thread-safe FIFO buffer that collects high-frequency engine events off `@MainActor`
/// so the UI applies them in periodic batches instead of spawning a main-actor task per item.
public final class CleanupEventBatcher: Sendable {
    private let buffer = OSAllocatedUnfairLock<[CleanupEngineEvent]>(initialState: [])

    public init() {}

    public func append(_ event: CleanupEngineEvent) {
        buffer.withLock { $0.append(event) }
    }

    public func drain() -> [CleanupEngineEvent] {
        buffer.withLock { events in
            guard !events.isEmpty else { return [] }
            let batch = events
            events.removeAll(keepingCapacity: true)
            return batch
        }
    }
}

@MainActor
@Observable
public final class CleanupCoordinator {
    private let stateMachine = CleanupStateMachine()
    private let engine: CleanupEngine
    private let journal: TransactionJournal
    private let settings: AppSettings
    private let trashManager: TrashManager
    private let itemManager: CleanupItemManager
    private let notifier: CleanupNotifier
    private let trashDirectoryURL: URL
    private let availableCapacityProvider: @Sendable () -> Int64?
    private let policyProvider: @Sendable () -> ScanResourcePolicy
    private var currentTask: Task<Void, Never>?
    private var activeFlushTask: Task<Void, Never>?
    private var activeRunID = UUID()

    public var state: CleanupState { stateMachine.state }
    public var currentStep: Int = 0
    public var totalSteps: Int = 1
    public var stepTitle: String = ""
    public var totalFreedBytes: Int64 = 0
    public var apfsDeltaBytes: Int64? = nil
    public var usedPermanentDeletion: Bool = false
    public var cleanedItems: [CleanupResultItem] = []
    public var skippedItems: [SkippedCleanupItem] = []
    public var lastError: String? = nil
    public var scriptLogs: [String] = []

    public init(
        engine: CleanupEngine,
        journal: TransactionJournal,
        settings: AppSettings,
        trashManager: TrashManager = TrashManager(),
        itemManager: CleanupItemManager,
        notifier: CleanupNotifier = CleanupNotifier(),
        trashDirectoryURL: URL? = nil,
        availableCapacityProvider: (@Sendable () -> Int64?)? = nil,
        policyProvider: (@Sendable () -> ScanResourcePolicy)? = nil
    ) {
        self.engine = engine
        self.journal = journal
        self.settings = settings
        self.trashManager = trashManager
        self.itemManager = itemManager
        self.notifier = notifier
        self.trashDirectoryURL = trashDirectoryURL ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        self.availableCapacityProvider = availableCapacityProvider ?? { Self.currentAPFSAvailableBytes() }
        self.policyProvider = policyProvider ?? { ScanResourcePolicyCenter.shared.currentPolicy() }
    }

    @MainActor
    public func cancel() {
        activeRunID = UUID()
        activeFlushTask?.cancel()
        activeFlushTask = nil
        currentTask?.cancel()
        currentTask = nil
        do {
            try stateMachine.transition(to: .cancelled)
        } catch {
            Logger.coordinator.error("Failed to transition to cancelled: \(error.localizedDescription)")
        }
        Logger.coordinator.info("Cleanup cancelled by user")
    }

    @MainActor
    private func startFlushTask(
        batcher: CleanupEventBatcher,
        policy: ScanResourcePolicy,
        runID: UUID
    ) -> Task<Void, Never> {
        activeFlushTask?.cancel()
        let task = Task.detached(priority: policy.taskPriority) { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { break }
                let batch = batcher.drain()
                if !batch.isEmpty {
                    await MainActor.run { [weak self] in
                        guard let self, self.activeRunID == runID else { return }
                        self.applyEngineEvents(batch)
                    }
                }
            }
        }
        activeFlushTask = task
        return task
    }

    private nonisolated func stopAndDrain(
        flushTask: Task<Void, Never>,
        batcher: CleanupEventBatcher
    ) async -> [CleanupEngineEvent] {
        flushTask.cancel()
        await flushTask.value
        return batcher.drain()
    }

    @MainActor
    public func startScan(options: CleanupOptions) {
        currentTask?.cancel()

        let runID = UUID()
        activeRunID = runID

        let policy = policyProvider()
        let emptyTrash = settings.emptyTrashDuringCleanup
        let showNotifications = settings.showNotifications
        var scanOptions = options
        scanOptions.largeFileMinBytes = settings.largeFileSizeThreshold.rawValue
        let categories = scanOptions.scanCategories()
        let engine = self.engine
        let trashManager = self.trashManager
        let trashURL = self.trashDirectoryURL
        let trashLabel = "trash_user_label".localized
        let batcher = CleanupEventBatcher()
        let flushTask = startFlushTask(batcher: batcher, policy: policy, runID: runID)

        currentTask = Task.detached(priority: policy.taskPriority) { [weak self] in
            guard let self else {
                flushTask.cancel()
                return
            }

            await ScanResourcePolicy.$active.withValue(policy) {
                await ScanActivity.run(policy: policy, reason: "Cleanup scan") {
                    do {
                        if emptyTrash {
                            try await trashManager.requestTrashAccess()
                        }
                        try Task.checkCancellation()

                        try await MainActor.run {
                            guard self.activeRunID == runID else { throw CancellationError() }
                            try self.stateMachine.transition(to: .scanning)
                            self.itemManager.clear()
                            FileManager.clearSizeCache()
                            self.lastError = nil
                            self.scriptLogs = []
                            self.skippedItems = []
                        }

                        _ = try await engine.scan(categories: categories, options: scanOptions) { event in
                            batcher.append(event)
                        }

                        let remaining = await self.stopAndDrain(flushTask: flushTask, batcher: batcher)
                        let trashEntries: [(path: String, size: Int64, modified: Date?, isDir: Bool)] = emptyTrash
                            ? await Self.scanTrashEntriesOffMain(trashURL: trashURL, qos: policy.dispatchQoS)
                            : []

                        try Task.checkCancellation()

                        await MainActor.run {
                            guard self.activeRunID == runID else { return }
                            self.activeFlushTask = nil
                            if !remaining.isEmpty {
                                self.applyEngineEvents(remaining)
                            }
                            self.deselectReviewOnlyGroups()
                            if emptyTrash {
                                self.applyScannedTrashEntries(trashEntries, trashLabel: trashLabel)
                            }
                            do {
                                try self.stateMachine.transition(to: .preview)
                                self.notifier.sendScanComplete(
                                    selectedSizeBytes: self.itemManager.selectedSizeBytes,
                                    showNotifications: showNotifications
                                )
                            } catch {
                                Logger.coordinator.error("Failed to transition to preview: \(error.localizedDescription)")
                            }
                        }
                    } catch is CancellationError {
                        flushTask.cancel()
                        await flushTask.value
                    } catch let error {
                        let remaining = await self.stopAndDrain(flushTask: flushTask, batcher: batcher)
                        Logger.coordinator.error("startScan failed: \(error.localizedDescription, privacy: .public)")
                        await MainActor.run {
                            guard self.activeRunID == runID else { return }
                            self.activeFlushTask = nil
                            if !remaining.isEmpty {
                                self.applyEngineEvents(remaining)
                            }
                            self.lastError = error.localizedDescription
                            do {
                                try self.stateMachine.transition(to: .failed)
                            } catch {
                                Logger.coordinator.error("Failed to transition to failed: \(error.localizedDescription)")
                            }
                        }
                    }
                }
            }
        }
    }

    @MainActor
    public func executeCleanup(options: CleanupOptions) {
        currentTask?.cancel()

        let runID = UUID()
        activeRunID = runID

        let policy = policyProvider()
        let emptyTrash = settings.emptyTrashDuringCleanup
        let bypassTrash = settings.bypassTrashOnUninstall
        let showNotifications = settings.showNotifications
        let trashLabel = "trash_user_label".localized
        let isTrashSelected = itemManager.items.first(where: { $0.label == trashLabel })?.isSelected ?? false
        let categories = itemManager.selectedCleanupCategories(from: options.categories())
        let safeCategories = categories.filter { !CleanupCategory.reviewOnly.contains($0) }
        let selectedPaths = itemManager.allSelectedPaths()
        struct ReviewTarget: Sendable {
            let category: CleanupCategory
            let entries: [(url: URL, sizeBytes: Int64, isSizeUnknown: Bool)]
        }
        var selectedReviewTargets: [ReviewTarget] = []
        for category in CleanupCategory.reviewOnly {
            let entries = self.selectedReviewLeafEntries(for: category)
            if !entries.isEmpty {
                selectedReviewTargets.append(ReviewTarget(category: category, entries: entries))
            }
        }
        let scannedBytes = itemManager.selectedSizeBytes
        let scopeName = CleanupCategory.historyScopeName(
            for: safeCategories + selectedReviewTargets.map(\.category)
        )
        let selectedTrash: [URL] = isTrashSelected
            ? itemManager.selectedLeafURLs(underParentLabel: trashLabel)
            : []

        let engine = self.engine
        let journal = self.journal
        let trashManager = self.trashManager
        let availableCapacityProvider = self.availableCapacityProvider
        let batcher = CleanupEventBatcher()
        let flushTask = startFlushTask(batcher: batcher, policy: policy, runID: runID)

        currentTask = Task.detached(priority: policy.taskPriority) { [weak self] in
            guard let self else {
                flushTask.cancel()
                return
            }

            await ScanResourcePolicy.$active.withValue(policy) {
                await ScanActivity.run(policy: policy, reason: "Cleanup execution") {
                    var records: [OperationRecord] = []
                    var trashEmptyStarted = false
                    do {
                        let quit = await AppQuitter.quit(AppQuitter.cleanupTargets())
                        try Task.checkCancellation()

                        let isImmediatePermanent = bypassTrash || emptyTrash
                        let sessionDeletionMode: OperationRecord.DeletionMode = isImmediatePermanent ? .permanent : .trash
                        let availableBefore = isImmediatePermanent ? availableCapacityProvider() : nil

                        try await MainActor.run {
                            guard self.activeRunID == runID else { throw CancellationError() }
                            try self.stateMachine.transition(to: .executing)
                            self.totalFreedBytes = 0
                            self.apfsDeltaBytes = nil
                            self.usedPermanentDeletion = isImmediatePermanent
                            self.cleanedItems = []
                            self.lastError = nil
                            self.scriptLogs = []
                            self.skippedItems = []
                            for name in quit.stillRunning {
                                self.skippedItems.append(SkippedCleanupItem(
                                    label: name,
                                    reason: "disk_analyzer_error_app_running".localized
                                ))
                                Logger.coordinator.warning("Still running after quit request: \(name, privacy: .public)")
                            }
                        }

                        if emptyTrash && isTrashSelected {
                            try await trashManager.requestTrashAccess()
                        }

                        var runOptions = options
                        runOptions.selectedPaths = selectedPaths
                        runOptions.bypassTrash = bypassTrash
                        FileManager.clearSizeCache()
                        await engine.invalidateSizeCache()

                        let results = try await engine.run(categories: safeCategories, dryRun: false, options: runOptions) { event in
                            batcher.append(event)
                        }

                        let remaining = await self.stopAndDrain(flushTask: flushTask, batcher: batcher)

                        var hadPartialFailure = false
                        var newCleanedItems: [CleanupResultItem] = []
                        var newSkippedItems: [SkippedCleanupItem] = []
                        var accumulatedFreed: Int64 = 0

                        for result in results {
                            accumulatedFreed += result.freedBytes
                            if result.freedBytes > 0 {
                                newCleanedItems.append(CleanupResultItem(
                                    label: result.label,
                                    freedMB: result.freedMB,
                                    freedBytes: result.freedBytes,
                                    iconName: CleanupCategory.iconName(forResultLabel: result.label)
                                ))
                            }
                            if result.isPartialFailure {
                                hadPartialFailure = true
                                newSkippedItems.append(SkippedCleanupItem(
                                    label: result.label,
                                    reason: "cleanup_partial_reason".localizedWithArgs(Int64(result.removedCount), Int64(result.failedCount))
                                ))
                            }
                            records.append(OperationRecord.from(result: result, deletionMode: sessionDeletionMode))
                        }

                        try Task.checkCancellation()

                        try await MainActor.run {
                            guard self.activeRunID == runID else { throw CancellationError() }
                            self.activeFlushTask = nil
                            if !remaining.isEmpty {
                                self.applyEngineEvents(remaining)
                            }
                            self.totalFreedBytes += accumulatedFreed
                            self.cleanedItems.append(contentsOf: newCleanedItems)
                            self.skippedItems.append(contentsOf: newSkippedItems)
                            for log in self.scriptLogs {
                                if log.contains("⚠️"), log.contains("skipped") {
                                    if let item = self.parseSkippedFromLog(log) {
                                        self.skippedItems.append(item)
                                    }
                                }
                            }
                        }

                        // Move selected review-only items to Trash (or delete directly if bypassTrashOnUninstall).
                        var trashedThisRun: [URL] = []
                        for target in selectedReviewTargets {
                            let category = target.category
                            let logLabel = category.localizedTitle
                            try await MainActor.run {
                                guard self.activeRunID == runID else { throw CancellationError() }
                                self.currentStep += 1
                                self.stepTitle = category.localizedTitle
                            }
                            var freed: Int64 = 0
                            var categoryPartialFailure = false
                            var categoryFailedCount = 0
                            var categoryFinished = false
                            // Single journal point: also runs when cancellation escapes mid-category.
                            defer {
                                if categoryFinished || freed > 0 {
                                    records.append(OperationRecord(
                                        id: UUID(),
                                        itemPath: category.localizedTitle,
                                        status: categoryPartialFailure ? "partial" : "success",
                                        bytesFreed: freed,
                                        categoryCode: category.rawValue,
                                        deletionMode: sessionDeletionMode.rawValue,
                                        skipped: 0,
                                        failed: categoryFailedCount
                                    ))
                                }
                            }
                            for entry in target.entries {
                                do {
                                    try Task.checkCancellation()
                                    let size: Int64
                                    var sizeUnknown = false
                                    if entry.sizeBytes > 0 && !entry.isSizeUnknown {
                                        size = entry.sizeBytes
                                    } else {
                                        switch await engine.measureForRemoval(entry.url.path) {
                                        case .measured(let measured):
                                            size = measured
                                        case .timedOut:
                                            size = 0
                                            sizeUnknown = true
                                        }
                                    }
                                    let policy = DeletionPolicy.forReviewItem(
                                        category: category,
                                        path: entry.url.path,
                                        home: engine.homePath
                                    )
                                    if bypassTrash {
                                        try await trashManager.removeItem(at: entry.url, bypassTrash: true, policy: policy)
                                    } else {
                                        let trashed = try await trashManager.trashItem(at: entry.url, policy: policy)
                                        trashedThisRun.append(trashed)
                                    }
                                    freed += size
                                    if sizeUnknown {
                                        let line = FileCleanupActor.removedSizeUnknownLog(entry.url.path)
                                        await MainActor.run {
                                            guard self.activeRunID == runID else { return }
                                            self.scriptLogs.append(line)
                                        }
                                    }
                                } catch is CancellationError {
                                    throw CancellationError()
                                } catch {
                                    categoryPartialFailure = true
                                    categoryFailedCount += 1
                                    hadPartialFailure = true
                                    let skipped = SkippedCleanupItem(
                                        label: entry.url.lastPathComponent,
                                        reason: Self.skipReason(for: error)
                                    )
                                    try await MainActor.run {
                                        guard self.activeRunID == runID else { throw CancellationError() }
                                        self.skippedItems.append(skipped)
                                    }
                                    Logger.coordinator.error("\(logLabel, privacy: .public) delete failed: \(error.localizedDescription, privacy: .public)")
                                }
                            }
                            categoryFinished = true
                            let mb = Int(freed / (1024 * 1024))
                            let catFreed = freed
                            try await MainActor.run {
                                guard self.activeRunID == runID else { throw CancellationError() }
                                self.totalFreedBytes += catFreed
                                if catFreed > 0 {
                                    self.cleanedItems.append(CleanupResultItem(
                                        label: category.localizedTitle,
                                        freedMB: mb,
                                        freedBytes: catFreed,
                                        iconName: category.iconName
                                    ))
                                }
                            }
                        }

                        // Final step: permanently delete selected Trash children and items moved this run.
                        if emptyTrash && (isTrashSelected || !trashedThisRun.isEmpty) {
                            let selectedTrashSet = Set(selectedTrash.map { $0.standardizedFileURL.path })
                            let uniqueTrashedThisRun = trashedThisRun.filter { !selectedTrashSet.contains($0.standardizedFileURL.path) }
                            if !selectedTrash.isEmpty || !uniqueTrashedThisRun.isEmpty {
                                try await MainActor.run {
                                    guard self.activeRunID == runID else { throw CancellationError() }
                                    self.totalSteps = self.currentStep + 1
                                    self.currentStep += 1
                                    self.stepTitle = "cleanup_emptying_trash".localized
                                }
                                try await trashManager.requestTrashAccess()
                                trashEmptyStarted = true
                                let deletedBytes = selectedTrash.isEmpty
                                    ? 0
                                    : try await trashManager.permanentlyDelete(urls: selectedTrash, measureFreed: true)
                                if !uniqueTrashedThisRun.isEmpty {
                                    // Freed bytes for these items were already counted above; avoid a second recursive traversal.
                                    _ = try await trashManager.permanentlyDelete(urls: uniqueTrashedThisRun, measureFreed: false)
                                }
                                let deletedMB = Int(deletedBytes / (1024 * 1024))
                                try await MainActor.run {
                                    guard self.activeRunID == runID else { throw CancellationError() }
                                    self.totalFreedBytes += deletedBytes
                                    if deletedBytes > 0 {
                                        self.cleanedItems.append(CleanupResultItem(label: trashLabel, freedMB: deletedMB, freedBytes: deletedBytes, iconName: "trash"))
                                    }
                                }
                                if !selectedTrash.isEmpty {
                                    records.append(OperationRecord(
                                        id: UUID(),
                                        itemPath: trashLabel,
                                        status: "success",
                                        bytesFreed: deletedBytes,
                                        categoryCode: "trash",
                                        deletionMode: OperationRecord.DeletionMode.permanent.rawValue,
                                        skipped: 0,
                                        failed: 0
                                    ))
                                }
                            }
                        }

                        let deltaBytes: Int64?
                        if isImmediatePermanent, let before = availableBefore, let after = availableCapacityProvider() {
                            deltaBytes = max(0, after - before)
                        } else {
                            deltaBytes = nil
                        }

                        let transaction = CleanupTransaction(
                            operations: records,
                            scannedBytes: scannedBytes,
                            scopeName: scopeName
                        )
                        try await journal.log(transaction: transaction)

                        let finalPartialFailure = hadPartialFailure
                        await MainActor.run {
                            guard self.activeRunID == runID else { return }
                            self.apfsDeltaBytes = deltaBytes
                            if !self.skippedItems.isEmpty || finalPartialFailure {
                                let skippedList = self.skippedItems.map { "\($0.label) (\($0.reason))" }.joined(separator: ", ")
                                self.scriptLogs.append("⚠️ Cleanup completed with partial results. Skipped: \(skippedList)")
                                if finalPartialFailure {
                                    self.lastError = "Cleanup finished with partial failures"
                                    Logger.coordinator.warning("Cleanup completed with partial failures")
                                }
                            }

                            self.notifier.sendCleanupComplete(
                                totalFreedBytes: self.totalFreedBytes,
                                showNotifications: showNotifications
                            )

                            do {
                                try self.stateMachine.transition(to: .completed)
                            } catch {
                                Logger.coordinator.error("Failed to transition to completed: \(error.localizedDescription)")
                            }
                        }
                    } catch is CancellationError {
                        flushTask.cancel()
                        await flushTask.value
                        if !records.isEmpty {
                            let adjusted = Self.recordsForCancelledCleanup(
                                records,
                                bypassTrash: bypassTrash,
                                trashEmptyStarted: trashEmptyStarted
                            )
                            let transaction = CleanupTransaction(
                                operations: adjusted,
                                scannedBytes: scannedBytes,
                                scopeName: scopeName
                            )
                            do {
                                try await journal.log(transaction: transaction)
                            } catch {
                                Logger.coordinator.error("Failed to journal cancelled cleanup: \(error.localizedDescription, privacy: .public)")
                            }
                        }
                    } catch let error {
                        let remaining = await self.stopAndDrain(flushTask: flushTask, batcher: batcher)
                        Logger.coordinator.error("executeCleanup failed: \(error.localizedDescription, privacy: .public)")
                        await MainActor.run {
                            guard self.activeRunID == runID else { return }
                            self.activeFlushTask = nil
                            if !remaining.isEmpty {
                                self.applyEngineEvents(remaining)
                            }
                            self.lastError = error.localizedDescription
                            do {
                                try self.stateMachine.transition(to: .failed)
                            } catch {
                                Logger.coordinator.error("Failed to transition to failed: \(error.localizedDescription)")
                            }
                        }
                    }
                }
            }
        }
    }

    private func parseSkippedFromLog(_ log: String) -> SkippedCleanupItem? {
        let patterns: [(category: CleanupCategory?, keywords: [String])] = [
            (.appContainers, ["App containers"]),
            (.largeFiles, ["Large files"]),
            (.dynamicCacheDiscovery, ["Dynamic cache discovery"]),
            (.appCaches, ["App caches"]),
            (.packageManagers, ["Package managers"]),
            (.gradleMaven, ["Gradle"]),
            (.flutterDart, ["Flutter"]),
            (.xcode, ["Xcode"]),
            (.iosSimulators, ["iOS Simulators"]),
            (.androidCaches, ["Android caches"]),
            (.androidSDK, ["Android SDK"]),
            (.ideCaches, ["IDE"]),
            (.browserCaches, ["Browser caches"]),
            (.messagingMedia, ["Messaging"]),
            (.docker, ["Docker"]),
            (.languageCaches, ["Language caches"]),
            (.userLogs, ["User logs"]),
            (.systemCaches, ["System caches"]),
            (.dotfileCaches, ["Dotfile caches"]),
            (.scatteredJunk, ["Scattered junk"]),
            (.timeMachineSnapshots, ["Time Machine"]),
            (.iosBackups, ["iOS Backups"]),
            (.mailDownloads, ["Mail Downloads"]),
            (.savedAppState, ["Saved Application State"]),
            (.crashReporter, ["Crash Reporter"]),
            (.assetsV2, ["AssetsV2"]),
            (.cloudKitCache, ["CloudKit"]),
            (.swiftPMCache, ["SwiftPM"]),
            (.carthageCache, ["Carthage"]),
            (.steamCache, ["Steam"]),
            (.teamsCache, ["Teams"]),
            (.adobeCaches, ["Adobe"]),
            (.chromeExtraCaches, ["Chrome"]),
            (.sharedFileLists, ["Shared File Lists"]),
            (.photosCache, ["Photos Cache"]),
            (.garminFitbit, ["Garmin"]),
            (.oldBackups, ["Old Backups"]),
            (.aiModels, ["AI Models"]),
            (.installerPackages, ["Installer Packages"]),
            (.projectBuildArtifacts, ["Project build artifacts"]),
        ]

        guard let matched = patterns.first(where: { $0.keywords.contains(where: { log.contains($0) }) }) else {
            return nil
        }

        let label: String
        if let category = matched.category {
            label = category.localizedTitle
        } else {
            label = matched.keywords[0]
        }

        let reason: String
        if let range = log.range(of: "— ") {
            let afterDash = log[range.upperBound...]
            if let skippedRange = afterDash.range(of: ", skipped") {
                reason = String(afterDash[..<skippedRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            } else {
                reason = String(afterDash).trimmingCharacters(in: .whitespaces)
            }
        } else {
            reason = "unknown"
        }

        return SkippedCleanupItem(label: label, reason: Self.humanReadableSkipReason(from: reason))
    }

    /// Typed errors already carry a localized text; only raw system messages need guessing.
    private nonisolated static func skipReason(for error: Error) -> String {
        if error is TrashError || error is SafetyError { return error.localizedDescription }
        return humanReadableSkipReason(from: error.localizedDescription)
    }

    private nonisolated static func humanReadableSkipReason(from raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("sip") || lower.contains("operation not permitted") || lower.contains("eperm") {
            return "cleanup_skip_reason_sip".localized
        }
        if lower.contains("permission denied") || lower.contains("eacces") || lower.contains("root") || lower.contains("admin") {
            return "cleanup_skip_reason_permission".localized
        }
        if lower.contains("in use") || lower.contains("busy") || lower.contains("ebusy") {
            return "cleanup_skip_reason_in_use".localized
        }
        return raw
    }

    @MainActor
    public func reset() {
        activeRunID = UUID()
        activeFlushTask?.cancel()
        activeFlushTask = nil
        currentTask?.cancel()
        currentTask = nil
        stateMachine.reset()
        itemManager.clear()
        cleanedItems = []
        skippedItems = []
        totalFreedBytes = 0
        apfsDeltaBytes = nil
        usedPermanentDeletion = false
        currentStep = 0
        stepTitle = ""
        lastError = nil
        scriptLogs = []
    }

    @MainActor
    private func deselectReviewOnlyGroups() {
        for category in CleanupCategory.reviewOnly {
            for label in category.previewLabels {
                itemManager.setSelection(underParentLabel: label, isSelected: false)
            }
        }
    }

    @MainActor
    private func selectedReviewLeafEntries(for category: CleanupCategory) -> [(url: URL, sizeBytes: Int64, isSizeUnknown: Bool)] {
        var entries: [(url: URL, sizeBytes: Int64, isSizeUnknown: Bool)] = []
        var seen = Set<String>()
        for label in category.previewLabels {
            for entry in itemManager.selectedLeafEntries(underParentLabel: label) {
                if seen.insert(NormalizedPath.key(entry.url)).inserted {
                    entries.append(entry)
                }
            }
        }
        return entries
    }

    private nonisolated static func scanTrashEntriesOffMain(
        trashURL: URL,
        qos: DispatchQoS
    ) async -> [(path: String, size: Int64, modified: Date?, isDir: Bool)] {
        await BlockingIO.run(qos: qos) { cancelFlag in
            let fm = FileManager.default
            guard fm.fileExists(atPath: trashURL.path),
                  let contents = try? fm.contentsOfDirectory(
                    at: trashURL,
                    includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey, .contentModificationDateKey],
                    options: []
                  ) else {
                return []
            }
            var entries: [(String, Int64, Date?, Bool)] = []
            for url in contents {
                if cancelFlag.isCancelled { break }
                let size = Self.physicalDirectorySize(url)
                guard size > 0 else { continue }
                var isDir: ObjCBool = false
                fm.fileExists(atPath: url.path, isDirectory: &isDir)
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                entries.append((url.path, size, modified, isDir.boolValue))
            }
            return entries
        }
    }

    @MainActor
    private func applyScannedTrashEntries(
        _ entries: [(path: String, size: Int64, modified: Date?, isDir: Bool)],
        trashLabel: String
    ) {
        for entry in entries {
            itemManager.appendFileItem(
                path: entry.path,
                sizeBytes: entry.size,
                modificationDate: entry.modified,
                isDirectory: entry.isDir,
                category: trashLabel,
                parentName: trashLabel,
                isSelected: true
            )
        }
        if let idx = itemManager.items.firstIndex(where: { $0.label == trashLabel }) {
            itemManager.items[idx].isSelected = true
        }
    }

    nonisolated private static func physicalDirectorySize(_ url: URL) -> Int64 {
        FileManager.default.getPhysicalDirectorySize(url: url)
    }

    /// Files trashed before the empty-trash step are still in the Trash when the run is cancelled.
    /// Direct command cleanups stay permanent because those tools never move files to the Trash.
    nonisolated private static func recordsForCancelledCleanup(
        _ records: [OperationRecord],
        bypassTrash: Bool,
        trashEmptyStarted: Bool
    ) -> [OperationRecord] {
        guard !bypassTrash, !trashEmptyStarted else { return records }
        return records.map { record in
            guard record.deletionMode == OperationRecord.DeletionMode.permanent.rawValue else { return record }
            if let code = record.categoryCode,
               let category = CleanupCategory(rawValue: code),
               category.isDirectCommandCleanup {
                return record
            }
            return record.withDeletionMode(.trash)
        }
    }

    nonisolated private static func currentAPFSAvailableBytes() -> Int64? {
        let homeURL = FileManager.default.homeDirectoryForCurrentUser
        return try? homeURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage
    }

    @MainActor
    func applyEngineEvents(_ events: [CleanupEngineEvent]) {
        var newLogs: [String] = []
        for event in events {
            switch event {
            case .step(let current, let total, let title):
                self.currentStep = current
                self.totalSteps = total
                self.stepTitle = title
            case .preview(let label, let sizeMB, let deletable, let parentName, let description):
                let effectiveParent = parentName.map { CleanupCategory.localizedGroupTitle(for: $0) }
                Logger.coordinator.debug("Preview event: label=\(label, privacy: .public), size=\(sizeMB), parent=\(effectiveParent ?? "none", privacy: .public), description=\(description ?? "none", privacy: .public)")
                self.itemManager.appendPreviewItem(label, size: sizeMB, deletable: deletable, parentName: effectiveParent, description: description)
            case .result(let label, let freedMB):
                Logger.coordinator.debug("Result event: label=\(label, privacy: .public), freed=\(freedMB)")
                if freedMB > 0 {
                    self.itemManager.appendPreviewItem(label, size: freedMB, deletable: true, parentName: nil, description: nil)
                }
            case .categoryResult(let category, let label, let freedMB):
                Logger.coordinator.debug("CategoryResult event: cat=\(category), label=\(label, privacy: .public), freed=\(freedMB)")
                if freedMB > 0, !hasPathBackedPreviewItems(for: category, label: label) {
                    self.itemManager.appendPreviewItem(label, size: freedMB, deletable: true, parentName: category, description: nil)
                }
            case .log(let message):
                newLogs.append(message)
            case .fileItem(let path, let sizeBytes, let modificationDate, let isDirectory, let category, let parentName, let isSelected, let isCommandBacked, let description, let isSizeUnknown):
                let localizedCategory = CleanupCategory.localizedGroupTitle(for: category)
                let effectiveParent = parentName.map { CleanupCategory.localizedGroupTitle(for: $0) } ?? localizedCategory
                self.itemManager.appendFileItem(
                    path: path,
                    sizeBytes: sizeBytes,
                    modificationDate: modificationDate,
                    isDirectory: isDirectory,
                    category: localizedCategory,
                    parentName: effectiveParent,
                    isSelected: isSelected,
                    isCommandBacked: isCommandBacked,
                    description: description,
                    isSizeUnknown: isSizeUnknown
                )
            }
        }
        if !newLogs.isEmpty {
            self.scriptLogs.append(contentsOf: newLogs)
        }
    }

    @MainActor
    private func hasPathBackedPreviewItems(for category: String, label: String) -> Bool {
        itemManager.items.contains { item in
            let matchesCategory = item.label == category
                || CleanupCategory.localizedGroupTitle(for: item.label) == category
                || item.label == label
            guard matchesCategory else { return false }
            return item.children.contains { $0.path != nil }
        }
    }
}
