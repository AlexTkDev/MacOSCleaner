import Foundation
import os

public struct HomebrewCaskZapEntry: Sendable, Hashable {
    public let token: String
    public let appNamesLower: Set<String>
    public let zapTrashTemplates: [String]

    public init(token: String, appNamesLower: Set<String>, zapTrashTemplates: [String]) {
        self.token = token
        self.appNamesLower = appNamesLower
        self.zapTrashTemplates = zapTrashTemplates
    }
}

public struct OrphanedCaskroomEntry: Sendable, Hashable {
    public let token: String
    public let caskURL: URL
    public let expectedAppNames: [String]
    public let zapTrashTemplates: [String]

    public init(token: String, caskURL: URL, expectedAppNames: [String], zapTrashTemplates: [String]) {
        self.token = token
        self.caskURL = caskURL
        self.expectedAppNames = expectedAppNames
        self.zapTrashTemplates = zapTrashTemplates
    }
}

/// Reads local Homebrew Cask metadata (`cask.jws.json` and Caskroom directories) without network calls.
public enum HomebrewCaskCatalog {
    private struct CacheKey: Equatable, Sendable {
        let path: String
        let modified: Date?
        let size: UInt64
    }

    private struct CacheState: Sendable {
        var key: CacheKey?
        var entriesByToken: [String: HomebrewCaskZapEntry] = [:]
        var tokensByAppNameLower: [String: [String]] = [:]
    }

    private static let cache = OSAllocatedUnfairLock(initialState: CacheState())

    public static func defaultAPIFileURL(home: String) -> URL {
        NormalizedPath.url("\(home)/Library/Caches/Homebrew/api/cask.jws.json")
    }

    /// Parses local `cask.jws.json` (either JWS wrapper `{"payload": "..."}` or a direct JSON array).
    /// Fails closed to an empty map when the file is absent or malformed.
    public static func loadIndex(
        apiFileURL: URL,
        fileManager: FileManager = .default
    ) -> [String: HomebrewCaskZapEntry] {
        let path = apiFileURL.standardizedFileURL.path
        guard fileManager.fileExists(atPath: path) else { return [:] }
        let attrs = try? fileManager.attributesOfItem(atPath: path)
        let key = CacheKey(
            path: path,
            modified: attrs?[.modificationDate] as? Date,
            size: (attrs?[.size] as? NSNumber)?.uint64Value ?? 0
        )

        if let cached = cache.withLock({ $0.key == key ? $0.entriesByToken : nil }) {
            return cached
        }

        guard let data = try? Data(contentsOf: apiFileURL, options: [.mappedIfSafe]) else {
            return [:]
        }
        let entries = parseEntries(from: data)
        var byToken: [String: HomebrewCaskZapEntry] = [:]
        var byApp: [String: [String]] = [:]
        byToken.reserveCapacity(entries.count)
        for entry in entries {
            byToken[entry.token.lowercased()] = entry
            for appName in entry.appNamesLower {
                byApp[appName, default: []].append(entry.token.lowercased())
            }
        }

        let frozenByToken = byToken
        let frozenByApp = byApp
        cache.withLock {
            $0.key = key
            $0.entriesByToken = frozenByToken
            $0.tokensByAppNameLower = frozenByApp
        }
        return frozenByToken
    }

    public static func entries(
        matchingAppName appFileName: String,
        tokenHint: String? = nil,
        apiFileURL: URL,
        fileManager: FileManager = .default
    ) -> [HomebrewCaskZapEntry] {
        let index = loadIndex(apiFileURL: apiFileURL, fileManager: fileManager)
        guard !index.isEmpty else { return [] }

        var results: [HomebrewCaskZapEntry] = []
        var seen = Set<String>()

        if let tokenHint = tokenHint?.lowercased(), let entry = index[tokenHint], seen.insert(tokenHint).inserted {
            results.append(entry)
        }

        let lowerApp = appFileName.lowercased()
        let matchingTokens = cache.withLock { $0.tokensByAppNameLower[lowerApp] ?? [] }
        for token in matchingTokens where seen.insert(token).inserted {
            if let entry = index[token] {
                results.append(entry)
            }
        }
        return results
    }

    /// Expands `zap.trash` templates and keeps only existing, non-admin, safety-validated URLs.
    public static func safeExistingZapURLs(
        forTemplates templates: [String],
        home: String,
        policy: DeletionPolicy,
        safetyManager: SafetyManager,
        fileManager: FileManager = .default
    ) -> [URL] {
        var found: [URL] = []
        var seen = Set<String>()

        for raw in templates {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.hasPrefix("~/") || trimmed.hasPrefix(home) else { continue }
            for expanded in CleanupPathExpander.expand(trimmed, home: home, fileManager: fileManager) {
                guard !isAdminPath(expanded, home: home) else { continue }
                let url = NormalizedPath.url(expanded)
                let key = NormalizedPath.key(url)
                guard seen.insert(key).inserted else { continue }
                guard !UserScanExclusions.isExcluded(url) else { continue }
                guard (try? safetyManager.validate(url: url, policy: policy)) != nil else { continue }
                found.append(url)
            }
        }
        return found
    }

    /// Detects Caskroom directories whose `.app` artifact is no longer present in installed apps or search directories.
    public static func findOrphanedCaskrooms(
        in caskroomDirectories: [URL],
        installedAppURLs: [URL],
        searchDirectories: [URL],
        caskIndex: [String: HomebrewCaskZapEntry],
        fileManager: FileManager = .default
    ) -> [OrphanedCaskroomEntry] {
        guard !caskroomDirectories.isEmpty else { return [] }

        let installedAppNamesLower = Set(installedAppURLs.map { $0.lastPathComponent.lowercased() })
        var orphans: [OrphanedCaskroomEntry] = []

        for caskroom in caskroomDirectories {
            guard let tokenDirs = try? fileManager.contentsOfDirectory(
                at: caskroom,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for tokenDir in tokenDirs {
                var isDir: ObjCBool = false
                guard fileManager.fileExists(atPath: tokenDir.path, isDirectory: &isDir), isDir.boolValue else { continue }
                let token = tokenDir.lastPathComponent
                let indexEntry = caskIndex[token.lowercased()]

                var expectedNames = Set<String>()
                if let indexEntry {
                    expectedNames.formUnion(indexEntry.appNamesLower)
                }
                expectedNames.formUnion(collectAppNamesInCaskroom(tokenDir, fileManager: fileManager))

                // Skip CLI/font/formula-like casks without a known `.app` artifact.
                guard !expectedNames.isEmpty else { continue }

                let stillInstalled = expectedNames.contains { nameLower in
                    if installedAppNamesLower.contains(nameLower) {
                        return true
                    }
                    return searchDirectories.contains { dir in
                        fileManager.fileExists(atPath: dir.appendingPathComponent(nameLower).path)
                    }
                }
                guard !stillInstalled else { continue }

                orphans.append(OrphanedCaskroomEntry(
                    token: token,
                    caskURL: NormalizedPath.canonicalize(tokenDir),
                    expectedAppNames: expectedNames.sorted(),
                    zapTrashTemplates: indexEntry?.zapTrashTemplates ?? []
                ))
            }
        }
        return orphans
    }

    static func parseEntries(from data: Data) -> [HomebrewCaskZapEntry] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return [] }
        let rawArray: [[String: Any]]
        if let dict = root as? [String: Any],
           let payloadString = dict["payload"] as? String,
           let payloadData = payloadString.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: payloadData) as? [[String: Any]] {
            rawArray = parsed
        } else if let direct = root as? [[String: Any]] {
            rawArray = direct
        } else {
            return []
        }

        var result: [HomebrewCaskZapEntry] = []
        result.reserveCapacity(rawArray.count)
        for item in rawArray {
            guard let token = item["token"] as? String, !token.isEmpty else { continue }
            var appNames = Set<String>()
            var trashTemplates: [String] = []

            if let artifacts = item["artifacts"] as? [[String: Any]] {
                for artifact in artifacts {
                    if let apps = artifact["app"] as? [Any] {
                        for app in apps {
                            if let name = app as? String, name.lowercased().hasSuffix(".app") {
                                appNames.insert(URL(fileURLWithPath: name).lastPathComponent.lowercased())
                            } else if let appDict = app as? [String: Any],
                                      let target = appDict["target"] as? String,
                                      target.lowercased().hasSuffix(".app") {
                                appNames.insert(URL(fileURLWithPath: target).lastPathComponent.lowercased())
                            }
                        }
                    }
                    if let zaps = artifact["zap"] as? [[String: Any]] {
                        for zap in zaps {
                            if let single = zap["trash"] as? String {
                                trashTemplates.append(single)
                            } else if let list = zap["trash"] as? [String] {
                                trashTemplates.append(contentsOf: list)
                            }
                        }
                    }
                }
            }

            if !appNames.isEmpty || !trashTemplates.isEmpty {
                result.append(HomebrewCaskZapEntry(
                    token: token,
                    appNamesLower: appNames,
                    zapTrashTemplates: trashTemplates
                ))
            }
        }
        return result
    }

    private static func isAdminPath(_ path: String, home: String) -> Bool {
        if path.hasPrefix(home + "/") { return false }
        let prefixes = ["/Library/", "/private/", "/var/", "/usr/local/", "/opt/homebrew/"]
        return prefixes.contains { path.hasPrefix($0) }
    }

    private static func collectAppNamesInCaskroom(_ tokenDir: URL, fileManager: FileManager) -> Set<String> {
        var names = Set<String>()
        guard let versions = try? fileManager.contentsOfDirectory(
            at: tokenDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return names }

        for versionDir in versions {
            guard let items = try? fileManager.contentsOfDirectory(
                at: versionDir,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for item in items where item.pathExtension.lowercased() == "app" {
                names.insert(item.lastPathComponent.lowercased())
            }
        }
        return names
    }
}
