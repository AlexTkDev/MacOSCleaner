import Foundation

/// Why a leftover is shown but never preselected: removing it could destroy something
/// the user cannot regenerate, or something another installed app still needs.
public enum LeftoverReviewReason: String, Sendable, Hashable, CaseIterable {
    case license
    case saves
    case credentials
    case virtualMachine
    case documents
    case database
    case vendorStillInstalled
    case unverified

    public var localizedTitle: String {
        "leftover_review_\(rawValue)".localized
    }
}

/// Decides whether a leftover needs an explicit user decision.
/// Shared by the Leftovers screen and the post-uninstall sheet so both follow one rule.
public enum LeftoverReviewClassifier {
    /// Large trees are not walked completely; an incomplete walk is reported as `.unverified`.
    static let maxInspectedEntries = 5_000
    private static let maxPreferenceBytes = 1_048_576

    private static let regenerablePathMarkers = [
        "/library/caches/", "/library/logs/", "/library/saved application state/",
        "/library/httpstorages/", "/.cache/",
    ]
    private static let regenerableDirectoryNames: Set<String> = [
        "cache", "caches", "code cache", "gpucache", "cacheddata", "logs", "crashpad",
        "shadercache", "dawncache", "blob_storage",
    ]
    private static let saveDirectoryNames: Set<String> = [
        "saves", "save", "savegames", "save games", "saved games", "savedata",
    ]
    private static let licenseTokens = ["license", "licence", "serialnumber", "serial_number", "activation", "registrationcode"]
    private static let noticeExtensions: Set<String> = ["md", "txt", "html", "htm", "rtf", "js", "map", "css"]

    private static let reasonByExtension: [String: LeftoverReviewReason] = {
        let groups: [(LeftoverReviewReason, [String])] = [
            (.license, ["lic", "license", "licence"]),
            (.saves, ["sav", "save", "savegame", "es3"]),
            (.credentials, ["pem", "p12", "pfx", "key", "keychain", "keychain-db", "kdbx", "kdb", "ovpn", "gpg"]),
            (.virtualMachine, [
                "vmdk", "vdi", "qcow2", "raw", "vhd", "vhdx", "hdd", "pvm", "utm", "vmwarevm",
                "sparseimage", "sparsebundle",
            ]),
            (.documents, [
                "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "pdf", "psd", "sketch",
                "fig", "blend", "logicx", "band", "als", "flp", "prproj", "aep", "fcpbundle",
            ]),
            (.database, ["sqlite", "sqlite3", "db", "realm", "storedata", "mdb"]),
        ]
        var map: [String: LeftoverReviewReason] = [:]
        for (reason, extensions) in groups {
            for ext in extensions { map[ext] = reason }
        }
        return map
    }()

    public static func reason(for url: URL, fileManager: FileManager = .default) -> LeftoverReviewReason? {
        if isRegenerable(url) { return nil }

        if isPreferenceFile(url) { return preferenceReason(at: url) }
        if let direct = reason(forName: url.lastPathComponent) { return direct }

        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return nil
        }
        var unreadable = false
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [],
            errorHandler: { _, _ in
                unreadable = true
                return true
            }
        ) else {
            return .unverified
        }

        var inspected = 0
        while let entry = enumerator.nextObject() as? URL {
            inspected += 1
            if inspected > maxInspectedEntries { return .unverified }
            let name = entry.lastPathComponent
            let entryIsDirectory = (try? entry.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
            if entryIsDirectory, regenerableDirectoryNames.contains(name.lowercased()) {
                enumerator.skipDescendants()
                continue
            }
            if entryIsDirectory, saveDirectoryNames.contains(name.lowercased()) { return .saves }
            if let found = reason(forName: name) { return found }
            // Sandboxed apps keep their preferences inside the container.
            if !entryIsDirectory, isPreferenceFile(entry), let found = preferenceReason(at: entry) { return found }
        }
        return unreadable ? .unverified : nil
    }

    static func isRegenerable(_ url: URL) -> Bool {
        let lowerPath = NormalizedPath.lowercaseKey(url.path)
        return regenerablePathMarkers.contains { lowerPath.contains($0) }
    }

    private static func reason(forName name: String) -> LeftoverReviewReason? {
        let lower = name.lowercased()
        let ext = (lower as NSString).pathExtension
        if let mapped = reasonByExtension[ext] {
            return mapped == .database && lower.contains("cache") ? nil : mapped
        }
        // Third-party notices such as LICENSE.txt are not the user's licence.
        let isNotice = noticeExtensions.contains(ext) || lower == "license" || lower == "licence" || lower == "licenses"
        if !isNotice, licenseTokens.contains(where: { lower.contains($0) }) { return .license }
        return nil
    }

    private static func isPreferenceFile(_ url: URL) -> Bool {
        let lower = NormalizedPath.lowercaseKey(url.path)
        return lower.contains("/library/preferences/") && lower.hasSuffix(".plist")
    }

    private static func preferenceReason(at url: URL) -> LeftoverReviewReason? {
        // Unity games keep progress in PlayerPrefs: `unity.<company>.<product>.plist`.
        if url.lastPathComponent.lowercased().hasPrefix("unity.") { return .saves }
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= maxPreferenceBytes,
              let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return .unverified
        }
        let holdsLicense = plist.keys.contains { key in
            let lower = key.lowercased()
            return licenseTokens.contains { lower.contains($0) }
        }
        return holdsLicense ? .license : nil
    }
}

/// Tells the removed app's own leftovers from data that other installed apps of the same vendor use.
/// Flags only what is provably shared, so the app's own files stay preselected.
struct VendorSharedData: Sendable {
    private let vendorPrefix: String
    private let ownIDs: Set<String>
    private let siblingIDs: Set<String>
    private let siblingGroups: Set<String>
    private let vendorFolderNames: Set<String>

    /// Nil when no other app of this vendor is installed.
    static func resolve(for removed: AppIdentity, installedApps: [URL]) async -> VendorSharedData? {
        guard let prefix = vendorPrefix(of: removed.bundleID.lowercased()) else { return nil }
        var siblings: [AppIdentity] = []
        for url in installedApps where isUserFacingApp(url) && url.path != removed.bundleURL.path {
            guard let id = Bundle(url: url)?.bundleIdentifier?.lowercased(), vendorPrefix(of: id) == prefix else { continue }
            siblings.append(await AppIdentity.resolve(from: url))
        }
        return siblings.isEmpty ? nil : VendorSharedData(removed: removed, siblings: siblings, vendorPrefix: prefix)
    }

    private init(removed: AppIdentity, siblings: [AppIdentity], vendorPrefix: String) {
        self.vendorPrefix = vendorPrefix
        ownIDs = Self.identifiers(of: removed)
        siblingIDs = siblings.reduce(into: []) { $0.formUnion(Self.identifiers(of: $1)) }
        siblingGroups = siblings.reduce(into: []) { result, app in
            result.formUnion(app.appGroups.map { OrphanScanner.stripTeamIDPrefixPublic($0.lowercased()) })
        }
        let siblingVendorNames = siblings.reduce(into: Set<String>()) { $0.formUnion($1.vendorNames.map { $0.lowercased() }) }
        var productNames = removed.productAliases
        let ownNames: [String?] = [removed.appName, removed.bundleName, removed.bundleID.components(separatedBy: ".").last]
        productNames.formUnion(ownNames.compactMap { $0?.lowercased() })
        vendorFolderNames = Set(removed.vendorNames.map { $0.lowercased() })
            .intersection(siblingVendorNames)
            .subtracting(productNames)
    }

    func contains(_ url: URL) -> Bool {
        if LeftoverReviewClassifier.isRegenerable(url) { return false }
        let name = OrphanScanner.stripTeamIDPrefixPublic(url.lastPathComponent.lowercased())
        if siblingGroups.contains(name) || vendorFolderNames.contains(name) { return true }
        // The longest identifier wins: `com.a.app.pro` is not data of `com.a.app`.
        let own = Self.longestMatch(for: name, in: ownIDs)
        let sibling = Self.longestMatch(for: name, in: siblingIDs)
        if sibling > 0, sibling >= own { return true }
        return own == 0 && Self.vendorPrefix(of: name) == vendorPrefix
    }

    static func vendorPrefix(of bundleID: String) -> String? {
        let parts = bundleID.split(separator: ".")
        guard parts.count >= 3 else { return nil }
        // Code hosts are not vendors: the account name is the third segment.
        let hosts: Set<Substring> = ["github", "gitlab", "bitbucket", "sourceforge"]
        let length = hosts.contains(parts[1]) ? 3 : 2
        return parts.prefix(length).joined(separator: ".")
    }

    /// Updaters under `Library`, build products and trashed apps do not mean the vendor is still in use.
    private static func isUserFacingApp(_ url: URL) -> Bool {
        !url.path.contains("/Library/") && !url.path.contains("/.Trash/")
            && FileManager.default.fileExists(atPath: url.path)
    }

    private static func identifiers(of app: AppIdentity) -> Set<String> {
        Set(app.embeddedBundleIDs.union(app.privilegedHelperLabels).union([app.bundleID]).map { $0.lowercased() })
    }

    private static func longestMatch(for name: String, in ids: Set<String>) -> Int {
        ids.reduce(0) { longest, id in
            guard name.hasPrefix(id) else { return longest }
            if let next = name.dropFirst(id.count).first, next.isLetter || next.isNumber { return longest }
            return max(longest, id.count)
        }
    }
}
