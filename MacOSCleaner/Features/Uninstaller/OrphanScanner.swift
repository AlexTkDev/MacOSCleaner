import AppKit
import Foundation
import OSLog

private extension Logger {
    static let orphanScanner = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "OrphanScanner")
}

public struct OrphanItem: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let url: URL
    public let name: String
    public let bundleID: String?
    public let sizeBytes: Int64
    public let category: String
    public let modificationDate: Date?
    public let evidence: Set<Evidence>
    public let confidence: ConfidenceTier
    public let score: Int
    /// Set when the item must never be preselected; the row shows why.
    public let reviewReason: LeftoverReviewReason?
    public var isSelected: Bool

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String,
        bundleID: String?,
        sizeBytes: Int64,
        category: String,
        modificationDate: Date? = nil,
        evidence: Set<Evidence> = [],
        confidence: ConfidenceTier = .possible,
        score: Int = 0,
        reviewReason: LeftoverReviewReason? = nil,
        isSelected: Bool = true
    ) {
        self.id = id
        self.url = NormalizedPath.canonicalize(url)
        self.name = name
        self.bundleID = bundleID
        self.sizeBytes = sizeBytes
        self.reviewReason = reviewReason
        self.category = category
        self.modificationDate = modificationDate
        self.evidence = evidence
        self.confidence = confidence
        self.score = score
        self.isSelected = isSelected
    }

    public static func localizedCategoryName(for category: String) -> String {
        switch category {
        case "Caches": return "uninstaller_orphan_cat_caches".localized
        case "Preferences": return "uninstaller_orphan_cat_preferences".localized
        case "Application Support": return "uninstaller_orphan_cat_app_support".localized
        case "Logs": return "uninstaller_orphan_cat_logs".localized
        case "Containers": return "uninstaller_orphan_cat_containers".localized
        case "Developer": return "uninstaller_orphan_cat_developer".localized
        case "Launch Agents", "LaunchAgents": return "uninstaller_orphan_cat_launch_agents".localized
        case "Cookies": return "uninstaller_orphan_cat_cookies".localized
        case "Receipts": return "uninstaller_orphan_cat_receipts".localized
        case "Other": return "uninstaller_orphan_cat_other".localized
        default: return category
        }
    }

    public var localizedCategory: String {
        Self.localizedCategoryName(for: category)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(NormalizedPath.key(url))
    }

    public static func == (lhs: OrphanItem, rhs: OrphanItem) -> Bool {
        NormalizedPath.key(lhs.url) == NormalizedPath.key(rhs.url) && lhs.isSelected == rhs.isSelected
    }
}

public struct OrphanGroup: Identifiable, Sendable, Hashable {
    public let id: String
    public let title: String
    public let bundleID: String?
    public let items: [OrphanItem]

    public var totalSizeBytes: Int64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    public var maxConfidence: ConfidenceTier {
        items.map(\.confidence).max() ?? .possible
    }

    public var allSelected: Bool {
        !items.isEmpty && items.allSatisfy(\.isSelected)
    }

    public static func grouping(_ items: [OrphanItem]) -> [OrphanGroup] {
        var buckets: [String: [OrphanItem]] = [:]
        var order: [String] = []
        for item in items {
            let key = groupKey(for: item)
            if buckets[key] == nil {
                order.append(key)
            }
            buckets[key, default: []].append(item)
        }
        return order.compactMap { key in
            guard let grouped = buckets[key], let first = grouped.first else { return nil }
            let title = grouped.first(where: { $0.bundleID != nil })?.name ?? first.name
            let bundleID = grouped.compactMap(\.bundleID).first
            return OrphanGroup(id: key, title: title, bundleID: bundleID, items: grouped)
        }
        .sorted { $0.totalSizeBytes > $1.totalSizeBytes }
    }

    private static func groupKey(for item: OrphanItem) -> String {
        if let bundleID = item.bundleID, !bundleID.isEmpty {
            return bundleID.lowercased()
        }
        return "name:" + item.name.lowercased()
    }
}

public actor OrphanScanner {
    private let safetyManager: SafetyManager
    private let commandRunner: CommandRunner
    private let fileSystemContext: FileSystemContext
    private let appDiscovery: AppDiscovery
    private let codesignCache: CodesignCache
    private let plistCache: PlistContentCache
    private let ruleRegistry: ApplicationRuleRegistry
    private let homebrewCellarDirectories: [URL]
    private let homebrewCaskroomDirectories: [URL]
    private let homebrewAPIFileURL: URL?
    private let darwinCacheDirectories: [URL]
    private let receiptsDirectory: URL
    private let isBundleIDInstalled: @Sendable (String) -> Bool
    private let isUserCLICommandInstalled: @Sendable (String) async -> Bool
    private let fileManager = FileManager.default

    public init(
        safetyManager: SafetyManager,
        commandRunner: CommandRunner = CommandRunner(),
        fileSystemContext: FileSystemContext = .production,
        codesignCache: CodesignCache = CodesignCache(),
        plistCache: PlistContentCache = PlistContentCache(),
        ruleRegistry: ApplicationRuleRegistry = .shared,
        appDiscovery: AppDiscovery? = nil,
        homebrewCellarDirectories: [URL] = AppDiscovery.defaultHomebrewCellarDirectories,
        homebrewCaskroomDirectories: [URL] = AppDiscovery.defaultHomebrewCaskroomDirectories,
        homebrewAPIFileURL: URL? = nil,
        darwinCacheDirectories: [URL]? = nil,
        receiptsDirectory: URL? = nil,
        isBundleIDInstalled: (@Sendable (String) -> Bool)? = nil,
        isUserCLICommandInstalled: (@Sendable (String) async -> Bool)? = nil
    ) {
        // Isolated test roots must not depend on what is installed on the machine running the tests.
        if let isBundleIDInstalled {
            self.isBundleIDInstalled = isBundleIDInstalled
        } else if fileSystemContext.isIsolatedTest {
            self.isBundleIDInstalled = { _ in false }
        } else {
            self.isBundleIDInstalled = Self.isRegisteredWithLaunchServices
        }
        if let isUserCLICommandInstalled {
            self.isUserCLICommandInstalled = isUserCLICommandInstalled
        } else if fileSystemContext.isIsolatedTest {
            self.isUserCLICommandInstalled = { _ in false }
        } else {
            let home = fileSystemContext.homePath
            self.isUserCLICommandInstalled = { tool in
                await Self.defaultIsUserCLICommandInstalled(tool, home: home)
            }
        }
        self.safetyManager = safetyManager
        self.commandRunner = commandRunner
        self.fileSystemContext = fileSystemContext
        self.appDiscovery = appDiscovery ?? AppDiscovery(
            commandRunner: commandRunner,
            homebrewCellarDirectories: homebrewCellarDirectories
        )
        self.codesignCache = codesignCache
        self.plistCache = plistCache
        self.ruleRegistry = ruleRegistry
        self.homebrewCellarDirectories = homebrewCellarDirectories
        self.homebrewCaskroomDirectories = homebrewCaskroomDirectories
        self.homebrewAPIFileURL = homebrewAPIFileURL
        if let darwinCacheDirectories {
            self.darwinCacheDirectories = darwinCacheDirectories
        } else if let cacheURL = DarwinUserDirectories.current().cacheURL {
            self.darwinCacheDirectories = [cacheURL]
        } else {
            self.darwinCacheDirectories = []
        }
        self.receiptsDirectory = (receiptsDirectory
            ?? URL(fileURLWithPath: "/private/var/db/receipts", isDirectory: true))
            .resolvingSymlinksInPath()
    }

    static let isRegisteredWithLaunchServices: @Sendable (String) -> Bool = { bundleID in
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return false }
        // LaunchServices keeps returning apps that already sit in the Trash.
        return !url.path.contains("/.Trash/") && FileManager.default.fileExists(atPath: url.path)
    }

    private static let systemBinaryPrefixes: [String] = [
        "/usr/bin/", "/bin/", "/sbin/", "/usr/sbin/", "/System/"
    ]

    private static func defaultIsUserCLICommandInstalled(_ toolName: String, home: String) async -> Bool {
        let trimmed = toolName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/") else { return false }
        let fm = FileManager.default
        let userBinDirs = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "\(home)/.cargo/bin",
            "\(home)/.local/bin",
            "\(home)/.bun/bin",
            "\(home)/.pub-cache/bin",
            "\(home)/go/bin",
            "\(home)/fvm/default/bin",
            "\(home)/.volta/bin",
            "\(home)/.mise/shims",
            "\(home)/.asdf/shims"
        ]
        for dir in userBinDirs {
            let candidate = "\(dir)/\(trimmed)"
            if fm.isExecutableFile(atPath: candidate) {
                return true
            }
        }
        let resolution = await UserShellEnvironment.shared.resolveTool(trimmed)
        if case .executable(let path) = resolution {
            return !systemBinaryPrefixes.contains { path.hasPrefix($0) }
        }
        return false
    }

    public func scanOrphans(progress: (@Sendable (String) -> Void)? = nil) async throws -> [OrphanItem] {
        try Task.checkCancellation()
        progress?("uninstaller.progress.discovering".localized)

        let installedURLs = await appDiscovery.findAll()
        let runner = commandRunner
        let identities = (try? await BoundedConcurrency.map(
            installedURLs,
            maxConcurrent: ScanResourcePolicy.current.maxParallelCategories
        ) { url in
            await AppIdentity.resolve(from: url, commandRunner: runner)
        }) ?? []
        let installedHomebrewFormulae = collectInstalledHomebrewFormulae()
        let nestedIDs = (try? await BoundedConcurrency.map(
            installedURLs,
            maxConcurrent: ScanResourcePolicy.current.maxParallelCategories
        ) { url in
            NestedBundleIdentifiers.collect(in: url)
        }) ?? []
        let ownership = OwnershipIndex(
            identities: identities,
            nestedBundleIDs: nestedIDs.reduce(into: Set<String>()) { $0.formUnion($1) }
        )

        try Task.checkCancellation()
        progress?("uninstaller_orphan_scanning_dirs".localized)

        let scanIndex = await ResidualScanIndex.build(
            fileSystemContext: fileSystemContext,
            homebrewCellarDirectories: homebrewCellarDirectories,
            darwinUserDirectories: darwinCacheDirectories,
            receiptsDirectory: receiptsDirectory,
            commandRunner: commandRunner,
            fileManager: .default
        )
        let allFiles = collectAllScanTargets(from: scanIndex, ownership: ownership)

        progress?(String(format: "uninstaller_orphan_analyzing_count".localized, Int64(allFiles.count)))
        let probe = EvidenceProbe(
            commandRunner: commandRunner,
            codesignCache: codesignCache,
            plistCache: plistCache
        )

        var pending: [PendingOrphan] = []
        var namedFolders: [URL] = []
        var receiptCandidates: [(file: URL, bundleID: String?, name: String)] = []
        var clusters: [OrphanCluster] = []
        var processed = 0
        let total = allFiles.count
        var commandExistsCache: [String: Bool] = [:]

        for file in allFiles {
            try Task.checkCancellation()
            processed += 1
            if processed % 100 == 0 {
                progress?(String(format: "uninstaller_orphan_analyzing_progress".localized, Int64(processed), Int64(total)))
            }

            guard (try? safetyManager.validate(url: file, policy: .uninstall)) != nil else { continue }
            if Self.isSystemOrProtected(file: file) { continue }
            if UserScanExclusions.isExcluded(file) { continue }

            let isOwned = await checkOwnership(
                file: file,
                identities: identities,
                ownership: ownership,
                probe: probe,
                installedHomebrewFormulae: installedHomebrewFormulae,
                commandExistsCache: &commandExistsCache
            )
            if isOwned { continue }

            let extracted = Self.extractBundleIDAndName(from: file)
            if let bundleID = extracted.bundleID, isBundleIDInstalled(bundleID) { continue }
            if extracted.bundleID == nil {
                if Self.isLaunchdPlist(file) {
                    if let launchdOrphan = await evaluateLaunchdOrphan(file: file, extracted: extracted, probe: probe) {
                        pending.append(launchdOrphan)
                        if launchdOrphan.confidence >= .veryLikely {
                            clusters.append(OrphanCluster(bundleID: launchdOrphan.bundleID, name: launchdOrphan.name, aliases: Self.productAliases(bundleID: launchdOrphan.bundleID, name: launchdOrphan.name)))
                        }
                    }
                    continue
                }
                if Self.isNamedResidualCandidate(file) {
                    namedFolders.append(file)
                }
                continue
            }

            if Self.isReceiptFile(file) {
                receiptCandidates.append((file: file, bundleID: extracted.bundleID, name: extracted.name))
                continue
            }

            let (evidence, score, tier) = await collectOrphanEvidence(
                for: file,
                bundleID: extracted.bundleID,
                name: extracted.name,
                probe: probe
            )
            guard tier >= .possible, !evidence.isEmpty else { continue }

            pending.append(PendingOrphan(
                url: file,
                name: extracted.name,
                bundleID: extracted.bundleID,
                category: Self.category(for: file),
                evidence: evidence,
                confidence: tier,
                score: score
            ))
            if tier >= .veryLikely, let bundleID = extracted.bundleID {
                clusters.append(OrphanCluster(
                    bundleID: bundleID,
                    name: extracted.name,
                    aliases: Self.productAliases(bundleID: bundleID, name: extracted.name)
                ))
            }
        }

        for candidate in receiptCandidates {
            try Task.checkCancellation()
            guard receiptPayloadIsGone(
                file: candidate.file,
                bundleID: candidate.bundleID,
                ownership: ownership,
                clusters: clusters
            ) else {
                continue
            }
            let (evidence, score, tier) = await collectOrphanEvidence(
                for: candidate.file,
                bundleID: candidate.bundleID,
                name: candidate.name,
                probe: probe
            )
            guard tier >= .possible, !evidence.isEmpty else { continue }
            pending.append(PendingOrphan(
                url: candidate.file,
                name: candidate.name,
                bundleID: candidate.bundleID,
                category: Self.category(for: candidate.file),
                evidence: evidence,
                confidence: tier,
                score: score
            ))
        }

        let linkedNamed = await linkNamedFolders(
            namedFolders,
            clusters: clusters,
            identities: identities,
            ownership: ownership,
            probe: probe
        )
        pending.append(contentsOf: linkedNamed)

        let catalogLinked = await linkKnownNonAdminPaths(
            clusters: clusters,
            existing: Set(pending.map { NormalizedPath.key($0.url) }),
            ownership: ownership,
            probe: probe
        )
        pending.append(contentsOf: catalogLinked)

        let home = fileSystemContext.homePath
        let apiURL = homebrewAPIFileURL ?? HomebrewCaskCatalog.defaultAPIFileURL(home: home)
        let caskIndex = HomebrewCaskCatalog.loadIndex(apiFileURL: apiURL, fileManager: fileManager)
        let orphanedCasks = HomebrewCaskCatalog.findOrphanedCaskrooms(
            in: homebrewCaskroomDirectories,
            installedAppURLs: installedURLs,
            searchDirectories: appDiscovery.searchDirectories,
            caskIndex: caskIndex,
            fileManager: fileManager
        )
        var existingKeys = Set(pending.map { NormalizedPath.key($0.url) })
        for orphanCask in orphanedCasks {
            let bundleID = "homebrew.cask.\(orphanCask.token)"
            if !UserScanExclusions.isExcluded(orphanCask.caskURL),
               (try? safetyManager.validate(url: orphanCask.caskURL, policy: .uninstall)) != nil,
               existingKeys.insert(NormalizedPath.key(orphanCask.caskURL)).inserted {
                pending.append(PendingOrphan(
                    url: orphanCask.caskURL,
                    name: "\(orphanCask.token) (Homebrew Cask)",
                    bundleID: bundleID,
                    category: "Receipts",
                    evidence: [.packageReceipt],
                    confidence: .guaranteed,
                    score: 95
                ))
            }

            let zapURLs = HomebrewCaskCatalog.safeExistingZapURLs(
                forTemplates: orphanCask.zapTrashTemplates,
                home: home,
                policy: .uninstall,
                safetyManager: safetyManager,
                fileManager: fileManager
            )
            for zapURL in zapURLs {
                guard existingKeys.insert(NormalizedPath.key(zapURL)).inserted else { continue }
                let owned = await checkOwnership(
                    file: zapURL,
                    identities: identities,
                    ownership: ownership,
                    probe: probe,
                    installedHomebrewFormulae: installedHomebrewFormulae,
                    commandExistsCache: &commandExistsCache
                )
                guard !owned else { continue }
                pending.append(PendingOrphan(
                    url: zapURL,
                    name: orphanCask.token,
                    bundleID: bundleID,
                    category: Self.category(for: zapURL),
                    evidence: [.packageReceipt, .knownCatalog],
                    confidence: .veryLikely,
                    score: 80
                ))
            }
        }

        var seen = Set<String>()
        pending = pending.filter { seen.insert(NormalizedPath.key($0.url)).inserted }

        let sized = try await measurePending(pending, ownership: ownership)
        return sized.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    static func isSystemOrProtected(file: URL) -> Bool {
        let rawFilename = file.lastPathComponent.lowercased()
        let filename = Self.stripTeamIDPrefix(from: rawFilename)
            .replacingOccurrences(of: "group.", with: "")
            .replacingOccurrences(of: "groups.", with: "")

        let protectedPrefixes = [
            "com.apple.",
            "com.mac.",
            "is.workflow.",
            "org.swift.",
            "org.llvm.",
            "org.gnu.",
            "org.cups.",
            "org.sparkle-project.",
            "org.openldap.",
            "org.apache.",
            "tvappservices.",
            "com.crashlytics.",
            "io.fabric."
        ]

        let protectedSharedSDKs = [
            "io.sentry",
            "com.plausiblelabs.crashreporter",
            "com.google.keystone",
            "sentrycrash"
        ]

        let cleanName = (filename as NSString).deletingPathExtension

        if rawFilename.contains("com.apple.") ||
           rawFilename.contains(".apple.") ||
           rawFilename.contains("group.com.apple") ||
           rawFilename.contains("groups.com.apple") ||
           protectedPrefixes.contains(where: { filename.hasPrefix($0) }) ||
           protectedSharedSDKs.contains(where: { filename == $0 || filename.hasPrefix("\($0).") }) ||
           appleSystemComponentNames.contains(rawFilename) ||
           appleSystemComponentNames.contains(filename) ||
           appleSystemComponentNames.contains(cleanName) {
            return true
        }

        return false
    }

    private static let appleSystemComponentNames: Set<String> = [
        // Non-com.apple.* macOS services & caches
        "geoservices", "cloudkit", "passkit", "familycircled",
        "networkserviceproxy", "icdd", "diskimages", "categories", "colorsync",
        "amsdatamigratortool", "arfilecache", "animoji", "gamekit", "gamestorekit",
        "installation", "jetpackresourcebundles", "lsmimagecache", "sharedimagecache",
        "sirientitycache", "trickplay", "askpermissiond", "tvapp_bag",
        "menkaure.enabled", "features_config", "desktop pictures", "proapps",
        "script editor", "windowserver", "xsan", "hidfw-crashlogs", "assistant",
        "baseband", "addressbook", "app store", "apple", "askpermission", "biome",
        "callhistorydb", "callhistorytransactions", "clouddocs", "controlcenter",
        "coreduet", "coremediaio", "coreservices", "coresimulator", "corespotlight", "corespeech",
        "coresuggestions", "coretext", "corewifi", "crashreporter", "crashreporterinfo",
        "datadetectors", "diagnosticreports", "differentialprivacy", "dock",
        "duetexpertcenter", "facetime", "familycircle", "fileprovider", "finder",
        "gamecenter", "homekit", "icloud", "ilifeassetmanagement", "ilifemediabrowser",
        "intelligenceplatform", "itunes", "knowledge", "mediaanalysis", "mobilesync",
        "notificationcenter", "preview", "proactiveeventtracker", "quick look",
        "screentime", "shortcuts", "siri", "siritts", "spotlight", "suggestions",
        "syncservices", "system preferences", "system settings", "textinput",
        "timemachine", "translation", "usernotifications", "wallpaper", "widgetkit",
        "windowmanager", "photossearch.aapbz", "photosupgrade.aapbz"
    ]

    private static func stripTeamIDPrefix(from string: String) -> String {
        let pattern = #"^[A-Z0-9]{10}\.(?:groups?\.)?"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            let range = NSRange(location: 0, length: string.utf16.count)
            return regex.stringByReplacingMatches(in: string, options: [], range: range, withTemplate: "")
        }
        return string
    }

    private func collectInstalledHomebrewFormulae() -> Set<String> {
        var formulae = Set<String>()
        var dirsToScan: [URL] = []
        for cellar in homebrewCellarDirectories {
            dirsToScan.append(cellar)
            let optSibling = cellar.deletingLastPathComponent().appendingPathComponent("opt", isDirectory: true)
            dirsToScan.append(optSibling)
        }
        for dir in dirsToScan {
            guard let contents = try? fileManager.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }
            for entry in contents {
                let name = entry.lastPathComponent.lowercased()
                if !name.isEmpty {
                    formulae.insert(name)
                }
            }
        }
        return formulae
    }

    static func extractLaunchdExecutablePaths(from plistURL: URL) -> [String] {
        autoreleasepool {
            guard let data = try? Data(contentsOf: plistURL),
                  let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
                return []
            }
            var candidates: [String] = []
            if let program = dict["Program"] as? String, !program.isEmpty {
                candidates.append(program)
            }
            if let args = dict["ProgramArguments"] as? [String], let first = args.first, !first.isEmpty {
                let wrappers: Set<String> = [
                    "/bin/sh", "/bin/bash", "/bin/zsh", "/usr/bin/env",
                    "/usr/bin/java", "/opt/homebrew/bin/brew", "/usr/local/bin/brew"
                ]
                if !wrappers.contains(first) {
                    candidates.append(first)
                }
                for arg in args.dropFirst() where arg.hasPrefix("/") {
                    if !arg.hasPrefix("/bin/") && !arg.hasPrefix("/usr/bin/") && !arg.hasPrefix("/System/") {
                        candidates.append(arg)
                    }
                }
            }
            return candidates
        }
    }

    private static let cliFolderBinaryAliases: [String: [String]] = [
        "gitkrakencli": ["gk", "gitkraken-cli"],
        "dart": ["dart", "flutter"],
        "flutter_engine": ["flutter"],
        "homebrew": ["brew"],
        "typescript": ["tsc", "node"],
        "node-gyp": ["node", "npm"],
        "ms-playwright-go": ["go", "playwright"],
        "pip": ["pip", "pip3", "python3"],
        "jedi": ["python3"],
        "jna": ["java"],
        "copilot": ["copilot", "gh"]
    ]

    private static let systemAllowedCLITools: Set<String> = ["python3", "java"]

    private static let ideExtensionDirs: [String] = [
        ".vscode/extensions",
        ".cursor/extensions",
        ".antigravity/extensions",
        ".windsurf/extensions"
    ]

    private func isIDEExtensionInstalled(prefix: String) -> Bool {
        let lowerPrefix = prefix.lowercased()
        let home = fileSystemContext.homePath
        for rel in Self.ideExtensionDirs {
            let dir = URL(fileURLWithPath: NormalizedPath.joinHome(home, rel), isDirectory: true)
            guard let items = try? fileManager.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }
            if items.contains(where: { $0.lastPathComponent.lowercased().hasPrefix(lowerPrefix) }) {
                return true
            }
        }
        return false
    }

    private func isSingleWordCLICandidate(_ lowerBare: String) -> Bool {
        guard lowerBare.count >= 2, !lowerBare.contains(" ") else { return false }
        return lowerBare.allSatisfy { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "-" || $0 == "_" }
    }

    private func isFormulaInstalled(_ lowerBare: String, in formulae: Set<String>) -> Bool {
        if formulae.contains(lowerBare) { return true }
        let compact = EvidenceProbe.compactIdentityToken(lowerBare)
        if !compact.isEmpty && formulae.contains(where: { EvidenceProbe.compactIdentityToken($0) == compact }) {
            return true
        }
        return false
    }

    private func cachedUserCLICommandExists(_ toolName: String, cache: inout [String: Bool]) async -> Bool {
        let key = "user:\(toolName)"
        if let cached = cache[key] { return cached }
        let exists = await isUserCLICommandInstalled(toolName)
        cache[key] = exists
        return exists
    }

    private func cachedCommandExists(_ toolName: String, cache: inout [String: Bool]) async -> Bool {
        if let cached = cache[toolName] { return cached }
        let quickPaths = [
            "/opt/homebrew/bin/\(toolName)",
            "/usr/local/bin/\(toolName)",
            "/usr/bin/\(toolName)",
            "/bin/\(toolName)"
        ]
        if quickPaths.contains(where: { fileManager.isExecutableFile(atPath: $0) }) {
            cache[toolName] = true
            return true
        }
        let exists = await commandRunner.commandExists(toolName)
        cache[toolName] = exists
        return exists
    }

    private func isJavaRuntimeInstalled(
        installedHomebrewFormulae: Set<String>,
        commandExistsCache: inout [String: Bool]
    ) async -> Bool {
        let javaFormulaPrefixes = ["openjdk@", "temurin", "zulu", "corretto"]
        if installedHomebrewFormulae.contains("openjdk")
            || installedHomebrewFormulae.contains(where: { formula in
                javaFormulaPrefixes.contains(where: { formula.hasPrefix($0) })
            }) {
            return true
        }
        if await cachedUserCLICommandExists("java", cache: &commandExistsCache) {
            return true
        }
        if !fileSystemContext.isIsolatedTest {
            let jvmDirs = [
                "/Library/Java/JavaVirtualMachines",
                NormalizedPath.joinHome(fileSystemContext.homePath, "Library/Java/JavaVirtualMachines")
            ]
            for dir in jvmDirs {
                guard let entries = try? fileManager.contentsOfDirectory(atPath: dir) else { continue }
                if entries.contains(where: { $0.lowercased().hasSuffix(".jdk") }) {
                    return true
                }
            }
        }
        return false
    }

    private func isCLIToolFolderOwned(
        file: URL,
        lowerBare: String,
        installedHomebrewFormulae: Set<String>,
        commandExistsCache: inout [String: Bool]
    ) async -> Bool {
        let parent = file.deletingLastPathComponent().lastPathComponent.lowercased()
        let isCLIRootParent = parent == "application support"
            || parent == "caches"
            || parent == "logs"
            || parent == ".config"
            || parent == ".cache"
            || parent == "share"
        guard isCLIRootParent else { return false }

        if isFormulaInstalled(lowerBare, in: installedHomebrewFormulae) {
            return true
        }

        if let aliases = Self.cliFolderBinaryAliases[lowerBare] {
            for alias in aliases {
                if await cachedUserCLICommandExists(alias, cache: &commandExistsCache) {
                    return true
                }
                if !fileSystemContext.isIsolatedTest,
                   Self.systemAllowedCLITools.contains(alias),
                   await cachedCommandExists(alias, cache: &commandExistsCache) {
                    return true
                }
            }
        }

        if lowerBare == "gitkrakencli", isIDEExtensionInstalled(prefix: "eamodio.gitlens") {
            return true
        }

        if isSingleWordCLICandidate(lowerBare),
           await cachedUserCLICommandExists(lowerBare, cache: &commandExistsCache) {
            return true
        }

        return false
    }

    private func checkOwnership(
        file: URL,
        identities: [AppIdentity],
        ownership: OwnershipIndex,
        probe: EvidenceProbe,
        installedHomebrewFormulae: Set<String>,
        commandExistsCache: inout [String: Bool]
    ) async -> Bool {
        let rawFilename = file.lastPathComponent.lowercased()
        let filename = Self.stripTeamIDPrefix(from: rawFilename)
            .replacingOccurrences(of: "group.", with: "")
            .replacingOccurrences(of: "groups.", with: "")
        let path = file.path.lowercased()
        let cleanName = (filename as NSString).deletingPathExtension.lowercased()
        let strippedByHost = Self.stripByHostUUID(from: cleanName)

        if path.contains("/launchagents/") || path.contains("/launchdaemons/") {
            if (rawFilename.hasPrefix("homebrew.mxcl.") || rawFilename.hasPrefix("homebrew.cask.")),
               rawFilename.hasSuffix(".plist") {
                let prefixLen = rawFilename.hasPrefix("homebrew.mxcl.")
                    ? "homebrew.mxcl.".count
                    : "homebrew.cask.".count
                let formulaName = String(rawFilename.dropFirst(prefixLen).dropLast(".plist".count))
                if !formulaName.isEmpty, installedHomebrewFormulae.contains(formulaName) {
                    return true
                }
                let execPaths = Self.extractLaunchdExecutablePaths(from: file)
                if execPaths.contains(where: { launchdTargetExists($0) }) {
                    return true
                }
            } else if rawFilename.hasSuffix(".plist") {
                let execPaths = Self.extractLaunchdExecutablePaths(from: file)
                if execPaths.contains(where: { launchdTargetExists($0) }) {
                    return true
                }
            }
        }

        if ownership.owns(
            rawFilename: rawFilename,
            filename: filename,
            cleanName: strippedByHost,
            path: path
        ) {
            return true
        }

        if filename.hasPrefix(".") {
            let toolName = String(filename.dropFirst())
            if !toolName.isEmpty {
                if await cachedUserCLICommandExists(toolName, cache: &commandExistsCache) {
                    return true
                }
                if !fileSystemContext.isIsolatedTest,
                   await cachedCommandExists(toolName, cache: &commandExistsCache) {
                    return true
                }
            }
        }

        if !filename.contains(".") || filename.hasPrefix(".") {
            let bare = filename.hasPrefix(".") ? String(filename.dropFirst()) : filename
            if await isCLIToolFolderOwned(
                file: file,
                lowerBare: bare,
                installedHomebrewFormulae: installedHomebrewFormulae,
                commandExistsCache: &commandExistsCache
            ) {
                return true
            }
        }

        if cleanName.contains("java") || cleanName.contains("openjdk") {
            if await isJavaRuntimeInstalled(
                installedHomebrewFormulae: installedHomebrewFormulae,
                commandExistsCache: &commandExistsCache
            ) {
                return true
            }
        }

        let priorityApps = identities.filter { identity in
            ownership.identity(identity, matchesPath: path, cleanName: strippedByHost)
        }

        for identity in priorityApps {
            let evidence = await probe.probe(url: file, identity: identity)
            guard !evidence.isEmpty else { continue }
            let rule = await ruleRegistry.bestRule(for: identity)
            let ruleScore = rule.evidence(for: file, identity: identity).reduce(0) { $0 + $1.weight }
            let assessment = ConfidenceEngine.assess(evidence, ruleScore: ruleScore, identity: identity)
            if assessment.tier >= .possible { return true }
        }

        return false
    }

    private func launchdTargetExists(_ path: String) -> Bool {
        if fileManager.fileExists(atPath: path) { return true }
        if let appRange = path.range(of: ".app/", options: .caseInsensitive) {
            let bundlePath = String(path[..<appRange.lowerBound]) + ".app"
            return fileManager.fileExists(atPath: bundlePath)
        }
        if path.lowercased().hasSuffix(".app") {
            return fileManager.fileExists(atPath: path)
        }
        return false
    }

    private func stripTeamIDPrefix(from string: String) -> String {
        Self.stripTeamIDPrefix(from: string)
    }

    public static func displayName(fromDotSeparated base: String) -> String {
        let rawParts = base.split(separator: ".").map(String.init)
        guard rawParts.count >= 2 else { return base }

        if rawParts.dropFirst().allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) {
            return base
        }

        var parts = rawParts
        let technicalTails: Set<String> = ["lssharedfilelist"]
        while parts.count > 2, let last = parts.last, technicalTails.contains(last.lowercased()) {
            parts.removeLast()
        }

        let last = parts.last ?? base
        if parts.count >= 2, !last.isEmpty, last.allSatisfy(\.isNumber) {
            let prev = parts[parts.count - 2]
            // Product versions (Photoshop.2024) vs reverse-DNS tails (org.python.python3 is handled above).
            if !displayNameTLDs.contains(prev.lowercased()) {
                if prev.last?.isNumber == true {
                    return "\(prev).\(last)"
                }
                return "\(formatSegment(prev)) \(last)"
            }
            return base
        }

        if parts.count >= 3, genericProductTails.contains(last.lowercased()) {
            return formatSegment(parts[parts.count - 2])
        }

        return formatSegment(last)
    }

    private static func formatSegment(_ segment: String) -> String {
        guard !segment.isEmpty else { return segment }
        if segment.contains(where: \.isUppercase) {
            return segment
        }
        return segment.prefix(1).uppercased() + segment.dropFirst()
    }

    private static let residualFileExtensions: Set<String> = [
        "plist", "savedstate", "sfl", "sfl2", "sfl3", "sfl4",
        "binarycookies", "log", "json", "yaml", "yml", "xml", "conf", "bom"
    ]

    private static let genericProductTails: Set<String> = [
        "xos", "client", "mac", "macos", "app", "helper", "desktop", "agent",
        "cache", "caches", "data", "logs", "updater", "shipit", "service", "daemon", "xpc"
    ]

    private static let displayNameTLDs: Set<String> = [
        "com", "org", "net", "io", "app", "dev", "co", "uk", "de", "ru",
        "us", "at", "ch", "me", "ai", "tv", "sh", "gg", "xyz", "nl",
        "fr", "jp", "cn", "kr", "pl", "ua", "cz", "se", "company"
    ]

    private static let knownReverseDNSLongTLDs: Set<String> = [
        "com", "org", "net", "edu", "gov", "mil", "int", "app", "dev", "xyz",
        "pro", "info", "biz", "name", "mobi", "asia", "cat", "coop", "jobs",
        "museum", "tel", "travel", "aero", "post", "arpa", "company", "software",
        "systems", "solutions", "studio", "design", "digital", "media", "network",
        "online", "site", "space", "tools", "works", "page", "one", "link", "live",
        "run", "codes", "cloud", "tech", "audio", "video", "music", "games", "game",
        "chat", "social", "email", "security", "science", "store", "shop", "club",
        "fun", "wtf", "rocks", "ninja", "guru", "expert", "agency", "ventures",
        "labs", "inc", "ltd", "llc", "foundation", "institute", "academy", "world",
        "global", "today", "news", "blog", "wiki", "pub", "plus", "zone", "cool",
        "art", "photo", "photos", "graphics", "film", "life", "health", "earth",
        "work", "team", "host", "press", "website", "stream", "moe", "ovh", "icu",
        "quest", "fyi", "diy", "nexus", "homebrew", "unity", "local", "mac", "apple"
    ]

    fileprivate static let nameStopwords: Set<String> = [
        "studio", "desktop", "code", "pro", "app", "client", "helper", "player",
        "browser", "viewer", "editor", "manager", "agent", "server", "mac", "macos",
        "lite", "plus", "free",
        "cache", "caches", "cached", "cacheddata", "data", "logs", "log",
        "tmp", "temp", "config", "settings", "shared", "default", "common",
        "support", "files", "local", "main", "compiled", "update", "updater",
        "shipit", "backup", "backups", "storage", "state", "media", "images",
        "downloads", "plugins", "extensions", "scripts", "service", "services",
        "daemon", "daemons", "system", "runtime", "core", "base", "framework",
        "library", "preferences", "containers", "cookies", "webkit", "reports",
        "crash", "crashpad", "xpc"
    ]

    fileprivate static let megaVendors: Set<String> = [
        "google", "microsoft", "adobe", "jetbrains", "mozilla", "oracle", "apple"
    ]

    static let vendorHubNames: Set<String> = [
        "google", "jetbrains", "microsoft", "adobe", "mozilla", "bravesoftware"
    ]

    private static let namedFolderDenyList: Set<String> = [
        "google", "microsoft", "adobe", "jetbrains", "mozilla", "bravesoftware",
        "apple", "crashreporter", "crashreporterinfo", "diagnosticreports",
        "addressbook", "icloud", "mobilesync", "syncservices", "knowledge",
        "clouddocs", "fileprovider", "callhistorydb", "caches", "logs",
        "preferences", "containers", "webkit", "httpstorages", "cookies",
        "safari", "firefox", "google chrome", "chromium",
        "addressbook", "syncservices", "icloud", "clouddocs", "knowledge",
        "callhistorydb", "differentialprivacy", "facetime", "askpermission",
        "controlcenter", "dock", "finder", "spotlight", "mobilesync",
        "app store", "system preferences", "system settings"
    ]

    private static let homeDotDenyList: Set<String> = [
        ".ssh", ".gnupg", ".trash", ".cfusertextencoding", ".ds_store", ".localized",
        ".zshrc", ".zprofile", ".zsh_history", ".bashrc", ".bash_profile", ".bash_history",
        ".profile", ".gitconfig", ".gitignore_global", ".npmrc", ".viminfo", ".lesshst",
        ".python_history", ".node_repl_history", ".cups", ".config", ".cache", ".local",
        ".oracle_jre_usage", ".mono", ".cocoapods"
    ]

    private static func strippingResidualExtension(from filename: String) -> String {
        let ext = (filename as NSString).pathExtension.lowercased()
        guard !ext.isEmpty, residualFileExtensions.contains(ext) else {
            return filename
        }
        return (filename as NSString).deletingPathExtension
    }

    static func stripByHostUUID(from value: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\.[0-9A-Fa-f-]{36}$"#) else {
            return value
        }
        let range = NSRange(location: 0, length: value.utf16.count)
        return regex.stringByReplacingMatches(in: value, options: [], range: range, withTemplate: "")
    }

    static func isValidReverseDNSTLD(_ tld: String) -> Bool {
        let lower = tld.lowercased()
        if lower.count == 2 && lower.allSatisfy({ $0.isASCII && $0.isLetter }) {
            return true
        }
        return knownReverseDNSLongTLDs.contains(lower)
    }

    static func isReverseDNSIdentifier(_ value: String, minimumSegments: Int) -> Bool {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= minimumSegments else { return false }
        guard isValidReverseDNSTLD(parts[0]) else { return false }
        return parts.allSatisfy { label in
            guard !label.isEmpty, label.count <= 63 else { return false }
            return label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        }
    }

    static func isVersionedIdentifier(_ value: String) -> Bool {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2 else { return false }
        let head = parts[0]
        guard head.count >= 2, head.first?.isLetter == true else { return false }
        guard head.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return false }
        return parts.dropFirst().allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
    }

    public static func extractBundleIDAndName(from file: URL) -> (bundleID: String?, name: String) {
        var filename = file.lastPathComponent
        let path = file.path

        filename = stripTeamIDPrefix(from: filename)
        filename = filename.replacingOccurrences(of: "group.", with: "")
                           .replacingOccurrences(of: "groups.", with: "")

        let ext = (filename as NSString).pathExtension.lowercased()
        var base = strippingResidualExtension(from: filename)
        base = stripByHostUUID(from: base)

        if ext == "plist" || ext == "savedstate" || ext == "sfl" || ext == "sfl2"
            || ext == "sfl3" || ext == "sfl4" || ext == "binarycookies" || ext == "bom" {
            if base.contains(".") && !base.hasPrefix(".") {
                if isReverseDNSIdentifier(base, minimumSegments: 2) || isVersionedIdentifier(base) {
                    return (base, displayName(fromDotSeparated: base))
                }
            }
        }

        if path.contains("/Containers/") || path.contains("/Group Containers/") {
            let clean = stripByHostUUID(from: strippingResidualExtension(from: filename))
            if isReverseDNSIdentifier(clean, minimumSegments: 2) {
                return (clean, displayName(fromDotSeparated: clean))
            }
        }

        if filename.contains(".") && !filename.hasPrefix(".") {
            let clean = stripByHostUUID(from: strippingResidualExtension(from: filename))
            if isReverseDNSIdentifier(clean, minimumSegments: 3) {
                return (clean, displayName(fromDotSeparated: clean))
            }
            if isReverseDNSIdentifier(clean, minimumSegments: 2),
               residualFileExtensions.contains(ext) {
                return (clean, displayName(fromDotSeparated: clean))
            }
        }

        return (nil, filename)
    }

    private func collectOrphanEvidence(
        for file: URL,
        bundleID: String?,
        name: String,
        probe: EvidenceProbe
    ) async -> (evidence: Set<Evidence>, score: Int, tier: ConfidenceTier) {
        var evidence = Set<Evidence>()
        let path = file.path

        if let bid = bundleID, Self.isReverseDNSIdentifier(bid, minimumSegments: 3) {
            evidence.insert(.bundleIDExact)
        } else if let bid = bundleID, Self.isReverseDNSIdentifier(bid, minimumSegments: 2) {
            evidence.insert(.bundleIDPrefix)
        }

        if path.contains("/Containers/") {
            evidence.insert(.container)
        }
        if path.contains("/Group Containers/") {
            evidence.insert(.appGroup)
        }
        if path.contains("/LaunchAgents/") {
            evidence.insert(.launchAgent)
        }
        if path.contains("/LaunchDaemons/") {
            evidence.insert(.launchDaemon)
        }
        if file.pathExtension.lowercased() == "plist" || path.contains("/Preferences/") {
            evidence.insert(.plistContent)
        }
        if Self.isReceiptFile(file) {
            evidence.insert(.packageReceipt)
        }

        if Self.isLaunchdPlist(file) {
            let execPaths = Self.extractLaunchdExecutablePaths(from: file)
            if !execPaths.isEmpty, execPaths.allSatisfy({ !launchdTargetExists($0) }),
               execPaths.contains(where: { Self.looksLikeRemovedAppPath($0) }) {
                evidence.insert(.launchAgent)
            }
        }

        guard let validBundleID = bundleID, validBundleID.contains(".") else {
            let assessment = ConfidenceEngine.assess(
                evidence,
                identity: Self.syntheticIdentity(bundleID: bundleID ?? name, name: name, path: path)
            )
            return (evidence, assessment.score, assessment.tier)
        }

        let syntheticIdentity = Self.syntheticIdentity(bundleID: validBundleID, name: name, path: path)
        let probeEvidence = await probe.probe(url: file, identity: syntheticIdentity)
        evidence.formUnion(probeEvidence)

        let rule = await ruleRegistry.bestRule(for: syntheticIdentity)
        let ruleScore = rule.evidence(for: file, identity: syntheticIdentity).reduce(0) { $0 + $1.weight }

        let assessment = ConfidenceEngine.assess(evidence, ruleScore: ruleScore, identity: syntheticIdentity)
        var tier = assessment.tier
        let lowerFilename = file.lastPathComponent.lowercased()
        if lowerFilename.hasPrefix("homebrew.mxcl.") || lowerFilename.hasPrefix("homebrew.cask.") {
            if Self.extractLaunchdExecutablePaths(from: file).isEmpty {
                tier = min(tier, .possible)
            } else {
                tier = min(tier, .veryLikely)
            }
        }
        if Self.isLaunchdPlist(file) {
            let execPaths = Self.extractLaunchdExecutablePaths(from: file)
            if !execPaths.isEmpty, execPaths.allSatisfy({ !launchdTargetExists($0) }),
               execPaths.contains(where: { Self.looksLikeRemovedAppPath($0) }) {
                tier = max(tier, .veryLikely)
            }
        }
        return (evidence, assessment.score, tier)
    }

    private func evaluateLaunchdOrphan(
        file: URL,
        extracted: (bundleID: String?, name: String),
        probe: EvidenceProbe
    ) async -> PendingOrphan? {
        let execPaths = Self.extractLaunchdExecutablePaths(from: file)
        if execPaths.contains(where: { launchdTargetExists($0) }) {
            return nil
        }
        let missingAppTarget = execPaths.contains(where: { Self.looksLikeRemovedAppPath($0) && !launchdTargetExists($0) })
        guard missingAppTarget || extracted.bundleID != nil else { return nil }

        let (evidence, score, tier) = await collectOrphanEvidence(
            for: file,
            bundleID: extracted.bundleID,
            name: extracted.name,
            probe: probe
        )
        var resolvedTier = tier
        var resolvedEvidence = evidence
        if missingAppTarget {
            resolvedEvidence.insert(file.path.contains("/LaunchDaemons/") ? .launchDaemon : .launchAgent)
            resolvedTier = max(resolvedTier, .veryLikely)
        }
        guard resolvedTier >= .possible, !resolvedEvidence.isEmpty else { return nil }
        return PendingOrphan(
            url: file,
            name: extracted.name,
            bundleID: extracted.bundleID,
            category: Self.category(for: file),
            evidence: resolvedEvidence,
            confidence: resolvedTier,
            score: max(score, 60)
        )
    }

    private func linkNamedFolders(
        _ folders: [URL],
        clusters: [OrphanCluster],
        identities: [AppIdentity],
        ownership: OwnershipIndex,
        probe: EvidenceProbe
    ) async -> [PendingOrphan] {
        var linked: [PendingOrphan] = []
        for folder in folders {
            guard (try? safetyManager.validate(url: folder, policy: .uninstall)) != nil else { continue }
            if Self.isSystemOrProtected(file: folder) { continue }

            let folderName = folder.lastPathComponent
            let bare = folderName.hasPrefix(".") ? String(folderName.dropFirst()) : folderName
            let lowerBare = bare.lowercased()
            if Self.namedFolderDenyList.contains(lowerBare) { continue }
            if Self.vendorHubNames.contains(lowerBare) { continue }
            if lowerBare.count < 3 { continue }

            if let cluster = clusters.first(where: { $0.matches(folderName: bare) }) {
                var evidence: Set<Evidence> = [.appNameExact, .parentDirectory]
                if cluster.bundleID != nil {
                    evidence.insert(.bundleIDPrefix)
                }
                let identity = Self.syntheticIdentity(
                    bundleID: cluster.bundleID ?? bare,
                    name: cluster.name,
                    path: folder.path
                )
                let rule = await ruleRegistry.bestRule(for: identity)
                let ruleScore = rule.evidence(for: folder, identity: identity).reduce(0) { $0 + $1.weight }
                let probeEvidence = await probe.probe(url: folder, identity: identity)
                evidence.formUnion(probeEvidence)
                let assessment = ConfidenceEngine.assess(evidence, ruleScore: ruleScore, identity: identity)
                // Shared CLI config folders match by name only; that is not proof of ownership.
                let tier: ConfidenceTier = UninstallerService.isCLIConfigPath(folder)
                    ? .possible
                    : max(assessment.tier, .veryLikely)
                linked.append(PendingOrphan(
                    url: folder,
                    name: cluster.name,
                    bundleID: cluster.bundleID,
                    category: Self.category(for: folder),
                    evidence: evidence,
                    confidence: tier,
                    score: max(assessment.score, 70)
                ))
                continue
            }

            // Unlinked named leftovers stay Possible so the Possible chip is useful
            // without preselecting weakly attributed folders or unrelated dotfiles/CLI dirs.
            guard !folderName.hasPrefix(".") else { continue }
            let lowerExt = folder.pathExtension.lowercased()
            let technicalSuffixes: Set<String> = ["cache", "enabled", "aapbz", "sqlite", "db"]
            if technicalSuffixes.contains(lowerExt) { continue }
            let homeKey = NormalizedPath.lowercaseKey(fileSystemContext.homePath)
            let folderKey = NormalizedPath.lowercaseKey(folder.path)
            guard NormalizedPath.isEqualOrDescendant(folderKey, of: homeKey) else { continue }
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else {
                continue
            }
            let parent = folder.deletingLastPathComponent().lastPathComponent.lowercased()
            guard parent == "application support" || parent == "caches" || parent == "logs" else {
                continue
            }
            if identities.contains(where: { ownership.identity($0, matchesPath: folder.path.lowercased(), cleanName: lowerBare) }) {
                continue
            }
            linked.append(PendingOrphan(
                url: folder,
                name: bare,
                bundleID: nil,
                category: Self.category(for: folder),
                evidence: [.parentDirectory],
                confidence: .possible,
                score: 30
            ))
        }
        return linked
    }

    private func linkKnownNonAdminPaths(
        clusters: [OrphanCluster],
        existing: Set<String>,
        ownership: OwnershipIndex,
        probe: EvidenceProbe
    ) async -> [PendingOrphan] {
        var linked: [PendingOrphan] = []
        let home = fileSystemContext.homePath
        var candidatePaths: [(url: URL, cluster: OrphanCluster, fromExactBundleTemplate: Bool)] = []

        for cluster in clusters {
            guard let bundleID = cluster.bundleID else { continue }
            for template in RegistryPathTemplates.uninstallTemplates(forBundleID: bundleID) {
                let resolved = template.hasPrefix("~") ? home + template.dropFirst() : template
                for path in CleanupPathExpander.expand(resolved, home: home, fileManager: fileManager) {
                    candidatePaths.append((NormalizedPath.url(path), cluster, true))
                }
            }
        }

        for path in Self.embeddedUserPaths(home: home) {
            let url = NormalizedPath.url(path)
            guard fileManager.fileExists(atPath: url.path) else { continue }
            if let cluster = clusters.first(where: { $0.matchesCatalogPath(url, home: home) }) {
                candidatePaths.append((url, cluster, false))
            }
        }

        for (url, cluster, fromExactBundleTemplate) in candidatePaths {
            let key = NormalizedPath.key(url)
            if existing.contains(key) { continue }
            if Self.isAdminOrSystemCatalogPath(url) { continue }
            if UserScanExclusions.isExcluded(url) { continue }
            guard (try? safetyManager.validate(url: url, policy: .uninstall)) != nil else { continue }
            if Self.isSystemOrProtected(file: url) { continue }
            let urlsToCheck: [URL] = [url] + (Self.topLevelAppFolder(for: url, home: home).map { [$0] } ?? [])
            if urlsToCheck.contains(where: { checkURL in
                ownership.owns(
                    rawFilename: checkURL.lastPathComponent.lowercased(),
                    filename: checkURL.lastPathComponent.lowercased(),
                    cleanName: (checkURL.lastPathComponent as NSString).deletingPathExtension.lowercased(),
                    path: checkURL.path.lowercased()
                )
            }) {
                continue
            }

            let identity = Self.syntheticIdentity(
                bundleID: cluster.bundleID ?? cluster.name,
                name: cluster.name,
                path: url.path
            )
            var evidence: Set<Evidence> = [.knownCatalog]
            if cluster.bundleID != nil {
                evidence.insert(.bundleIDPrefix)
            }
            let probeEvidence = await probe.probe(url: url, identity: identity)
            evidence.formUnion(probeEvidence)
            let rule = await ruleRegistry.bestRule(for: identity)
            let ruleScore = rule.evidence(for: url, identity: identity).reduce(0) { $0 + $1.weight }
            let assessment = ConfidenceEngine.assess(evidence, ruleScore: ruleScore, identity: identity)
            let rawTier = max(assessment.tier, .veryLikely)
            let finalTier = fromExactBundleTemplate ? rawTier : min(rawTier, .veryLikely)
            linked.append(PendingOrphan(
                url: url,
                name: cluster.name,
                bundleID: cluster.bundleID,
                category: Self.category(for: url),
                evidence: evidence,
                confidence: finalTier,
                score: max(assessment.score, 80)
            ))
        }
        return linked
    }

    static func topLevelAppFolder(for url: URL, home: String) -> URL? {
        let roots = [
            "Library/Application Support",
            "Library/Caches",
            "Library/Logs",
            "Library/Containers",
            ".config",
            ".cache",
            ".local/share"
        ]
        let standardizedPath = NormalizedPath.string(url.path)
        let lowerPath = standardizedPath.lowercased()
        let normalizedHome = NormalizedPath.string(home)
        for rel in roots {
            let rootPath = NormalizedPath.joinHome(normalizedHome, rel)
            let lowerPrefix = rootPath.lowercased() + "/"
            guard lowerPath.hasPrefix(lowerPrefix) else { continue }
            let remainder = standardizedPath.dropFirst(lowerPrefix.count)
            guard let firstSegment = remainder.split(separator: "/").first, !firstSegment.isEmpty else {
                return nil
            }
            return URL(fileURLWithPath: "\(rootPath)/\(firstSegment)", isDirectory: true)
        }
        return nil
    }

    private func measurePending(_ pending: [PendingOrphan], ownership: OwnershipIndex) async throws -> [OrphanItem] {
        let measured = try await BoundedConcurrency.map(
            pending,
            maxConcurrent: ScanResourcePolicy.current.maxParallelCategories
        ) { item -> OrphanItem? in
            try Task.checkCancellation()
            let size = FileManager.default.getPhysicalDirectorySize(url: item.url)
            let ext = item.url.pathExtension.lowercased()
            let isConfig = ["plist", "json", "yaml", "xml", "conf", "bom", "binarycookies"].contains(ext)
            if size < 4 * 1024 && !isConfig {
                return nil
            }
            let modDate = (try? FileManager.default.attributesOfItem(atPath: item.url.path)[.modificationDate] as? Date)
            let reviewReason: LeftoverReviewReason? = ownership.hasInstalledVendorSibling(of: item.bundleID)
                ? .vendorStillInstalled
                : LeftoverReviewClassifier.reason(for: item.url)
            return OrphanItem(
                url: item.url,
                name: item.name,
                bundleID: item.bundleID,
                sizeBytes: size,
                category: item.category,
                modificationDate: modDate,
                evidence: item.evidence,
                confidence: item.confidence,
                score: item.score,
                reviewReason: reviewReason,
                isSelected: item.confidence >= .veryLikely && reviewReason == nil
            )
        }
        return measured.compactMap { $0 }
    }

    private func collectAllScanTargets(from index: ResidualScanIndex, ownership: OwnershipIndex) -> [URL] {
        var targets = Set<URL>()

        func insertIfScannable(_ url: URL) {
            if fileSystemContext.enforceAllowedRoots, !fileSystemContext.isInsideAllowedRoots(url) {
                return
            }
            targets.insert(NormalizedPath.canonicalize(url))
        }

        for entry in index.allBaseEntries {
            insertVendorAware(entry, into: &targets, index: index, ownership: ownership)
        }
        for entry in index.darwinEntries {
            insertIfScannable(entry.url)
        }
        for entry in index.receiptEntries {
            let ext = (entry.name as NSString).pathExtension.lowercased()
            if ext == "plist" || ext == "bom" {
                insertIfScannable(entry.url)
            }
        }
        for entry in index.homeEntries where entry.name.hasPrefix(".") {
            if Self.homeDotDenyList.contains(entry.lowerName) { continue }
            insertIfScannable(entry.url)
        }

        return Array(targets)
    }

    private func insertVendorAware(
        _ entry: ResidualScanIndex.IndexedEntry,
        into targets: inout Set<URL>,
        index: ResidualScanIndex,
        ownership: OwnershipIndex
    ) {
        if fileSystemContext.enforceAllowedRoots, !fileSystemContext.isInsideAllowedRoots(entry.url) {
            return
        }
        let parent = entry.lowerParentName
        let isHubParent = parent == "application support" || parent == "caches" || parent == "logs"
        if isHubParent, Self.vendorHubNames.contains(entry.lowerName), entry.isDirectory {
            let children = index.entries(inDirectory: entry.url, fileManager: .default)
            let vendorStillInstalled = ownership.hasVendorHub(entry.lowerName)
            if children.isEmpty, !vendorStillInstalled {
                targets.insert(entry.url)
            }
            for child in children {
                targets.insert(child.url)
            }
            return
        }
        targets.insert(entry.url)
    }

    private func receiptPayloadIsGone(
        file: URL,
        bundleID: String?,
        ownership: OwnershipIndex,
        clusters: [OrphanCluster]
    ) -> Bool {
        var effectiveBundleID = bundleID
        var explicitAppPrefix: String?

        if let bundleID, ownership.ownsBundleID(bundleID) {
            return false
        }
        if let bundleID, isBundleIDInstalled(bundleID) {
            return false
        }
        if file.pathExtension.lowercased() == "plist",
           let data = try? Data(contentsOf: file),
           let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
            if let packageID = dict["PackageIdentifier"] as? String ?? dict["CFBundleIdentifier"] as? String {
                if ownership.ownsBundleID(packageID) { return false }
                if isBundleIDInstalled(packageID) {
                    return false
                }
                effectiveBundleID = packageID
            }
            if let prefix = dict["InstallPrefixPath"] as? String, !prefix.isEmpty, prefix != "/" {
                let expanded = (prefix as NSString).expandingTildeInPath
                let lower = expanded.lowercased()
                if lower.contains(".app") || lower.hasPrefix("/applications/") {
                    if fileManager.fileExists(atPath: expanded) {
                        return false
                    }
                    explicitAppPrefix = expanded
                }
            }
        }
        if let bundleID {
            let product = Self.displayName(fromDotSeparated: bundleID)
            let candidates = [
                "/Applications/\(product).app",
                NormalizedPath.joinHome(fileSystemContext.homePath, "Applications/\(product).app")
            ]
            if candidates.contains(where: { fileManager.fileExists(atPath: $0) }) {
                return false
            }
        }
        if explicitAppPrefix != nil {
            return true
        }
        if let effectiveBundleID {
            let lower = effectiveBundleID.lowercased()
            return clusters.contains { cluster in
                guard let clusterID = cluster.bundleID?.lowercased() else { return false }
                return clusterID == lower || clusterID.hasPrefix(lower + ".") || lower.hasPrefix(clusterID + ".")
            }
        }
        return false
    }

    private static func syntheticIdentity(bundleID: String, name: String, path: String) -> AppIdentity {
        AppIdentity(
            bundleID: bundleID,
            appName: name,
            bundleName: name,
            bundleVersion: nil,
            executableName: name,
            teamID: nil,
            signingAuthority: nil,
            bundleURL: URL(fileURLWithPath: "/Applications/\(name).app"),
            isAppStore: false,
            isSandboxed: path.contains("/Containers/"),
            isAdHocSigned: false,
            vendorNames: [],
            helperNames: [],
            frameworkNames: [],
            xpcServiceNames: [],
            plugInNames: [],
            isElectron: path.contains("Electron"),
            isJetBrains: path.contains("JetBrains"),
            isFlutter: path.contains("Flutter"),
            isJava: false,
            isQt: false,
            isDocker: false
        )
    }

    private static func category(for file: URL) -> String {
        let pathStr = file.path
        if pathStr.contains("/Preferences/") { return "Preferences" }
        if pathStr.contains("/Application Support/") { return "Application Support" }
        if pathStr.contains("/Logs/") { return "Logs" }
        if pathStr.contains("/Containers/") || pathStr.contains("/Group Containers/") { return "Containers" }
        if pathStr.contains("/LaunchAgents/") || pathStr.contains("/LaunchDaemons/") { return "Launch Agents" }
        if pathStr.contains("/Library/Caches/") || pathStr.contains("/.cache/") { return "Caches" }
        if pathStr.contains("/Developer/") || pathStr.contains("CommandLineTools") { return "Developer" }
        if pathStr.contains("/Cookies/") { return "Cookies" }
        if pathStr.contains("/receipts/") || pathStr.contains("/Receipts/") { return "Receipts" }
        // Darwin user caches live under …/C; test homes also sit under /var/folders/…/T.
        if pathStr.contains("/var/folders/"), pathStr.contains("/C/") { return "Caches" }
        return "Other"
    }

    private static func isLaunchdPlist(_ file: URL) -> Bool {
        let path = file.path
        return file.pathExtension.lowercased() == "plist"
            && (path.contains("/LaunchAgents/") || path.contains("/LaunchDaemons/"))
    }

    private static func isReceiptFile(_ file: URL) -> Bool {
        let path = file.path.lowercased()
        let ext = file.pathExtension.lowercased()
        return (path.contains("/receipts/") || path.contains("/receipts"))
            && (ext == "plist" || ext == "bom")
    }

    private static func isNamedResidualCandidate(_ file: URL) -> Bool {
        let path = file.path
        let name = file.lastPathComponent
        if name.hasPrefix(".") {
            return !homeDotDenyList.contains(name.lowercased())
        }
        return path.contains("/Application Support/")
            || path.contains("/Caches/")
            || path.contains("/Logs/")
            || path.contains("/.config/")
            || path.contains("/.cache/")
            || path.contains("/.local/share/")
            || path.contains("/Cookies/")
            || path.contains("/HTTPStorages/")
            || path.contains("/WebKit/")
            || path.contains("/DiagnosticReports/")
            || path.contains("/Internet Plug-Ins/")
            || path.contains("/QuickLook/")
            || path.contains("/Audio/Plug-Ins/")
    }

    static func looksLikeRemovedAppPath(_ path: String) -> Bool {
        let lower = path.lowercased()
        return lower.contains("/applications/") && lower.contains(".app")
            || lower.contains("/privilegedhelpertools/")
            || lower.hasSuffix(".app")
    }

    private static func isAdminOrSystemCatalogPath(_ url: URL) -> Bool {
        let path = url.path
        return path.hasPrefix("/Library/")
            || path.hasPrefix("/private/")
            || path.hasPrefix("/var/")
            || path.hasPrefix("/System/")
    }

    static func productAliases(bundleID: String?, name: String) -> Set<String> {
        var aliases: Set<String> = [name.lowercased()]
        let compact = EvidenceProbe.compactIdentityToken(name)
        if compact.count >= 3 {
            aliases.insert(compact)
        }
        guard let bundleID else { return aliases }
        let parts = bundleID.split(separator: ".").map { String($0).lowercased() }
        if let last = parts.last {
            if genericProductTails.contains(last), parts.count >= 2 {
                aliases.insert(parts[parts.count - 2])
            } else if last.count >= 3, !nameStopwords.contains(last) {
                aliases.insert(last)
            }
        }
        return aliases.filter { $0.count >= 3 && !nameStopwords.contains($0) }
    }

    private static func embeddedUserPaths(home: String) -> [String] {
        let categories: [CleanupCategory] = [
            .appCaches, .browserCaches, .messagingMedia, .ideCaches,
            .languageCaches, .dotfileCaches, .userLogs, .savedAppState, .crashReporter
        ]
        var paths: [String] = []
        for category in categories {
            for item in EmbeddedCleanupPaths.paths(for: category) {
                let raw = item.path
                if raw.hasPrefix("/Library") || raw.hasPrefix("/private") { continue }
                let resolved = raw.hasPrefix("~") ? home + raw.dropFirst() : raw
                paths.append(resolved)
            }
        }
        return paths
    }
}

// MARK: - Ownership

private struct OwnershipIndex: Sendable {
    let identities: [AppIdentity]
    let bundleIDs: Set<String>
    let appGroups: Set<String>
    let exactNames: Set<String>
    let helperLikeNames: Set<String>
    let distinctiveTokens: Set<String>
    let vendorHubs: Set<String>
    let vendorPrefixes: Set<String>
    let hasVSCodeFamilyIDE: Bool

    private static let vsCodeFamilyBundleIDs: Set<String> = [
        "com.microsoft.vscode",
        "com.microsoft.vscodeinsiders",
        "com.todesktop.230313mzl4w4u92",
        "com.todesktop.230113mitalod2",
        "com.google.antigravity-ide",
        "com.exafunction.windsurf",
        "com.vscodium.codium",
        "com.trae.app",
        "dev.kiro.desktop"
    ]

    init(identities: [AppIdentity], nestedBundleIDs: Set<String> = []) {
        self.identities = identities
        var bundleIDs = nestedBundleIDs
        var vendorPrefixes = Set<String>()
        var appGroups = Set<String>()
        var exactNames = Set<String>()
        var helperLikeNames = Set<String>()
        var distinctiveTokens = Set<String>()
        var vendorHubs = Set<String>()
        var hasVSCodeFamilyIDE = false

        for identity in identities {
            let bid = identity.bundleID.lowercased()
            if !bid.isEmpty, !bid.hasPrefix("unknown.") {
                bundleIDs.insert(bid)
                if let prefix = VendorSharedData.vendorPrefix(of: bid) { vendorPrefixes.insert(prefix) }
                if Self.vsCodeFamilyBundleIDs.contains(bid) {
                    hasVSCodeFamilyIDE = true
                }
                if bid == "com.microsoft.vscode" {
                    exactNames.insert("code")
                } else if bid == "com.microsoft.vscodeinsiders" {
                    exactNames.insert("code - insiders")
                }
                let bidParts = bid.split(separator: ".").map(String.init)
                if let last = bidParts.last {
                    let productSeg: String
                    if OrphanScanner.nameStopwords.contains(last), bidParts.count >= 2 {
                        productSeg = bidParts[bidParts.count - 2]
                    } else {
                        productSeg = last
                    }
                    if Self.isDistinctiveToken(productSeg),
                       !OrphanScanner.megaVendors.contains(productSeg),
                       !OrphanScanner.vendorHubNames.contains(productSeg) {
                        distinctiveTokens.insert(productSeg)
                    }
                }
            }
            for alias in identity.productAliases {
                let lower = alias.lowercased()
                if lower.count >= 2 {
                    exactNames.insert(lower)
                }
            }
            for nested in identity.embeddedBundleIDs.union(identity.privilegedHelperLabels) {
                bundleIDs.insert(nested.lowercased())
            }
            for group in identity.appGroups {
                let lower = group.lowercased()
                appGroups.insert(lower)
                appGroups.insert(OrphanScanner.stripTeamIDPrefixPublic(lower))
            }
            for name in [identity.appName, identity.bundleName ?? "", identity.executableName] {
                let lower = name.lowercased()
                if lower.count >= 2 {
                    exactNames.insert(lower)
                    exactNames.insert(EvidenceProbe.compactIdentityToken(lower))
                }
                for token in Self.tokens(in: lower) where Self.isDistinctiveToken(token) {
                    if OrphanScanner.megaVendors.contains(token) || OrphanScanner.vendorHubNames.contains(token) {
                        continue
                    }
                    distinctiveTokens.insert(token)
                }
            }
            for helper in identity.helperNames.union(identity.frameworkNames)
                .union(identity.xpcServiceNames)
                .union(identity.plugInNames) {
                let lower = helper.lowercased()
                if lower.count >= 3 {
                    helperLikeNames.insert(lower)
                }
            }
            for vendor in identity.vendorNames {
                let lower = vendor.lowercased()
                if OrphanScanner.vendorHubNames.contains(lower) || OrphanScanner.megaVendors.contains(lower) {
                    vendorHubs.insert(lower)
                }
            }
            let bidParts = bid.split(separator: ".")
            if bidParts.count >= 2 {
                let vendor = String(bidParts[1]).lowercased()
                if OrphanScanner.vendorHubNames.contains(vendor) {
                    vendorHubs.insert(vendor)
                }
            }
        }

        self.bundleIDs = bundleIDs
        self.appGroups = appGroups
        self.exactNames = exactNames
        self.helperLikeNames = helperLikeNames
        self.distinctiveTokens = distinctiveTokens
        self.vendorHubs = vendorHubs
        self.vendorPrefixes = vendorPrefixes
        self.hasVSCodeFamilyIDE = hasVSCodeFamilyIDE
    }

    /// Suites such as Office share files under IDs that belong to no single app.
    func hasInstalledVendorSibling(of bundleID: String?) -> Bool {
        guard let bundleID, let prefix = VendorSharedData.vendorPrefix(of: bundleID.lowercased()) else { return false }
        return vendorPrefixes.contains(prefix)
    }

    func hasVendorHub(_ name: String) -> Bool {
        vendorHubs.contains(name.lowercased())
    }

    func ownsBundleID(_ bundleID: String) -> Bool {
        let lower = bundleID.lowercased()
        if bundleIDs.contains(lower) { return true }
        return bundleIDs.contains { $0.hasPrefix(lower + ".") || lower.hasPrefix($0 + ".") }
    }

    func owns(rawFilename: String, filename: String, cleanName: String, path: String) -> Bool {
        if exactNames.contains(cleanName) || exactNames.contains(filename) || exactNames.contains(rawFilename) {
            return true
        }
        if helperLikeNames.contains(cleanName) || helperLikeNames.contains(filename) {
            return true
        }
        if appGroups.contains(filename) || appGroups.contains(cleanName) || appGroups.contains(rawFilename) {
            return true
        }
        if vendorHubs.contains(cleanName) {
            return true
        }
        if hasVSCodeFamilyIDE {
            if cleanName == "copilot"
                || EvidenceProbe.wordBoundaryMatch(cleanName, "vscode")
                || EvidenceProbe.wordBoundaryMatch(filename, "vscode") {
                return true
            }
        }

        for bid in bundleIDs {
            if cleanName == bid || filename == bid || rawFilename == bid {
                return true
            }
            if cleanName.hasPrefix(bid + ".") || filename.hasPrefix(bid + ".") {
                return true
            }
            if path.contains("/\(bid)/") || path.contains("/\(bid).") || path.hasSuffix("/\(bid)") {
                return true
            }
            // Helper / nested IDs of the same product: com.spotify.client.helper
            if bid.hasPrefix(cleanName + "."), cleanName.split(separator: ".").count >= 3 {
                return true
            }
        }

        for token in distinctiveTokens {
            if EvidenceProbe.wordBoundaryMatch(cleanName, token) || EvidenceProbe.wordBoundaryMatch(filename, token) {
                return true
            }
        }
        return false
    }

    func identity(_ identity: AppIdentity, matchesPath path: String, cleanName: String) -> Bool {
        let bid = identity.bundleID.lowercased()
        let appName = identity.appName.lowercased()
        if !bid.isEmpty, path.contains(bid) { return true }
        if !appName.isEmpty, cleanName == appName { return true }
        if let bundleName = identity.bundleName?.lowercased(), !bundleName.isEmpty, cleanName == bundleName {
            return true
        }
        return false
    }

    private static func tokens(in name: String) -> [String] {
        name.components(separatedBy: CharacterSet(charactersIn: " -_.")).filter { !$0.isEmpty }
    }

    private static func isDistinctiveToken(_ token: String) -> Bool {
        token.count >= 4 && !OrphanScanner.nameStopwords.contains(token)
    }
}

private struct PendingOrphan: Sendable {
    let url: URL
    let name: String
    let bundleID: String?
    let category: String
    let evidence: Set<Evidence>
    let confidence: ConfidenceTier
    let score: Int
}

private struct OrphanCluster: Sendable {
    let bundleID: String?
    let name: String
    let aliases: Set<String>

    func matches(folderName: String) -> Bool {
        let lower = folderName.lowercased()
        let compact = EvidenceProbe.compactIdentityToken(lower)
        if aliases.contains(lower) || aliases.contains(compact) {
            return true
        }
        return aliases.contains { alias in
            lower == alias || compact == EvidenceProbe.compactIdentityToken(alias)
        }
    }

    func matchesCatalogPath(_ url: URL, home: String) -> Bool {
        let components = url.pathComponents.map { $0.lowercased() }
        if let bundleID {
            let lowerBID = bundleID.lowercased()
            if components.contains(where: { component in
                component == lowerBID || (component as NSString).deletingPathExtension == lowerBID
            }) {
                return true
            }
        }
        guard let rootFolder = OrphanScanner.topLevelAppFolder(for: url, home: home) else {
            return false
        }
        let rootName = rootFolder.lastPathComponent.lowercased()
        guard !OrphanScanner.nameStopwords.contains(rootName) else {
            return false
        }
        return matches(folderName: rootName)
    }
}

extension OrphanScanner {
    static func stripTeamIDPrefixPublic(_ string: String) -> String {
        stripTeamIDPrefix(from: string)
            .replacingOccurrences(of: "group.", with: "")
            .replacingOccurrences(of: "groups.", with: "")
    }
}
