import Foundation
import Observation
import OSLog

private extension Logger {
    static let uninstallerVM = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "UninstallerViewModel")
}

public enum AppSortOption: String, CaseIterable, Identifiable, Sendable {
    case sizeDescending
    case lastUsedOldest
    case nameAscending

    public var id: String { rawValue }

    public var localizedTitle: String {
        switch self {
        case .sizeDescending: return "uninstaller_sort_size".localized
        case .lastUsedOldest: return "uninstaller_sort_last_used".localized
        case .nameAscending: return "uninstaller_sort_name".localized
        }
    }
}

public enum AppFilterOption: Hashable, Identifiable, Sendable {
    case all
    case unused(months: Int)
    case intelOnly

    public var id: String {
        switch self {
        case .all: return "all"
        case .unused(let months): return "unused-\(months)"
        case .intelOnly: return "intel"
        }
    }

    public var localizedTitle: String {
        switch self {
        case .all: return "uninstaller_filter_all".localized
        case .unused(let months): return String(format: "uninstaller_filter_unused".localized, Int64(months))
        case .intelOnly: return "uninstaller_filter_intel".localized
        }
    }

    public static let chips: [AppFilterOption] = [.all, .unused(months: 3), .unused(months: 6), .unused(months: 12), .intelOnly]
}

@MainActor
@Observable
public final class UninstallerViewModel {
    public let service: UninstallerService

    // Applications tab state
    var selectedTab: UninstallerTab = .applications
    public var allApps: [UninstallerService.AppInfo] = []
    public var selectedApp: UninstallerService.AppInfo?
    public var searchText = ""
    public var sortOption: AppSortOption = .sizeDescending
    public var filterOption: AppFilterOption = .all
    public var isLoading = false
    public var isUninstalling = false
    public var uninstallingAppName = ""
    public var isDeepScanning = false
    public var deepScanCompleted = 0
    public var deepScanTotal = 0
    public var expandedConfidenceTiers: Set<ConfidenceTier> = [.guaranteed, .veryLikely]
    public var selectedVersionID: UUID? = nil
    public var postUninstallReport: VerificationReport? = nil
    public var showingPostUninstallSheet = false
    public var uninstallErrorMessage: String? = nil
    public var showingUninstallErrorAlert = false
    public var uninstallErrorShowsPermissionActions = false
    public var showingRestartBanner = false
    public var isSpotlightAvailable: Bool = true
    public var lastUpdatedAt: Date? = nil

    // Leftovers tab state
    public var orphanItems: [OrphanItem] = []
    public var isLoadingOrphans = false
    public var hasScannedOrphans = false
    public var orphanScanProgressMessage = ""
    public var orphanSearchText = ""
    public var orphanFilterTier: ConfidenceTier? = nil
    public var expandedOrphanIDs: Set<UUID> = []
    public var expandedOrphanGroupIDs: Set<String> = []
    public var isCleaningOrphans = false
    public var orphanErrorMessage: String? = nil
    public var showingOrphanErrorAlert = false

    private var deepScanCache: [String: UninstallerService.AppInfo] = [:]
    private var activeScanIndex: ResidualScanIndex?
    private var scanTask: Task<Void, Never>?
    private var priorityDeepScanTask: Task<Void, Never>?
    private var orphanScanTask: Task<Void, Never>?
    private let discoverAppsHandler: (@Sendable () async throws -> [UninstallerService.AppInfo])?
    private let deepScanHandler: (@Sendable (UninstallerService.AppInfo, ScanMode) async throws -> UninstallerService.AppInfo)?
    private let journal: TransactionJournal

    public init(
        service: UninstallerService = UninstallerService(),
        discoverAppsHandler: (@Sendable () async throws -> [UninstallerService.AppInfo])? = nil,
        deepScanHandler: (@Sendable (UninstallerService.AppInfo, ScanMode) async throws -> UninstallerService.AppInfo)? = nil,
        journal: TransactionJournal = TransactionJournal()
    ) {
        self.service = service
        self.discoverAppsHandler = discoverAppsHandler
        self.deepScanHandler = deepScanHandler
        self.journal = journal
    }

    public var searchFilteredApps: [UninstallerService.AppInfo] {
        if searchText.isEmpty {
            return allApps
        }
        return allApps.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    public var filteredApps: [UninstallerService.AppInfo] {
        Self.sorted(Self.filtered(searchFilteredApps, by: filterOption), by: sortOption)
    }

    public func filterCount(for option: AppFilterOption) -> Int {
        Self.filtered(searchFilteredApps, by: option).count
    }

    public func filterBytes(for option: AppFilterOption) -> Int64 {
        Self.filtered(searchFilteredApps, by: option).reduce(0) { $0 + $1.totalSize }
    }

    public var visibleFilterOptions: [AppFilterOption] {
        AppFilterOption.chips.filter { option in
            if case .all = option { return true }
            return filterCount(for: option) > 0
        }
    }

    public func ensureValidFilterOption() {
        if !visibleFilterOptions.contains(filterOption) {
            filterOption = .all
        }
        syncSelectionWithVisibleApps()
    }

    public func syncSelectionWithVisibleApps() {
        guard let selectedApp else { return }
        let visible = filteredApps.contains { $0.id == selectedApp.id || sameAppURL($0.url, selectedApp.url) }
        if !visible {
            self.selectedApp = nil
            selectedVersionID = nil
        }
    }

    public var filteredAppsTotalBytes: Int64 {
        var total: Int64 = 0
        for app in filteredApps {
            if app.scanState == .deepScanned {
                total += app.totalSize
            } else {
                total += app.size
            }
        }
        return total
    }

    public func setRelatedFilesSelection(in app: UninstallerService.AppInfo, tier: ConfidenceTier, selected: Bool) {
        updateApp(app) { current in
            for index in current.relatedFiles.indices where current.relatedFiles[index].confidence == tier {
                current.relatedFiles[index].isSelected = selected
            }
        }
    }

    private func updateApp(_ app: UninstallerService.AppInfo, mutate: (inout UninstallerService.AppInfo) -> Void) {
        if let appIndex = allApps.firstIndex(where: { $0.id == app.id }) {
            mutate(&allApps[appIndex])
            let updated = allApps[appIndex]
            deepScanCache[NormalizedPath.key(updated.url)] = updated
            if selectedApp?.id == app.id {
                selectedApp = updated
            }
            return
        }
        if var current = selectedApp, current.id == app.id {
            mutate(&current)
            deepScanCache[NormalizedPath.key(current.url)] = current
            selectedApp = current
        }
    }

    static func filtered(_ apps: [UninstallerService.AppInfo], by option: AppFilterOption, now: Date = Date()) -> [UninstallerService.AppInfo] {
        switch option {
        case .all:
            return apps
        case .unused(let months):
            let cutoff = Calendar.current.date(byAdding: .month, value: -months, to: now) ?? now
            return apps.filter { app in
                guard let lastUsed = Self.effectiveLastUsed(app) else { return true }
                return lastUsed < cutoff
            }
        case .intelOnly:
            return apps.filter(Self.isIntelApp)
        }
    }

    static func sorted(_ apps: [UninstallerService.AppInfo], by option: AppSortOption) -> [UninstallerService.AppInfo] {
        switch option {
        case .sizeDescending:
            return apps.sorted { lhs, rhs in
                if lhs.totalSize != rhs.totalSize { return lhs.totalSize > rhs.totalSize }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        case .lastUsedOldest:
            return apps.sorted { lhs, rhs in
                let left = Self.effectiveLastUsed(lhs) ?? .distantPast
                let right = Self.effectiveLastUsed(rhs) ?? .distantPast
                if left != right { return left < right }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        case .nameAscending:
            return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    private static func effectiveLastUsed(_ app: UninstallerService.AppInfo) -> Date? {
        if let lastUsed = app.lastUsed { return lastUsed }
        return app.versions.compactMap(\.lastUsed).max()
    }

    private static func isIntelApp(_ app: UninstallerService.AppInfo) -> Bool {
        app.isIntelOnly || app.versions.contains(where: \.isIntelOnly)
    }

    public func sameAppURL(_ lhs: URL, _ rhs: URL) -> Bool {
        NormalizedPath.key(lhs) == NormalizedPath.key(rhs)
    }

    public func refreshSpotlightAvailability() {
        Task { [weak self] in
            let available = await Task.detached(priority: .utility) {
                SpotlightMetadata.isIndexingAvailable()
            }.value
            self?.isSpotlightAvailable = available
        }
    }

    public func loadAppsIfNeeded(mode: ScanMode) {
        refreshSpotlightAvailability()
        guard lastUpdatedAt == nil, allApps.isEmpty, !isLoading else { return }
        loadApps(mode: mode)
    }

    public func loadApps(mode: ScanMode) {
        scanTask?.cancel()
        priorityDeepScanTask?.cancel()
        refreshSpotlightAvailability()
        isLoading = true
        isDeepScanning = false
        deepScanCompleted = 0
        deepScanTotal = 0
        deepScanCache.removeAll()
        activeScanIndex = nil

        let discover = discoverAppsHandler
        let deepScanRunner = deepScanHandler
        let service = self.service
        let policy = ScanResourcePolicyCenter.shared.currentPolicy()

        scanTask = Task.detached(priority: policy.taskPriority) { [weak self] in
            guard let self else { return }
            await ScanResourcePolicy.$active.withValue(policy) {
                let fresh: [UninstallerService.AppInfo]
                if let discover {
                    fresh = (try? await discover()) ?? []
                } else {
                    fresh = (try? await service.scanAllApplications()) ?? []
                }
                guard !Task.isCancelled else { return }

                let total = fresh.count
                await MainActor.run {
                    self.allApps = fresh
                    self.lastUpdatedAt = Date()
                    self.isLoading = false
                    guard total > 0 else { return }
                    self.isDeepScanning = true
                    self.deepScanCompleted = 0
                    self.deepScanTotal = total
                }
                guard total > 0 else { return }

                let scanIndex: ResidualScanIndex?
                if deepScanRunner == nil {
                    let built = await service.buildResidualScanIndex()
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        self.activeScanIndex = built
                    }
                    scanIndex = built
                } else {
                    scanIndex = nil
                }

                let maxConcurrent = max(1, policy.maxParallelCategories)
                await BoundedConcurrency.forEach(
                    fresh,
                    maxConcurrent: maxConcurrent,
                    priority: policy.taskPriority
                ) { app in
                    guard !Task.isCancelled else { return }
                    let needsScan = await MainActor.run { () -> Bool in
                        let key = NormalizedPath.key(app.url)
                        if let existingIdx = self.allApps.firstIndex(where: { $0.id == app.id || self.sameAppURL($0.url, app.url) }),
                           self.allApps[existingIdx].scanState == .deepScanned {
                            self.deepScanCompleted = min(self.deepScanTotal, self.deepScanCompleted + 1)
                            return false
                        }
                        if let cached = self.deepScanCache[key] {
                            self.applyDeepScanResult(cached)
                            self.deepScanCompleted = min(self.deepScanTotal, self.deepScanCompleted + 1)
                            return false
                        }
                        return true
                    }
                    guard needsScan, !Task.isCancelled else { return }
                    let scanned: UninstallerService.AppInfo?
                    if let deepScanRunner {
                        scanned = try? await deepScanRunner(app, mode)
                    } else {
                        scanned = try? await service.deepScan(app, mode: mode, scanIndex: scanIndex)
                    }
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        if let existingIdx = self.allApps.firstIndex(where: { $0.id == app.id || self.sameAppURL($0.url, app.url) }),
                           self.allApps[existingIdx].scanState == .deepScanned {
                            self.deepScanCompleted = min(self.deepScanTotal, self.deepScanCompleted + 1)
                        } else {
                            if let scanned {
                                self.applyDeepScanResult(scanned)
                            }
                            self.deepScanCompleted = min(self.deepScanTotal, self.deepScanCompleted + 1)
                        }
                    }
                }

                if !Task.isCancelled {
                    await MainActor.run {
                        self.activeScanIndex = nil
                        self.isDeepScanning = false
                    }
                }
            }
        }
    }

    public func selectApp(_ app: UninstallerService.AppInfo, mode: ScanMode) {
        selectedVersionID = nil
        if let latest = allApps.first(where: { $0.id == app.id || sameAppURL($0.url, app.url) }) {
            selectedApp = latest
        } else {
            selectedApp = app
        }
        guard let current = selectedApp, current.scanState != .deepScanned else { return }

        let key = NormalizedPath.key(current.url)
        if let cached = deepScanCache[key] {
            applyDeepScanResult(cached)
            return
        }

        priorityDeepScanTask?.cancel()
        let service = self.service
        let deepScanRunner = self.deepScanHandler
        let scanIndex = self.activeScanIndex
        priorityDeepScanTask = Task {
            let result: UninstallerService.AppInfo?
            if let deepScanRunner {
                result = try? await deepScanRunner(current, mode)
            } else {
                result = try? await service.deepScan(current, mode: mode, scanIndex: scanIndex)
            }
            guard !Task.isCancelled, let result else { return }
            applyDeepScanResult(result)
        }
    }

    public func dropApp(at url: URL, mode: ScanMode) {
        Task {
            if let scanned = try? await service.scan(appURL: url) {
                let deep = (try? await service.deepScan(scanned, mode: mode)) ?? scanned
                self.selectedVersionID = nil
                self.selectedApp = deep
            }
        }
    }

    public func resetApplicationData(_ app: UninstallerService.AppInfo, settings: AppSettings) {
        uninstallingAppName = app.name
        isUninstalling = true
        let mode = settings.uninstallerScanMode
        let bypassTrash = settings.bypassTrashOnUninstall

        Task {
            defer { isUninstalling = false }
            do {
                let result = try await service.resetApplicationData(app, bypassTrash: bypassTrash)
                let record = OperationRecord(
                    id: UUID(),
                    itemPath: app.url.path,
                    status: result.failed.isEmpty ? "success" : "partial",
                    bytesFreed: result.freedBytes,
                    categoryCode: "reset_app_data",
                    deletionMode: bypassTrash ? OperationRecord.DeletionMode.permanent.rawValue : OperationRecord.DeletionMode.trash.rawValue,
                    skipped: 0,
                    failed: result.failed.count
                )
                try? await journal.log(transaction: CleanupTransaction(operations: [record], scopeName: "total"))

                let rescanned = (try? await service.deepScan(app, mode: mode)) ?? app
                applyDeepScanResult(rescanned)
            } catch {
                Logger.uninstallerVM.error("Reset app data failed: \(error.localizedDescription, privacy: .public)")
                presentUninstallError(error)
            }
        }
    }

    public func uninstall(_ app: UninstallerService.AppInfo, settings: AppSettings) {
        uninstallingAppName = app.name
        isUninstalling = true
        let mode = settings.uninstallerScanMode
        let bypassTrash = settings.bypassTrashOnUninstall
        let emptyTrash = settings.emptyTrashDuringCleanup
        let removeFromDock = settings.removeFromDockOnUninstall
        let showNotifications = settings.showNotifications
        let candidateURLs = Self.selectedRemovalURLs(for: app)

        Task {
            defer { isUninstalling = false }
            do {
                let report = try await service.uninstall(
                    app: app,
                    bypassTrash: bypassTrash,
                    emptyTrashImmediately: emptyTrash,
                    removeFromDock: removeFromDock
                )

                updateRestartBanner(for: candidateURLs, report: report)

                loadApps(mode: mode)
                selectedApp = nil
                if let report, report.hasLeftovers || !report.failedDeletions.isEmpty {
                    postUninstallReport = report
                    showingPostUninstallSheet = true
                } else if showNotifications {
                    let title = "uninstaller_complete_title".localized
                    let body = String(format: "uninstaller_complete_body".localized, app.name)
                    NotificationManager.shared.sendNotification(title: title, body: body)
                }
            } catch {
                Logger.uninstallerVM.error("Uninstall failed: \(error.localizedDescription, privacy: .public)")
                presentUninstallError(error)
            }
        }
    }

    public func uninstallVersion(_ versionApp: UninstallerService.AppInfo, from parentApp: UninstallerService.AppInfo, settings: AppSettings) {
        uninstallingAppName = "\(parentApp.name) v\(versionApp.version)"
        isUninstalling = true
        let bypassTrash = settings.bypassTrashOnUninstall
        let emptyTrash = settings.emptyTrashDuringCleanup
        let removeFromDock = settings.removeFromDockOnUninstall
        let showNotifications = settings.showNotifications
        let otherVersionsRemain = parentApp.versions.contains { !sameAppURL($0.url, versionApp.url) }
        let target = otherVersionsRemain ? versionApp.bundleOnlyTarget : versionApp
        let candidateURLs = Self.selectedRemovalURLs(for: target)

        Task {
            defer { isUninstalling = false }
            do {
                let report = try await service.uninstall(
                    app: target,
                    bypassTrash: bypassTrash,
                    emptyTrashImmediately: emptyTrash,
                    removeFromDock: removeFromDock
                )

                updateRestartBanner(for: candidateURLs, report: report)

                if let report, report.hasLeftovers || !report.failedDeletions.isEmpty {
                    postUninstallReport = report
                    showingPostUninstallSheet = true
                } else if showNotifications {
                    let title = "uninstaller_complete_title".localized
                    let body = String(format: "uninstaller_version_deleted_body".localized, versionApp.version, parentApp.name)
                    NotificationManager.shared.sendNotification(title: title, body: body)
                }

                let remaining = parentApp.versions.filter { !sameAppURL($0.url, versionApp.url) }
                if remaining.isEmpty {
                    allApps.removeAll { $0.id == parentApp.id }
                    selectedApp = nil
                } else if remaining.count == 1 {
                    var updatedParent = remaining[0]
                    updatedParent.versions = []
                    if let idx = allApps.firstIndex(where: { $0.id == parentApp.id }) {
                        allApps[idx] = updatedParent
                    }
                    selectedApp = updatedParent
                } else {
                    var updatedParent = parentApp
                    updatedParent.versions = remaining
                    updatedParent.size = remaining.reduce(0) { $0 + $1.size }
                    if let idx = allApps.firstIndex(where: { $0.id == parentApp.id }) {
                        allApps[idx] = updatedParent
                    }
                    selectedApp = updatedParent
                }
            } catch {
                Logger.uninstallerVM.error("Uninstall version failed: \(error.localizedDescription, privacy: .public)")
                presentUninstallError(error)
            }
        }
    }

    public func cleanPostUninstallLeftovers(_ items: [LeftoverItem], settings: AppSettings) {
        guard !items.isEmpty else {
            showingPostUninstallSheet = false
            postUninstallReport = nil
            return
        }
        let bypassTrash = settings.bypassTrashOnUninstall
        let showNotifications = settings.showNotifications
        Task {
            do {
                let result = try await service.removeLeftovers(items, bypassTrash: bypassTrash)
                if UninstallerService.requiresRestartForRemovedPaths(result.removed.map(\.url)) {
                    showingRestartBanner = true
                }
                if !result.failed.isEmpty, let report = postUninstallReport {
                    // Keep the sheet open: what could not be removed must stay visible with its reason.
                    postUninstallReport = report.removing(result.removed, failed: result.failed)
                    return
                }
                self.showingPostUninstallSheet = false
                self.postUninstallReport = nil
                if showNotifications {
                    let title = "uninstaller_complete_title".localized
                    let body = String(
                        format: "uninstaller_leftovers_cleaned_notification".localized,
                        Int64(result.removed.count),
                        ByteCountFormatter.localizedString(fromByteCount: result.freedBytes, countStyle: .file)
                    )
                    NotificationManager.shared.sendNotification(title: title, body: body)
                }
            } catch {
                Logger.uninstallerVM.error("Failed to clean leftovers: \(error.localizedDescription, privacy: .public)")
                presentUninstallError(error)
            }
        }
    }

    private func updateRestartBanner(for candidateURLs: [URL], report: VerificationReport?) {
        let failedKeys = Set((report?.failedDeletions ?? []).map { NormalizedPath.key($0.url) })
        let removedURLs = candidateURLs.filter { !failedKeys.contains(NormalizedPath.key($0)) }
        if UninstallerService.requiresRestartForRemovedPaths(removedURLs) {
            showingRestartBanner = true
        }
    }

    private static func selectedRemovalURLs(for app: UninstallerService.AppInfo) -> [URL] {
        let bundles = app.versions.isEmpty ? [app.url] : app.versions.map(\.url)
        return bundles
            + app.relatedFiles.filter(\.isSelected).map(\.url)
            + app.developerComponents.filter(\.isSelected).map(\.url)
    }

    public func toggleSelection(_ file: UninstallerService.RelatedFile, in app: UninstallerService.AppInfo) {
        if let appIndex = allApps.firstIndex(where: { $0.id == app.id }),
           let fileIndex = allApps[appIndex].relatedFiles.firstIndex(where: { $0.id == file.id }) {
            allApps[appIndex].relatedFiles[fileIndex].isSelected.toggle()
            let updated = allApps[appIndex]
            deepScanCache[NormalizedPath.key(updated.url)] = updated
            if selectedApp?.id == app.id {
                selectedApp = updated
            }
            return
        }
        if var current = selectedApp, current.id == app.id,
           let fileIndex = current.relatedFiles.firstIndex(where: { $0.id == file.id }) {
            current.relatedFiles[fileIndex].isSelected.toggle()
            deepScanCache[NormalizedPath.key(current.url)] = current
            selectedApp = current
        }
    }

    public func toggleDeveloperComponent(in app: UninstallerService.AppInfo, componentID: UUID, value: Bool) {
        if let appIndex = allApps.firstIndex(where: { $0.id == app.id }),
           let index = allApps[appIndex].developerComponents.firstIndex(where: { $0.id == componentID }) {
            allApps[appIndex].developerComponents[index].isSelected = value
            let updated = allApps[appIndex]
            deepScanCache[NormalizedPath.key(updated.url)] = updated
            if selectedApp?.id == app.id {
                selectedApp = updated
            }
            return
        }
        if var current = selectedApp, current.id == app.id,
           let index = current.developerComponents.firstIndex(where: { $0.id == componentID }) {
            current.developerComponents[index].isSelected = value
            deepScanCache[NormalizedPath.key(current.url)] = current
            selectedApp = current
        }
    }

    // MARK: - Orphans

    public func startOrphanScan() {
        orphanScanTask?.cancel()
        isLoadingOrphans = true
        orphanScanProgressMessage = "uninstaller.progress.discovering".localized

        let service = self.service
        let policy = ScanResourcePolicyCenter.shared.currentPolicy()
        orphanScanTask = Task.detached(priority: policy.taskPriority) { [weak self] in
            guard let self else { return }
            await ScanResourcePolicy.$active.withValue(policy) {
                do {
                    let found = try await service.scanOrphanedResiduals { message in
                        Task { @MainActor in
                            self.orphanScanProgressMessage = message
                        }
                    }
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        self.orphanItems = found
                        self.isLoadingOrphans = false
                        self.hasScannedOrphans = true
                    }
                } catch is CancellationError {
                    await MainActor.run {
                        self.isLoadingOrphans = false
                    }
                } catch {
                    Logger.uninstallerVM.error("Orphan scan failed: \(error.localizedDescription, privacy: .public)")
                    await MainActor.run {
                        self.isLoadingOrphans = false
                        self.hasScannedOrphans = true
                    }
                }
            }
        }
    }

    public func cleanSelectedOrphans(_ targets: [OrphanItem], settings: AppSettings) {
        guard !targets.isEmpty else { return }
        isCleaningOrphans = true
        let bypassTrash = settings.bypassTrashOnUninstall
        let showNotifications = settings.showNotifications

        Task {
            defer { isCleaningOrphans = false }
            do {
                let result = try await service.removeOrphanedResiduals(targets, bypassTrash: bypassTrash)
                let removedIDs = Set(result.succeededItems.map(\.id))
                self.orphanItems.removeAll { removedIDs.contains($0.id) }
                if UninstallerService.requiresRestartForRemovedPaths(result.succeededItems.map(\.url)) {
                    self.showingRestartBanner = true
                }

                if !result.failedItems.isEmpty {
                    var message = String(format: "orphaned_cleanup_failed_count".localized, Int64(result.failedItems.count))
                    if !result.failureReasons.isEmpty {
                        message += "\n" + result.failureReasons.joined(separator: "\n")
                    }
                    self.orphanErrorMessage = message
                    self.showingOrphanErrorAlert = true
                }

                if showNotifications, !result.succeededItems.isEmpty {
                    let title = "uninstaller_complete_title".localized
                    let body = String(
                        format: "uninstaller_leftovers_cleaned_notification".localized,
                        Int64(result.succeededItems.count),
                        ByteCountFormatter.localizedString(fromByteCount: result.freed, countStyle: .file)
                    )
                    NotificationManager.shared.sendNotification(title: title, body: body)
                }
            } catch {
                Logger.uninstallerVM.error("Cleaning orphans failed: \(error.localizedDescription, privacy: .public)")
                self.orphanErrorMessage = error.localizedDescription
                self.showingOrphanErrorAlert = true
            }
        }
    }

    private func presentUninstallError(_ error: Error) {
        let needsHelp = UninstallerService.needsPermissionSettings(error)
        uninstallErrorShowsPermissionActions = needsHelp
        if needsHelp {
            uninstallErrorMessage = error.localizedDescription + "\n\n" + "uninstaller_permission_hint".localized
        } else {
            uninstallErrorMessage = error.localizedDescription
        }
        showingUninstallErrorAlert = true
    }

    private func applyDeepScanResult(_ result: UninstallerService.AppInfo) {
        deepScanCache[NormalizedPath.key(result.url)] = result
        if let idx = allApps.firstIndex(where: { $0.id == result.id || sameAppURL($0.url, result.url) }) {
            allApps[idx] = result
        }
        if let selected = selectedApp, selected.id == result.id || sameAppURL(selected.url, result.url) {
            selectedApp = result
        }
    }
}
