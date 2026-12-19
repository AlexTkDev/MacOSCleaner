import Foundation
import SwiftUI
import Observation
import OSLog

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
    public var deletionFeedback: DiskDeletionFeedback?

    private var scanTask: Task<Void, Never>?
    private var feedbackDismissTask: Task<Void, Never>?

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
    
    public func selectFolderAndScan() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/")
        panel.message = "disk_analyzer_select_folder".localized
        panel.prompt = "disk_analyzer_scan".localized
        
        if panel.runModal() == .OK, let url = panel.url {
            startScan(for: url)
        }
    }
    
    public func startScan(for url: URL) {
        scanTask?.cancel()

        rootURL = url
        isScanning = true
        currentScanningName = ""
        rootItem = nil
        pathTrail = []
        selectedItem = nil
        quickLookURL = nil
        dismissDeletionFeedback()

        let policy = ScanResourcePolicyCenter.shared.currentPolicy()
        let scanner = self.scanner
        let logger = self.logger

        scanTask = Task.detached(priority: policy.taskPriority) { [weak self] in
            guard let self else { return }
            await ScanResourcePolicy.$active.withValue(policy) {
                do {
                    let scannedRoot = try await scanner.scan(directoryURL: url) { folderName in
                        Task { @MainActor in
                            self.currentScanningName = folderName
                        }
                    }

                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        self.rootItem = scannedRoot
                        self.pathTrail = [scannedRoot]
                        self.lastUpdatedAt = Date()
                        self.isScanning = false
                    }
                } catch is CancellationError {
                    await MainActor.run {
                        self.isScanning = false
                    }
                } catch {
                    logger.error("Scan failed: \(error.localizedDescription)")
                    await MainActor.run {
                        self.isScanning = false
                    }
                }
            }
        }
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
        case .permissionDenied:
            return .permissionDenied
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
}

