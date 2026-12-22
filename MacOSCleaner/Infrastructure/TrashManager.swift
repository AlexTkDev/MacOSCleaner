import Foundation
import AppKit
import OSLog

private extension Logger {
    static let trash = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "TrashManager")
}

public enum TrashError: Error, Equatable, LocalizedError, Sendable {
    case applicationRunning(String)
    case diskImageMounted(String)
    case itemInUse(String)
    case permissionDenied(String)
    case appManagementRequired(String)
    case protectedPath(String)
    case itemNotFound(String)
    case adminCancelled
    case trashOperationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .applicationRunning(let name):
            return String(format: "trash_error_application_running".localized, name)
        case .diskImageMounted(let name):
            return String(format: "trash_error_disk_image_mounted".localized, name)
        case .itemInUse(let name):
            return String(format: "trash_error_item_in_use".localized, name)
        case .permissionDenied(let name):
            return String(format: "trash_error_permission_denied".localized, name)
        case .appManagementRequired(let name):
            return String(format: "trash_error_app_management_required".localized, name)
        case .protectedPath(let path):
            return String(format: "trash_error_protected_path".localized, path)
        case .itemNotFound(let name):
            return String(format: "trash_error_item_not_found".localized, name)
        case .adminCancelled:
            return "trash_error_admin_cancelled".localized
        case .trashOperationFailed(let message):
            return message
        }
    }

    public var isPermissionFailure: Bool {
        switch self {
        case .permissionDenied, .appManagementRequired:
            return true
        default:
            return false
        }
    }

    public var needsPermissionSettings: Bool {
        switch self {
        case .permissionDenied, .appManagementRequired, .adminCancelled:
            return true
        default:
            return false
        }
    }

    /// Maps NSError/POSIX/Cocoa/OSStatus failure chains to a specific `TrashError` reason.
    public static func classify(_ error: Error, url: URL) -> TrashError {
        if let trashError = error as? TrashError {
            return trashError
        }
        if PrivilegedTaskRunner.isCancellation(error) {
            return .adminCancelled
        }
        if let safety = error as? SafetyError, case .protectedPath(let path) = safety {
            return .protectedPath(path)
        }

        let name = url.lastPathComponent
        var current: NSError? = error as NSError
        var depth = 0

        while let nsError = current, depth < 5 {
            switch nsError.domain {
            case NSPOSIXErrorDomain:
                if nsError.code == Int(EBUSY) || nsError.code == Int(ETXTBSY) {
                    return .itemInUse(name)
                }
                if nsError.code == Int(ENOENT) {
                    return .itemNotFound(name)
                }
                if nsError.code == Int(EACCES) || nsError.code == Int(EPERM) || nsError.code == Int(EROFS) {
                    return permissionFailure(for: url)
                }
            case NSCocoaErrorDomain:
                if nsError.code == NSFileNoSuchFileError || nsError.code == NSFileReadNoSuchFileError {
                    return .itemNotFound(name)
                }
                if nsError.code == NSFileLockingError {
                    return .itemInUse(name)
                }
                if nsError.code == NSFileWriteNoPermissionError
                    || nsError.code == NSFileReadNoPermissionError
                    || nsError.code == NSFileWriteVolumeReadOnlyError {
                    return permissionFailure(for: url)
                }
            case NSOSStatusErrorDomain:
                // fBsyErr (-47), fLckdErr (-45)
                if nsError.code == -47 || nsError.code == -45 {
                    return .itemInUse(name)
                }
                // afpAccessDenied (-5000), permErr (-54), wrPermErr (-61)
                if nsError.code == -5000 || nsError.code == -54 || nsError.code == -61 {
                    return permissionFailure(for: url)
                }
            default:
                break
            }

            current = nsError.userInfo[NSUnderlyingErrorKey] as? NSError
            depth += 1
        }

        return .trashOperationFailed((error as NSError).localizedDescription)
    }

    static func permissionFailureFallback(for url: URL) -> TrashError {
        permissionFailure(for: url)
    }

    private static func permissionFailure(for url: URL) -> TrashError {
        let name = url.lastPathComponent
        if url.pathExtension.lowercased() == "app" {
            return .appManagementRequired(name)
        }
        return .permissionDenied(name)
    }
}

public struct TrashBatchResult: Sendable {
    public let trashed: [URL]
    public let failures: [URL: TrashError]
    public let skippedProtected: [URL: SafetyError]
    public let usedPrivilegedFallback: Bool

    public init(
        trashed: [URL] = [],
        failures: [URL: TrashError] = [:],
        skippedProtected: [URL: SafetyError] = [:],
        usedPrivilegedFallback: Bool = false
    ) {
        self.trashed = trashed
        self.failures = failures
        self.skippedProtected = skippedProtected
        self.usedPrivilegedFallback = usedPrivilegedFallback
    }

    public func failure(for url: URL) -> TrashError? {
        let key = url.standardizedFileURL
        if let match = failures.first(where: { $0.key.standardizedFileURL == key }) {
            return match.value
        }
        return nil
    }
}

public actor TrashManager {
    private let safetyManager: SafetyManager
    private let fileManager: FileManager
    private let bookmarkKey = "com.macoscleaner.trashBookmark"
    private let runningApplicationURLs: @Sendable () -> [URL]
    private let mountedDiskImagePaths: @Sendable () async -> Set<String>
    private let privilegedRunner: PrivilegedCommandRunning?
    nonisolated public let trashDirectoryURL: URL

    public init(
        safetyManager: SafetyManager = SafetyManager(),
        fileManager: FileManager = .default,
        trashDirectoryURL: URL? = nil,
        runningApplicationURLs: (@Sendable () -> [URL])? = nil,
        mountedDiskImagePaths: (@Sendable () async -> Set<String>)? = nil,
        privilegedRunner: PrivilegedCommandRunning? = nil
    ) {
        self.safetyManager = safetyManager
        self.fileManager = fileManager
        let resolvedTrash = trashDirectoryURL ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        self.trashDirectoryURL = resolvedTrash
        self.runningApplicationURLs = runningApplicationURLs ?? {
            NSWorkspace.shared.runningApplications
                .filter { !$0.isTerminated }
                .compactMap(\.bundleURL)
        }
        self.mountedDiskImagePaths = mountedDiskImagePaths ?? {
            await Self.queryMountedDiskImagePaths()
        }
        if let privilegedRunner {
            self.privilegedRunner = privilegedRunner
        } else {
            let systemTrash = fileManager.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").standardizedFileURL
            let isolated = resolvedTrash.standardizedFileURL != systemTrash
            if isolated || AppQuitter.isRunningUnderTests {
                self.privilegedRunner = nil
            } else {
                self.privilegedRunner = PrivilegedTaskRunner.liveRunner()
            }
        }
    }

    public var allowsPrivilegedFallback: Bool {
        privilegedRunner != nil
    }

    private static func queryMountedDiskImagePaths() async -> Set<String> {
        let qos = ScanResourcePolicy.current.dispatchQoS
        return await BlockingIO.run(qos: qos) { _ in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
            process.arguments = ["info", "-plist"]
            let stdout = Pipe()
            process.standardOutput = stdout
            process.standardError = Pipe()

            do {
                try process.run()
                let data = stdout.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                guard process.terminationStatus == 0 else {
                    return []
                }
                guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                      let images = plist["images"] as? [[String: Any]] else {
                    return []
                }
                var paths = Set<String>()
                for image in images {
                    if let rawPath = image["image-path"] as? String, !rawPath.isEmpty {
                        paths.insert(URL(fileURLWithPath: rawPath).standardizedFileURL.path)
                    }
                }
                return paths
            } catch {
                Logger.trash.debug("Failed to query mounted disk images: \(error.localizedDescription, privacy: .public)")
                return []
            }
        }
    }

    private func preflightRemoval(at url: URL) async throws {
        let ext = url.pathExtension.lowercased()
        let targetPath = url.standardizedFileURL.path

        if ext == "app" {
            let isRunning = runningApplicationURLs().contains {
                $0.standardizedFileURL.path == targetPath
            }
            if isRunning {
                throw TrashError.applicationRunning(url.lastPathComponent)
            }
        } else if ext == "dmg" {
            let mounted = await mountedDiskImagePaths()
            if mounted.contains(targetPath) {
                throw TrashError.diskImageMounted(url.lastPathComponent)
            }
        }
    }
    
    @discardableResult
    public func trashItem(at url: URL, policy: DeletionPolicy = .cleanup) async throws -> URL {
        let results = try await trashItems(urls: [url], policy: policy)
        guard let first = results.first else {
            throw TrashError.itemNotFound(url.lastPathComponent)
        }
        return first
    }

    /// Moves a single item to Trash or permanently deletes it when `bypassTrash` is true.
    public func removeItem(at url: URL, bypassTrash: Bool, policy: DeletionPolicy = .cleanup) async throws {
        try safetyManager.validate(url: url, policy: policy)
        guard fileManager.fileExists(atPath: url.path) else { return }
        try await preflightRemoval(at: url)
        let result = try await removeBatch(urls: [url], bypassTrash: bypassTrash, policy: policy)
        if let skipped = result.skippedProtected.values.first {
            throw skipped
        }
        if fileManager.fileExists(atPath: url.path) {
            throw result.failure(for: url) ?? result.failures.values.first
                ?? TrashError.permissionFailureFallback(for: url)
        }
    }

    /// Trashes multiple items. Protected paths are skipped; permission failures use one admin prompt.
    @discardableResult
    public func trashItems(urls: [URL], policy: DeletionPolicy = .cleanup) async throws -> [URL] {
        let result = try await trashBatch(urls: urls, policy: policy)
        if result.trashed.isEmpty, !urls.isEmpty {
            if let failure = result.failures.first?.value {
                throw failure
            }
            if let skipped = result.skippedProtected.first?.value {
                throw skipped
            }
            throw TrashError.itemNotFound(urls[0].lastPathComponent)
        }
        if !result.failures.isEmpty {
            Logger.trash.warning("Trash skipped \(result.failures.count) item(s) due to insufficient permissions")
        }
        return result.trashed
    }

    public func trashBatch(
        urls: [URL],
        policy: DeletionPolicy = .cleanup,
        privilegedPrefixCommands: [String] = [],
        privilegedSuffixCommands: [String] = []
    ) async throws -> TrashBatchResult {
        try await removeBatch(
            urls: urls,
            bypassTrash: false,
            policy: policy,
            privilegedPrefixCommands: privilegedPrefixCommands,
            privilegedSuffixCommands: privilegedSuffixCommands
        )
    }

    public func removeBatch(
        urls: [URL],
        bypassTrash: Bool,
        policy: DeletionPolicy = .cleanup,
        privilegedPrefixCommands: [String] = [],
        privilegedSuffixCommands: [String] = []
    ) async throws -> TrashBatchResult {
        guard !urls.isEmpty else { return TrashBatchResult() }

        var trashedURLs: [URL] = []
        var failures: [URL: TrashError] = [:]
        var skippedProtected: [URL: SafetyError] = [:]
        var permissionFailed: [URL] = []

        let systemTrashDir = fileManager.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").standardizedFileURL
        let isIsolatedTestTrash = trashDirectoryURL.standardizedFileURL != systemTrashDir
        let qos = ScanResourcePolicy.current.dispatchQoS

        for url in urls {
            try Task.checkCancellation()
            do {
                try safetyManager.validate(url: url, policy: policy)
            } catch let safety as SafetyError {
                skippedProtected[url] = safety
                Logger.trash.debug("Skipped protected path: \(url.path, privacy: .public)")
                continue
            } catch {
                failures[url] = TrashError.classify(error, url: url)
                continue
            }

            guard fileManager.fileExists(atPath: url.path) else {
                failures[url] = .itemNotFound(url.lastPathComponent)
                Logger.trash.debug("Skipped missing item: \(url.path, privacy: .public)")
                continue
            }

            do {
                if bypassTrash {
                    try fileManager.removeItem(at: url)
                    trashedURLs.append(url)
                    Logger.trash.debug("Removed item: \(url.path, privacy: .public)")
                } else if isIsolatedTestTrash {
                    let targetURL = uniqueDestination(for: url, in: trashDirectoryURL)
                    try fileManager.moveItem(at: url, to: targetURL)
                    trashedURLs.append(targetURL)
                } else {
                    let trashedURL: URL? = try await BlockingIO.runThrowing(qos: qos) { _ in
                        var resultingURL: NSURL?
                        try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
                        return resultingURL as URL?
                    }
                    if let result = trashedURL {
                        trashedURLs.append(result)
                        Logger.trash.debug("Trashed item via FileManager: \(url.path, privacy: .public)")
                    } else if !fileManager.fileExists(atPath: url.path) {
                        trashedURLs.append(url)
                        Logger.trash.debug("Trashed item via FileManager: \(url.path, privacy: .public)")
                    } else {
                        permissionFailed.append(url)
                    }
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                let classified = TrashError.classify(error, url: url)
                Logger.trash.debug("Removal failed for '\(url.path, privacy: .public)': \(classified.localizedDescription, privacy: .public)")
                if classified.isPermissionFailure {
                    permissionFailed.append(url)
                } else {
                    failures[url] = classified
                }
            }
        }

        var usedPrivilegedFallback = false
        if !permissionFailed.isEmpty {
            if privilegedRunner != nil {
                usedPrivilegedFallback = true
                do {
                    try await elevateRemoval(
                        urls: permissionFailed,
                        bypassTrash: bypassTrash,
                        prefix: privilegedPrefixCommands,
                        suffix: privilegedSuffixCommands,
                        trashedURLs: &trashedURLs,
                        failures: &failures
                    )
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    let mapped: TrashError = PrivilegedTaskRunner.isCancellation(error) ? .adminCancelled : TrashError.classify(error, url: permissionFailed[0])
                    for url in permissionFailed where fileManager.fileExists(atPath: url.path) {
                        failures[url] = mapped.isPermissionFailure || mapped == .adminCancelled
                            ? mapped
                            : TrashError.classify(error, url: url)
                    }
                }
            } else {
                for url in permissionFailed {
                    failures[url] = TrashError.permissionFailureFallback(for: url)
                }
            }
        }

        return TrashBatchResult(
            trashed: trashedURLs,
            failures: failures,
            skippedProtected: skippedProtected,
            usedPrivilegedFallback: usedPrivilegedFallback
        )
    }

    /// Permanently deletes only the given URLs (typically items just moved into Trash, or contents of ~/.Trash).
    @discardableResult
    public func permanentlyDelete(urls: [URL], measureFreed: Bool = true) async throws -> Int64 {
        try await ensureAccess()

        var totalFreed: Int64 = 0
        var permissionFailed: [(url: URL, size: Int64)] = []
        let qos = ScanResourcePolicy.current.dispatchQoS

        let systemTrashURL = fileManager.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").standardizedFileURL
        let customTrashURL = trashDirectoryURL.standardizedFileURL

        for url in urls {
            do {
                try Task.checkCancellation()
                let stdURL = url.standardizedFileURL
                guard stdURL != customTrashURL && stdURL != systemTrashURL else {
                    Logger.trash.warning("Refusing to delete ~/.Trash directory itself")
                    continue
                }
                guard isDirectTrashChild(stdURL) else {
                    Logger.trash.warning("Refusing permanent delete outside Trash: \(stdURL.path, privacy: .public)")
                    continue
                }
                guard fileManager.fileExists(atPath: stdURL.path) else { continue }
                let size: Int64 = try await BlockingIO.runThrowing(qos: qos) { _ in
                    let localFM = FileManager.default
                    let measured = measureFreed ? localFM.getPhysicalDirectorySize(url: stdURL) : 0
                    try localFM.removeItem(at: stdURL)
                    return measured
                }
                totalFreed += size
                Logger.trash.debug("Permanently deleted: \(stdURL.path, privacy: .public) (\(size) bytes)")
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                let classified = TrashError.classify(error, url: url)
                if classified.isPermissionFailure {
                    let size = measureFreed ? fileManager.getPhysicalDirectorySize(url: url) : 0
                    permissionFailed.append((url, size))
                } else {
                    Logger.trash.error("Failed to delete '\(url.lastPathComponent, privacy: .public)': \(error.localizedDescription, privacy: .public)")
                }
            }
        }

        if !permissionFailed.isEmpty, privilegedRunner != nil {
            do {
                let command = try PrivilegedTaskRunner.removeAsAdminCommand(permissionFailed.map(\.url))
                try await runPrivileged(command)
                for item in permissionFailed where !fileManager.fileExists(atPath: item.url.path) {
                    totalFreed += item.size
                    Logger.trash.debug("Permanently deleted as admin: \(item.url.path, privacy: .public)")
                }
                for item in permissionFailed where fileManager.fileExists(atPath: item.url.path) {
                    Logger.trash.error("Admin delete left item on disk: \(item.url.lastPathComponent, privacy: .public)")
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                Logger.trash.error("Admin permanent delete failed: \(error.localizedDescription, privacy: .public)")
            }
        } else if !permissionFailed.isEmpty {
            Logger.trash.warning("Permanent delete skipped \(permissionFailed.count) item(s) due to insufficient permissions")
        }

        return totalFreed
    }

    private func elevateRemoval(
        urls: [URL],
        bypassTrash: Bool,
        prefix: [String],
        suffix: [String],
        trashedURLs: inout [URL],
        failures: inout [URL: TrashError]
    ) async throws {
        let body: String
        var destinations: [URL: URL] = [:]
        if bypassTrash {
            body = try PrivilegedTaskRunner.removeAsAdminCommand(urls)
        } else {
            try fileManager.createDirectory(at: trashDirectoryURL, withIntermediateDirectories: true)
            var moves: [(source: String, destination: String)] = []
            // Nothing is moved until the whole script runs, so names taken earlier in this batch must be reserved.
            var reserved = Set<String>()
            for url in urls {
                let destination = uniqueDestination(for: url, in: trashDirectoryURL, reserved: reserved)
                reserved.insert(NormalizedPath.lowercaseKey(destination.path))
                destinations[url] = destination
                moves.append((url.path, destination.path))
            }
            body = try PrivilegedTaskRunner.trashMoveAsAdminCommand(moves: moves)
        }

        let command = PrivilegedTaskRunner.joinedAdminCommand(prefix: prefix, body: body, suffix: suffix)
        // The script can stop halfway: account for what already moved before reporting the error.
        var commandError: Error?
        do {
            try await runPrivileged(command)
        } catch {
            commandError = error
        }

        for url in urls {
            if fileManager.fileExists(atPath: url.path) {
                if commandError == nil {
                    failures[url] = TrashError.permissionFailureFallback(for: url)
                }
                continue
            }
            if bypassTrash {
                trashedURLs.append(url)
            } else if let destination = destinations[url] {
                trashedURLs.append(destination)
            }
        }
        if let commandError { throw commandError }
    }

    private func runPrivileged(_ command: String) async throws {
        guard let privilegedRunner else {
            throw TrashError.permissionDenied("admin")
        }
        do {
            _ = try await privilegedRunner(command)
        } catch {
            if PrivilegedTaskRunner.isCancellation(error) {
                throw TrashError.adminCancelled
            }
            throw error
        }
    }
    
    private func uniqueDestination(for source: URL, in trash: URL, reserved: Set<String> = []) -> URL {
        let ext = source.pathExtension
        let base = source.deletingPathExtension().lastPathComponent
        var index = 0
        while true {
            let name: String
            if index == 0 {
                name = source.lastPathComponent
            } else if ext.isEmpty {
                name = "\(base) \(index)"
            } else {
                name = "\(base) \(index).\(ext)"
            }
            let candidate = trash.appendingPathComponent(name)
            if !fileManager.fileExists(atPath: candidate.path),
               !reserved.contains(NormalizedPath.lowercaseKey(candidate.path)) {
                return candidate
            }
            index += 1
        }
    }

    private func isDirectTrashChild(_ url: URL) -> Bool {
        let parent = url.deletingLastPathComponent().standardizedFileURL.path
        if parent == trashDirectoryURL.standardizedFileURL.path { return true }
        let homeTrash = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent(".Trash")
            .standardizedFileURL.path
        if parent == homeTrash { return true }
        let uid = String(getuid())
        let parts = url.standardizedFileURL.pathComponents
        guard parts.count >= 6, parts.dropFirst().first == "Volumes" else { return false }
        return parts[parts.count - 3] == ".Trashes" && parts[parts.count - 2] == uid
    }

    nonisolated public func ensureAccess() async throws {
        let trashURL = trashDirectoryURL
        
        if hasAccess() { return }
        if loadBookmark() { return }
        
        Logger.trash.info("No Trash access — requesting via NSOpenPanel")
        
        try await MainActor.run {
            let panel = NSOpenPanel()
            panel.message = "trash_access_prompt_message".localized
            panel.prompt = "trash_access_prompt_button".localized
            panel.directoryURL = trashURL
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.showsHiddenFiles = true
            panel.allowsMultipleSelection = false
            
            let response = panel.runModal()
            if response == .OK, let url = panel.url {
                self.saveBookmark(for: url)
            } else if response != .OK {
                Logger.trash.error("User denied Trash access via NSOpenPanel")
                throw TrashError.trashOperationFailed("Permission to access Trash was denied.")
            }
        }
        
        let granted = hasAccess()
        if !granted {
            Logger.trash.error("Trash access still not available after NSOpenPanel confirmation")
            throw TrashError.trashOperationFailed("Permission to access Trash was not granted.")
        }
        Logger.trash.info("Trash access granted")
    }
    
    nonisolated public func requestTrashAccess() async throws {
        try await ensureAccess()
    }
    
    nonisolated private func hasAccess() -> Bool {
        let fileManager = FileManager.default
        let trashURL = trashDirectoryURL
        return (try? fileManager.contentsOfDirectory(atPath: trashURL.path)) != nil
    }
    
    nonisolated private func saveBookmark(for url: URL) {
        do {
            let bookmarkData = try url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(bookmarkData, forKey: bookmarkKey)
            let _ = url.startAccessingSecurityScopedResource()
            Logger.trash.info("Saved security-scoped bookmark for Trash")
        } catch {
            Logger.trash.error("Failed to save bookmark: \(error.localizedDescription, privacy: .public)")
        }
    }
    
    nonisolated private func loadBookmark() -> Bool {
        guard let bookmarkData = UserDefaults.standard.data(forKey: bookmarkKey) else {
            return false
        }
        
        var isStale = false
        do {
            let url = try URL(
                resolvingBookmarkData: bookmarkData,
                options: .withSecurityScope,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            
            if isStale {
                UserDefaults.standard.removeObject(forKey: bookmarkKey)
                Logger.trash.warning("Stale bookmark detected, will re-request access")
                return false
            }
            
            let _ = url.startAccessingSecurityScopedResource()
            Logger.trash.info("Successfully loaded security-scoped bookmark for Trash")
            return true
        } catch {
            Logger.trash.error("Failed to load bookmark: \(error.localizedDescription, privacy: .public)")
            UserDefaults.standard.removeObject(forKey: bookmarkKey)
            return false
        }
    }
}
