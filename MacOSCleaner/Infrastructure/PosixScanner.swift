import Foundation
import OSLog

private let scannerLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "PosixScanner")

public struct PosixScanner: Sendable {
    public struct Config: Sendable {
        public let excludedPrefixes: [String]
        public let excludedDirectoryNames: Set<String>
        public let maxDepth: Int?
        public let batchSize: Int

        public init(
            excludedPrefixes: [String] = ["/Library/", "/.Trash/", "/.git/"],
            excludedDirectoryNames: Set<String> = [".git", ".Trash", "node_modules", "__MACOSX"],
            maxDepth: Int? = nil,
            batchSize: Int = 1000
        ) {
            self.excludedPrefixes = excludedPrefixes
            self.excludedDirectoryNames = excludedDirectoryNames
            self.maxDepth = maxDepth
            self.batchSize = batchSize
        }
    }

    public struct Entry: Sendable {
        public let path: String
        public let name: String
        public let isDirectory: Bool
        public let isSymlink: Bool
        public let depth: Int
        public let inode: UInt64
    }

    public init() {}

    public nonisolated func scanParallel(
        roots: [String],
        config: Config = .init(),
        policy: ScanResourcePolicy? = nil,
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) -> AsyncStream<[Entry]> {
        let safeRoots = roots
        let safeConfig = config
        let safeProgress = progress
        let activePolicy = policy ?? ScanResourcePolicy.current

        return AsyncStream(bufferingPolicy: .unbounded) { continuation in
            let task = Task.detached(priority: activePolicy.taskPriority) {
                let fm = FileManager.default
                let allRoots = safeRoots.filter { fm.fileExists(atPath: $0) }
                let uniqueRoots = Self.deduplicateRoots(allRoots)
                let maxConcurrentRoots = max(1, activePolicy.maxParallelCategories)
                var totalScanned = 0
                var totalFound = 0

                await withTaskGroup(of: (Int, Int).self) { group in
                    var iterator = uniqueRoots.makeIterator()
                    var launched = 0

                    while launched < maxConcurrentRoots, let root = iterator.next() {
                        launched += 1
                        group.addTask {
                            await BlockingIO.run(qos: activePolicy.dispatchQoS) { cancelFlag in
                                Self.scanRoot(root, config: safeConfig, cancelFlag: cancelFlag) { batch in
                                    continuation.yield(batch)
                                }
                            }
                        }
                    }

                    for await (scanned, found) in group {
                        totalScanned += scanned
                        totalFound += found
                        safeProgress?(totalScanned, totalFound)

                        if !Task.isCancelled, let nextRoot = iterator.next() {
                            group.addTask {
                                await BlockingIO.run(qos: activePolicy.dispatchQoS) { cancelFlag in
                                    Self.scanRoot(nextRoot, config: safeConfig, cancelFlag: cancelFlag) { batch in
                                        continuation.yield(batch)
                                    }
                                }
                            }
                        }
                    }
                }

                safeProgress?(totalScanned, totalFound)
                continuation.finish()
            }

            continuation.onTermination = { @Sendable _ in task.cancel() }
        }
    }

    private static func deduplicateRoots(_ roots: [String]) -> [String] {
        let sorted = roots.sorted { $0.count < $1.count }
        var result: [String] = []
        for root in sorted {
            let isChild = result.contains { root.hasPrefix($0 + "/") }
            if !isChild { result.append(root) }
        }
        return result
    }

    private static func scanRoot(
        _ root: String,
        config: Config,
        cancelFlag: CancellationFlag,
        yield: @Sendable ([Entry]) -> Void
    ) -> (Int, Int) {
        var batch: [Entry] = []
        batch.reserveCapacity(config.batchSize)
        var scanned = 0
        var found = 0
        var visitedInodes = Set<UInt64>()

        var stack: [(path: String, depth: Int)] = [(root, 0)]

        while let (currentPath, depth) = stack.popLast() {
            if cancelFlag.isCancelled { break }
            if let maxDepth = config.maxDepth, depth > maxDepth { continue }

            guard let dir = opendir(currentPath) else { continue }

            var dirStat = Darwin.stat()
            if fstat(dirfd(dir), &dirStat) == 0 {
                let inode = dirStat.st_ino
                if visitedInodes.contains(inode) {
                    closedir(dir)
                    continue
                }
                visitedInodes.insert(inode)
            }

            var subdirs: [(String, Int)] = []

            while let entry = readdir(dir) {
                if cancelFlag.isCancelled { break }
                let name = withUnsafePointer(to: &entry.pointee.d_name) { ptr in
                    String(cString: UnsafeRawPointer(ptr).assumingMemoryBound(to: CChar.self))
                }
                if name == "." || name == ".." { continue }
                if config.excludedDirectoryNames.contains(name) { continue }

                let inode = entry.pointee.d_ino
                let fullPath = currentPath + "/" + name
                let dType = entry.pointee.d_type
                let isDir: Bool
                let isLink: Bool
                if dType == DT_UNKNOWN {
                    var st = Darwin.stat()
                    if lstat(fullPath, &st) == 0 {
                        let mode = st.st_mode & S_IFMT
                        isDir = mode == S_IFDIR
                        isLink = mode == S_IFLNK
                    } else {
                        isDir = false
                        isLink = false
                    }
                } else {
                    isDir = dType == DT_DIR
                    isLink = dType == DT_LNK
                }

                scanned += 1

                var excluded = false
                for prefix in config.excludedPrefixes {
                    let trimmedPrefix = prefix.hasSuffix("/") && prefix.count > 1 ? String(prefix.dropLast()) : prefix
                    if fullPath.contains(prefix) || fullPath.hasSuffix(trimmedPrefix) {
                        excluded = true
                        break
                    }
                }

                if !excluded {
                    batch.append(Entry(
                        path: fullPath,
                        name: name,
                        isDirectory: isDir,
                        isSymlink: isLink,
                        depth: depth,
                        inode: inode
                    ))
                    found += 1

                    if batch.count >= config.batchSize {
                        yield(batch)
                        batch = []
                        batch.reserveCapacity(config.batchSize)
                    }
                }

                if isDir && !excluded {
                    subdirs.append((fullPath, depth + 1))
                }
            }

            closedir(dir)

            for sub in subdirs.reversed() {
                stack.append(sub)
            }
        }

        if !batch.isEmpty {
            yield(batch)
        }

        return (scanned, found)
    }
}
