import SwiftUI
import Observation

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case russian = "ru"
    case ukrainian = "uk"
    case spanish = "es"
    case german = "de"
    case japanese = "ja"
    case french = "fr"
    case chineseSimplified = "zh-Hans"
    case chineseTraditional = "zh-Hant"
    case italian = "it"
    case portugueseBrazil = "pt-BR"
    case arabic = "ar"
    case korean = "ko"
    case polish = "pl"

    public var id: String { rawValue }

    /// Mirrors the locale's character direction so SwiftUI flips leading/trailing for Arabic.
    public var layoutDirection: LayoutDirection {
        locale.language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    public var displayName: String {
        switch self {
        case .english: return "language.english".localized
        case .russian: return "language.russian".localized
        case .ukrainian: return "language.ukrainian".localized
        case .spanish: return "language.spanish".localized
        case .german: return "language.german".localized
        case .japanese: return "language.japanese".localized
        case .french: return "language.french".localized
        case .chineseSimplified: return "language.chinese_simplified".localized
        case .italian: return "language.italian".localized
        case .portugueseBrazil: return "language.portuguese_brazil".localized
        case .arabic: return "language.arabic".localized
        case .chineseTraditional: return "language.chinese_traditional".localized
        case .korean: return "language.korean".localized
        case .polish: return "language.polish".localized
        }
    }
}

extension View {
    func applyAppLanguage(_ language: AppLanguage) -> some View {
        environment(\.locale, language.locale)
            .environment(\.layoutDirection, language.layoutDirection)
    }
}

public enum AppTheme: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    public var id: String { rawValue }

    public var localizedName: String {
        switch self {
        case .system: return "theme_system".localized
        case .light:  return "theme_light".localized
        case .dark:   return "theme_dark".localized
        }
    }

    public var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

public enum RefreshInterval: String, CaseIterable, Identifiable {
    case manual = "Manual"
    case seconds5 = "5 sec"
    case seconds10 = "10 sec"
    case seconds30 = "30 sec"

    public var id: String { rawValue }

    public var timeInterval: TimeInterval? {
        switch self {
        case .manual: return nil
        case .seconds5: return 5
        case .seconds10: return 10
        case .seconds30: return 30
        }
    }

    public var localizedName: String {
        switch self {
        case .manual: return "refresh_manual".localized
        case .seconds5: return "refresh_5s".localized
        case .seconds10: return "refresh_10s".localized
        case .seconds30: return "refresh_30s".localized
        }
    }
}

public enum LargeFileSizeThreshold: Int64, CaseIterable, Identifiable, Sendable {
    case mb50 = 52_428_800
    case mb100 = 104_857_600
    case mb500 = 524_288_000

    public var id: Int64 { rawValue }

    public var localizedName: String {
        switch self {
        case .mb50: return "cleanup_large_threshold_50".localized
        case .mb100: return "cleanup_large_threshold_100".localized
        case .mb500: return "cleanup_large_threshold_500".localized
        }
    }
}

public enum ScanMode: String, CaseIterable, Identifiable, Sendable {
    case safe
    case balanced

    public var id: String { rawValue }

    public var localizedName: String {
        switch self {
        case .safe: return "scan_mode.safe".localized
        case .balanced: return "scan_mode.balanced".localized
        }
    }

    public var localizedDescription: String {
        switch self {
        case .safe: return "scan_mode.safe.desc".localized
        case .balanced: return "scan_mode.balanced.desc".localized
        }
    }
}

public enum ProcessSortOption: String, CaseIterable, Identifiable {
    case cpu = "CPU"
    case memory = "Memory"
    case name = "Name"
    case threads = "Threads"

    public var id: String { rawValue }

    public var localizedName: String {
        switch self {
        case .cpu: return "sort_cpu".localized
        case .memory: return "sort_memory".localized
        case .name: return "sort_name".localized
        case .threads: return "sort_threads".localized
        }
    }
}

public enum ProjectArtifactsAgeLimit: Int, CaseIterable, Identifiable, Sendable {
    case days30 = 30
    case days60 = 60
    case days90 = 90
    case days180 = 180

    public var id: Int { rawValue }

    public var localizedName: String {
        String(format: "settings_days_count".localized, rawValue)
    }
}

public enum SettingsNavigationTarget: Equatable, Sendable {
    case cleanupScanPerformance
    case cleanupTrash
    case uninstallerScanMode
}

@MainActor
@Observable
public final class AppSettings {
    // MARK: - Storage Keys

    private enum Keys {
        static let language = "settings_language"
        static let theme = "settings_theme"
        static let showNotifications = "settings_showNotifications"
        static let autoScanOnStartup = "settings_autoScanOnStartup"
        static let emptyTrashDuringCleanup = "settings_emptyTrashDuringCleanup"
        static let bypassTrashOnUninstall = "settings_bypassTrashOnUninstall"
        static let showRelatedFiles = "settings_showRelatedFiles"
        static let removeFromDockOnUninstall = "settings_removeFromDockOnUninstall"
        static let automaticallyCheckForUpdates = "settings_automaticallyCheckForUpdates"
        static let processRefreshInterval = "settings_processRefreshInterval"
        static let processSortOption = "settings_processSortOption"
        static let aiProcessIdleThreshold = "settings_aiProcessIdleThreshold"
        static let uninstallerScanMode = "settings_uninstallerScanMode"
        static let projectArtifactsOlderThanDays = "settings_projectArtifactsOlderThanDays"
        static let scanResourceMode = "settings_scanResourceMode"
        static let scanResourceModeAutoAssigned = "settings_scanResourceModeAutoAssigned"
        static let hasShownResourceModeBanner = "settings_hasShownResourceModeBanner"
        static let hasShownStarHint = "starHintShown"
        static let enableAI = "settings_enableAI"
        static let enableSiri = "settings_enableSiri"
        static let enableShortcutsAndAutomator = "settings_enableShortcutsAndAutomator"
        static let enableDeveloperCachesCommand = "settings_cmd_developer_caches"
        static let enableStorageStatusCommand = "settings_cmd_storage_status"
        static let enableCleanCategoryCommand = "settings_cmd_clean_category"
        static let enableScheduledCleanupCommand = "settings_cmd_scheduled_cleanup"
        static let enableEmptyTrashCommand = "settings_cmd_empty_trash"
        static let customSiriCommands = "settings_custom_siri_commands"
        static let isDebugMode = "settings_isDebugMode"
        static let userExcludedPaths = UserScanExclusions.defaultsKey
        static let largeFileSizeThreshold = "settings_largeFileSizeThreshold"
    }

    private let defaults: UserDefaults
    private let policyCenter: ScanResourcePolicyCenter?
    public let hardwareProfile: HardwareProfile

    /// Transient navigation request (not persisted) used to jump directly to a settings section.
    public var pendingSettingsNavigation: SettingsNavigationTarget? = nil

    public var userExcludedPaths: [String] = [] {
        didSet {
            let normalized = UserScanExclusions.normalize(userExcludedPaths)
            if normalized != userExcludedPaths {
                userExcludedPaths = normalized
                return
            }
            UserScanExclusions.replace(normalized, defaults: defaults)
        }
    }

    public func addUserExcludedPath(_ path: String) {
        userExcludedPaths = UserScanExclusions.normalize(userExcludedPaths + [path])
    }

    public func removeUserExcludedPath(_ path: String) {
        let key = UserScanExclusions.normalizeOne(path)
        userExcludedPaths.removeAll { $0 == key }
    }

    public var largeFileSizeThreshold: LargeFileSizeThreshold = .mb100 {
        didSet { defaults.set(largeFileSizeThreshold.rawValue, forKey: Keys.largeFileSizeThreshold) }
    }

    public var recommendedResourceMode: ScanResourceMode {
        ScanResourceMode.recommended(for: hardwareProfile)
    }

    // MARK: - General

    public var language: AppLanguage {
        willSet {
            // Bundle must switch before Observation notifies views that call `.localized`.
            LanguageManager.shared.setLanguage(newValue)
        }
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Keys.language)
        }
    }

    public var theme: AppTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: Keys.theme)
            applyTheme()
        }
    }

    public var showNotifications: Bool {
        didSet {
            UserDefaults.standard.set(showNotifications, forKey: Keys.showNotifications)
            if showNotifications {
                NotificationManager.shared.requestAuthorization()
            }
        }
    }

    public var autoScanOnStartup: Bool {
        didSet { UserDefaults.standard.set(autoScanOnStartup, forKey: Keys.autoScanOnStartup) }
    }

    public var enableAI: Bool {
        didSet { UserDefaults.standard.set(enableAI, forKey: Keys.enableAI) }
    }

    // MARK: - Siri & System Integrations

    public var enableSiri: Bool {
        didSet { UserDefaults.standard.set(enableSiri, forKey: Keys.enableSiri) }
    }

    public var enableShortcutsAndAutomator: Bool {
        didSet { UserDefaults.standard.set(enableShortcutsAndAutomator, forKey: Keys.enableShortcutsAndAutomator) }
    }

    public var enableDeveloperCachesCommand: Bool {
        didSet {
            UserDefaults.standard.set(enableDeveloperCachesCommand, forKey: Keys.enableDeveloperCachesCommand)
            syncCommandState(key: Keys.enableDeveloperCachesCommand, isEnabled: enableDeveloperCachesCommand)
        }
    }

    public var enableStorageStatusCommand: Bool {
        didSet {
            UserDefaults.standard.set(enableStorageStatusCommand, forKey: Keys.enableStorageStatusCommand)
            syncCommandState(key: Keys.enableStorageStatusCommand, isEnabled: enableStorageStatusCommand)
        }
    }

    public var enableCleanCategoryCommand: Bool {
        didSet {
            UserDefaults.standard.set(enableCleanCategoryCommand, forKey: Keys.enableCleanCategoryCommand)
            syncCommandState(key: Keys.enableCleanCategoryCommand, isEnabled: enableCleanCategoryCommand)
        }
    }

    public var enableScheduledCleanupCommand: Bool {
        didSet {
            UserDefaults.standard.set(enableScheduledCleanupCommand, forKey: Keys.enableScheduledCleanupCommand)
            syncCommandState(key: Keys.enableScheduledCleanupCommand, isEnabled: enableScheduledCleanupCommand)
        }
    }

    public var enableEmptyTrashCommand: Bool {
        didSet {
            UserDefaults.standard.set(enableEmptyTrashCommand, forKey: Keys.enableEmptyTrashCommand)
            syncCommandState(key: Keys.enableEmptyTrashCommand, isEnabled: enableEmptyTrashCommand)
        }
    }

    public var customSiriCommands: [CustomSiriCommand] {
        didSet {
            for cmd in customSiriCommands {
                if let key = cmd.settingKey {
                    UserDefaults.standard.set(cmd.isEnabled, forKey: key)
                    switch key {
                    case Keys.enableDeveloperCachesCommand:
                        if enableDeveloperCachesCommand != cmd.isEnabled { enableDeveloperCachesCommand = cmd.isEnabled }
                    case Keys.enableStorageStatusCommand:
                        if enableStorageStatusCommand != cmd.isEnabled { enableStorageStatusCommand = cmd.isEnabled }
                    case Keys.enableCleanCategoryCommand:
                        if enableCleanCategoryCommand != cmd.isEnabled { enableCleanCategoryCommand = cmd.isEnabled }
                    case Keys.enableScheduledCleanupCommand:
                        if enableScheduledCleanupCommand != cmd.isEnabled { enableScheduledCleanupCommand = cmd.isEnabled }
                    case Keys.enableEmptyTrashCommand:
                        if enableEmptyTrashCommand != cmd.isEnabled { enableEmptyTrashCommand = cmd.isEnabled }
                    default:
                        break
                    }
                }
            }
            if let data = try? JSONEncoder().encode(customSiriCommands) {
                UserDefaults.standard.set(data, forKey: Keys.customSiriCommands)
            }
        }
    }

    private func syncCommandState(key: String, isEnabled: Bool) {
        if let idx = customSiriCommands.firstIndex(where: { $0.settingKey == key }) {
            if customSiriCommands[idx].isEnabled != isEnabled {
                customSiriCommands[idx].isEnabled = isEnabled
            }
        }
    }

    // MARK: - Cleanup

    public var emptyTrashDuringCleanup: Bool {
        didSet { UserDefaults.standard.set(emptyTrashDuringCleanup, forKey: Keys.emptyTrashDuringCleanup) }
    }

    public var projectArtifactsOlderThanDays: Int {
        didSet { defaults.set(projectArtifactsOlderThanDays, forKey: Keys.projectArtifactsOlderThanDays) }
    }

    public var scanResourceMode: ScanResourceMode {
        didSet {
            defaults.set(scanResourceMode.rawValue, forKey: Keys.scanResourceMode)
            policyCenter?.setConfiguredMode(scanResourceMode)
        }
    }

    public var scanResourceModeAutoAssigned: Bool {
        didSet { defaults.set(scanResourceModeAutoAssigned, forKey: Keys.scanResourceModeAutoAssigned) }
    }

    public var hasShownResourceModeBanner: Bool {
        didSet { defaults.set(hasShownResourceModeBanner, forKey: Keys.hasShownResourceModeBanner) }
    }

    public var hasShownStarHint: Bool {
        didSet { defaults.set(hasShownStarHint, forKey: Keys.hasShownStarHint) }
    }

    /// Manual mode selection from Settings: clears the auto-assigned flag and suppresses the one-time banner.
    public func selectScanResourceMode(_ mode: ScanResourceMode) {
        scanResourceMode = mode
        scanResourceModeAutoAssigned = false
        hasShownResourceModeBanner = true
    }

    // MARK: - Uninstaller

    public var bypassTrashOnUninstall: Bool {
        didSet { UserDefaults.standard.set(bypassTrashOnUninstall, forKey: Keys.bypassTrashOnUninstall) }
    }

    public var uninstallerScanMode: ScanMode {
        didSet { UserDefaults.standard.set(uninstallerScanMode.rawValue, forKey: Keys.uninstallerScanMode) }
    }

    // MARK: - Advanced

    public var showRelatedFiles: Bool {
        didSet { UserDefaults.standard.set(showRelatedFiles, forKey: Keys.showRelatedFiles) }
    }

    public var removeFromDockOnUninstall: Bool {
        didSet { UserDefaults.standard.set(removeFromDockOnUninstall, forKey: Keys.removeFromDockOnUninstall) }
    }

    public var automaticallyCheckForUpdates: Bool {
        didSet { UserDefaults.standard.set(automaticallyCheckForUpdates, forKey: Keys.automaticallyCheckForUpdates) }
    }

    public var isDebugMode: Bool {
        didSet { UserDefaults.standard.set(isDebugMode, forKey: Keys.isDebugMode) }
    }

    // MARK: - Process Management

    public var processRefreshInterval: RefreshInterval {
        didSet {
            UserDefaults.standard.set(processRefreshInterval.rawValue, forKey: Keys.processRefreshInterval)
        }
    }

    public var processSortOption: ProcessSortOption {
        didSet {
            UserDefaults.standard.set(processSortOption.rawValue, forKey: Keys.processSortOption)
        }
    }

    public var aiProcessIdleThreshold: AIProcessIdleThreshold {
        didSet {
            defaults.set(aiProcessIdleThreshold.rawValue, forKey: Keys.aiProcessIdleThreshold)
        }
    }

    // MARK: - Init

    public init(
        defaults: UserDefaults = .standard,
        hardware: HardwareProfile = .current,
        policyCenter: ScanResourcePolicyCenter? = .shared
    ) {
        self.defaults = defaults
        self.hardwareProfile = hardware
        self.policyCenter = policyCenter

        let lang = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .english
        self.language = lang
        self.theme = AppTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .system
        self.showNotifications = defaults.object(forKey: Keys.showNotifications) as? Bool ?? false
        self.autoScanOnStartup = defaults.bool(forKey: Keys.autoScanOnStartup)
        self.emptyTrashDuringCleanup = defaults.bool(forKey: Keys.emptyTrashDuringCleanup)
        self.projectArtifactsOlderThanDays = defaults.object(forKey: Keys.projectArtifactsOlderThanDays) as? Int ?? 60

        let resolvedResourceMode: ScanResourceMode
        if let storedModeRaw = defaults.string(forKey: Keys.scanResourceMode),
           let storedMode = ScanResourceMode(rawValue: storedModeRaw) {
            resolvedResourceMode = storedMode
            self.scanResourceMode = storedMode
            self.scanResourceModeAutoAssigned = defaults.bool(forKey: Keys.scanResourceModeAutoAssigned)
        } else {
            let recommended = ScanResourceMode.recommended(for: hardware)
            resolvedResourceMode = recommended
            self.scanResourceMode = recommended
            self.scanResourceModeAutoAssigned = true
            defaults.set(recommended.rawValue, forKey: Keys.scanResourceMode)
            defaults.set(true, forKey: Keys.scanResourceModeAutoAssigned)
        }
        self.hasShownResourceModeBanner = defaults.bool(forKey: Keys.hasShownResourceModeBanner)
        self.hasShownStarHint = defaults.bool(forKey: Keys.hasShownStarHint)
        policyCenter?.setConfiguredMode(resolvedResourceMode)

        self.bypassTrashOnUninstall = defaults.bool(forKey: Keys.bypassTrashOnUninstall)
        self.showRelatedFiles = defaults.object(forKey: Keys.showRelatedFiles) as? Bool ?? true
        self.removeFromDockOnUninstall = defaults.object(forKey: Keys.removeFromDockOnUninstall) as? Bool ?? true
        self.automaticallyCheckForUpdates = defaults.object(forKey: Keys.automaticallyCheckForUpdates) as? Bool ?? true
        self.processRefreshInterval = RefreshInterval(rawValue: defaults.string(forKey: Keys.processRefreshInterval) ?? "") ?? .manual
        self.processSortOption = ProcessSortOption(rawValue: defaults.string(forKey: Keys.processSortOption) ?? "") ?? .cpu
        if let rawIdle = defaults.object(forKey: Keys.aiProcessIdleThreshold) as? Int,
           let parsedIdle = AIProcessIdleThreshold(rawValue: rawIdle) {
            self.aiProcessIdleThreshold = parsedIdle
        } else {
            self.aiProcessIdleThreshold = .hours4
        }
        self.uninstallerScanMode = ScanMode(rawValue: defaults.string(forKey: Keys.uninstallerScanMode) ?? "") ?? .balanced
        self.enableAI = defaults.object(forKey: Keys.enableAI) as? Bool ?? false
        self.enableSiri = defaults.object(forKey: Keys.enableSiri) as? Bool ?? true
        self.enableShortcutsAndAutomator = defaults.object(forKey: Keys.enableShortcutsAndAutomator) as? Bool ?? true
        self.enableDeveloperCachesCommand = defaults.object(forKey: Keys.enableDeveloperCachesCommand) as? Bool ?? true
        self.enableStorageStatusCommand = defaults.object(forKey: Keys.enableStorageStatusCommand) as? Bool ?? true
        self.enableCleanCategoryCommand = defaults.object(forKey: Keys.enableCleanCategoryCommand) as? Bool ?? true
        self.enableScheduledCleanupCommand = defaults.object(forKey: Keys.enableScheduledCleanupCommand) as? Bool ?? true
        self.enableEmptyTrashCommand = defaults.object(forKey: Keys.enableEmptyTrashCommand) as? Bool ?? true
        self.isDebugMode = defaults.bool(forKey: Keys.isDebugMode)

        if let data = defaults.data(forKey: Keys.customSiriCommands),
           let decoded = try? JSONDecoder().decode([CustomSiriCommand].self, from: data) {
            var commands = decoded
            let defaultsList = CustomSiriCommand.makeDefaultCommands()
            for i in 0..<commands.count {
                if commands[i].settingKey == nil,
                   let matchingDef = defaultsList.first(where: { $0.categoryRawValue == commands[i].categoryRawValue }) {
                    commands[i].settingKey = matchingDef.settingKey
                }
            }
            for def in defaultsList {
                if !commands.contains(where: { $0.settingKey == def.settingKey || $0.categoryRawValue == def.categoryRawValue }) {
                    commands.append(def)
                }
            }
            self.customSiriCommands = commands
        } else {
            self.customSiriCommands = CustomSiriCommand.makeDefaultCommands()
        }

        LanguageManager.shared.setLanguage(lang)

        if self.showNotifications {
            NotificationManager.shared.requestAuthorization()
        }

        self.userExcludedPaths = UserScanExclusions.normalize(defaults.stringArray(forKey: Keys.userExcludedPaths) ?? [])
        UserScanExclusions.replace(self.userExcludedPaths, defaults: defaults)
        if let stored = defaults.object(forKey: Keys.largeFileSizeThreshold) as? Int64
            ?? (defaults.object(forKey: Keys.largeFileSizeThreshold) as? Int).map(Int64.init),
           let threshold = LargeFileSizeThreshold(rawValue: stored) {
            self.largeFileSizeThreshold = threshold
        }
    }

    // MARK: - Reset

    public func resetAll() {
        let allKeys = [
            Keys.language, Keys.theme, Keys.showNotifications,
            Keys.autoScanOnStartup, Keys.emptyTrashDuringCleanup, Keys.bypassTrashOnUninstall,
            Keys.showRelatedFiles, Keys.removeFromDockOnUninstall, Keys.automaticallyCheckForUpdates,
            Keys.isDebugMode,
            Keys.processRefreshInterval, Keys.processSortOption, Keys.aiProcessIdleThreshold, Keys.uninstallerScanMode,
            Keys.projectArtifactsOlderThanDays,
            Keys.scanResourceMode, Keys.scanResourceModeAutoAssigned, Keys.hasShownResourceModeBanner,
            Keys.hasShownStarHint,
            Keys.enableAI, Keys.enableSiri, Keys.enableShortcutsAndAutomator,
            Keys.enableDeveloperCachesCommand, Keys.enableStorageStatusCommand,
            Keys.enableCleanCategoryCommand, Keys.enableScheduledCleanupCommand,
            Keys.enableEmptyTrashCommand,
            Keys.customSiriCommands,
            Keys.userExcludedPaths,
            Keys.largeFileSizeThreshold,
            "settings_emptyTrashImmediately",
            "settings_startupVendorPrefixes"
        ]
        for key in allKeys {
            defaults.removeObject(forKey: key)
        }

        language = .english
        theme = .system
        showNotifications = false
        autoScanOnStartup = false
        emptyTrashDuringCleanup = false
        projectArtifactsOlderThanDays = 60
        let recommended = ScanResourceMode.recommended(for: hardwareProfile)
        scanResourceMode = recommended
        scanResourceModeAutoAssigned = true
        hasShownResourceModeBanner = false
        hasShownStarHint = false
        bypassTrashOnUninstall = false
        showRelatedFiles = true
        removeFromDockOnUninstall = true
        automaticallyCheckForUpdates = true
        isDebugMode = false
        processRefreshInterval = .manual
        processSortOption = .cpu
        aiProcessIdleThreshold = .hours4
        uninstallerScanMode = .balanced
        enableAI = false
        enableSiri = true
        enableShortcutsAndAutomator = true
        enableDeveloperCachesCommand = true
        enableStorageStatusCommand = true
        enableCleanCategoryCommand = true
        enableScheduledCleanupCommand = true
        enableEmptyTrashCommand = true
        customSiriCommands = CustomSiriCommand.makeDefaultCommands()
        userExcludedPaths = []
        largeFileSizeThreshold = .mb100

        LanguageManager.shared.setLanguage(.english)
    }

    public func resetAllAppData(journal: TransactionJournal) async {
        resetAll()
        try? await journal.clearAll()
        FileManager.clearSizeCache()
    }

    // MARK: - Theme

    public func applyTheme() {
        NSApp.appearance = theme.appearance
    }
}
