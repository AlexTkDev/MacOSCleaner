// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import AppKit
import Foundation
import SwiftUI
import OSLog
import os

private extension Logger {
    static let duplicatesVM = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "DuplicatesViewModel")
}

@Observable
@MainActor
public final class DuplicatesViewModel {
    public var selectedFolderURL: URL
    public var isScanning: Bool = false
    public var isTrashing: Bool = false
    public var hasCompletedScan: Bool = false
    public var progressStage: DuplicateFinderEngine.ScanStage = .collectingFiles
    public var filesScanned: Int = 0
    public var groups: [DuplicateGroup] = []
    public var currentStrategy: SmartSelectStrategy = .keepOldest
    public var statusMessage: String = ""
    public var showConfirmationAlert: Bool = false
    public var searchFilter: String = ""
    public var locationErrorMessage: String?

    private let engine: DuplicateFinderEngine
    private var scanTask: Task<Void, Never>?
    private var scanGeneration = 0
    private var groupsBeforeScan: [DuplicateGroup] = []
    private var completedScanBeforeScan = false
    private var scopedScanURL: URL?

    public var isIdle: Bool {
        !isScanning && !hasCompletedScan
    }

    public var totalSelectedBytes: Int64 {
        actionableGroups.reduce(0) { $0 + $1.selectedWastedBytes }
    }

    public var totalSelectedCount: Int {
        actionableGroups.reduce(0) { $0 + $1.items.filter(\.isSelected).count }
    }

    /// Groups as deletion sees them: files hidden by the search filter count as not selected,
    /// but stay in the group so the engine still knows about the other copies.
    private var actionableGroups: [DuplicateGroup] {
        guard isFilterActive else { return groups }
        let visibleIDs = Set(filteredGroups.flatMap { $0.items.map(\.id) })
        return groups.map { group in
            var copy = group
            for index in copy.items.indices where !visibleIDs.contains(copy.items[index].id) {
                copy.items[index].isSelected = false
            }
            return copy
        }
    }

    public var totalPotentialWastedBytes: Int64 {
        groups.reduce(0) { $0 + $1.potentialWastedBytes }
    }

    public var selectedAPFSCloneCount: Int {
        groups.reduce(0) { partial, group in
            partial + group.items.filter { $0.isSelected && $0.isAPFSClone }.count
        }
    }

    public var filteredGroups: [DuplicateGroup] {
        guard !searchFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return groups
        }
        let query = searchFilter.lowercased()
        return groups.compactMap { group in
            let matchingItems = group.items.filter { $0.name.lowercased().contains(query) || $0.path.lowercased().contains(query) }
            guard !matchingItems.isEmpty else { return nil }
            var copy = group
            copy.items = matchingItems
            return copy
        }
    }

    public var isFilterActive: Bool {
        !searchFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(engine: DuplicateFinderEngine = DuplicateFinderEngine()) {
        self.engine = engine
        self.selectedFolderURL = FileManager.default.homeDirectoryForCurrentUser
    }

    public nonisolated static var homeDirectoryURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
    }

    public nonisolated static var downloadsDirectoryURL: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? homeDirectoryURL.appendingPathComponent("Downloads", isDirectory: true)
    }

    public nonisolated static var picturesDirectoryURL: URL {
        FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? homeDirectoryURL.appendingPathComponent("Pictures", isDirectory: true)
    }

    public nonisolated static var documentsDirectoryURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? homeDirectoryURL.appendingPathComponent("Documents", isDirectory: true)
    }

    public func makeQuickLocations() -> [QuickLocation] {
        [
            QuickLocation(
                badge: .home,
                title: "duplicate_folder_home".localized,
                subtitle: Self.homeDirectoryURL.path,
                url: Self.homeDirectoryURL
            ),
            QuickLocation(
                badge: .downloads,
                title: "duplicate_folder_downloads".localized,
                subtitle: FolderScanURL.abbreviatedPath(Self.downloadsDirectoryURL),
                url: Self.downloadsDirectoryURL
            ),
            QuickLocation(
                badge: .pictures,
                title: "duplicate_folder_pictures".localized,
                subtitle: FolderScanURL.abbreviatedPath(Self.picturesDirectoryURL),
                url: Self.picturesDirectoryURL
            ),
            QuickLocation(
                badge: .documents,
                title: "duplicate_folder_documents".localized,
                subtitle: FolderScanURL.abbreviatedPath(Self.documentsDirectoryURL),
                url: Self.documentsDirectoryURL
            ),
        ]
    }

    public func selectFolderAndScan(startingAt directoryURL: URL? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = directoryURL ?? selectedFolderURL
        panel.prompt = "select".localized

        if panel.runModal() == .OK, let url = panel.url {
            startScanIfAvailable(for: url)
        }
    }

    public func startScanIfAvailable(for url: URL) {
        if FolderScanURL.canScanDirectly(url) {
            locationErrorMessage = nil
            startScan(for: url)
            return
        }
        if FolderScanURL.isAppSandboxed, FolderScanURL.isExistingDirectory(url) {
            selectFolderAndScan(startingAt: url)
            return
        }
        locationErrorMessage = "disk_analyzer_location_unavailable".localized
    }

    @discardableResult
    public func handleDroppedURLs(_ urls: [URL]) -> Bool {
        guard let directory = FolderScanURL.firstDirectory(from: urls) else { return false }
        startScanIfAvailable(for: directory)
        return isScanning || hasCompletedScan
    }

    public func startScan(for url: URL) {
        selectedFolderURL = url
        startScan()
    }

    public func startScan() {
        guard !isScanning else { return }
        groupsBeforeScan = groups
        completedScanBeforeScan = hasCompletedScan
        scanGeneration += 1
        let generation = scanGeneration
        isScanning = true
        groups = []
        filesScanned = 0
        searchFilter = ""
        locationErrorMessage = nil
        statusMessage = "duplicate_scanning_start".localized
        beginScopedAccess(to: selectedFolderURL)

        let policy = ScanResourcePolicyCenter.shared.currentPolicy()
        let engine = self.engine
        let directory = self.selectedFolderURL
        let strategy = self.currentStrategy

        scanTask = Task.detached(priority: policy.taskPriority) { [weak self] in
            guard let self else { return }
            let latestProgress = OSAllocatedUnfairLock<DuplicateFinderEngine.Progress?>(initialState: nil)
            let flushTask = Task.detached(priority: policy.taskPriority) {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(120))
                    guard !Task.isCancelled else { break }
                    if let progress = latestProgress.withLock({ let p = $0; $0 = nil; return p }) {
                        await MainActor.run {
                            guard self.scanGeneration == generation else { return }
                            self.progressStage = progress.stage
                            self.filesScanned = progress.filesScanned
                            self.updateStatusMessage(stage: progress.stage)
                        }
                    }
                }
            }

            await ScanResourcePolicy.$active.withValue(policy) {
                do {
                    let foundGroups = try await engine.scan(
                        directory: directory,
                        progress: { progress in
                            latestProgress.withLock { $0 = progress }
                        }
                    )
                    let selectedGroups = await engine.applySmartSelect(groups: foundGroups, strategy: strategy)
                    flushTask.cancel()
                    guard !Task.isCancelled else { return }
                    let finalProgress = latestProgress.withLock { $0 }

                    await MainActor.run {
                        guard self.scanGeneration == generation else { return }
                        if let finalProgress {
                            self.progressStage = finalProgress.stage
                            self.filesScanned = finalProgress.filesScanned
                        }
                        self.groups = selectedGroups
                        self.isScanning = false
                        self.hasCompletedScan = true
                        self.endScopedAccess()
                        self.statusMessage = String(format: "duplicate_scan_completed".localized, selectedGroups.count)
                        Logger.duplicatesVM.info("Scan completed with \(selectedGroups.count) duplicate groups")
                    }
                } catch is CancellationError {
                    flushTask.cancel()
                    await MainActor.run {
                        guard self.scanGeneration == generation else { return }
                        self.restoreAfterInterruptedScan()
                        Logger.duplicatesVM.info("Scan cancelled")
                    }
                } catch {
                    flushTask.cancel()
                    await MainActor.run {
                        guard self.scanGeneration == generation else { return }
                        self.restoreAfterInterruptedScan()
                        self.statusMessage = String(format: "duplicate_scan_failed".localized, error.localizedDescription)
                        self.locationErrorMessage = self.statusMessage
                        Logger.duplicatesVM.error("Scan failed: \(error.localizedDescription, privacy: .public)")
                    }
                }
            }
        }
    }

    public func cancelScan() {
        scanGeneration += 1
        scanTask?.cancel()
        scanTask = nil
        restoreAfterInterruptedScan()
        statusMessage = "duplicate_scan_cancelled".localized
    }

    public func resetToIdle() {
        scanGeneration += 1
        scanTask?.cancel()
        scanTask = nil
        endScopedAccess()
        isScanning = false
        hasCompletedScan = false
        groups = []
        filesScanned = 0
        searchFilter = ""
        statusMessage = ""
        locationErrorMessage = nil
        groupsBeforeScan = []
        completedScanBeforeScan = false
    }

    public func applyStrategy(_ strategy: SmartSelectStrategy) {
        self.currentStrategy = strategy
        Task {
            let updated = await engine.applySmartSelect(groups: groups, strategy: strategy)
            self.groups = updated
        }
    }

    public func toggleItemSelection(groupId: UUID, itemId: UUID) {
        guard let gIdx = groups.firstIndex(where: { $0.id == groupId }) else { return }
        guard let iIdx = groups[gIdx].items.firstIndex(where: { $0.id == itemId }) else { return }
        groups[gIdx].items[iIdx].isSelected.toggle()
    }

    public func clearSelection() {
        for groupIndex in groups.indices {
            for itemIndex in groups[groupIndex].items.indices {
                groups[groupIndex].items[itemIndex].isSelected = false
            }
        }
    }

    public func trashSelected(bypassTrash: Bool = false) {
        guard totalSelectedCount > 0 else { return }
        isTrashing = true

        Task {
            do {
                let result = try await engine.trashSelectedFiles(groups: actionableGroups, bypassTrash: bypassTrash)
                guard !Task.isCancelled else { return }

                self.groups = self.groups.compactMap { group in
                    var g = group
                    g.items.removeAll { result.removedIDs.contains($0.id) }
                    return g.items.count > 1 ? g : nil
                }

                self.isTrashing = false
                self.statusMessage = String(format: "duplicate_trash_completed".localized, result.removedCount, FileCleanupActor.formatBytes(result.freedBytes))
                if !result.keptIDs.isEmpty {
                    self.statusMessage += " " + String(format: "duplicate_trash_kept".localized, result.keptIDs.count)
                }
                Logger.duplicatesVM.info("Trashed \(result.removedCount) files freeing \(result.freedBytes) bytes")
            } catch {
                self.isTrashing = false
                self.statusMessage = String(format: "duplicate_trash_failed".localized, error.localizedDescription)
                Logger.duplicatesVM.error("Trash failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func restoreAfterInterruptedScan() {
        isScanning = false
        endScopedAccess()
        groups = groupsBeforeScan
        hasCompletedScan = completedScanBeforeScan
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

    private func updateStatusMessage(stage: DuplicateFinderEngine.ScanStage) {
        switch stage {
        case .collectingFiles:
            statusMessage = String(format: "duplicate_stage_collecting".localized, filesScanned)
        case .sizeFiltering:
            statusMessage = "duplicate_stage_size_filtering".localized
        case .headerHashing(let current, let total):
            statusMessage = String(format: "duplicate_stage_header_hashing".localized, current, total)
        case .fullHashing(let current, let total):
            statusMessage = String(format: "duplicate_stage_full_hashing".localized, current, total)
        case .completed:
            statusMessage = "duplicate_stage_completed".localized
        }
    }
}
