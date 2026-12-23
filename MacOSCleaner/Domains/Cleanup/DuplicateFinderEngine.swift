// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import Foundation
import CryptoKit
import Darwin
import OSLog

private extension Logger {
    static let duplicateEngine = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "DuplicateFinderEngine")
}

public actor DuplicateFinderEngine {
    public enum ScanStage: Sendable, Equatable {
        case collectingFiles
        case sizeFiltering
        case headerHashing(current: Int, total: Int)
        case fullHashing(current: Int, total: Int)
        case completed
    }

    public struct Progress: Sendable {
        public let stage: ScanStage
        public let filesScanned: Int
        public let duplicateGroupsFound: Int

        public init(stage: ScanStage, filesScanned: Int, duplicateGroupsFound: Int) {
            self.stage = stage
            self.filesScanned = filesScanned
            self.duplicateGroupsFound = duplicateGroupsFound
        }
    }

    private let fm = FileManager.default
    private let safetyManager: SafetyManager
    private let trashManager: TrashManager

    /// System and user directory names to skip during duplicate scanning — system OS directories, Library, VCS, caches, package managers, asset catalogs.
    private static let excludedDirectoryNames: Set<String> = [
        // System OS roots
        "System", "Library", "Applications", "usr", "bin", "sbin",
        "private", "etc", "var", "tmp", "opt", "dev", "Volumes",
        "Network", "cores",
        // Developer & Build artifacts
        "DerivedData", ".build", "build", "Build", "bin", "obj", "out",
        ".git", ".svn", ".hg",
        "node_modules", ".npm", "Pods", ".cocoapods",
        "__pycache__", ".tox", "venv", ".venv",
        ".Trash", ".Spotlight-V100", ".fseventsd",
        "Intermediates.noindex", "Index.noindex",
        ".swiftpm", "Assets.xcassets", "xcassets",
        ".config", ".cache", ".local", ".vscode", ".idea", ".eclipse",
        ".m2", ".cargo", ".rustup", ".gradle", ".nvm", ".yarn",
        ".docker", ".kube", ".aws", ".ssh", ".gnupg"
    ]

    /// Directory extensions whose contents must NEVER be scanned as user duplicates (Asset catalogs, Xcode projects, App bundles).
    private static let excludedDirectoryExtensions: Set<String> = [
        "xcassets", "imageset", "appiconset", "colorset", "symbolset", "dataset", "stitchgroup",
        "xcodeproj", "xcworkspace", "xcdatamodeld",
        "app", "framework", "plugin", "bundle", "kext", "systemextension", "qlgenerator", "mdimporter", "dsym"
    ]

    /// File extensions to skip — source code, build intermediates, system resources, and database files that must never be deleted as user duplicates.
    private static let excludedExtensions: Set<String> = [
        // Build & Intermediate files
        "o", "d", "dia", "swiftdeps", "swiftsourceinfo",
        "swiftmodule", "swiftinterface", "swiftdoc",
        "hmap", "modulemap", "pcm", "pch",
        "pyc", "pyo", "class", "a", "dylib", "so",
        // Source Code & Project Configs
        "swift", "m", "h", "mm", "c", "cpp", "hpp", "cs", "java", "kt",
        "ts", "js", "jsx", "tsx", "py", "rb", "go", "rs", "php",
        "css", "scss", "sass", "less", "html", "htm", "xml", "json", "yaml", "yml",
        "plist", "storyboard", "xib", "entitlements", "pbxproj", "lock", "toml",
        "properties", "gradle", "cmake", "make",
        // System Resources, Fonts, Localizations & Databases
        "strings", "stringsdict", "po", "mo", "icns", "car", "nib",
        "ttf", "otf", "woff", "woff2", "eot", "icc", "icm", "xmp",
        "dat", "icu", "db", "sqlite", "sqlite3", "db-wal", "db-shm", "log"
    ]

    public init(safetyManager: SafetyManager = SafetyManager(), trashManager: TrashManager? = nil) {
        self.safetyManager = safetyManager
        self.trashManager = trashManager ?? TrashManager(safetyManager: safetyManager)
    }

    /// Checks if a file path is safe to scan and recommend for user duplicate removal.
    nonisolated static func isSafeUserFilePath(
        _ path: String,
        home: String = FileManager.default.homeDirectoryForCurrentUser.path,
        allowExternalVolumes: Bool = false
    ) -> Bool {
        // User temp (`/var/folders/…`, `/private/var/folders/…`) is a valid scan root.
        if path.hasPrefix("/var/folders/") || path.hasPrefix("/private/var/folders/") {
            return true
        }

        if allowExternalVolumes && SafetyManager.isAllowedExternalVolumePath(path, policy: .userSelected) {
            return true
        }

        let forbiddenPrefixes = [
            "/System", "/Library", "/Applications", "/usr", "/bin", "/sbin",
            "/private", "/etc", "/var", "/tmp", "/opt", "/dev", "/Volumes", "/Network", "/cores"
        ]
        for prefix in forbiddenPrefixes {
            if path == prefix || path.hasPrefix(prefix + "/") {
                return false
            }
        }

        let userForbiddenPrefixes = [
            "\(home)/Library",
            "\(home)/.ssh",
            "\(home)/.gnupg",
            "\(home)/.Trash"
        ]
        for prefix in userForbiddenPrefixes {
            if path == prefix || path.hasPrefix(prefix + "/") {
                return false
            }
        }

        return true
    }

    func isSafeUserFilePath(_ path: String, allowExternalVolumes: Bool = false) -> Bool {
        Self.isSafeUserFilePath(path, home: fm.homeDirectoryForCurrentUser.path, allowExternalVolumes: allowExternalVolumes)
    }

    private static func isExplicitExternalVolumeRoot(_ directory: URL) -> Bool {
        let normalized = NormalizedPath.string(directory.standardizedFileURL.path)
        let components = normalized.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard components.count >= 2, components[0].lowercased() == "volumes" else { return false }
        guard SafetyManager.isAllowedExternalVolumeName(components[1]) else { return false }
        let resolved = NormalizedPath.resolvedString(normalized)
        return resolved.lowercased().hasPrefix("/volumes/")
    }

    /// Scans a directory for duplicate files using multi-stage comparison (Size -> Header SHA256 -> Full SHA256).
    public func scan(
        directory: URL,
        minSizeBytes: Int64 = 51200, // 50 KB minimum
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async throws -> [DuplicateGroup] {
        try Task.checkCancellation()

        let policy = ScanResourcePolicy.current
        return try await ScanActivity.run(policy: policy, reason: "Scanning duplicates at \(directory.lastPathComponent)") {
            let allowExternalVolumes = Self.isExplicitExternalVolumeRoot(directory)
            progress?(Progress(stage: .collectingFiles, filesScanned: 0, duplicateGroupsFound: 0))

            let homePath = fm.homeDirectoryForCurrentUser.path
            let rawGroups: [(fileSize: Int64, hash: String, items: [(url: URL, date: Date?, storage: APFSStorageIdentity)])] = try await BlockingIO.runThrowing(qos: policy.dispatchQoS) { cancelFlag in
            let localFM = FileManager.default
            var filesBySize: [Int64: [URL]] = [:]
            var totalScanned = 0

            let keys: [URLResourceKey] = [
                .fileSizeKey,
                .isDirectoryKey,
                .isPackageKey,
                .isSymbolicLinkKey,
                .contentModificationDateKey,
                .isUbiquitousItemKey,
                .ubiquitousItemDownloadingStatusKey
            ]

            guard let enumerator = localFM.enumerator(
                at: directory,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else {
                return []
            }

            while let obj = enumerator.nextObject() {
                if cancelFlag.isCancelled { throw CancellationError() }
                guard let fileURL = obj as? URL else { continue }

                guard let resourceValues = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }

                let path = fileURL.path
                let dirName = fileURL.lastPathComponent
                let dirExt = fileURL.pathExtension.lowercased()

                if resourceValues.isDirectory == true {
                    if Self.excludedDirectoryNames.contains(dirName)
                        || Self.excludedDirectoryExtensions.contains(dirExt)
                        || UserScanExclusions.isExcluded(fileURL)
                        || !Self.isSafeUserFilePath(path, home: homePath, allowExternalVolumes: allowExternalVolumes) {
                        enumerator.skipDescendants()
                    }
                    continue
                }

                if UserScanExclusions.isExcluded(fileURL) { continue }

                if resourceValues.isSymbolicLink == true || resourceValues.isPackage == true {
                    continue
                }

                if FileManager.isNotDownloadedUbiquitous(resourceValues) {
                    continue
                }

                guard Self.isSafeUserFilePath(path, home: homePath, allowExternalVolumes: allowExternalVolumes) else { continue }

                let pathExt = fileURL.pathExtension.lowercased()
                if Self.excludedExtensions.contains(pathExt) { continue }

                let pathComponents = fileURL.pathComponents
                if pathComponents.contains(where: { comp in
                    let ext = (comp as NSString).pathExtension.lowercased()
                    return Self.excludedDirectoryExtensions.contains(ext)
                }) {
                    continue
                }

                let size = Int64(resourceValues.fileSize ?? 0)
                guard size >= minSizeBytes else { continue }

                totalScanned += 1
                filesBySize[size, default: []].append(fileURL)

                if totalScanned % 500 == 0 {
                    progress?(Progress(stage: .collectingFiles, filesScanned: totalScanned, duplicateGroupsFound: 0))
                }
            }

            // Stage 1: Keep sizes with >= 2 files
            progress?(Progress(stage: .sizeFiltering, filesScanned: totalScanned, duplicateGroupsFound: 0))
            let sizeCandidates = filesBySize.filter { $0.value.count > 1 }

            var headerCandidates: [String: [URL]] = [:]
            let totalHeaderCheck = sizeCandidates.values.reduce(0) { $0 + $1.count }

            // Stage 2: Header 4KB Hash
            var currentHeaderCheck = 0
            for (size, urls) in sizeCandidates {
                if cancelFlag.isCancelled { throw CancellationError() }
                for url in urls {
                    if cancelFlag.isCancelled { throw CancellationError() }
                    currentHeaderCheck += 1
                    progress?(Progress(
                        stage: .headerHashing(current: currentHeaderCheck, total: totalHeaderCheck),
                        filesScanned: totalScanned,
                        duplicateGroupsFound: 0
                    ))

                    if let headerHash = Self.computeHeaderHashStatic(fileURL: url) {
                        let key = "\(size)_\(headerHash)"
                        headerCandidates[key, default: []].append(url)
                    }
                }
            }

            let fullCandidates = headerCandidates.filter { $0.value.count > 1 }
            let totalFullCheck = fullCandidates.values.reduce(0) { $0 + $1.count }

            // Stage 3: Full SHA-256 Hash
            var fullHashGroups: [String: [(url: URL, date: Date?)]] = [:]
            var currentFullCheck = 0

            for urls in fullCandidates.values {
                if cancelFlag.isCancelled { throw CancellationError() }
                for url in urls {
                    if cancelFlag.isCancelled { throw CancellationError() }
                    currentFullCheck += 1

                    if let fullHash = Self.computeFullHashStatic(fileURL: url, cancelFlag: cancelFlag) {
                        let modDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                        fullHashGroups[fullHash, default: []].append((url: url, date: modDate))
                    }

                    progress?(Progress(
                        stage: .fullHashing(current: currentFullCheck, total: totalFullCheck),
                        filesScanned: totalScanned,
                        duplicateGroupsFound: 0
                    ))
                }
            }

            var grouped: [(Int64, String, [(url: URL, date: Date?, storage: APFSStorageIdentity)])] = []
            for (hash, items) in fullHashGroups where items.count > 1 {
                let fileSize = Int64((try? items.first?.url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
                let probed = items.map { item in
                    (url: item.url, date: item.date, storage: APFSStorageIdentity.probe(url: item.url, logicalSize: fileSize))
                }
                grouped.append((fileSize, hash, probed))
            }
            grouped.sort { $0.0 > $1.0 }
            progress?(Progress(
                stage: .completed,
                filesScanned: totalScanned,
                duplicateGroupsFound: grouped.count
            ))
            return grouped
        }

        try Task.checkCancellation()

        var resultGroups: [DuplicateGroup] = rawGroups.map { entry in
            let duplicateItems = entry.items.map { item in
                let storage = item.storage
                return DuplicateFileItem(
                    url: item.url,
                    sizeBytes: entry.fileSize,
                    allocatedSizeBytes: storage.allocatedSizeBytes,
                    deviceID: storage.deviceID,
                    inode: storage.inode,
                    linkCount: storage.linkCount,
                    cloneID: storage.cloneID,
                    privateSizeBytes: storage.privateSizeBytes,
                    cloneRefCount: storage.cloneRefCount,
                    modificationDate: item.date,
                    isSelected: false
                )
            }
            return DuplicateGroup(
                fileSize: entry.fileSize,
                hashValue: entry.hash,
                items: duplicateItems
            )
        }

        // Default smart selection: Keep Oldest
        resultGroups = applySmartSelect(groups: resultGroups, strategy: .keepOldest)
        return resultGroups
        }
    }

    private nonisolated static func computeHeaderHashStatic(fileURL: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? handle.close() }

        guard let data = try? handle.read(upToCount: 4096) else { return nil }
        let digest = SHA256.hash(data: data)
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func computeFullHashStatic(fileURL: URL, cancelFlag: CancellationFlag) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? handle.close() }

        var hasher = SHA256()
        let chunkSize = 64 * 1024 // 64KB

        while true {
            if cancelFlag.isCancelled { return nil }
            // A read error must not look like end of file: a partial hash can match a different file.
            guard let chunk = try? handle.read(upToCount: chunkSize) ?? Data() else { return nil }
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }

        let digest = hasher.finalize()
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }

    /// Applies smart selection strategy to duplicate groups.
    public func applySmartSelect(groups: [DuplicateGroup], strategy: SmartSelectStrategy) -> [DuplicateGroup] {
        return groups.map { group in
            var updatedGroup = group
            let items = group.items

            switch strategy {
            case .keepOldest:
                // Sort by modification date ascending (oldest first). Keep 1st, select others.
                let sortedIndices = items.indices.sorted { idx1, idx2 in
                    let d1 = items[idx1].modificationDate ?? Date.distantFuture
                    let d2 = items[idx2].modificationDate ?? Date.distantFuture
                    return d1 < d2
                }
                for (position, index) in sortedIndices.enumerated() {
                    updatedGroup.items[index].isSelected = (position != 0)
                }

            case .keepNewest:
                // Sort by modification date descending (newest first). Keep 1st, select others.
                let sortedIndices = items.indices.sorted { idx1, idx2 in
                    let d1 = items[idx1].modificationDate ?? Date.distantPast
                    let d2 = items[idx2].modificationDate ?? Date.distantPast
                    return d1 > d2
                }
                for (position, index) in sortedIndices.enumerated() {
                    updatedGroup.items[index].isSelected = (position != 0)
                }

            case .selectAll:
                for idx in updatedGroup.items.indices {
                    updatedGroup.items[idx].isSelected = true
                }

            case .deselectAll:
                for idx in updatedGroup.items.indices {
                    updatedGroup.items[idx].isSelected = false
                }
            }

            return updatedGroup
        }
    }

    /// Trashes selected files using macOS trashItem, or deletes permanently when `bypassTrash` is true.
    public func trashSelectedFiles(
        groups: [DuplicateGroup],
        bypassTrash: Bool = false,
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws -> TrashOutcome {
        var removedIDs = Set<UUID>()
        var keptIDs = Set<UUID>()
        let total = groups.reduce(0) { $0 + $1.items.filter(\.isSelected).count }
        var position = 0

        for group in groups {
            let selected = group.items.filter(\.isSelected)
            guard !selected.isEmpty else { continue }
            // The last intact copy always survives, even when every copy is selected or the
            // unselected ones changed since the scan.
            var hasSurvivor = false
            for item in group.items where !item.isSelected && !hasSurvivor {
                hasSurvivor = await matchesScannedContent(item, in: group)
            }

            for item in selected {
                try Task.checkCancellation()
                position += 1
                progress?(position, total)

                let url = item.url
                guard isSafeUserFilePath(url.path, allowExternalVolumes: true) else {
                    Logger.duplicateEngine.warning("Refused to trash unsafe path: \(url.path, privacy: .public)")
                    keptIDs.insert(item.id)
                    continue
                }
                guard await matchesScannedContent(item, in: group) else {
                    Logger.duplicateEngine.warning("Skipped file changed since the scan: \(url.path, privacy: .public)")
                    keptIDs.insert(item.id)
                    continue
                }
                guard hasSurvivor else {
                    hasSurvivor = true
                    keptIDs.insert(item.id)
                    continue
                }
                do {
                    try await trashManager.removeItem(at: url, bypassTrash: bypassTrash, policy: .userSelected)
                    removedIDs.insert(item.id)
                    Logger.duplicateEngine.info("Removed duplicate file: \(url.path, privacy: .public)")
                } catch {
                    keptIDs.insert(item.id)
                    Logger.duplicateEngine.error("Failed to remove duplicate file \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
                }
            }
        }

        let actualFreed = groups.reduce(Int64(0)) { sum, group in
            let removed = group.items.filter { removedIDs.contains($0.id) }
            return sum + DuplicateGroup.reclaimBytes(deleting: removed, in: group.items)
        }
        return TrashOutcome(removedIDs: removedIDs, keptIDs: keptIDs, freedBytes: actualFreed)
    }

    public struct TrashOutcome: Sendable {
        public let removedIDs: Set<UUID>
        /// Selected files still on disk: protected, changed since the scan, last copy, or not removable.
        public let keptIDs: Set<UUID>
        public let freedBytes: Int64
        public var removedCount: Int { removedIDs.count }
    }

    private func matchesScannedContent(_ item: DuplicateFileItem, in group: DuplicateGroup) async -> Bool {
        let url = item.url
        let expected: String = group.hashValue
        return await BlockingIO.run(qos: ScanResourcePolicy.current.dispatchQoS) { cancelFlag in
            Self.computeFullHashStatic(fileURL: url, cancelFlag: cancelFlag) == expected
        }
    }
}

struct APFSStorageIdentity: Sendable {
    let allocatedSizeBytes: Int64
    let deviceID: UInt64
    let inode: UInt64
    let linkCount: UInt32
    let cloneID: UInt64
    let privateSizeBytes: Int64
    let cloneRefCount: UInt32

    static func probe(url: URL, logicalSize: Int64) -> APFSStorageIdentity {
        let values = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
        let allocated = Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? Int(logicalSize))

        var st = stat()
        let statOK = url.path.withCString { lstat($0, &st) } == 0
        let clone = readCloneAttributes(path: url.path)

        return APFSStorageIdentity(
            allocatedSizeBytes: max(0, allocated),
            deviceID: statOK ? UInt64(st.st_dev) : 0,
            inode: statOK ? UInt64(st.st_ino) : 0,
            linkCount: statOK ? UInt32(st.st_nlink) : 1,
            cloneID: clone.cloneID,
            privateSizeBytes: clone.privateSize ?? max(0, allocated),
            cloneRefCount: clone.refCount
        )
    }

    private static func readCloneAttributes(path: String) -> (cloneID: UInt64, privateSize: Int64?, refCount: UInt32) {
        var request = attrlist()
        request.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        request.commonattr = UInt32(ATTR_CMN_RETURNED_ATTRS)
        request.forkattr = UInt32(ATTR_CMNEXT_PRIVATESIZE) | UInt32(ATTR_CMNEXT_CLONEID) | UInt32(ATTR_CMNEXT_CLONE_REFCNT)

        var buffer = [UInt8](repeating: 0, count: 256)
        let status = path.withCString { cPath in
            buffer.withUnsafeMutableBytes { raw in
                getattrlist(
                    cPath,
                    &request,
                    raw.baseAddress,
                    raw.count,
                    UInt32(FSOPT_ATTR_CMN_EXTENDED) | UInt32(FSOPT_NOFOLLOW)
                )
            }
        }
        guard status == 0 else { return (0, nil, 1) }

        return buffer.withUnsafeBytes { raw in
            guard raw.count >= 4 else { return (0, nil, 1) }
            var offset = 4 // length prefix
            guard offset + MemoryLayout<attribute_set_t>.size <= raw.count else { return (0, nil, 1) }
            let returned = raw.loadUnaligned(fromByteOffset: offset, as: attribute_set_t.self)
            offset += MemoryLayout<attribute_set_t>.size

            var privateSize: Int64?
            var cloneID: UInt64 = 0
            var refCount: UInt32 = 1

            if returned.forkattr & UInt32(ATTR_CMNEXT_PRIVATESIZE) != 0 {
                offset = align4(offset)
                if offset + 8 <= raw.count {
                    privateSize = raw.loadUnaligned(fromByteOffset: offset, as: Int64.self)
                    offset += 8
                }
            }
            if returned.forkattr & UInt32(ATTR_CMNEXT_CLONEID) != 0 {
                offset = align4(offset)
                if offset + 8 <= raw.count {
                    cloneID = raw.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
                    offset += 8
                }
            }
            if returned.forkattr & UInt32(ATTR_CMNEXT_CLONE_REFCNT) != 0 {
                offset = align4(offset)
                if offset + 4 <= raw.count {
                    refCount = max(1, raw.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
                }
            }
            return (cloneID, privateSize, refCount)
        }
    }

    private static func align4(_ offset: Int) -> Int {
        (offset + 3) & ~3
    }
}
