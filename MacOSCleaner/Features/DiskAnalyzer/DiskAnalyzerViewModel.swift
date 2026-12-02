import Foundation
import SwiftUI
import Observation
import OSLog

@MainActor
@Observable
public final class DiskAnalyzerViewModel {
    private let logger = Logger(subsystem: "input.MacOSCleaner", category: "DiskAnalyzerViewModel")
    private let scanner = DiskScanner()
    private let trashManager = TrashManager()
    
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

    private var scanTask: Task<Void, Never>?
    
    public init() {}
    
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
    
    public func moveToTrash(item: DiskItem, bypassTrash: Bool = false) {
        Task {
            do {
                try await trashManager.removeItem(at: item.url, bypassTrash: bypassTrash, policy: .userSelected)
                
                // Remove item from currentItem's children in memory
                removeItemFromTree(item: item)
            } catch {
                self.logger.error("Failed to remove item: \(error.localizedDescription)")
            }
        }
    }
    
    public func showInFinder(item: DiskItem) {
        NSWorkspace.shared.selectFile(item.url.path, inFileViewerRootedAtPath: "")
    }
    
    private func removeItemFromTree(item: DiskItem) {
        guard var curr = pathTrail.last else { return }
        let freedSize = item.size
        let freedFiles = item.isDirectory ? item.fileCount : 1
        
        curr.children?.removeAll { $0.url == item.url }
        curr.size = max(0, curr.size - freedSize)
        curr.fileCount = max(0, curr.fileCount - freedFiles)
        pathTrail[pathTrail.count - 1] = curr
        
        // Propagate size reduction up the trail
        for i in (0..<(pathTrail.count - 1)).reversed() {
            var ancestor = pathTrail[i]
            ancestor.size = max(0, ancestor.size - freedSize)
            ancestor.fileCount = max(0, ancestor.fileCount - freedFiles)
            if let childIndex = ancestor.children?.firstIndex(where: { $0.url == pathTrail[i + 1].url }) {
                ancestor.children?[childIndex] = pathTrail[i + 1]
            }
            pathTrail[i] = ancestor
        }
        
        if let first = pathTrail.first {
            rootItem = first
        }
        
        if selectedItem?.url == item.url {
            selectedItem = nil
        }
        if quickLookURL == item.url {
            quickLookURL = nil
        }
    }
}

