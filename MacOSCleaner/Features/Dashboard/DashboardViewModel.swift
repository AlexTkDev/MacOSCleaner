import SwiftUI
import Foundation
import OSLog

private extension Logger {
    static let dashboard = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "DashboardViewModel")
}

private struct CategoryScanEvent: Sendable {
    let key: String
    let bytes: Int64
    let filesInCurrentPath: Int
    let completedPaths: Int
    let finished: Bool
}

@MainActor
class DashboardViewModel: ObservableObject {
    @Published var totalDiskSpace: Int64 = 0
    /// Physically free blocks (`volumeAvailableCapacity`).
    @Published var freeDiskSpace: Int64 = 0
    /// Finder “Available” (`volumeAvailableCapacityForImportantUsage`).
    @Published var availableDiskSpace: Int64 = 0
    /// `max(0, available - free)` — Time Machine snapshots and system caches.
    @Published var purgeableDiskSpace: Int64 = 0
    @Published var volumeName: String = ""
    @Published var volumeFormatDescription: String = ""
    @Published var totalFreedBytes: Int64 = 0
    @Published var cleanupCount: Int = 0
    @Published var recentTransactions: [CleanupTransaction] = []
    @Published var recentRecords: [CleanupRecord] = []
    @Published var systemInfo: SystemInfo = .current
    
    // Disk Categories (Donut Chart)
    @Published var isCategoriesLoading: Bool = true
    @Published var diskCategories: [DiskCategoryItem] = []
    @Published var completedCategoriesCount: Int = 0
    @Published var lastUpdatedAt: Date? = nil
    let totalScanCategoriesCount: Int = 5
    private var isRefreshing: Bool = false

    private struct CategorySpec: Sendable {
        let id: String
        let labelKey: String
        let color: Color
        let gradientColors: [Color]
        let iconName: String
        let paths: [String]
    }

    private let journal: TransactionJournal

    init(journal: TransactionJournal) {
        self.journal = journal
    }

    func refreshIfNeeded() async {
        if lastUpdatedAt == nil && !isRefreshing {
            await refresh()
        } else {
            systemInfo = .current
            await fetchDiskUsage()
            await fetchHistory()
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        systemInfo = .current
        await fetchDiskUsage()
        await fetchHistory()
        await fetchCategoryData()
        lastUpdatedAt = Date()
    }
    
    private func fetchDiskUsage() async {
        let fileManager = FileManager.default
        let url = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first ?? fileManager.homeDirectoryForCurrentUser
        let volume = DiskVolumeInfo.current()
        volumeName = volume.name
        volumeFormatDescription = volume.formatDescription

        do {
            let values = try url.resourceValues(forKeys: [
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey,
            ])
            let metrics = DiskSpaceMetrics.make(
                total: Int64(values.volumeTotalCapacity ?? 0),
                availableCapacity: Int64(values.volumeAvailableCapacity ?? 0),
                importantUsage: values.volumeAvailableCapacityForImportantUsage
            )
            totalDiskSpace = metrics.total
            freeDiskSpace = metrics.free
            availableDiskSpace = metrics.available
            purgeableDiskSpace = metrics.purgeable
        } catch {
            Logger.dashboard.error("Failed to fetch disk usage: \(error.localizedDescription, privacy: .public)")
        }
    }
    
    private func fetchHistory() async {
        do {
            let allTransactions = try await journal.loadAll()
            recentTransactions = Array(allTransactions.reversed().prefix(5))
            let records = allTransactions.reversed().map { CleanupRecord(transaction: $0) }
            recentRecords = Array(records.prefix(3))
            totalFreedBytes = allTransactions.reduce(0) { sum, transaction in
                sum + transaction.operations.reduce(0) { $0 + $1.bytesFreed }
            }
            cleanupCount = allTransactions.count
        } catch {
            Logger.dashboard.error("Failed to load history: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func allCategorySpecs(home: String) -> [CategorySpec] {
        [
            CategorySpec(
                id: "caches",
                labelKey: "dashboard_radar_caches",
                color: Color(red: 0.0, green: 0.75, blue: 0.95),
                gradientColors: [Color(red: 0.0, green: 0.75, blue: 0.95), Color(red: 0.0, green: 0.55, blue: 0.85)],
                iconName: "archivebox.fill",
                paths: ["\(home)/Library/Caches", "/Library/Caches"]
            ),
            CategorySpec(
                id: "logs",
                labelKey: "dashboard_radar_logs",
                color: Color(red: 1.0, green: 0.6, blue: 0.0),
                gradientColors: [Color(red: 1.0, green: 0.6, blue: 0.0), Color(red: 0.95, green: 0.45, blue: 0.0)],
                iconName: "doc.text.fill",
                paths: ["\(home)/Library/Logs", "/Library/Logs"]
            ),
            CategorySpec(
                id: "dev",
                labelKey: "dashboard_radar_dev",
                color: Color(red: 0.15, green: 0.55, blue: 1.0),
                gradientColors: [Color(red: 0.15, green: 0.55, blue: 1.0), Color(red: 0.35, green: 0.35, blue: 0.95)],
                iconName: "hammer.fill",
                paths: ["\(home)/Library/Developer"]
            ),
            CategorySpec(
                id: "apps",
                labelKey: "dashboard_radar_apps",
                color: Color(red: 0.65, green: 0.35, blue: 0.95),
                gradientColors: [Color(red: 0.65, green: 0.35, blue: 0.95), Color(red: 0.45, green: 0.2, blue: 0.85)],
                iconName: "app.badge.fill",
                paths: ["/Applications", "\(home)/Applications", "/System/Applications"]
            ),
            CategorySpec(
                id: "media",
                labelKey: "dashboard_radar_media",
                color: Color(red: 0.95, green: 0.3, blue: 0.55),
                gradientColors: [Color(red: 0.95, green: 0.3, blue: 0.55), Color(red: 0.9, green: 0.2, blue: 0.35)],
                iconName: "photo.stack.fill",
                paths: ["\(home)/Music", "\(home)/Pictures", "\(home)/Movies"]
            ),
            CategorySpec(
                id: "other",
                labelKey: "dashboard_radar_other",
                color: Color(red: 0.45, green: 0.5, blue: 0.6),
                gradientColors: [Color(red: 0.45, green: 0.5, blue: 0.6), Color(red: 0.3, green: 0.35, blue: 0.45)],
                iconName: "square.grid.2x2.fill",
                paths: []
            ),
        ]
    }

    private static func buildCategoryItems(
        specs: [CategorySpec],
        sizes: [String: Int64],
        completedKeys: Set<String>,
        otherBytes: Int64,
        isScanning: Bool,
        scanProgress: [String: Double] = [:]
    ) -> [DiskCategoryItem] {
        let scannedCount = specs.filter { !$0.paths.isEmpty }.count
        return specs.compactMap { spec in
            if spec.id == "other" {
                if !isScanning && otherBytes <= 0 { return nil }
                let otherProgress = scannedCount > 0
                    ? Double(completedKeys.count) / Double(scannedCount)
                    : 0
                return DiskCategoryItem(
                    id: spec.id,
                    label: spec.labelKey.localized,
                    bytes: isScanning ? 0 : otherBytes,
                    color: spec.color,
                    gradientColors: spec.gradientColors,
                    iconName: spec.iconName,
                    isScanning: isScanning,
                    scanProgress: isScanning ? otherProgress : 1
                )
            }
            let bytes = sizes[spec.id, default: 0]
            if !isScanning && bytes <= 0 { return nil }
            let itemScanning = isScanning && !completedKeys.contains(spec.id)
            return DiskCategoryItem(
                id: spec.id,
                label: spec.labelKey.localized,
                bytes: bytes,
                color: spec.color,
                gradientColors: spec.gradientColors,
                iconName: spec.iconName,
                isScanning: itemScanning,
                scanProgress: itemScanning ? scanProgress[spec.id, default: 0] : 1
            )
        }
    }

    /// Path completion plus a capped intra-path curve so a long folder walk still fills the tab.
    nonisolated static func categoryScanProgress(
        pathCount: Int,
        completedPaths: Int,
        filesInCurrentPath: Int,
        finished: Bool
    ) -> Double {
        if finished { return 1 }
        guard pathCount > 0 else { return 0 }
        let slice = 1.0 / Double(pathCount)
        let done = min(pathCount, max(0, completedPaths))
        let intra = filesInCurrentPath > 0
            ? min(0.92, 1 - exp(-Double(filesInCurrentPath) / 2500))
            : 0
        return min(0.99, Double(done) * slice + slice * intra)
    }

    private func fetchCategoryData() async {
        isCategoriesLoading = true
        completedCategoriesCount = 0

        let home = NSHomeDirectory()
        let specs = Self.allCategorySpecs(home: home)
        let scanSpecs = specs.filter { !$0.paths.isEmpty }

        var liveSizes: [String: Int64] = [:]
        var liveProgress: [String: Double] = [:]
        var completedKeys = Set<String>()
        diskCategories = Self.buildCategoryItems(
            specs: specs,
            sizes: liveSizes,
            completedKeys: completedKeys,
            otherBytes: 0,
            isScanning: true,
            scanProgress: liveProgress
        )

        let policy = ScanResourcePolicyCenter.shared.currentPolicy()
        let maxConcurrent = max(1, policy.maxParallelCategories)
        let pathCounts = Dictionary(uniqueKeysWithValues: scanSpecs.map { ($0.id, $0.paths.count) })

        let stream = AsyncStream<CategoryScanEvent> { continuation in
            let producer = Task.detached(priority: policy.taskPriority) {
                await ScanResourcePolicy.$active.withValue(policy) {
                    await BoundedConcurrency.forEach(
                        scanSpecs,
                        maxConcurrent: maxConcurrent,
                        priority: policy.taskPriority
                    ) { spec in
                        var completedPathBytes: Int64 = 0
                        var completedPaths = 0
                        for path in spec.paths {
                            if Task.isCancelled { break }
                            let baseBytes = completedPathBytes
                            let pathsDone = completedPaths
                            let pathSize = await Self.calculatePathSize(path) { partial, files in
                                continuation.yield(
                                    CategoryScanEvent(
                                        key: spec.id,
                                        bytes: baseBytes + partial,
                                        filesInCurrentPath: files,
                                        completedPaths: pathsDone,
                                        finished: false
                                    )
                                )
                            }
                            completedPathBytes += pathSize
                            completedPaths += 1
                            continuation.yield(
                                CategoryScanEvent(
                                    key: spec.id,
                                    bytes: completedPathBytes,
                                    filesInCurrentPath: 0,
                                    completedPaths: completedPaths,
                                    finished: false
                                )
                            )
                        }
                        continuation.yield(
                            CategoryScanEvent(
                                key: spec.id,
                                bytes: completedPathBytes,
                                filesInCurrentPath: 0,
                                completedPaths: completedPaths,
                                finished: true
                            )
                        )
                    }
                    continuation.finish()
                }
            }
            continuation.onTermination = { _ in
                producer.cancel()
            }
        }

        let uiClock = ContinuousClock()
        var lastUIUpdate = uiClock.now - .seconds(1)

        for await event in stream {
            liveSizes[event.key] = event.bytes
            liveProgress[event.key] = Self.categoryScanProgress(
                pathCount: pathCounts[event.key, default: 1],
                completedPaths: event.completedPaths,
                filesInCurrentPath: event.filesInCurrentPath,
                finished: event.finished
            )
            if event.finished {
                completedKeys.insert(event.key)
                completedCategoriesCount = completedKeys.count
            }
            // Cap main-thread SwiftUI rebuilds to ~4–5 Hz during scanning.
            if event.finished || uiClock.now - lastUIUpdate >= .milliseconds(220) {
                lastUIUpdate = uiClock.now
                diskCategories = Self.buildCategoryItems(
                    specs: specs,
                    sizes: liveSizes,
                    completedKeys: completedKeys,
                    otherBytes: 0,
                    isScanning: true,
                    scanProgress: liveProgress
                )
            }
        }

        // "Other" = used space not accounted for by the 5 scanned categories.
        let identifiedSum = scanSpecs.reduce(Int64(0)) { $0 + liveSizes[$1.id, default: 0] }
        let otherUsed = max(0, usedDiskSpace - identifiedSum)
        diskCategories = Self.buildCategoryItems(
            specs: specs,
            sizes: liveSizes,
            completedKeys: completedKeys,
            otherBytes: otherUsed,
            isScanning: false
        )
        isCategoriesLoading = false
    }

    nonisolated static func calculatePathSize(_ path: String) async -> Int64 {
        await calculatePathSize(path, onProgress: nil)
    }

    nonisolated static func calculatePathSize(
        _ path: String,
        onProgress: (@Sendable (Int64, Int) -> Void)?
    ) async -> Int64 {
        let qos = ScanResourcePolicy.current.dispatchQoS
        return await BlockingIO.run(qos: qos) { cancelFlag in
            let fm = FileManager.default
            let url = URL(fileURLWithPath: path)
            var isDirectory: ObjCBool = false

            guard fm.fileExists(atPath: path, isDirectory: &isDirectory) else { return 0 }
            if !isDirectory.boolValue {
                let attribs = try? fm.attributesOfItem(atPath: path)
                return (attribs?[.size] as? Int64) ?? 0
            }

            let keys: Set<URLResourceKey> = [
                .fileSizeKey,
                .isDirectoryKey,
                .isSymbolicLinkKey,
                .isUbiquitousItemKey,
                .ubiquitousItemDownloadingStatusKey,
            ]
            guard let enumerator = fm.enumerator(
                at: url,
                includingPropertiesForKeys: Array(keys),
                options: [.skipsHiddenFiles]
            ) else { return 0 }

            var totalSize: Int64 = 0
            var filesVisited = 0
            let clock = ContinuousClock()
            var lastReport = clock.now
            var finished = false

            while !finished {
                if cancelFlag.isCancelled { break }
                autoreleasepool {
                    var batchCount = 0
                    while batchCount < 256 {
                        if cancelFlag.isCancelled {
                            finished = true
                            return
                        }
                        guard let fileURL = enumerator.nextObject() as? URL else {
                            finished = true
                            return
                        }
                        batchCount += 1

                        if FileManager.shouldExclude(url: fileURL) {
                            if (try? fileURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                                enumerator.skipDescendants()
                            }
                            continue
                        }
                        guard let values = try? fileURL.resourceValues(forKeys: keys) else { continue }
                        if values.isSymbolicLink == true {
                            if values.isDirectory == true {
                                enumerator.skipDescendants()
                            }
                            continue
                        }
                        if FileManager.isNotDownloadedUbiquitous(values) {
                            if values.isDirectory == true {
                                enumerator.skipDescendants()
                            }
                            continue
                        }
                        if values.isDirectory == true {
                            continue
                        }
                        totalSize += Int64(values.fileSize ?? 0)
                        filesVisited += 1
                    }
                }

                if let onProgress, clock.now - lastReport >= .milliseconds(220) {
                    lastReport = clock.now
                    onProgress(totalSize, filesVisited)
                }
            }

            return totalSize
        }
    }
    
    var usedDiskSpace: Int64 {
        max(0, totalDiskSpace - availableDiskSpace)
    }

    var volumeSubtitle: String {
        DiskVolumeInfo(name: volumeName, formatDescription: volumeFormatDescription)
            .subtitle(totalBytes: totalDiskSpace)
    }
}

struct DiskSpaceMetrics: Equatable, Sendable {
    let total: Int64
    let free: Int64
    let available: Int64
    let purgeable: Int64

    static func make(total: Int64, availableCapacity: Int64, importantUsage: Int64?) -> DiskSpaceMetrics {
        let free = max(0, availableCapacity)
        let available = max(0, importantUsage ?? availableCapacity)
        return DiskSpaceMetrics(
            total: max(0, total),
            free: free,
            available: available,
            purgeable: max(0, available - free)
        )
    }

    /// Share of `total` in 0...100. Zero when the volume size is unknown.
    static func percent(of bytes: Int64, total: Int64) -> Double {
        guard total > 0 else { return 0 }
        return (Double(max(0, bytes)) / Double(total)) * 100
    }
}

struct DiskVolumeInfo: Equatable, Sendable {
    let name: String
    let formatDescription: String

    static func current() -> DiskVolumeInfo {
        let url = URL(fileURLWithPath: "/")
        let values = try? url.resourceValues(forKeys: [
            .volumeNameKey,
            .volumeLocalizedFormatDescriptionKey,
        ])
        return DiskVolumeInfo(
            name: values?.volumeName ?? "",
            formatDescription: values?.volumeLocalizedFormatDescription ?? ""
        )
    }

    func subtitle(totalBytes: Int64) -> String {
        var parts: [String] = []
        if !name.isEmpty { parts.append(name) }
        if totalBytes > 0 { parts.append(totalBytes.formattedByteCount()) }
        if !formatDescription.isEmpty { parts.append(formatDescription) }
        return parts.joined(separator: " · ")
    }
}
