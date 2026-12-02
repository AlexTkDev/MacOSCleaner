import Foundation

/// Resolves the current user's per-user Darwin directories (`…/C`, `…/T`, `…/X`)
/// sitting alongside `FileManager.temporaryDirectory` (`…/T`).
public struct DarwinUserDirectories: Sendable, Equatable {
    public let tempURL: URL
    public let parentURL: URL?
    public let cacheURL: URL?
    public let xpcURL: URL?

    public init(
        tempDirectory: URL = FileManager.default.temporaryDirectory,
        resolveSymlinks: Bool = true
    ) {
        let stdTemp = tempDirectory.standardizedFileURL
        let baseTemp = resolveSymlinks ? stdTemp.resolvingSymlinksInPath().standardizedFileURL : stdTemp
        self.tempURL = baseTemp
        if baseTemp.lastPathComponent == "T" {
            let parent = baseTemp.deletingLastPathComponent().standardizedFileURL
            self.parentURL = parent
            self.cacheURL = parent.appendingPathComponent("C", isDirectory: true).standardizedFileURL
            self.xpcURL = parent.appendingPathComponent("X", isDirectory: true).standardizedFileURL
        } else {
            self.parentURL = nil
            self.cacheURL = nil
            self.xpcURL = nil
        }
    }

    public static func current(fileManager: FileManager = .default) -> DarwinUserDirectories {
        DarwinUserDirectories(tempDirectory: fileManager.temporaryDirectory)
    }

    /// `[C, T, X]` when temp lives under a Darwin per-user `…/T` layout, or empty otherwise.
    public var allDirectories: [URL] {
        [cacheURL, parentURL != nil ? tempURL : nil, xpcURL].compactMap { $0 }
    }

    /// `[C, X]` when temp lives under a Darwin per-user `…/T` layout, or empty otherwise.
    public var cacheAndXPCDirectories: [URL] {
        [cacheURL, xpcURL].compactMap { $0 }
    }

    /// Standardized and symlink-resolved variants for `parent`, `C`, and `X`.
    public static func pathVariants(
        tempDirectory: URL = URL(fileURLWithPath: NSTemporaryDirectory())
    ) -> (parents: [String], caches: [String], xpcs: [String]) {
        let std = DarwinUserDirectories(tempDirectory: tempDirectory, resolveSymlinks: false)
        let resolved = DarwinUserDirectories(tempDirectory: tempDirectory, resolveSymlinks: true)
        var parents: [String] = []
        var caches: [String] = []
        var xpcs: [String] = []
        for variant in [std, resolved] {
            if let parent = variant.parentURL {
                parents.append(NormalizedPath.string(parent.path))
            }
            if let cache = variant.cacheURL {
                caches.append(NormalizedPath.string(cache.path))
            }
            if let xpc = variant.xpcURL {
                xpcs.append(NormalizedPath.string(xpc.path))
            }
        }
        return (
            dedupe(parents),
            dedupe(caches),
            dedupe(xpcs)
        )
    }

    private static func dedupe(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for value in values where seen.insert(value).inserted {
            result.append(value)
        }
        return result
    }
}
