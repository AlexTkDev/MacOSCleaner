import Foundation
import os

/// User-selected folders and volumes that scanners must not index.
public enum UserScanExclusions {
    public static let defaultsKey = "settings_userExcludedPaths"

    private static let lock = OSAllocatedUnfairLock(initialState: load(from: .standard))

    public static func paths() -> [String] {
        lock.withLock { $0 }
    }

    public static func replace(_ paths: [String], defaults: UserDefaults = .standard) {
        let normalized = normalize(paths)
        lock.withLock { $0 = normalized }
        defaults.set(normalized, forKey: defaultsKey)
    }

    public static func reload(from defaults: UserDefaults = .standard) {
        let normalized = load(from: defaults)
        lock.withLock { $0 = normalized }
    }

    public static func isExcluded(_ url: URL) -> Bool {
        isExcluded(url.path)
    }

    public static func isExcluded(_ path: String) -> Bool {
        isExcluded(path, excludedPaths: paths())
    }

    public static func isExcluded(_ path: String, excludedPaths: [String]) -> Bool {
        guard !excludedPaths.isEmpty else { return false }
        let candidate = normalizeOne(path)
        guard !candidate.isEmpty else { return false }
        for excluded in excludedPaths {
            if candidate == excluded || candidate.hasPrefix(excluded + "/") {
                return true
            }
        }
        return false
    }

    public static func normalize(_ paths: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for path in paths {
            let normalized = normalizeOne(path)
            guard !normalized.isEmpty, seen.insert(normalized).inserted else { continue }
            result.append(normalized)
        }
        return result
    }

    public static func normalizeOne(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let expanded = (trimmed as NSString).expandingTildeInPath
        return NormalizedPath.string(URL(fileURLWithPath: expanded).standardizedFileURL.path)
    }

    private static func load(from defaults: UserDefaults) -> [String] {
        normalize(defaults.stringArray(forKey: defaultsKey) ?? [])
    }
}
