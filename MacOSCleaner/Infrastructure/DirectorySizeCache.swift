import Foundation

public struct CachedDirectoryInfo: Sendable {
    public let size: Int64
    public let fileCount: Int
    public let timestamp: Date

    public init(size: Int64, fileCount: Int, timestamp: Date) {
        self.size = size
        self.fileCount = fileCount
        self.timestamp = timestamp
    }

    public var isExpired: Bool {
        Date().timeIntervalSince(timestamp) > 300 // 5 minutes TTL
    }
}

public actor DirectorySizeCache {
    private struct InFlightEntry {
        let task: Task<CachedDirectoryInfo?, Never>
        var waiters: Set<UUID>
    }

    private var cache: [String: CachedDirectoryInfo] = [:]
    private var inFlight: [String: InFlightEntry] = [:]

    /// Optional custom computer for deterministic unit tests (e.g. simulating slow I/O or counting walks).
    private let computeOverride: (@Sendable (String, CancellationFlag) -> CachedDirectoryInfo?)?

    public init(
        computeOverride: (@Sendable (String, CancellationFlag) -> CachedDirectoryInfo?)? = nil
    ) {
        self.computeOverride = computeOverride
    }

    public func getSize(for path: String) async -> Int64 {
        (await getSizeIfCompleted(for: path)) ?? 0
    }

    /// Returns the measured directory size, or `nil` if the walk was cancelled before finishing.
    /// Cancelled/partial walks are never written into the cache.
    public func getSizeIfCompleted(for path: String) async -> Int64? {
        if let cached = cache[path], !cached.isExpired {
            return cached.size
        }

        let waiterID = UUID()
        let task: Task<CachedDirectoryInfo?, Never>
        if var existing = inFlight[path] {
            existing.waiters.insert(waiterID)
            inFlight[path] = existing
            task = existing.task
        } else {
            let policy = ScanResourcePolicy.current
            let override = computeOverride
            let created = Task.detached(priority: policy.taskPriority) {
                await BlockingIO.run(qos: policy.dispatchQoS) { cancelFlag in
                    if let override {
                        return override(path, cancelFlag)
                    }
                    return Self.computeSize(path, cancelFlag: cancelFlag)
                }
            }
            inFlight[path] = InFlightEntry(task: created, waiters: [waiterID])
            task = created
        }

        let info: CachedDirectoryInfo? = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            Task {
                await self.releaseWaiter(id: waiterID, for: path, cancelIfLast: true)
            }
        }

        await releaseWaiter(id: waiterID, for: path, cancelIfLast: false)

        guard let info, !Task.isCancelled else {
            return nil
        }

        cache[path] = info
        return info.size
    }

    private func releaseWaiter(id waiterID: UUID, for path: String, cancelIfLast: Bool) {
        guard var entry = inFlight[path] else { return }
        guard entry.waiters.remove(waiterID) != nil else { return }
        if entry.waiters.isEmpty {
            if cancelIfLast {
                entry.task.cancel()
            }
            inFlight.removeValue(forKey: path)
        } else {
            inFlight[path] = entry
        }
    }

    public func invalidate(_ path: String) {
        cache.removeValue(forKey: path)
        inFlight[path]?.task.cancel()
        inFlight.removeValue(forKey: path)
        FileManager.clearSizeCache()
    }

    public func invalidateAll() {
        cache.removeAll()
        for entry in inFlight.values {
            entry.task.cancel()
        }
        inFlight.removeAll()
        FileManager.clearSizeCache()
    }

    /// Reclaimable disk footprint (allocated blocks), not logical/apparent size.
    /// APFS clones in DerivedData can report tens of GB logical while only
    /// hundreds of MB are actually freed on delete.
    private nonisolated static func computeSize(_ path: String, cancelFlag: CancellationFlag) -> CachedDirectoryInfo? {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: path)
        var size: Int64 = 0
        var fileCount: Int = 0
        let keys: [URLResourceKey] = [
            .fileSizeKey,
            .totalFileAllocatedSizeKey,
            .isDirectoryKey,
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey
        ]
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: []
        ) else {
            return CachedDirectoryInfo(size: 0, fileCount: 0, timestamp: Date())
        }

        var stopEnumerating = false
        while !stopEnumerating {
            if cancelFlag.isCancelled { return nil }
            autoreleasepool {
                var batchCount = 0
                while batchCount < 256 {
                    if cancelFlag.isCancelled {
                        stopEnumerating = true
                        break
                    }
                    guard let fileURL = enumerator.nextObject() as? URL else {
                        stopEnumerating = true
                        break
                    }
                    batchCount += 1
                    let shouldExclude = FileManager.shouldExclude(url: fileURL)
                    if shouldExclude {
                        if (try? fileURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                            enumerator.skipDescendants()
                        }
                        continue
                    }
                    guard let values = try? fileURL.resourceValues(forKeys: Set(keys)) else {
                        continue
                    }
                    if FileManager.isNotDownloadedUbiquitous(values) {
                        if values.isDirectory == true { enumerator.skipDescendants() }
                        continue
                    }
                    fileCount += 1
                    // Prefer allocated (physical) size — what deleting actually reclaims.
                    // Use allocated even when 0 (true sparse files); only fall back if key is missing.
                    if let allocated = values.totalFileAllocatedSize {
                        size += Int64(allocated)
                    } else if let fileSize = values.fileSize {
                        size += Int64(fileSize)
                    }
                }
            }
        }
        if cancelFlag.isCancelled { return nil }
        return CachedDirectoryInfo(size: size, fileCount: fileCount, timestamp: Date())
    }
}
