import Foundation
import OSLog

public actor DiskScanner {
    private let logger = Logger(subsystem: "input.MacOSCleaner", category: "DiskScanner")
    
    private static let packageExtensions: Set<String> = [
        "app", "bundle", "framework", "plugin", "kext", "photoslibrary",
        "savedstate", "pkg", "dmg", "lproj", "workflow", "qlgenerator", "prefpane"
    ]
    
    public init() {}
    
    /// Scans a directory and returns its hierarchical tree rooted at `directoryURL`.
    public func scan(
        directoryURL: URL,
        onProgress: @Sendable @escaping (String) -> Void
    ) async throws -> DiskItem {
        let policy = ScanResourcePolicy.current
        let activity = ProcessInfo.processInfo.beginActivity(
            options: policy.activityOptions,
            reason: "Scanning disk space at \(directoryURL.lastPathComponent)"
        )
        defer {
            ProcessInfo.processInfo.endActivity(activity)
        }

        let rootURL = directoryURL.standardizedFileURL
        return await BlockingIO.run(qos: policy.dispatchQoS) { cancelFlag in
            Self.scanSynchronously(rootURL: rootURL, cancelFlag: cancelFlag, onProgress: onProgress)
        }
    }

    private nonisolated static func scanSynchronously(
        rootURL: URL,
        cancelFlag: CancellationFlag,
        onProgress: @Sendable (String) -> Void
    ) -> DiskItem {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [
            .isDirectoryKey,
            .isPackageKey,
            .isSymbolicLinkKey,
            .linkCountKey,
            .fileSizeKey,
            .totalFileAllocatedSizeKey,
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey
        ]

        let rootNode = DirectoryNode(url: rootURL, name: rootURL.lastPathComponent, parentURL: nil)
        var directoryNodes: [URL: DirectoryNode] = [rootURL: rootNode]
        var seenHardlinkIDs = Set<HardlinkKey>()
        var seenFileURLs = Set<URL>()

        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles],
            errorHandler: { _, _ in true }
        ) else {
            return rootNode.toDiskItem()
        }

        var count = 0

        while let fileURL = enumerator.nextObject() as? URL {
            if cancelFlag.isCancelled { break }
            let standardURL = fileURL.standardizedFileURL

            if FileManager.shouldExclude(url: standardURL) {
                if (try? standardURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    enumerator.skipDescendants()
                }
                continue
            }

            guard let values = try? standardURL.resourceValues(forKeys: Set(keys)) else { continue }

            // Never follow or duplicate symlink entries.
            if values.isSymbolicLink == true {
                if values.isDirectory == true {
                    enumerator.skipDescendants()
                }
                continue
            }

            // Skip dataless iCloud files to avoid triggering network downloads
            if let isUbiquitous = values.isUbiquitousItem, isUbiquitous {
                if values.ubiquitousItemDownloadingStatus == .notDownloaded {
                    if values.isDirectory == true {
                        enumerator.skipDescendants()
                    }
                    continue
                }
            }

            let isDir = values.isDirectory ?? false
            let ext = standardURL.pathExtension.lowercased()
            let isPackage = (values.isPackage ?? false) || Self.packageExtensions.contains(ext)

            if isDir && !isPackage {
                _ = getOrCreateDirectoryNode(
                    url: standardURL,
                    rootURL: rootURL,
                    directoryNodes: &directoryNodes
                )
            } else if isDir && isPackage {
                enumerator.skipDescendants()
                guard seenFileURLs.insert(standardURL).inserted else { continue }
                let pkgSize = calculatePackageSize(url: standardURL, seenHardlinkIDs: &seenHardlinkIDs, cancelFlag: cancelFlag)
                let parentURL = standardURL.deletingLastPathComponent().standardizedFileURL
                let parentNode = getOrCreateDirectoryNode(
                    url: parentURL,
                    rootURL: rootURL,
                    directoryNodes: &directoryNodes
                )

                let item = DiskItem(
                    url: standardURL,
                    name: standardURL.lastPathComponent,
                    isDirectory: true,
                    isPackage: true,
                    size: pkgSize.size,
                    fileCount: pkgSize.fileCount,
                    fileType: FileCategory.from(url: standardURL),
                    parentURL: parentURL
                )
                parentNode.fileChildren.append(item)
                propagateSize(pkgSize.size, fileCount: pkgSize.fileCount, from: parentNode, directoryNodes: directoryNodes, rootURL: rootURL)
            } else {
                guard seenFileURLs.insert(standardURL).inserted else { continue }
                let rawSize = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
                let allocatedSize = Self.deduplicatedSize(rawSize, for: standardURL, linkCount: values.linkCount ?? 1, seenHardlinkIDs: &seenHardlinkIDs)
                let parentURL = standardURL.deletingLastPathComponent().standardizedFileURL
                let parentNode = getOrCreateDirectoryNode(
                    url: parentURL,
                    rootURL: rootURL,
                    directoryNodes: &directoryNodes
                )

                let item = DiskItem(
                    url: standardURL,
                    name: standardURL.lastPathComponent,
                    isDirectory: false,
                    isPackage: false,
                    size: allocatedSize,
                    fileCount: 1,
                    fileType: FileCategory.from(url: standardURL),
                    parentURL: parentURL
                )
                parentNode.fileChildren.append(item)
                propagateSize(allocatedSize, fileCount: 1, from: parentNode, directoryNodes: directoryNodes, rootURL: rootURL)
            }

            count += 1
            if count % 1000 == 0 {
                onProgress(standardURL.lastPathComponent)
            }
        }

        return rootNode.toDiskItem()
    }

    private nonisolated static func getOrCreateDirectoryNode(
        url: URL,
        rootURL: URL,
        directoryNodes: inout [URL: DirectoryNode]
    ) -> DirectoryNode {
        if let existing = directoryNodes[url] {
            return existing
        }

        let parentURL = url.deletingLastPathComponent().standardizedFileURL
        let parentNode: DirectoryNode?
        if url != rootURL && url.path.hasPrefix(rootURL.path) {
            parentNode = getOrCreateDirectoryNode(
                url: parentURL,
                rootURL: rootURL,
                directoryNodes: &directoryNodes
            )
        } else {
            parentNode = nil
        }

        let node = DirectoryNode(
            url: url,
            name: url.lastPathComponent,
            parentURL: parentNode?.url
        )
        directoryNodes[url] = node
        parentNode?.subdirectories[url] = node
        return node
    }

    private nonisolated static func propagateSize(
        _ size: Int64,
        fileCount: Int,
        from node: DirectoryNode,
        directoryNodes: [URL: DirectoryNode],
        rootURL: URL
    ) {
        var current: DirectoryNode? = node
        while let curr = current {
            curr.size += size
            curr.fileCount += fileCount
            if curr.url == rootURL { break }
            if let pURL = curr.parentURL {
                current = directoryNodes[pURL]
            } else {
                break
            }
        }
    }

    private nonisolated static func calculatePackageSize(
        url: URL,
        seenHardlinkIDs: inout Set<HardlinkKey>,
        cancelFlag: CancellationFlag
    ) -> (size: Int64, fileCount: Int) {
        if cancelFlag.isCancelled { return (0, 0) }
        let fm = FileManager.default
        let keys: [URLResourceKey] = [
            .totalFileAllocatedSizeKey,
            .fileSizeKey,
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .linkCountKey,
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey,
        ]

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            let values = try? url.resourceValues(forKeys: Set(keys))
            if let values, FileManager.isNotDownloadedUbiquitous(values) {
                return (0, 0)
            }
            let s = Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
            return (s, 1)
        }

        var totalSize: Int64 = 0
        var totalFiles = 0

        while let fileURL = enumerator.nextObject() as? URL {
            if cancelFlag.isCancelled { break }
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }
            if values.isSymbolicLink == true {
                if values.isDirectory == true { enumerator.skipDescendants() }
                continue
            }
            if FileManager.isNotDownloadedUbiquitous(values) { continue }
            let isDir = values.isDirectory ?? false
            if !isDir {
                let rawSize = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
                totalSize += Self.deduplicatedSize(rawSize, for: fileURL, linkCount: values.linkCount ?? 1, seenHardlinkIDs: &seenHardlinkIDs)
                totalFiles += 1
            }
        }

        return (totalSize, max(1, totalFiles))
    }

    private struct HardlinkKey: Hashable {
        let dev: Int32
        let ino: UInt64
    }

    private static func deduplicatedSize(
        _ size: Int64,
        for url: URL,
        linkCount: Int,
        seenHardlinkIDs: inout Set<HardlinkKey>
    ) -> Int64 {
        guard linkCount > 1 else { return size }
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return size }
        let key = HardlinkKey(dev: st.st_dev, ino: st.st_ino)
        return seenHardlinkIDs.insert(key).inserted ? size : 0
    }
}

private final class DirectoryNode: @unchecked Sendable {
    let url: URL
    let name: String
    let parentURL: URL?
    var fileCount: Int = 0
    var size: Int64 = 0
    var fileChildren: [DiskItem] = []
    var subdirectories: [URL: DirectoryNode] = [:]
    
    init(url: URL, name: String, parentURL: URL?) {
        self.url = url
        self.name = name
        self.parentURL = parentURL
    }
    
    func toDiskItem() -> DiskItem {
        var allChildren: [DiskItem] = []
        allChildren.append(contentsOf: fileChildren)
        for (_, subNode) in subdirectories {
            allChildren.append(subNode.toDiskItem())
        }
        allChildren.sort { $0.size > $1.size }
        
        return DiskItem(
            url: url,
            name: name.isEmpty ? "/" : name,
            isDirectory: true,
            isPackage: false,
            size: size,
            fileCount: fileCount,
            children: allChildren,
            fileType: .all,
            parentURL: parentURL
        )
    }
}

