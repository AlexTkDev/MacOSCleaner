import Foundation
import SwiftUI
import AppKit
import OSLog

private extension Logger {
    static let uninstaller = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "UninstallerService")
}

@Observable
public final class ScanProgress: @unchecked Sendable {
    public var currentStep: Int = 0
    public var totalSteps: Int = 1
    public var message: String = ""
    public var percentage: Double = 0.0

    public init() {}
}

public actor UninstallerService {
    public let progress = ScanProgress()
    private let fileManager: FileManager
    private let safetyManager: SafetyManager
    private let trashManager: TrashManager
    private let commandRunner: CommandRunner
    private let fileSystemContext: FileSystemContext
    private let appDiscovery: AppDiscovery
    private let privilegedRunner: PrivilegedCommandRunning?
    private let codesignCache = CodesignCache()
    private let plistCache = PlistContentCache()
    private let ruleRegistry: ApplicationRuleRegistry

    public init(
        fileManager: FileManager = .default,
        safetyManager: SafetyManager? = nil,
        trashManager: TrashManager? = nil,
        commandRunner: CommandRunner = CommandRunner(),
        fileSystemContext: FileSystemContext = .production,
        appDiscovery: AppDiscovery? = nil,
        privilegedRunner: PrivilegedCommandRunning? = nil
    ) {
        self.fileManager = fileManager
        self.fileSystemContext = fileSystemContext
        let resolvedSafety = safetyManager ?? SafetyManager(
            homeDirectory: fileSystemContext.homePath,
            fileSystemContext: fileSystemContext
        )
        self.safetyManager = resolvedSafety
        let resolvedRunner: PrivilegedCommandRunning?
        if let privilegedRunner {
            resolvedRunner = privilegedRunner
        } else if AppQuitter.isRunningUnderTests {
            resolvedRunner = nil
        } else {
            resolvedRunner = PrivilegedTaskRunner.liveRunner()
        }
        self.privilegedRunner = resolvedRunner
        self.trashManager = trashManager ?? TrashManager(
            safetyManager: resolvedSafety,
            privilegedRunner: resolvedRunner
        )
        self.commandRunner = commandRunner
        self.appDiscovery = appDiscovery ?? AppDiscovery(commandRunner: commandRunner)
        self.ruleRegistry = ApplicationRuleRegistry.createDefault()
    }

    // MARK: - Types

    public enum DeletionRisk: String, Sendable, CaseIterable {
        case safe
        case normal
        /// Shared updater / suite component — preselected; user can deselect.
        case shared
    }

    public enum ScanState: Equatable, Sendable {
        case discovered
        case scanning(progress: Double?)
        case deepScanned
        case failed(String)
    }

    public struct RelatedCleanupComponent: Identifiable, Sendable, Hashable {
        public let id = UUID()
        public let title: String
        public let category: CleanupCategory
        public let sizeBytes: Int64
        public let url: URL
        public var isSelected: Bool = false

        public init(title: String, category: CleanupCategory, sizeBytes: Int64, url: URL, isSelected: Bool = false) {
            self.title = title
            self.category = category
            self.sizeBytes = sizeBytes
            self.url = NormalizedPath.url(url)
            self.isSelected = isSelected
        }

        public func hash(into hasher: inout Hasher) { hasher.combine(id) }
        public static func == (lhs: RelatedCleanupComponent, rhs: RelatedCleanupComponent) -> Bool {
            lhs.id == rhs.id && lhs.isSelected == rhs.isSelected && lhs.sizeBytes == rhs.sizeBytes
        }
    }

    public struct RelatedFile: Identifiable, Sendable, Hashable {
        public let id = UUID()
        public let url: URL
        public var isSelected: Bool = true
        public let size: Int64
        public let deletionRisk: DeletionRisk
        public let evidence: Set<Evidence>
        public let confidence: ConfidenceTier
        public let isBrowserData: Bool

        public init(
            url: URL,
            isSelected: Bool = true,
            size: Int64 = 0,
            deletionRisk: DeletionRisk = .normal,
            evidence: Set<Evidence> = [],
            confidence: ConfidenceTier = .possible,
            isBrowserData: Bool = false
        ) {
            self.url = NormalizedPath.url(url)
            self.isSelected = isSelected
            self.size = size
            self.deletionRisk = deletionRisk
            self.evidence = evidence
            self.confidence = confidence
            self.isBrowserData = isBrowserData
        }

        public func hash(into hasher: inout Hasher) { hasher.combine(id) }
        public static func == (lhs: RelatedFile, rhs: RelatedFile) -> Bool {
            lhs.id == rhs.id && lhs.isSelected == rhs.isSelected && lhs.size == rhs.size && lhs.confidence == rhs.confidence
        }
    }

    public struct OrphanCleanupResult: Sendable {
        public let freed: Int64
        public let succeededItems: [OrphanItem]
        public let failedItems: [OrphanItem]
        public let failureReasons: [String]

        public init(
            freed: Int64,
            succeededItems: [OrphanItem],
            failedItems: [OrphanItem],
            failureReasons: [String] = []
        ) {
            self.freed = freed
            self.succeededItems = succeededItems
            self.failedItems = failedItems
            self.failureReasons = failureReasons
        }
    }

    public struct AppInfo: Identifiable, Sendable, Hashable {
        public let id: UUID
        public var url: URL
        public let bundleID: String?
        public let name: String
        public var relatedFiles: [RelatedFile] = []
        public var developerComponents: [RelatedCleanupComponent] = []
        /// Helper / Electron Helper URLs folded into this app (attached after deep scan).
        public var absorbedHelperURLs: [URL] = []
        public var identity: AppIdentity?
        public var scanState: ScanState = .discovered

        public var size: Int64 = 0
        public var version: String = ""
        public var lastUsed: Date? = nil
        public var isIntelOnly: Bool = false
        /// Multiple versions of the same app grouped together.
        public var versions: [AppInfo] = []

        public init(
            id: UUID = UUID(),
            url: URL,
            bundleID: String? = nil,
            name: String,
            relatedFiles: [RelatedFile] = [],
            developerComponents: [RelatedCleanupComponent] = [],
            absorbedHelperURLs: [URL] = [],
            identity: AppIdentity? = nil,
            scanState: ScanState = .discovered,
            size: Int64 = 0,
            version: String = "",
            lastUsed: Date? = nil,
            isIntelOnly: Bool = false,
            versions: [AppInfo] = []
        ) {
            self.id = id
            self.url = url
            self.bundleID = bundleID
            self.name = name
            self.relatedFiles = relatedFiles
            self.developerComponents = developerComponents
            self.absorbedHelperURLs = absorbedHelperURLs
            self.identity = identity
            self.scanState = scanState
            self.size = size
            self.version = version
            self.lastUsed = lastUsed
            self.isIntelOnly = isIntelOnly
            self.versions = versions
        }

        public var isGrouped: Bool {
            versions.count > 1
        }

        /// Removes just this bundle. Without a bundle ID or identity the uninstall cannot quit, forget,
        /// un-dock or offer leftovers of the versions that stay installed.
        var bundleOnlyTarget: AppInfo {
            AppInfo(url: url, name: name, size: size, version: version)
        }

        /// The last version of a group, carrying the group's own selection.
        func sharedDataTarget(for version: AppInfo) -> AppInfo {
            AppInfo(
                url: version.url,
                bundleID: bundleID,
                name: name,
                relatedFiles: relatedFiles.filter { FileManager.default.fileExists(atPath: $0.url.path) },
                developerComponents: developerComponents,
                identity: version.identity ?? identity,
                size: version.size,
                version: version.version
            )
        }

        public func hash(into hasher: inout Hasher) { hasher.combine(id) }
        public static func == (lhs: AppInfo, rhs: AppInfo) -> Bool {
            lhs.id == rhs.id &&
            lhs.relatedFiles == rhs.relatedFiles &&
            lhs.developerComponents == rhs.developerComponents &&
            lhs.absorbedHelperURLs == rhs.absorbedHelperURLs &&
            lhs.scanState == rhs.scanState &&
            lhs.size == rhs.size &&
            lhs.versions == rhs.versions
        }

        public var totalSize: Int64 {
            if !versions.isEmpty {
                return versions.reduce(0) { $0 + $1.totalSize }
            }
            let relatedSize = relatedFiles
                .filter(\.isSelected)
                .reduce(0) { $0 + $1.size }
            let devSize = developerComponents.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
            return size + relatedSize + devSize
        }
    }

    // MARK: - Scan All Applications (Discovery only)

    public func scanAllApplications() async throws -> [AppInfo] {
        // Keep distinct bundle URLs separate even when bundle IDs collide.
        let listable = uniqueApplicationURLs(await appDiscovery.findAll())
            .filter { AppDiscovery.isListableApplication($0) }
        // Progress denominator ≈ final sidebar (helpers indexed but not counted).
        let primaryCount = listable.filter { !HelperAppCollapser.isLikelyHelperURL($0) }.count

        await MainActor.run {
            progress.currentStep = 0
            progress.totalSteps = max(primaryCount, 1)
            progress.message = "uninstaller.progress.discovering".localized
            progress.percentage = 0.0
        }

        let maxConcurrent = max(1, ScanResourcePolicy.current.maxParallelCategories)
        let results: [AppInfo?] = try await BoundedConcurrency.map(
            listable,
            maxConcurrent: maxConcurrent
        ) { url -> AppInfo? in
            do {
                let app = try await self.discoverAndIndex(url)
                let countsTowardProgress = !HelperAppCollapser.isLikelyHelperURL(url)
                await MainActor.run {
                    if countsTowardProgress {
                        self.progress.currentStep += 1
                        self.progress.percentage = Double(self.progress.currentStep)
                            / Double(self.progress.totalSteps)
                    }
                }
                return app
            } catch {
                Logger.uninstaller.warning(
                    "Skip '\(url.lastPathComponent, privacy: .public)': \(error.localizedDescription, privacy: .public)"
                )
                let countsTowardProgress = !HelperAppCollapser.isLikelyHelperURL(url)
                await MainActor.run {
                    if countsTowardProgress {
                        self.progress.currentStep += 1
                        self.progress.percentage = Double(self.progress.currentStep)
                            / Double(self.progress.totalSteps)
                    }
                }
                return nil
            }
        }

        let apps = results.compactMap { $0 }
        let merged = mergeApps(apps)
        let collapsed = HelperAppCollapser.collapse(merged).apps

        await MainActor.run {
            // Align counter with what the UI actually lists.
            progress.totalSteps = max(collapsed.count, 1)
            progress.currentStep = collapsed.count
            progress.message = "uninstaller.progress.complete".localized
            progress.percentage = 1.0
        }

        return collapsed.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    /// Keep one entry per physical app bundle path.
    private func uniqueApplicationURLs(_ urls: [URL]) -> [URL] {
        NormalizedPath.unique(urls).sorted { $0.path.localizedCompare($1.path) == .orderedAscending }
    }

    nonisolated private func discoverAndIndex(_ url: URL) async throws -> AppInfo {
        try safetyManager.validate(url: url, policy: .uninstall)

        let identity = await AppIdentity.resolve(from: url, commandRunner: commandRunner)

        let size = await getDirectorySize(url: url)
        let lastUsed = SpotlightMetadata.lastUsedDate(for: url)

        let isIntelOnly = Self.isIntelOnlyApp(at: url)

        return AppInfo(
            url: NormalizedPath.canonicalize(url),
            bundleID: identity.bundleID,
            name: identity.appName,
            relatedFiles: [],
            developerComponents: [],
            identity: identity,
            scanState: .discovered,
            size: size,
            version: version(from: url),
            lastUsed: lastUsed,
            isIntelOnly: isIntelOnly
        )
    }

    // MARK: - Deep Forensics

    public nonisolated func buildResidualScanIndex() async -> ResidualScanIndex {
        await ResidualScanIndex.build(
            fileSystemContext: fileSystemContext,
            commandRunner: commandRunner
        )
    }

    public nonisolated func deepScan(
        _ app: AppInfo,
        mode: ScanMode = .balanced,
        scanIndex: ResidualScanIndex? = nil
    ) async throws -> AppInfo {
        if !app.versions.isEmpty {
            var scannedVersions: [AppInfo] = []
            for versionApp in app.versions {
                let scanned = try await deepScanSingle(versionApp, mode: mode, scanIndex: scanIndex)
                scannedVersions.append(scanned)
            }
            scannedVersions.sort { preferredApp($0, $1) == $0 }

            let primary = scannedVersions[0]
            let versionStrings = scannedVersions.compactMap { $0.version.isEmpty ? nil : $0.version }
            let versionSummary = versionStrings.isEmpty ? primary.version : versionStrings.joined(separator: ", ")

            var updated = app
            updated.versions = scannedVersions
            updated.url = primary.url
            updated.version = versionSummary
            updated.lastUsed = scannedVersions.compactMap(\.lastUsed).max()
            updated.relatedFiles = aggregateRelatedFiles(from: scannedVersions)
            updated.developerComponents = aggregateDeveloperComponents(from: scannedVersions)
            updated.absorbedHelperURLs = NormalizedPath.unique(scannedVersions.flatMap(\.absorbedHelperURLs))
            updated.isIntelOnly = primary.isIntelOnly
            updated.scanState = .deepScanned
            return updated
        } else {
            return try await deepScanSingle(app, mode: mode, scanIndex: scanIndex)
        }
    }

    nonisolated private func deepScanSingle(
        _ app: AppInfo,
        mode: ScanMode = .balanced,
        scanIndex: ResidualScanIndex? = nil
    ) async throws -> AppInfo {
        let identity: AppIdentity
        if let existing = app.identity {
            identity = existing
        } else {
            identity = await AppIdentity.resolve(from: app.url, commandRunner: commandRunner)
        }

        var updated = app
        updated.identity = identity
        updated.scanState = .scanning(progress: 0.0)

        let graph = EvidenceGraph(identity: identity)

        async let relatedTask: [RelatedFile] = runDeepRelatedFiles(
            identity: identity,
            graph: graph,
            mode: mode,
            scanIndex: scanIndex
        )
        async let developerTask: [RelatedCleanupComponent] = DeveloperComponentsDetector.detect(
            appName: identity.appName,
            bundleID: identity.bundleID
        )

        let (related, developer) = await (relatedTask, developerTask)
        // Developer components are SSOT for IDE tooling paths (gradle/android/sdk, …).
        let developerRoots = developer.map { NormalizedPath.key($0.url) }
        var filteredRelated = related.filter { file in
            !Self.overlapsDeveloperRoot(NormalizedPath.key(file.url), roots: developerRoots)
        }
        filteredRelated = await attachAbsorbedHelpers(
            filteredRelated,
            helperURLs: app.absorbedHelperURLs,
            parentBundlePath: NormalizedPath.key(identity.bundleURL)
        )
        updated.relatedFiles = filteredRelated
        updated.developerComponents = developer
        updated.absorbedHelperURLs = app.absorbedHelperURLs
        updated.scanState = .deepScanned

        return updated
    }

    /// Paths that belong to developer-components SSOT must not also appear as related (or locked Shared).
    static func overlapsDeveloperRoot(_ path: String, roots: [String]) -> Bool {
        let pathKey = NormalizedPath.key(NormalizedPath.url(path))
        return roots.contains { root in
            let rootKey = NormalizedPath.key(NormalizedPath.url(root))
            return pathKey == rootKey || pathKey.hasPrefix(rootKey + "/") || rootKey.hasPrefix(pathKey + "/")
        }
    }

    nonisolated private func attachAbsorbedHelpers(
        _ related: [RelatedFile],
        helperURLs: [URL],
        parentBundlePath: String
    ) async -> [RelatedFile] {
        guard !helperURLs.isEmpty else { return related }
        let fm = FileManager.default
        var existing = Set(related.map { NormalizedPath.key($0.url) })
        var result = related
        for url in helperURLs {
            let standardized = NormalizedPath.canonicalize(url)
            let path = NormalizedPath.key(standardized)
            if path.hasPrefix(parentBundlePath + "/") { continue }
            if safetyManager.isBrowserUserDataPath(path) { continue }
            guard existing.insert(path).inserted else { continue }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: path, isDirectory: &isDir) else { continue }
            let fileSize = await getDirectorySize(url: standardized)
            result.append(RelatedFile(
                url: standardized,
                isSelected: true,
                size: fileSize,
                deletionRisk: .normal,
                evidence: [.bundleIDExact],
                confidence: .guaranteed
            ))
        }
        return dedupAndSort(result.map { ($0, $0.confidence) })
    }

    nonisolated private func runDeepRelatedFiles(
        identity: AppIdentity,
        graph: EvidenceGraph,
        mode: ScanMode = .balanced,
        scanIndex: ResidualScanIndex? = nil
    ) async -> [RelatedFile] {
        let fm = FileManager.default
        let collector = CandidateCollector(
            commandRunner: commandRunner,
            fileSystemContext: fileSystemContext,
            safetyManager: safetyManager,
            scanIndex: scanIndex
        )
        let collection = await collector.collectDetailed(identity: identity, mode: mode)
        let probe = EvidenceProbe(commandRunner: commandRunner, codesignCache: codesignCache, plistCache: plistCache)

        // Record evidence
        let receiptKeys = Set(collection.receiptPaths.map(NormalizedPath.key))
        let catalogKeys = Set(collection.catalogPaths.map(NormalizedPath.key))
        for url in collection.candidates {
            var evidences = await probe.probe(url: url, identity: identity)
            let pathKey = NormalizedPath.key(url)
            if receiptKeys.contains(pathKey) {
                evidences.insert(.packageReceipt)
            }
            if catalogKeys.contains(pathKey) {
                evidences.insert(.knownCatalog)
            }
            await graph.record(evidences, for: url)

            // Attach via ParentLinker
            let links = ParentLinker.link(url: url, identity: identity)
            for (parent, via) in links {
                await graph.attach(url, to: parent, via: via)
            }
        }

        // Propogate from seeds
        await graph.propagateFromSeeds(maxDepth: 5)

        // Assess confidence, boosted by app-specific rule knowledge (Docker, Office, ...)
        let rule = await ruleRegistry.bestRule(for: identity)
        let nodes = await graph.allNodes()
        var related: [(RelatedFile, ConfidenceTier)] = []

        // Safe mode: only veryLikely and guaranteed; balanced: possible and above
        let minimumTier: ConfidenceTier = mode == .safe ? .veryLikely : .possible

        for node in nodes {
            let ruleScore = rule.evidence(for: node.url, identity: identity).reduce(0) { $0 + $1.weight }
            let assessment = ConfidenceEngine.assess(node.evidence, ruleScore: ruleScore, identity: identity)
            guard assessment.tier >= minimumTier else { continue }
            guard (try? safetyManager.validate(url: node.url, policy: .uninstallApp(bundleID: identity.bundleID))) != nil else { continue }
            guard !Self.isProtectedMailPath(node.url.path, homeDirectory: fileSystemContext.homePath) else { continue }
            guard node.url.path != identity.bundleURL.path else { continue }
            guard !identity.bundleURL.path.hasPrefix(node.url.path + "/") else { continue }
            guard !node.url.path.hasPrefix(identity.bundleURL.path + "/") else { continue }

            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: node.url.path, isDirectory: &isDir) else { continue }

            // Browser user data carries logins/sessions/extensions — never preselect or label "safe".
            let isBrowserData = safetyManager.isBrowserUserDataPath(node.url.path)
            let isVMUserData = SafetyManager.isVirtualizationUserDataResidual(
                node.url.path,
                homeVariants: [fileSystemContext.homePath],
                policy: .uninstallApp(bundleID: identity.bundleID)
            ) || (
                VirtualizationAppProfile.matching(bundleID: identity.bundleID, appName: identity.appName)?
                    .isHomeVMDirectory(node.url.path, home: fileSystemContext.homePath) ?? false
            )
            let risk: DeletionRisk = (node.url.path.contains("Preferences") || isBrowserData || isVMUserData)
                ? .normal : .safe

            let isConfig = Self.isApplicationConfigurationPath(node.url.path)
            let isSelectedByDefault = (isConfig || isBrowserData || isVMUserData) ? false : (assessment.tier >= .veryLikely)

            let file = RelatedFile(
                url: node.url,
                // App configuration/settings, browser user data, and external VM data are opt-in only.
                isSelected: isSelectedByDefault,
                size: 0,
                deletionRisk: (isConfig || isVMUserData) ? .normal : risk,
                evidence: assessment.evidence,
                confidence: assessment.tier,
                isBrowserData: isBrowserData
            )
            related.append((file, assessment.tier))
        }

        // Collapse covered descendants before paying directory-size I/O.
        let collapsed = dedupAndSort(related)
        var result: [RelatedFile] = []
        result.reserveCapacity(collapsed.count)
        for file in collapsed {
            let fileSize = await getDirectorySize(url: file.url)
            result.append(RelatedFile(
                url: file.url,
                isSelected: file.isSelected,
                size: fileSize,
                deletionRisk: file.deletionRisk,
                evidence: file.evidence,
                confidence: file.confidence,
                isBrowserData: file.isBrowserData
            ))
        }

        let sharedSet = Set(collection.sharedPaths.map(NormalizedPath.key))
        let informationalSet = Set(collection.informationalPaths.map(NormalizedPath.key))

        // Demote any leftover that matches shared/user_content (belt-and-suspenders).
        // Android Studio developer tooling paths stay selectable even if catalog marks them shared.
        let unlockSharedForAndroidStudio = identity.bundleID.lowercased().contains("android.studio")
            || identity.appName.lowercased().contains("android studio")
        result = result.map { file in
            let path = NormalizedPath.key(file.url)
            if sharedSet.contains(path) {
                if unlockSharedForAndroidStudio, Self.isAndroidStudioDeveloperPath(path) {
                    return RelatedFile(
                        url: file.url,
                        isSelected: true,
                        size: file.size,
                        deletionRisk: .normal,
                        evidence: file.evidence,
                        confidence: max(file.confidence, .guaranteed)
                    )
                }
                return RelatedFile(
                    url: file.url,
                    isSelected: false,
                    size: file.size,
                    deletionRisk: .shared,
                    evidence: file.evidence,
                    confidence: file.confidence,
                    isBrowserData: file.isBrowserData
                )
            }
            if informationalSet.contains(path) {
                return RelatedFile(
                    url: file.url,
                    isSelected: false,
                    size: file.size,
                    deletionRisk: .normal,
                    evidence: file.evidence,
                    confidence: file.confidence,
                    isBrowserData: file.isBrowserData
                )
            }
            if Self.isCLIConfigPath(file.url) {
                return RelatedFile(
                    url: file.url,
                    isSelected: false,
                    size: file.size,
                    deletionRisk: .shared,
                    evidence: file.evidence,
                    confidence: file.confidence,
                    isBrowserData: file.isBrowserData
                )
            }
            return file
        }

        // Shared components (Keystone, MAU, …): optional, never preselected by default
        var existing = Set(result.map { NormalizedPath.key($0.url) })
        for url in collection.sharedPaths {
            let standardized = NormalizedPath.canonicalize(url)
            guard existing.insert(NormalizedPath.key(standardized)).inserted else { continue }
            if unlockSharedForAndroidStudio, Self.isAndroidStudioDeveloperPath(NormalizedPath.key(standardized)) {
                continue // SSOT is developerComponents / unlocked related above
            }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: standardized.path, isDirectory: &isDir) else { continue }
            let fileSize = await getDirectorySize(url: standardized)
            result.append(RelatedFile(
                url: standardized,
                isSelected: false,
                size: fileSize,
                deletionRisk: .shared,
                evidence: [],
                confidence: .guaranteed,
                isBrowserData: safetyManager.isBrowserUserDataPath(standardized.path)
            ))
        }

        // User content roots: shown for review, never preselected.
        for url in collection.informationalPaths {
            let standardized = NormalizedPath.canonicalize(url)
            guard existing.insert(NormalizedPath.key(standardized)).inserted else { continue }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: standardized.path, isDirectory: &isDir) else { continue }
            let fileSize = await getDirectorySize(url: standardized)
            result.append(RelatedFile(
                url: standardized,
                isSelected: false,
                size: fileSize,
                deletionRisk: .normal,
                evidence: [],
                confidence: .guaranteed,
                isBrowserData: safetyManager.isBrowserUserDataPath(standardized.path)
            ))
        }

        // Final path-key dedupe after shared/informational append.
        return dedupAndSort(result.map { ($0, $0.confidence) })
    }

    // MARK: - Batch Deep Scan

    // MARK: - Backward compatibility

    public func scan(appURL: URL) async throws -> AppInfo {
        guard AppDiscovery.isListableApplication(appURL) else {
            throw SafetyError.protectedPath(appURL.path)
        }
        return try await discoverAndIndex(appURL)
    }

    // MARK: - Orphaned App Residuals

    public func scanOrphanedResiduals(progress: (@Sendable (String) -> Void)? = nil) async throws -> [OrphanItem] {
        let scanner = OrphanScanner(
            safetyManager: safetyManager,
            commandRunner: commandRunner,
            fileSystemContext: fileSystemContext,
            codesignCache: codesignCache,
            plistCache: plistCache,
            ruleRegistry: ruleRegistry,
            appDiscovery: appDiscovery
        )
        return try await scanner.scanOrphans(progress: progress)
    }

    public static func isApplicationConfigurationPath(_ path: String) -> Bool {
        let lower = path.lowercased()
        if lower.contains("/preferences/") && (lower.hasSuffix(".plist") || lower.hasSuffix(".json")) {
            return true
        }
        if lower.contains("/.config/") {
            return true
        }
        if lower.contains("/application support/jetbrains/") && (lower.contains("/options") || lower.contains("/config")) {
            return true
        }
        if lower.contains("/application support/code/user") || lower.contains("/application support/cursor/user") {
            return true
        }
        if lower.contains("/application support/") && (lower.hasSuffix("/config") || lower.hasSuffix("/settings.json")) {
            return true
        }
        return false
    }

    private func bootoutLaunchdService(at path: String) async {
        await LaunchdControl.bootout(plistPath: path, runner: commandRunner)
    }

    /// Throws when the app survives the quit request: deleting data under a running app corrupts it.
    private func terminateRunningApp(_ app: AppInfo) async throws {
        guard !AppQuitter.isRunningUnderTests else { return }
        let appBundleURL = app.url.standardizedFileURL
        let bundleID = app.bundleID?.trimmingCharacters(in: .whitespacesAndNewlines)
        let context = fileSystemContext

        let runningApps = await MainActor.run {
            NSWorkspace.shared.runningApplications.filter { running in
                if running.processIdentifier == ProcessInfo.processInfo.processIdentifier { return false }
                if context.enforceAllowedRoots,
                   let runningURL = running.bundleURL,
                   !context.isInsideAllowedRoots(runningURL) {
                    return false
                }
                if let bundleID, !bundleID.isEmpty, running.bundleIdentifier == bundleID {
                    return true
                }
                if let runningURL = running.bundleURL?.standardizedFileURL, runningURL == appBundleURL {
                    return true
                }
                return false
            }
        }

        guard !runningApps.isEmpty else { return }
        Logger.uninstaller.info("Terminating \(runningApps.count) running instance(s) of '\(app.name, privacy: .public)'")

        let handles: [AppQuitter.Handle] = try await MainActor.run {
            let policy = ProcessSafetyPolicy()
            return try runningApps.map { running in
                let process = RunningProcess(application: running)
                guard case .allowed = policy.isKillable(process) else {
                    Logger.uninstaller.warning("Skipped terminate for protected process: \(process.name, privacy: .public)")
                    throw TrashError.applicationRunning(process.name)
                }
                return AppQuitter.Handle(application: running)
            }
        }
        let outcome = await AppQuitter.quit(handles)
        for name in outcome.stillRunning {
            Logger.uninstaller.warning("Still running after quit request: \(name, privacy: .public)")
        }
        if let name = outcome.stillRunning.first {
            throw TrashError.applicationRunning(name)
        }
    }

    @discardableResult
    public func removeOrphanedResiduals(_ items: [OrphanItem], bypassTrash: Bool = false) async throws -> OrphanCleanupResult {
        guard !items.isEmpty else {
            return OrphanCleanupResult(freed: 0, succeededItems: [], failedItems: [])
        }

        // 1. Modern launchctl bootout for user LaunchAgents; collect system LaunchDaemons for the elevated batch.
        var systemBootoutCommands: [String] = []
        for item in items where (try? safetyManager.validate(url: item.url, policy: .uninstall)) != nil {
            if let command = LaunchdControl.systemBootoutCommand(plistPath: item.url.path) {
                systemBootoutCommands.append(command)
            } else {
                await bootoutLaunchdService(at: item.url.path)
            }
        }

        var succeeded: [OrphanItem] = []
        var failed: [OrphanItem] = []
        var failureReasons: [String] = []
        var freed: Int64 = 0

        var existingItems: [OrphanItem] = []
        for item in items {
            if fileManager.fileExists(atPath: item.url.path) {
                existingItems.append(item)
            } else {
                let err = TrashError.itemNotFound(item.url.lastPathComponent)
                failed.append(item)
                failureReasons.append(Self.orphanRemovalFailureReason(for: item, error: err))
            }
        }

        let batchResult: TrashBatchResult
        if existingItems.isEmpty {
            batchResult = TrashBatchResult()
        } else {
            batchResult = try await trashManager.removeBatch(
                urls: existingItems.map(\.url),
                bypassTrash: bypassTrash,
                policy: .uninstall,
                privilegedPrefixCommands: systemBootoutCommands
            )
        }

        for item in existingItems {
            let stdURL = item.url.standardizedFileURL
            if let skipped = batchResult.skippedProtected.first(where: { $0.key.standardizedFileURL == stdURL })?.value {
                failed.append(item)
                failureReasons.append(Self.orphanRemovalFailureReason(for: item, error: skipped))
                continue
            }
            if fileManager.fileExists(atPath: item.url.path) {
                let failure = batchResult.failure(for: item.url)
                failed.append(item)
                failureReasons.append(Self.orphanRemovalFailureReason(for: item, error: failure))
                Logger.uninstaller.warning("Orphan file still exists on disk: \(item.url.path, privacy: .public)")
            } else {
                succeeded.append(item)
                freed += item.sizeBytes
                Logger.uninstaller.debug("Removed orphan: \(item.url.path, privacy: .public)")
            }
        }

        return OrphanCleanupResult(
            freed: freed,
            succeededItems: succeeded,
            failedItems: failed,
            failureReasons: failureReasons
        )
    }

    static func orphanRemovalFailureReason(for item: OrphanItem, error: Error?) -> String {
        let name = item.url.lastPathComponent
        if let safety = error as? SafetyError {
            return "\(name): \(safety.localizedDescription)"
        }
        if let trashError = error as? TrashError {
            if trashError.isPermissionFailure {
                return String(format: "orphaned_cleanup_requires_admin".localized, name)
            }
            return "\(name): \(trashError.localizedDescription)"
        }
        if let error {
            return "\(name): \(error.localizedDescription)"
        }
        if Self.requiresAdministratorPrivileges(item.url) {
            return String(format: "orphaned_cleanup_requires_admin".localized, name)
        }
        return name
    }

    static func requiresAdministratorPrivileges(_ url: URL) -> Bool {
        let path = url.path
        return path.hasPrefix("/Library/")
            || path.hasPrefix("/private/")
            || path.hasPrefix("/var/")
    }

    public struct LeftoverCleanupResult: Sendable {
        public let removed: [LeftoverItem]
        public let failed: [FailedDeletion]
        public var freedBytes: Int64 { removed.reduce(0) { $0 + $1.sizeBytes } }
    }

    public func removeLeftovers(_ items: [LeftoverItem], bypassTrash: Bool = false) async throws -> LeftoverCleanupResult {
        let urls = items.map(\.url)
        let failed: [FailedDeletion]
        do {
            let batch = try await trashManager.removeBatch(urls: urls, bypassTrash: bypassTrash, policy: .uninstall)
            failed = Self.failedDeletions(from: batch, requested: urls, fileManager: fileManager)
        } catch let error as CancellationError {
            throw error
        } catch {
            // Part of the batch may already be gone, for example when the password prompt was cancelled.
            Logger.uninstaller.error("Remove leftovers failed: \(error.localizedDescription, privacy: .public)")
            failed = urls.filter { fileManager.fileExists(atPath: $0.path) }.map {
                FailedDeletion(
                    url: $0,
                    reason: error.localizedDescription,
                    needsPermissionHelp: Self.needsPermissionSettings(error)
                )
            }
        }
        return LeftoverCleanupResult(
            removed: items.filter { !fileManager.fileExists(atPath: $0.url.path) },
            failed: failed
        )
    }

    public struct ResetAppDataResult: Sendable {
        public let removedCount: Int
        public let freedBytes: Int64
        public let failed: [FailedDeletion]
    }

    /// Removes selected related files while leaving the `.app` bundle, Dock tile, and package receipt intact.
    public func resetApplicationData(_ app: AppInfo, bypassTrash: Bool = false) async throws -> ResetAppDataResult {
        try await terminateRunningApp(app)

        let selected = app.relatedFiles.filter(\.isSelected)
        for file in selected where Self.isUserLaunchAgent(file.url) {
            await bootoutLaunchdService(at: file.url.path)
        }

        let urls = selected.map(\.url)
        guard !urls.isEmpty else {
            return ResetAppDataResult(removedCount: 0, freedBytes: 0, failed: [])
        }

        var sizesBefore: [String: Int64] = [:]
        for file in selected {
            sizesBefore[file.url.standardizedFileURL.path] = file.size
        }

        let result = try await trashManager.removeBatch(
            urls: urls,
            bypassTrash: bypassTrash,
            policy: .uninstallApp(bundleID: app.bundleID)
        )
        let failed = Self.failedDeletions(from: result, requested: urls, fileManager: fileManager)
        var freed: Int64 = 0
        var removed = 0
        for url in urls where !fileManager.fileExists(atPath: url.path) {
            removed += 1
            freed += sizesBefore[url.standardizedFileURL.path] ?? 0
        }
        Logger.uninstaller.info("Reset data for '\(app.name, privacy: .public)': removed \(removed) related item(s)")
        return ResetAppDataResult(removedCount: removed, freedBytes: freed, failed: failed)
    }

    static func isUserLaunchAgent(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        return path.contains("/LaunchAgents/") && path.hasSuffix(".plist") && !path.hasPrefix("/Library/LaunchAgents/")
    }

    // MARK: - Uninstall

    @discardableResult
    public func uninstall(
        app: AppInfo,
        bypassTrash: Bool = false,
        emptyTrashImmediately: Bool = false,
        removeFromDock: Bool = true
    ) async throws -> VerificationReport? {
        if !app.versions.isEmpty {
            var combinedLeftovers: [LeftoverItem] = []
            var combinedChecked = 0
            var combinedFailed: [FailedDeletion] = []
            for (index, version) in app.versions.enumerated() {
                // Versions share one set of data. It goes with the last bundle, only when every other
                // bundle is gone, and only with the selection the user saw on the grouped app.
                let removesSharedData = index == app.versions.count - 1 && combinedFailed.isEmpty
                let versionApp = removesSharedData ? app.sharedDataTarget(for: version) : version.bundleOnlyTarget
                do {
                    if let report = try await uninstall(
                        app: versionApp,
                        bypassTrash: bypassTrash,
                        emptyTrashImmediately: emptyTrashImmediately,
                        removeFromDock: removeFromDock
                    ) {
                        combinedLeftovers.append(contentsOf: report.items)
                        combinedChecked += report.checkedCandidateCount
                        combinedFailed.append(contentsOf: report.failedDeletions)
                    }
                } catch {
                    combinedFailed.append(
                        FailedDeletion(
                            url: versionApp.url,
                            reason: error.localizedDescription,
                            needsPermissionHelp: Self.needsPermissionSettings(error)
                        )
                    )
                    Logger.uninstaller.error("Uninstall version failed '\(versionApp.url.path, privacy: .public)': \(error.localizedDescription, privacy: .public)")
                }
            }
            return (combinedLeftovers.isEmpty && combinedFailed.isEmpty)
                ? nil
                : VerificationReport(
                    appName: app.name,
                    bundleID: app.bundleID,
                    items: combinedLeftovers,
                    checkedCandidateCount: combinedChecked,
                    failedDeletions: combinedFailed
                )
        }

        Logger.uninstaller.info("Uninstalling '\(app.name, privacy: .public)' bypassTrash=\(bypassTrash)")

        // 1. Quit running app before bootout & deletion
        try await terminateRunningApp(app)

        let relatedTargets = app.relatedFiles
            .filter(\.isSelected)
            .map(\.url)
        let devTargets = app.developerComponents.filter(\.isSelected).map(\.url)
        let deletionTargets = relatedTargets + devTargets

        var privilegedExtras: [String] = []
        // 2. Bootout helpers and daemons before deletion
        let bootoutPolicy = DeletionPolicy.uninstallApp(bundleID: app.bundleID)
        for file in app.relatedFiles
        where file.isSelected && (try? safetyManager.validate(url: file.url, policy: bootoutPolicy)) != nil {
            if let command = LaunchdControl.systemBootoutCommand(plistPath: file.url.path) {
                privilegedExtras.append(command)
            } else {
                await bootoutLaunchdService(at: file.url.path)
            }
        }

        var trashedURLs: [URL] = []
        var failedDeletions: [FailedDeletion] = []
        let uninstallPolicy = DeletionPolicy.uninstallApp(bundleID: app.bundleID)
        let appExisted = fileManager.fileExists(atPath: app.url.path)

        let hasReceipt = await hasPackageReceipt(bundleID: app.bundleID)
        var pendingPkgForget: [String] = (hasReceipt ? app.bundleID.flatMap { LaunchdControl.pkgutilForgetCommand(bundleID: $0) } : nil)
            .map { [$0] } ?? []

        // 3. Remove the app bundle first so a failed uninstall cannot wipe settings.
        let appResult = try await trashManager.removeBatch(
            urls: [app.url],
            bypassTrash: bypassTrash,
            policy: uninstallPolicy,
            privilegedPrefixCommands: privilegedExtras,
            privilegedSuffixCommands: pendingPkgForget
        )
        if appResult.usedPrivilegedFallback {
            privilegedExtras.removeAll()
            if !fileManager.fileExists(atPath: app.url.path) {
                pendingPkgForget.removeAll()
            }
        }
        trashedURLs.append(contentsOf: appResult.trashed)

        if appExisted, fileManager.fileExists(atPath: app.url.path) {
            let reason = Self.deletionFailure(
                url: app.url,
                result: appResult
            )
            Logger.uninstaller.error("App bundle removal failed '\(app.url.path, privacy: .public)': \(reason.localizedDescription, privacy: .public)")
            throw reason
        }
        if !appExisted, deletionTargets.isEmpty {
            throw TrashError.itemNotFound(app.url.lastPathComponent)
        }

        // 4. Related files: skip protected paths, keep going after individual failures.
        if !deletionTargets.isEmpty {
            let relatedResult = try await trashManager.removeBatch(
                urls: deletionTargets,
                bypassTrash: bypassTrash,
                policy: uninstallPolicy,
                privilegedPrefixCommands: privilegedExtras,
                privilegedSuffixCommands: pendingPkgForget
            )
            if relatedResult.usedPrivilegedFallback {
                privilegedExtras.removeAll()
                pendingPkgForget.removeAll()
            }
            trashedURLs.append(contentsOf: relatedResult.trashed)
            failedDeletions.append(contentsOf: Self.failedDeletions(from: relatedResult, requested: deletionTargets, fileManager: fileManager))
            Logger.uninstaller.info("Removed \(relatedResult.trashed.count) related item(s) for '\(app.name, privacy: .public)'")
        }

        if removeFromDock {
            await DockTileManager.removeFromDock(appURL: app.url, bundleID: app.bundleID, commandRunner: commandRunner)
        }

        await forgetPackageReceipt(
            bundleID: app.bundleID,
            pendingPrivileged: &privilegedExtras,
            pendingPkgForget: &pendingPkgForget
        )

        // Only permanently delete items we just moved into Trash — never empty whole ~/.Trash.
        // Fires for both normal trash path and bypassTrash permission-error fallback.
        if emptyTrashImmediately, !trashedURLs.isEmpty {
            do {
                try await trashManager.requestTrashAccess()
                _ = try await trashManager.permanentlyDelete(urls: trashedURLs)
            } catch {
                Logger.uninstaller.error("permanent delete of trashed items failed: \(error.localizedDescription, privacy: .public)")
            }
        }

        Logger.uninstaller.info("Uninstall complete: '\(app.name, privacy: .public)'")

        // Verification — exclude files the user explicitly left unchecked (e.g. browser profiles).
        let keptURLs = app.relatedFiles.filter { !$0.isSelected }.map(\.url)
            + app.developerComponents.filter { !$0.isSelected }.map(\.url)
        let intentionallyKeptPaths = Set(keptURLs.map { NormalizedPath.lowercaseKey($0.path) })
        if let identity = app.identity {
            // Isolated test roots must not depend on what is installed on the machine running the tests.
            let discovery = fileSystemContext.enforceAllowedRoots ? nil : appDiscovery
            let engine = VerificationEngine(
                commandRunner: commandRunner,
                codesignCache: codesignCache,
                plistCache: plistCache,
                fileSystemContext: fileSystemContext,
                safetyManager: safetyManager,
                installedApps: { await discovery?.findAll() ?? [] }
            )
            let report = await engine
                .verify(identity: identity, excludedPaths: intentionallyKeptPaths)
                .withFailedDeletions(failedDeletions)
            if report.hasLeftovers {
                Logger.uninstaller.warning("\(report.count, privacy: .public) leftover(s) after uninstall of '\(app.name, privacy: .public)'")
            } else {
                Logger.uninstaller.info("0 leftovers — clean uninstall of '\(app.name, privacy: .public)'")
            }
            return report
        }
        return failedDeletions.isEmpty ? nil : VerificationReport(appName: app.name, bundleID: app.bundleID, failedDeletions: failedDeletions)
    }

    // MARK: - Private helpers

    /// NSCocoaErrorDomain 513 = NSFileWriteNoPermissionError (maps to POSIX EPERM/EACCES).
    static func isPermissionError(_ error: Error) -> Bool {
        if let trash = error as? TrashError {
            return trash.isPermissionFailure || trash == .adminCancelled
        }
        if PrivilegedTaskRunner.isCancellation(error) {
            return false
        }
        var current: NSError? = error as NSError
        var depth = 0
        while let nsError = current, depth < 5 {
            if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileWriteNoPermissionError {
                return true
            }
            if nsError.domain == NSPOSIXErrorDomain,
               nsError.code == Int(EPERM) || nsError.code == Int(EACCES) {
                return true
            }
            current = nsError.userInfo[NSUnderlyingErrorKey] as? NSError
            depth += 1
        }
        return false
    }

    static func needsPermissionSettings(_ error: Error) -> Bool {
        if let trash = error as? TrashError {
            return trash.needsPermissionSettings
        }
        return isPermissionError(error)
    }

    static func deletionFailure(url: URL, result: TrashBatchResult) -> Error {
        if let skipped = result.skippedProtected.first(where: { $0.key.standardizedFileURL == url.standardizedFileURL })?.value
            ?? result.skippedProtected.values.first {
            return skipped
        }
        if let failure = result.failure(for: url) ?? result.failures.values.first {
            return failure
        }
        return TrashError.permissionFailureFallback(for: url)
    }

    static func failedDeletions(
        from result: TrashBatchResult,
        requested: [URL],
        fileManager: FileManager
    ) -> [FailedDeletion] {
        var items: [FailedDeletion] = []
        for url in requested {
            if let skipped = result.skippedProtected.first(where: { $0.key.standardizedFileURL == url.standardizedFileURL })?.value {
                items.append(FailedDeletion(url: url, reason: skipped.localizedDescription))
                continue
            }
            guard fileManager.fileExists(atPath: url.path) else { continue }
            let failure = result.failure(for: url) ?? TrashError.permissionFailureFallback(for: url)
            items.append(
                FailedDeletion(
                    url: url,
                    reason: failure.localizedDescription,
                    needsPermissionHelp: failure.needsPermissionSettings
                )
            )
        }
        return items
    }

    private func hasPackageReceipt(bundleID: String?) async -> Bool {
        guard let bundleID, !bundleID.isEmpty else { return false }
        let canTouchReceipts = !AppQuitter.isRunningUnderTests || privilegedRunner != nil
        guard canTouchReceipts else { return false }
        do {
            _ = try await commandRunner.run(command: "/usr/sbin/pkgutil", arguments: ["--pkg-info", bundleID])
            return true
        } catch {
            return false
        }
    }

    private func forgetPackageReceipt(
        bundleID: String?,
        pendingPrivileged: inout [String],
        pendingPkgForget: inout [String]
    ) async {
        var commands = pendingPrivileged
        pendingPrivileged.removeAll()
        let shouldForget = !pendingPkgForget.isEmpty
        pendingPkgForget.removeAll()

        var pkgutilFailed = false
        if shouldForget, let bundleID, !bundleID.isEmpty {
            if commands.isEmpty {
                do {
                    _ = try await commandRunner.run(command: "/usr/sbin/pkgutil", arguments: ["--forget", bundleID])
                    Logger.uninstaller.debug("pkgutil --forget \(bundleID, privacy: .public)")
                } catch {
                    pkgutilFailed = true
                    Logger.uninstaller.warning("pkgutil --forget '\(bundleID, privacy: .public)': \(error.localizedDescription, privacy: .public)")
                }
            } else if let forget = LaunchdControl.pkgutilForgetCommand(bundleID: bundleID) {
                commands.append(forget)
            }
        }

        if pkgutilFailed, let bundleID, let forget = LaunchdControl.pkgutilForgetCommand(bundleID: bundleID) {
            commands.append(forget)
        }

        guard !commands.isEmpty else { return }
        guard let privilegedRunner else {
            Logger.uninstaller.warning("Skipped privileged launchd/pkgutil cleanup (\(commands.count) command(s))")
            return
        }
        do {
            let command = PrivilegedTaskRunner.joinedAdminCommand(prefix: commands, body: "")
            _ = try await privilegedRunner(command)
        } catch {
            Logger.uninstaller.warning("Privileged leftover cleanup failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Mail message storage must never be offered as an app residual.
    /// ~/Library/Mail/Bundles stays allowed — Mail plugins are legitimate residuals.
    static func isProtectedMailPath(_ path: String, homeDirectory: String = NSHomeDirectory()) -> Bool {
        let home = homeDirectory
        let mailRoot = "\(home)/Library/Mail"
        let bundles = "\(home)/Library/Mail/Bundles"
        let mailContainer = "\(home)/Library/Containers/com.apple.mail"

        if path == mailContainer || path.hasPrefix(mailContainer + "/") { return true }
        if path == mailRoot { return true }
        if path.hasPrefix(mailRoot + "/") {
            return !(path == bundles || path.hasPrefix(bundles + "/"))
        }
        return false
    }

    static func isAndroidStudioDeveloperPath(_ path: String) -> Bool {
        let lower = path.lowercased()
        if lower.hasSuffix("/.gradle") || lower.contains("/.gradle/") { return true }
        if lower.hasSuffix("/.android") || lower.contains("/.android/") { return true }
        if lower.contains("/library/android") { return true }
        return false
    }

    nonisolated private func version(from url: URL) -> String {
        Bundle(url: url)?.infoDictionary?["CFBundleShortVersionString"] as? String
            ?? Bundle(url: url)?.infoDictionary?["CFBundleVersion"] as? String
            ?? "version_unknown".localized
    }

    /// Physical size: what deleting the item actually frees. Sparse VM images
    /// (OrbStack data.img.raw) report tens of GB here, not their logical 500 GB.
    nonisolated private func getDirectorySize(url: URL) async -> Int64 {
        FileManager.default.getPhysicalDirectorySize(url: url, excludedPaths: [])
    }

    public static func groupKey(for app: AppInfo) -> String {
        if let bundleID = app.bundleID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !bundleID.isEmpty,
           !bundleID.lowercased().hasPrefix("unknown.") {
            return "bundleid:" + bundleID.lowercased()
        }
        return "name:" + app.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    nonisolated private func aggregateRelatedFiles(from versions: [AppInfo]) -> [RelatedFile] {
        let allRelated = versions.flatMap(\.relatedFiles)
        return dedupAndSort(allRelated.map { ($0, $0.confidence) })
    }

    nonisolated private func aggregateDeveloperComponents(from versions: [AppInfo]) -> [RelatedCleanupComponent] {
        var seen = Set<String>()
        var result: [RelatedCleanupComponent] = []
        for v in versions {
            for comp in v.developerComponents {
                let key = NormalizedPath.key(comp.url)
                if seen.insert(key).inserted {
                    result.append(comp)
                }
            }
        }
        return result
    }

    private func mergeApps(_ apps: [AppInfo]) -> [AppInfo] {
        var urlMap: [String: AppInfo] = [:]
        for app in apps {
            let key = NormalizedPath.key(app.url)
            if let existing = urlMap[key] {
                urlMap[key] = preferredApp(existing, app)
            } else {
                urlMap[key] = app
            }
        }
        let uniquePathApps = Array(urlMap.values)

        var groups: [String: [AppInfo]] = [:]
        for app in uniquePathApps {
            let key = Self.groupKey(for: app)
            groups[key, default: []].append(app)
        }

        var result: [AppInfo] = []
        for (_, groupApps) in groups {
            if groupApps.count == 1 {
                result.append(groupApps[0])
            } else {
                let sortedVersions = groupApps.sorted { preferredApp($0, $1) == $0 }
                let primary = sortedVersions[0]

                let versionStrings = sortedVersions.compactMap { $0.version.isEmpty ? nil : $0.version }
                let versionSummary = versionStrings.isEmpty ? primary.version : versionStrings.joined(separator: ", ")
                let latestLastUsed = sortedVersions.compactMap(\.lastUsed).max()

                let parent = AppInfo(
                    url: primary.url,
                    bundleID: primary.bundleID,
                    name: primary.name,
                    relatedFiles: aggregateRelatedFiles(from: sortedVersions),
                    developerComponents: aggregateDeveloperComponents(from: sortedVersions),
                    absorbedHelperURLs: NormalizedPath.unique(sortedVersions.flatMap(\.absorbedHelperURLs)),
                    identity: primary.identity,
                    scanState: sortedVersions.allSatisfy { $0.scanState == .deepScanned } ? .deepScanned : .discovered,
                    size: sortedVersions.reduce(0) { $0 + $1.size },
                    version: versionSummary,
                    lastUsed: latestLastUsed,
                    isIntelOnly: primary.isIntelOnly,
                    versions: sortedVersions
                )
                result.append(parent)
            }
        }
        return result
    }

    nonisolated private func preferredApp(_ lhs: AppInfo, _ rhs: AppInfo) -> AppInfo {
        let lhsIsStandard = lhs.url.path.hasPrefix("/Applications/")
        let rhsIsStandard = rhs.url.path.hasPrefix("/Applications/")
        if lhsIsStandard != rhsIsStandard {
            return rhsIsStandard ? rhs : lhs
        }

        let versionOrder = lhs.version.compare(rhs.version, options: .numeric)
        if versionOrder != .orderedSame {
            return versionOrder == .orderedAscending ? rhs : lhs
        }
        return lhs.url.path <= rhs.url.path ? lhs : rhs
    }

    nonisolated private func dedupAndSort(_ items: [(file: RelatedFile, tier: ConfidenceTier)]) -> [RelatedFile] {
        let sortedByPath = items.map(\.file).sorted { $0.url.path.count < $1.url.path.count }
        var deduplicated: [String: RelatedFile] = [:]
        for file in sortedByPath {
            let pathKey = NormalizedPath.key(file.url)
            // Collapse into parent only when the parent is at least as confident;
            // a guaranteed child must not disappear inside an unselected possible parent.
            let coveredByParent = deduplicated.values.contains {
                pathKey.hasPrefix(NormalizedPath.key($0.url) + "/") && $0.confidence >= file.confidence
            }
            if coveredByParent { continue }

            if let existing = deduplicated[pathKey] {
                deduplicated[pathKey] = RelatedFile(
                    url: NormalizedPath.canonicalize(file.url),
                    isSelected: (existing.isBrowserData || file.isBrowserData) ? false : (existing.isSelected || file.isSelected),
                    size: max(existing.size, file.size),
                    deletionRisk: existing.deletionRisk == .shared || file.deletionRisk == .shared
                        ? .shared
                        : (existing.deletionRisk == .normal || file.deletionRisk == .normal ? .normal : existing.deletionRisk),
                    evidence: existing.evidence.union(file.evidence),
                    confidence: max(existing.confidence, file.confidence),
                    isBrowserData: existing.isBrowserData || file.isBrowserData
                )
            } else {
                deduplicated[pathKey] = RelatedFile(
                    url: NormalizedPath.canonicalize(file.url),
                    isSelected: file.isBrowserData ? false : file.isSelected,
                    size: file.size,
                    deletionRisk: file.deletionRisk,
                    evidence: file.evidence,
                    confidence: file.confidence,
                    isBrowserData: file.isBrowserData
                )
            }
        }
        return Array(deduplicated.values).sorted { lhs, rhs in
            if lhs.confidence != rhs.confidence { return lhs.confidence > rhs.confidence }
            return NormalizedPath.key(lhs.url) < NormalizedPath.key(rhs.url)
        }
    }

    // MARK: - Architecture & CLI Protection Helpers

    public static func isIntelOnlyApp(at url: URL) -> Bool {
        guard let bundle = Bundle(url: url),
              let archs = bundle.executableArchitectures?.compactMap({ $0.intValue }),
              !archs.isEmpty else {
            return false
        }
        let hasArm = archs.contains { ($0 & 0x00FFFFFF) == 12 }
        let hasIntel = archs.contains { ($0 & 0x00FFFFFF) == 7 }
        return hasIntel && !hasArm
    }

    public static let sharedCLIConfigNames: Set<String> = [
        "cursor", "claude", "opencode", "github-copilot", "gh", "git", "docker", "nvim", "helix", "alacritty", "kitty", "fish", "zsh"
    ]

    public static func isCLIConfigPath(_ url: URL) -> Bool {
        let path = url.path
        let isXDG = path.contains("/.config/") || path.contains("/.cache/") || path.contains("/.local/share/")
            || path.hasSuffix("/.config") || path.hasSuffix("/.cache") || path.hasSuffix("/.local/share")
        guard isXDG else { return false }
        let name = url.lastPathComponent.lowercased()
        return sharedCLIConfigNames.contains(name)
    }

    /// True when any removed path belongs to system-wide daemons, kernel/system extensions,
    /// privileged helpers, or hardware plug-ins that stay resident until reboot.
    public static func requiresRestartForRemovedPaths(_ urls: [URL]) -> Bool {
        let systemComponentPrefixes = [
            "/library/launchdaemons/",
            "/library/systemextensions/",
            "/library/extensions/",
            "/library/privilegedhelpertools/",
            "/library/audio/plug-ins/",
            "/library/coremediaio/plug-ins/",
            "/library/filesystems/",
            "/library/security/securityagentplugins/"
        ]
        return urls.contains { url in
            let normalized = NormalizedPath.lowercaseKey(url.path)
            if systemComponentPrefixes.contains(where: { normalized.hasPrefix($0) }) {
                return true
            }
            let ext = url.pathExtension.lowercased()
            return ext == "kext" || ext == "systemextension"
        }
    }
}
