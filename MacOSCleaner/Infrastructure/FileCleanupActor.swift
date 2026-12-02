import Foundation
import OSLog
import os

private extension Logger {
    static let fileActor = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "FileCleanupActor")
}

public actor FileCleanupActor {
    private let safetyManager: SafetyManager
    private let sizeCache: DirectorySizeCache
    private let fileSystemContext: FileSystemContext
    private let trashManager: TrashManager
    private let fm = FileManager.default

    /// Skip scan preview for items that reclaim nothing meaningful on disk.
    private static let minPreviewBytes: Int64 = 1024

    /// Bytes actually removed in the current task tree; lets callers journal work done before an abort.
    @TaskLocal static var freedBytesTally: OSAllocatedUnfairLock<Int64>?

    public init(
        safetyManager: SafetyManager = SafetyManager(),
        sizeCache: DirectorySizeCache = DirectorySizeCache(),
        fileSystemContext: FileSystemContext = .production,
        trashManager: TrashManager? = nil
    ) {
        self.safetyManager = safetyManager
        self.sizeCache = sizeCache
        self.fileSystemContext = fileSystemContext
        self.trashManager = trashManager ?? TrashManager(safetyManager: safetyManager)
    }

    private func deleteItem(at url: URL, bypassTrash: Bool) async throws {
        try fileSystemContext.assertAllowedForMutation(url)
        try await trashManager.removeItem(at: url, bypassTrash: bypassTrash)
    }

    private func recordFreed(_ bytes: Int64) {
        guard bytes > 0 else { return }
        Self.freedBytesTally?.withLock { $0 += bytes }
    }

    static func removedSizeUnknownLog(_ path: String) -> String {
        "  \(shortPath(path)) — removed (size unknown)"
    }

    func getDirectorySize(_ path: String) async -> Int64 {
        await sizeCache.getSize(for: path)
    }

    func cleanContents(of path: String, dryRun: Bool, bypassTrash: Bool = false, progress: (@Sendable (CleanupEngineEvent) -> Void)? = nil) async throws -> (freed: Int64, item: CleanupFileItem?, failedCount: Int) {
        try Task.checkCancellation()
        let url = URL(fileURLWithPath: path)
        try safetyManager.validate(url: url)
        try fileSystemContext.assertAllowedForMutation(url)

        guard fm.fileExists(atPath: path) else {
            progress?(.log("  \(Self.shortPath(path)) — not found, skipped"))
            return (0, nil, 0)
        }

        // Do not traverse into symlink directories — leaf symlink is removed as the link itself.
        if safetyManager.isSymlinkDirectory(url) {
            progress?(.log("  \(Self.shortPath(path)) — symlink directory, skipped"))
            return (0, nil, 0)
        }

        var isDir: ObjCBool = false
        fm.fileExists(atPath: path, isDirectory: &isDir)

        if !isDir.boolValue {
            let size = Self.physicalSize(of: path, fm: fm)
            if dryRun {
                progress?(.log("  \(Self.shortPath(path)) — \(Self.formatBytes(size))"))
                guard size >= Self.minPreviewBytes else { return (0, nil, 0) }
                return (size, Self.fileItemForPath(path, size: size, isDirectory: false), 0)
            }
            do {
                try await deleteItem(at: url, bypassTrash: bypassTrash)
            } catch {
                progress?(.log("  \(Self.shortPath(path)) — delete failed: \(error.localizedDescription)"))
                Logger.fileActor.error("Delete failed \(path, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return (0, nil, 1)
            }
            guard !fm.fileExists(atPath: path) else {
                progress?(.log("  \(Self.shortPath(path)) — still present after delete, not counting"))
                return (0, nil, 1)
            }
            recordFreed(size)
            progress?(.log("  \(Self.shortPath(path)) — removed, freed \(Self.formatBytes(size))"))
            return (size, nil, 0)
        }

        if dryRun {
            let before = await getDirectorySize(path)
            progress?(.log("  \(Self.shortPath(path)) — \(Self.formatBytes(before))"))
            guard before >= Self.minPreviewBytes else { return (0, nil, 0) }
            return (before, Self.fileItemForPath(path, size: before, isDirectory: true), 0)
        }

        let contents: [String]
        do {
            contents = try fm.contentsOfDirectory(atPath: path)
        } catch {
            let nsError = error as NSError
            if (nsError.domain == NSPOSIXErrorDomain && (nsError.code == Int(EPERM) || nsError.code == Int(EACCES)))
                || (nsError.domain == NSCocoaErrorDomain && (nsError.code == NSFileReadNoPermissionError || nsError.code == NSFileWriteNoPermissionError)) {
                progress?(.log("  \(Self.shortPath(path)) — access denied by macOS (Full Disk Access required)"))
            } else {
                progress?(.log("  \(Self.shortPath(path)) — read failed: \(error.localizedDescription)"))
            }
            return (0, nil, 1)
        }
        var freed: Int64 = 0
        var removedCount = 0
        var failedCount = 0
        let runningBundle = Bundle.main.bundlePath
        for item in contents {
            try Task.checkCancellation()
            let itemURL = url.appendingPathComponent(item)
            // Never delete the live app / test host (e.g. DerivedData/.../MacOSCleaner.app).
            if Self.pathContainsRunningBundle(itemURL.path, bundlePath: runningBundle) {
                progress?(.log("  \(Self.shortPath(itemURL.path)) — running app, skipped"))
                continue
            }
            // Skip symlink directories; leaf symlinks are removed as links (validate allows them).
            if safetyManager.isSymlinkDirectory(itemURL) {
                progress?(.log("  \(Self.shortPath(itemURL.path)) — symlink directory, skipped"))
                continue
            }
            guard (try? safetyManager.validate(url: itemURL)) != nil else {
                progress?(.log("  \(Self.shortPath(itemURL.path)) — protected, skipped"))
                continue
            }
            // Measure once before deletion so we never need a second post-deletion traversal.
            var childIsDir: ObjCBool = false
            fm.fileExists(atPath: itemURL.path, isDirectory: &childIsDir)
            let itemSize: Int64
            if childIsDir.boolValue {
                itemSize = await getDirectorySize(itemURL.path)
            } else {
                itemSize = Self.physicalSize(of: itemURL.path, fm: fm)
            }
            do {
                try await deleteItem(at: itemURL, bypassTrash: bypassTrash)
                if !fm.fileExists(atPath: itemURL.path) {
                    freed += itemSize
                    recordFreed(itemSize)
                    removedCount += 1
                    if childIsDir.boolValue {
                        await sizeCache.invalidate(itemURL.path)
                    }
                } else {
                    failedCount += 1
                    progress?(.log("  \(Self.shortPath(itemURL.path)) — still present after delete, not counting"))
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                failedCount += 1
                progress?(.log("  \(Self.shortPath(itemURL.path)) — delete failed: \(error.localizedDescription)"))
                Logger.fileActor.error("Delete failed \(itemURL.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }

        await sizeCache.invalidate(path)
        if failedCount > 0 {
            progress?(.log("  \(Self.shortPath(path)) — removed \(removedCount), failed \(failedCount), freed \(Self.formatBytes(freed))"))
        } else if freed > 0 {
            progress?(.log("  \(Self.shortPath(path)) — removed \(removedCount) items, freed \(Self.formatBytes(freed))"))
        }
        return (freed, nil, failedCount)
    }

    func removeDirectory(
        _ path: String,
        dryRun: Bool,
        bypassTrash: Bool = false,
        sizeHint: DirectorySizeMeasurement? = nil,
        progress: (@Sendable (CleanupEngineEvent) -> Void)? = nil
    ) async throws -> (freed: Int64, item: CleanupFileItem?) {
        let url = URL(fileURLWithPath: path)
        try safetyManager.validate(url: url)
        try fileSystemContext.assertAllowedForMutation(url)

        guard fm.fileExists(atPath: path) else {
            progress?(.log("  \(Self.shortPath(path)) — not found, skipped"))
            return (0, nil)
        }

        if Self.pathContainsRunningBundle(path, bundlePath: Bundle.main.bundlePath) {
            progress?(.log("  \(Self.shortPath(path)) — running app, skipped"))
            return (0, nil)
        }

        let before: Int64
        let sizeUnknown: Bool
        switch sizeHint {
        case .some(.measured(let size)):
            before = size
            sizeUnknown = false
        case .some(.timedOut):
            before = 0
            sizeUnknown = true
        case .none:
            before = await getDirectorySize(path)
            sizeUnknown = false
        }

        if dryRun {
            progress?(.log("  \(Self.shortPath(path)) — \(Self.formatBytes(before))"))
            guard before >= Self.minPreviewBytes else { return (0, nil) }
            return (before, Self.fileItemForPath(path, size: before, isDirectory: true))
        }

        do {
            try await deleteItem(at: url, bypassTrash: bypassTrash)
        } catch {
            progress?(.log("  \(Self.shortPath(path)) — delete failed: \(error.localizedDescription)"))
            Logger.fileActor.error("Delete failed \(path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return (0, nil)
        }
        await sizeCache.invalidate(path)
        guard !fm.fileExists(atPath: path) else {
            progress?(.log("  \(Self.shortPath(path)) — still present after delete, not counting"))
            return (0, nil)
        }
        if sizeUnknown {
            progress?(.log(Self.removedSizeUnknownLog(path)))
            return (0, nil)
        }
        recordFreed(before)
        progress?(.log("  \(Self.shortPath(path)) — removed, freed \(Self.formatBytes(before))"))
        return (before, nil)
    }

    func removeFile(_ path: String, dryRun: Bool, bypassTrash: Bool = false, progress: (@Sendable (CleanupEngineEvent) -> Void)? = nil) async throws -> (freed: Int64, item: CleanupFileItem?) {
        let url = URL(fileURLWithPath: path)
        try safetyManager.validate(url: url)
        try fileSystemContext.assertAllowedForMutation(url)

        guard fm.fileExists(atPath: path) else {
            progress?(.log("  \(Self.shortPath(path)) — not found, skipped"))
            return (0, nil)
        }
        let size = Self.physicalSize(of: path, fm: fm)
        let attrs = try? fm.attributesOfItem(atPath: path)

        if dryRun {
            progress?(.log("  \(Self.shortPath(path)) — \(Self.formatBytes(size))"))
            guard size >= Self.minPreviewBytes else { return (0, nil) }
            let modDate = attrs?[.modificationDate] as? Date
            let item = CleanupFileItem(path: path, sizeBytes: size, modificationDate: modDate, isDirectory: false)
            return (size, item)
        }

        do {
            try await deleteItem(at: url, bypassTrash: bypassTrash)
        } catch {
            progress?(.log("  \(Self.shortPath(path)) — delete failed: \(error.localizedDescription)"))
            Logger.fileActor.error("Delete failed \(path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return (0, nil)
        }
        guard !fm.fileExists(atPath: path) else {
            progress?(.log("  \(Self.shortPath(path)) — still present after delete, not counting"))
            return (0, nil)
        }
        recordFreed(size)
        progress?(.log("  \(Self.shortPath(path)) — removed, freed \(Self.formatBytes(size))"))
        return (size, nil)
    }

    func cleanOldFiles(in path: String, olderThanDays days: Int, dryRun: Bool, bypassTrash: Bool = false, progress: (@Sendable (CleanupEngineEvent) -> Void)? = nil) async throws -> (freed: Int64, item: CleanupFileItem?) {
        guard fm.fileExists(atPath: path) else {
            progress?(.log("  \(Self.shortPath(path)) — not found, skipped"))
            return (0, nil)
        }
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date().addingTimeInterval(-Double(days) * 86400)
        var freed: Int64 = 0
        var removedCount = 0

        let contents: [String]
        do {
            contents = try fm.contentsOfDirectory(atPath: path)
        } catch {
            let nsError = error as NSError
            if (nsError.domain == NSPOSIXErrorDomain && (nsError.code == Int(EPERM) || nsError.code == Int(EACCES)))
                || (nsError.domain == NSCocoaErrorDomain && (nsError.code == NSFileReadNoPermissionError || nsError.code == NSFileWriteNoPermissionError)) {
                progress?(.log("  \(Self.shortPath(path)) — access denied by macOS (Full Disk Access required)"))
            } else {
                progress?(.log("  \(Self.shortPath(path)) — read failed: \(error.localizedDescription)"))
            }
            return (0, nil)
        }

        let runningBundle = Bundle.main.bundlePath
        for item in contents {
            try Task.checkCancellation()
            let itemURL = URL(fileURLWithPath: path).appendingPathComponent(item)
            if Self.pathContainsRunningBundle(itemURL.path, bundlePath: runningBundle) {
                continue
            }
            if safetyManager.isSymlinkDirectory(itemURL) {
                continue
            }
            guard (try? safetyManager.validate(url: itemURL, policy: .cleanup)) != nil else {
                continue
            }
            guard (try? fileSystemContext.assertAllowedForMutation(itemURL)) != nil else {
                continue
            }

            let attrs = try? fm.attributesOfItem(atPath: itemURL.path)
            if let modDate = attrs?[.modificationDate] as? Date, modDate < cutoffDate {
                var isDir: ObjCBool = false
                fm.fileExists(atPath: itemURL.path, isDirectory: &isDir)
                let size: Int64
                if isDir.boolValue {
                    size = await getDirectorySize(itemURL.path)
                } else {
                    size = Self.physicalSize(of: itemURL.path, fm: fm)
                }
                if dryRun {
                    freed += size
                    removedCount += 1
                } else {
                    do {
                        try await deleteItem(at: itemURL, bypassTrash: bypassTrash)
                        guard !fm.fileExists(atPath: itemURL.path) else { continue }
                        freed += size
                        recordFreed(size)
                        removedCount += 1
                    } catch {
                        progress?(.log("  \(Self.shortPath(itemURL.path)) — delete failed: \(error.localizedDescription)"))
                    }
                }
            }
        }
        if dryRun {
            progress?(.log("  \(Self.shortPath(path)) — \(removedCount) items older than \(days) days (\(Self.formatBytes(freed)))"))
            guard freed >= Self.minPreviewBytes else { return (0, nil) }
            return (freed, Self.fileItemForPath(path, size: freed, isDirectory: true))
        } else {
            progress?(.log("  \(Self.shortPath(path)) — removed \(removedCount) old items, freed \(Self.formatBytes(freed))"))
        }
        return (freed, nil)
    }

    func cleanOldFilesRecursive(in path: String, olderThanDays days: Int, dryRun: Bool, bypassTrash: Bool = false, progress: (@Sendable (CleanupEngineEvent) -> Void)? = nil) async throws -> (freed: Int64, item: CleanupFileItem?) {
        guard fm.fileExists(atPath: path) else {
            progress?(.log("  \(Self.shortPath(path)) — not found, skipped"))
            return (0, nil)
        }
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date().addingTimeInterval(-Double(days) * 86400)
        let runningBundle = Bundle.main.bundlePath
        let safety = safetyManager
        let fsContext = fileSystemContext

        // Enumerate off the cooperative pool so other categories and UI stay responsive.
        let qos = ScanResourcePolicy.current.dispatchQoS
        let candidates: [(path: String, size: Int64)] = await BlockingIO.run(qos: qos) { cancelFlag in
            let localFM = FileManager.default
            guard let enumerator = localFM.enumerator(atPath: path) else { return [] }
            var matched: [(String, Int64)] = []
            while let item = enumerator.nextObject() as? String {
                if cancelFlag.isCancelled { break }
                let itemPath = "\(path)/\(item)"
                let itemURL = URL(fileURLWithPath: itemPath)
                if Self.pathContainsRunningBundle(itemURL.path, bundlePath: runningBundle) {
                    continue
                }
                if FileManager.shouldExclude(url: itemURL) {
                    var isDir: ObjCBool = false
                    localFM.fileExists(atPath: itemPath, isDirectory: &isDir)
                    if isDir.boolValue { enumerator.skipDescendants() }
                    continue
                }
                if safety.isSymlinkDirectory(itemURL) {
                    enumerator.skipDescendants()
                    continue
                }
                guard (try? safety.validate(url: itemURL, policy: .cleanup)) != nil,
                      (try? fsContext.assertAllowedForMutation(itemURL)) != nil else {
                    continue
                }
                let attrs = try? localFM.attributesOfItem(atPath: itemPath)
                if let modDate = attrs?[.modificationDate] as? Date, modDate < cutoffDate {
                    let size = Self.physicalSize(of: itemPath, fm: localFM)
                    matched.append((itemPath, size))
                }
            }
            return matched
        }

        try Task.checkCancellation()

        var freed: Int64 = 0
        var removedCount = 0
        for (itemPath, size) in candidates {
            try Task.checkCancellation()
            if dryRun {
                freed += size
                removedCount += 1
            } else {
                let itemURL = URL(fileURLWithPath: itemPath)
                do {
                    try await deleteItem(at: itemURL, bypassTrash: bypassTrash)
                    guard !fm.fileExists(atPath: itemPath) else { continue }
                    freed += size
                    recordFreed(size)
                    removedCount += 1
                } catch {
                    progress?(.log("  \(Self.shortPath(itemPath)) — delete failed: \(error.localizedDescription)"))
                }
            }
        }

        if dryRun {
            progress?(.log("  \(Self.shortPath(path)) — \(removedCount) items older than \(days) days (\(Self.formatBytes(freed)))"))
            guard freed >= Self.minPreviewBytes else { return (0, nil) }
            return (freed, Self.fileItemForPath(path, size: freed, isDirectory: true))
        } else {
            progress?(.log("  \(Self.shortPath(path)) — removed \(removedCount) old items, freed \(Self.formatBytes(freed))"))
        }
        return (freed, nil)
    }

    func cleanContentsBatch(_ paths: [String], dryRun: Bool, bypassTrash: Bool = false, progress: (@Sendable (CleanupEngineEvent) -> Void)? = nil) async throws -> Int64 {
        var totalFreed: Int64 = 0
        for path in paths {
            try Task.checkCancellation()
            let (freed, item, _) = try await cleanContents(of: path, dryRun: dryRun, bypassTrash: bypassTrash, progress: progress)
            totalFreed += freed
            if dryRun, let item { emitFileItem(item, category: nil, parentName: nil, progress: progress) }
        }
        return totalFreed
    }

    func emitFileItem(_ item: CleanupFileItem?, category: String?, parentName: String?, progress: (@Sendable (CleanupEngineEvent) -> Void)?) {
        guard let item, item.sizeBytes >= Self.minPreviewBytes else { return }
        progress?(.fileItem(
            path: item.path,
            sizeBytes: item.sizeBytes,
            modificationDate: item.modificationDate,
            isDirectory: item.isDirectory,
            category: category ?? "",
            parentName: parentName
        ))
    }

    static func fileItemForPath(_ path: String, size: Int64, isDirectory: Bool) -> CleanupFileItem? {
        let fm = FileManager.default
        let attrs = try? fm.attributesOfItem(atPath: path)
        let modDate = attrs?[.modificationDate] as? Date
        return CleanupFileItem(path: path, sizeBytes: size, modificationDate: modDate, isDirectory: isDirectory)
    }

    /// Physical allocated size for a single file (or directory via getDirectorySize).
    static func physicalSize(of path: String, fm: FileManager) -> Int64 {
        let url = URL(fileURLWithPath: path)
        if let values = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey]) {
            if let allocated = values.totalFileAllocatedSize {
                return Int64(allocated)
            }
            if let fileSize = values.fileSize {
                return Int64(fileSize)
            }
        }
        return (try? fm.attributesOfItem(atPath: path)[.size] as? Int64) ?? 0
    }

    static func formatBytes(_ bytes: Int64) -> String {
        if bytes < 1024 { return String(format: "format_bytes_b".localized, bytes) }
        if bytes < 1024 * 1024 { return String(format: "format_bytes_kb".localized, Double(bytes) / 1024) }
        if bytes < 1024 * 1024 * 1024 { return String(format: "format_bytes_mb".localized, Double(bytes) / (1024 * 1024)) }
        return String(format: "format_bytes_gb".localized, Double(bytes) / (1024 * 1024 * 1024))
    }

    static func shortPath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.replacingOccurrences(of: home, with: "~")
    }

    /// True when `path` is the running bundle or an ancestor/descendant of it.
    static func pathContainsRunningBundle(_ path: String, bundlePath: String) -> Bool {
        let p = URL(fileURLWithPath: path).standardizedFileURL.path
        let b = URL(fileURLWithPath: bundlePath).standardizedFileURL.path
        guard !b.isEmpty else { return false }
        return p == b || b.hasPrefix(p + "/") || p.hasPrefix(b + "/")
    }
}
