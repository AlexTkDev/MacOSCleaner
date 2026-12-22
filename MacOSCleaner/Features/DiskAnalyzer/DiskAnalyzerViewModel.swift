import Foundation
import SwiftUI
import Observation
import OSLog

public struct DiskAnalyzerVolumeSummary: Equatable, Sendable {
    public var name: String
    public var usedBytes: Int64
    public var isLoaded: Bool

    public static let placeholder = DiskAnalyzerVolumeSummary(name: "", usedBytes: 0, isLoaded: false)
}

public struct DiskAnalyzerQuickLocation: Identifiable, Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        case volume
        case home
        case downloads
        case applications
    }

    public let kind: Kind
    public var id: Kind { kind }
    public let title: String
    public let subtitle: String
    public let url: URL

    public init(kind: Kind, title: String, subtitle: String, url: URL) {
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.url = url
    }
}

public struct DiskDeletionFeedback: Identifiable, Equatable, Sendable {
    public enum FailureReason: Equatable, Sendable {
        case applicationRunning
        case diskImageMounted
        case itemInUse
        case protectedPath(String)
        case permissionDenied
        case unknown(String)
    }

    public enum Kind: Equatable, Sendable {
        case deletedToTrash(Int64)
        case deletedPermanently(Int64)
        case failed(FailureReason)
    }

    public let id: UUID
    public let fileName: String
    public let kind: Kind

    public init(id: UUID = UUID(), fileName: String, kind: Kind) {
        self.id = id
        self.fileName = fileName
        self.kind = kind
    }

    public var isError: Bool {
        if case .failed = kind { return true }
        return false
    }

    public var localizedMessage: String {
        switch kind {
        case .deletedToTrash(let size):
            return String(format: "disk_analyzer_deleted_to_trash".localized, fileName, size.formattedByteCount())
        case .deletedPermanently(let size):
            return String(format: "disk_analyzer_deleted_permanently".localized, fileName, size.formattedByteCount())
        case .failed(let reason):
            let detail: String
            switch reason {
            case .applicationRunning:
                detail = "disk_analyzer_error_app_running".localized
            case .diskImageMounted:
                detail = "disk_analyzer_error_dmg_mounted".localized
            case .itemInUse:
                detail = "disk_analyzer_error_in_use".localized
            case .protectedPath(let path):
                detail = String(format: "disk_analyzer_error_protected_path".localized, path)
            case .permissionDenied:
                detail = "disk_analyzer_error_permission_denied".localized
            case .unknown(let message):
                detail = message
            }
            return String(format: "disk_analyzer_delete_failed".localized, fileName, detail)
        }
    }
}

@MainActor
@Observable
public final class DiskAnalyzerViewModel {
    private let logger = Logger(subsystem: "input.MacOSCleaner", category: "DiskAnalyzerViewModel")
    private let scanner: DiskScanner
    private let trashManager: TrashManager
    private let feedbackAutoDismissDuration: Duration

    public var isScanning = false
    public var currentScanningName = ""
    public var rootURL: URL?
    public var rootItem: DiskItem?
    public var pathTrail: [DiskItem] = []

    public var selectedItem: DiskItem?
    public var quickLookURL: URL?
    public var selectedCategory: FileCategory = .all
    public var searchQuery: String = ""
    public var lastUpdatedAt: Date?
    public var skippedExclusionCount = 0
    public var inaccessibleURLs: [URL] = []
    public var hiddenUnscannedBytes: Int64 = 0
    public var deletionFeedback: DiskDeletionFeedback?
    public var locationErrorMessage: String?
    public var volumeSummary = DiskAnalyzerVolumeSummary.placeholder

    private var scanTask: Task<Void, Never>?
    private var feedbackDismissTask: Task<Void, Never>?
    private var scanGeneration = 0
    private var scopedScanURL: URL?

    public init(
        scanner: DiskScanner = DiskScanner(),
        trashManager: TrashManager = TrashManager(),
        feedbackAutoDismissDuration: Duration = .seconds(4.5)
    ) {
        self.scanner = scanner
        self.trashManager = trashManager
        self.feedbackAutoDismissDuration = feedbackAutoDismissDuration
    }
    
    public var currentItem: DiskItem? {
        pathTrail.last ?? rootItem
    }
    
    public var displayedItems: [DiskItem] {
        guard let current = currentItem else { return [] }
        let baseItems: [DiskItem]
        if selectedCategory == .all {
            baseItems = current.children ?? []
        } else {
            baseItems = current.allDescendantFiles(matching: selectedCategory)
        }
        
        if searchQuery.isEmpty {
            return baseItems
        }
        
        return baseItems.filter { item in
            item.name.localizedCaseInsensitiveContains(searchQuery) ||
            item.url.path.localizedCaseInsensitiveContains(searchQuery)
        }
    }
    
    public var canNavigateUp: Bool {
        pathTrail.count > 1
    }

    public var isIdle: Bool {
        rootURL == nil && !isScanning
    }

    public nonisolated static var homeDirectoryURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
    }

    public nonisolated static var downloadsDirectoryURL: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? homeDirectoryURL.appendingPathComponent("Downloads", isDirectory: true)
    }

    public nonisolated static var applicationsDirectoryURL: URL {
        URL(fileURLWithPath: "/Applications", isDirectory: true)
    }

    public nonisolated static var volumeRootURL: URL {
        URL(fileURLWithPath: "/", isDirectory: true)
    }

    public func selectFolderAndScan(startingAt directoryURL: URL? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = directoryURL ?? Self.volumeRootURL
        panel.message = "disk_analyzer_select_folder".localized
        panel.prompt = "disk_analyzer_scan".localized

        if panel.runModal() == .OK, let url = panel.url {
            startScanIfAvailable(for: url)
        }
    }

    public func startScanIfAvailable(for url: URL) {
        guard Self.isExistingDirectory(url) else {
            locationErrorMessage = "disk_analyzer_location_unavailable".localized
            return
        }
        locationErrorMessage = nil
        startScan(for: url)
    }

    @discardableResult
    public func handleDroppedURLs(_ urls: [URL]) -> Bool {
        guard let directory = Self.resolvedScanDirectory(from: urls) else { return false }
        startScanIfAvailable(for: directory)
        return rootURL != nil
    }

    public func startScan(for url: URL) {
        scanTask?.cancel()
        scanGeneration += 1
        let generation = scanGeneration
        beginScopedAccess(to: url)

        rootURL = url
        isScanning = true
        currentScanningName = ""
        skippedExclusionCount = 0
        inaccessibleURLs = []
        hiddenUnscannedBytes = 0
        rootItem = nil
        pathTrail = []
        selectedItem = nil
        quickLookURL = nil
        locationErrorMessage = nil
        dismissDeletionFeedback()

        let policy = ScanResourcePolicyCenter.shared.currentPolicy()
        let scanner = self.scanner
        let logger = self.logger

        scanTask = Task.detached(priority: policy.taskPriority) { [weak self] in
            guard let self else { return }
            await ScanResourcePolicy.$active.withValue(policy) {
                do {
                    let report = try await scanner.scan(directoryURL: url) { folderName in
                        Task { @MainActor in
                            guard self.scanGeneration == generation else { return }
                            self.currentScanningName = folderName
                        }
                    }
                    let hidden = Self.hiddenUnscannedBytes(rootURL: url, scannedBytes: report.rootItem.size)

                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        guard self.scanGeneration == generation else { return }
                        self.rootItem = report.rootItem
                        self.pathTrail = [report.rootItem]
                        self.lastUpdatedAt = Date()
                        self.skippedExclusionCount = report.userExcludedCount
                        self.inaccessibleURLs = report.inaccessibleURLs
                        self.hiddenUnscannedBytes = hidden
                        self.isScanning = false
                        self.endScopedAccess()
                    }
                } catch is CancellationError {
                    await MainActor.run {
                        guard self.scanGeneration == generation else { return }
                        self.isScanning = false
                        self.endScopedAccess()
                    }
                } catch {
                    logger.error("Scan failed: \(error.localizedDescription)")
                    await MainActor.run {
                        guard self.scanGeneration == generation else { return }
                        self.isScanning = false
                        self.endScopedAccess()
                    }
                }
            }
        }
    }

    public func cancelScan() {
        scanGeneration += 1
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        currentScanningName = ""
        if rootItem == nil {
            resetToIdle()
        } else {
            endScopedAccess()
        }
    }

    public func resetToIdle() {
        scanGeneration += 1
        scanTask?.cancel()
        scanTask = nil
        endScopedAccess()
        isScanning = false
        currentScanningName = ""
        rootURL = nil
        rootItem = nil
        pathTrail = []
        selectedItem = nil
        quickLookURL = nil
        selectedCategory = .all
        searchQuery = ""
        skippedExclusionCount = 0
        inaccessibleURLs = []
        hiddenUnscannedBytes = 0
        locationErrorMessage = nil
        dismissDeletionFeedback()
    }

    public func refreshVolumeSummary() async {
        let summary = await BlockingIO.run(qos: .utility) { _ in
            Self.loadVolumeSummary()
        }
        volumeSummary = summary
    }

    public func makeQuickLocations() -> [DiskAnalyzerQuickLocation] {
        let volumeName = volumeSummary.name.isEmpty
            ? "disk_analyzer_volume_fallback".localized
            : volumeSummary.name
        let volumeSubtitle: String
        if volumeSummary.isLoaded {
            volumeSubtitle = String(
                format: "disk_analyzer_volume_used".localized,
                volumeSummary.usedBytes.formattedByteCount()
            )
        } else {
            volumeSubtitle = "/"
        }

        return [
            DiskAnalyzerQuickLocation(
                kind: .volume,
                title: volumeName,
                subtitle: volumeSubtitle,
                url: Self.volumeRootURL
            ),
            DiskAnalyzerQuickLocation(
                kind: .home,
                title: "disk_analyzer_home_directory".localized,
                subtitle: Self.homeDirectoryURL.path,
                url: Self.homeDirectoryURL
            ),
            DiskAnalyzerQuickLocation(
                kind: .downloads,
                title: "duplicate_folder_downloads".localized,
                subtitle: "~/Downloads",
                url: Self.downloadsDirectoryURL
            ),
            DiskAnalyzerQuickLocation(
                kind: .applications,
                title: "disk_analyzer_applications".localized,
                subtitle: Self.applicationsDirectoryURL.path,
                url: Self.applicationsDirectoryURL
            ),
        ]
    }
    
    public func drillDown(into item: DiskItem) {
        guard item.isDirectory && !item.isPackage else { return }
        pathTrail.append(item)
        selectedItem = nil
    }
    
    public func navigateUp() {
        guard pathTrail.count > 1 else { return }
        pathTrail.removeLast()
        selectedItem = nil
    }
    
    public func navigateTo(item: DiskItem) {
        guard let index = pathTrail.firstIndex(where: { $0.url == item.url }) else { return }
        pathTrail = Array(pathTrail.prefix(through: index))
        selectedItem = nil
    }
    
    public func toggleQuickLook(for item: DiskItem? = nil) {
        let target = item ?? selectedItem
        if let target {
            if quickLookURL == target.url {
                quickLookURL = nil
            } else {
                quickLookURL = target.url
            }
        } else {
            quickLookURL = nil
        }
    }
    
    public func dismissDeletionFeedback() {
        feedbackDismissTask?.cancel()
        feedbackDismissTask = nil
        deletionFeedback = nil
    }

    public func moveToTrash(item: DiskItem, bypassTrash: Bool = false) {
        Task {
            await removeItem(item, bypassTrash: bypassTrash)
        }
    }

    public func removeItem(_ item: DiskItem, bypassTrash: Bool = false) async {
        do {
            try await trashManager.removeItem(at: item.url, bypassTrash: bypassTrash, policy: .userSelected)
            removeItemFromTree(item: item)
            let kind: DiskDeletionFeedback.Kind = bypassTrash
                ? .deletedPermanently(item.size)
                : .deletedToTrash(item.size)
            presentDeletionFeedback(DiskDeletionFeedback(fileName: item.name, kind: kind))
        } catch {
            logger.error("Failed to remove item '\(item.url.path, privacy: .public)': \(error.localizedDescription, privacy: .public)")
            let reason = Self.failureReason(for: error, url: item.url)
            presentDeletionFeedback(DiskDeletionFeedback(fileName: item.name, kind: .failed(reason)))
        }
    }

    public static func failureReason(for error: Error, url: URL = URL(fileURLWithPath: "/")) -> DiskDeletionFeedback.FailureReason {
        if let safetyError = error as? SafetyError {
            switch safetyError {
            case .protectedPath(let path):
                return .protectedPath(path)
            case .pathNormalizationFailed, .symlinkEscapeAttempted:
                return .protectedPath(safetyError.localizedDescription)
            }
        }

        switch TrashError.classify(error, url: url) {
        case .applicationRunning:
            return .applicationRunning
        case .diskImageMounted:
            return .diskImageMounted
        case .itemInUse:
            return .itemInUse
        case .permissionDenied, .appManagementRequired, .adminCancelled:
            return .permissionDenied
        case .protectedPath(let path):
            return .protectedPath(path)
        case .itemNotFound(let name):
            return .unknown(TrashError.itemNotFound(name).localizedDescription)
        case .trashOperationFailed(let message):
            return .unknown(message)
        }
    }

    private func presentDeletionFeedback(_ feedback: DiskDeletionFeedback) {
        feedbackDismissTask?.cancel()
        feedbackDismissTask = nil
        deletionFeedback = feedback

        guard !feedback.isError else { return }
        let targetID = feedback.id
        let duration = feedbackAutoDismissDuration
        feedbackDismissTask = Task { [weak self] in
            do {
                try await Task.sleep(for: duration)
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            if self.deletionFeedback?.id == targetID {
                self.deletionFeedback = nil
            }
        }
    }

    public func showInFinder(item: DiskItem) {
        NSWorkspace.shared.selectFile(item.url.path, inFileViewerRootedAtPath: "")
    }

    private func removeItemFromTree(item: DiskItem) {
        guard var root = rootItem else { return }
        guard root.removeDescendant(at: item.url) != nil else { return }
        rootItem = root

        // Sync every node in pathTrail with the updated tree; stop if the open folder itself was removed.
        var updatedTrail: [DiskItem] = []
        for node in pathTrail {
            guard let refreshed = root.findItem(at: node.url) else { break }
            updatedTrail.append(refreshed)
        }
        pathTrail = updatedTrail.isEmpty ? [root] : updatedTrail

        let removedPath = item.url.standardizedFileURL.path
        let isRemovedOrDescendant: (URL) -> Bool = { url in
            let candidate = url.standardizedFileURL.path
            return candidate == removedPath || candidate.hasPrefix(removedPath + "/")
        }

        if let selected = selectedItem, isRemovedOrDescendant(selected.url) {
            selectedItem = nil
        }
        if let quickLook = quickLookURL, isRemovedOrDescendant(quickLook) {
            quickLookURL = nil
        }
    }

    public var showsScanCoverageNotice: Bool {
        guard let rootURL, !isScanning else { return false }
        guard Self.isHomeOrVolumeRoot(rootURL) else { return false }
        return !inaccessibleURLs.isEmpty || skippedExclusionCount > 0 || hiddenUnscannedBytes > 0
    }

    nonisolated static func isHomeOrVolumeRoot(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        if path == home { return true }
        if path == "/" || path == "/System/Volumes/Data" { return true }
        if path.hasPrefix("/Volumes/") {
            let rest = String(path.dropFirst("/Volumes/".count))
            return !rest.isEmpty && !rest.contains("/")
        }
        return false
    }

    nonisolated static func isVolumeRoot(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        if path == "/" || path == "/System/Volumes/Data" { return true }
        if path.hasPrefix("/Volumes/") {
            let rest = String(path.dropFirst("/Volumes/".count))
            return !rest.isEmpty && !rest.contains("/")
        }
        return false
    }

    nonisolated static func hiddenUnscannedBytes(rootURL: URL, scannedBytes: Int64) -> Int64 {
        guard isVolumeRoot(rootURL) else { return 0 }
        guard let values = try? rootURL.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
        ]) else { return 0 }
        let metrics = DiskSpaceMetrics.make(
            total: Int64(values.volumeTotalCapacity ?? 0),
            availableCapacity: Int64(values.volumeAvailableCapacity ?? 0),
            importantUsage: values.volumeAvailableCapacityForImportantUsage
        )
        let used = max(0, metrics.total - metrics.available)
        return max(0, used - scannedBytes)
    }

    nonisolated static func loadVolumeSummary() -> DiskAnalyzerVolumeSummary {
        let url = volumeRootURL
        let values = try? url.resourceValues(forKeys: [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ])
        let rawName = values?.volumeName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let metrics = DiskSpaceMetrics.make(
            total: Int64(values?.volumeTotalCapacity ?? 0),
            availableCapacity: Int64(values?.volumeAvailableCapacity ?? 0),
            importantUsage: values?.volumeAvailableCapacityForImportantUsage
        )
        return DiskAnalyzerVolumeSummary(
            name: rawName,
            usedBytes: max(0, metrics.total - metrics.available),
            isLoaded: metrics.total > 0
        )
    }

    nonisolated static func isExistingDirectory(_ url: URL) -> Bool {
        FolderScanURL.isExistingDirectory(url)
    }

    /// First dropped directory wins. A file resolves to its parent folder.
    nonisolated static func resolvedScanDirectory(from urls: [URL]) -> URL? {
        FolderScanURL.resolvedScanDirectory(from: urls)
    }

    private func beginScopedAccess(to url: URL) {
        endScopedAccess()
        if url.startAccessingSecurityScopedResource() {
            scopedScanURL = url
        }
    }

    private func endScopedAccess() {
        scopedScanURL?.stopAccessingSecurityScopedResource()
        scopedScanURL = nil
    }
}

