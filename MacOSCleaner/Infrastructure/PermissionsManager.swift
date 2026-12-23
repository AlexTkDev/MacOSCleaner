import Foundation
import AppKit
import os.log

private extension Logger {
    static let permissions = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macoscleaner", category: "PermissionsManager")
}

/// Manages file system permissions and guides users through granting access.
@Observable
public final class PermissionsManager {
    /// Whether the app has Full Disk Access.
    public private(set) var hasFullDiskAccess = false

    /// Per-domain FDA matrix (`.full` only when every present domain is readable).
    public private(set) var accessStatus: FDAAccessStatus = .none

    /// Granted / denied scopes from the last probe, including absent domains omitted.
    public private(set) var grantedScopes: Set<FDAScope> = []
    public private(set) var deniedScopes: Set<FDAScope> = []
    
    /// Whether the guidance panel should be shown.
    public var showGuidance = false
    
    /// Whether the user has dismissed the guidance permanently.
    public private(set) var guidanceDismissed = false

    /// Whether Full Disk Access was ever granted (persisted across launches).
    public private(set) var fdaEverGranted = false

    private let userDefaultsKey = "com.macoscleaner.guidanceDismissed"
    private let fdaGrantedKey = "com.macoscleaner.fdaGranted"
    private let userDefaults: UserDefaults
    private let fdaCheckClosure: @Sendable () -> Bool
    private let statusCheckClosure: @Sendable () -> FDAAccessStatus

    public init(
        userDefaults: UserDefaults = .standard,
        fdaCheck: (@Sendable () -> Bool)? = nil,
        statusCheck: (@Sendable () -> FDAAccessStatus)? = nil
    ) {
        self.userDefaults = userDefaults
        if let statusCheck {
            self.statusCheckClosure = statusCheck
            self.fdaCheckClosure = fdaCheck ?? { statusCheck().isFull }
        } else if let fdaCheck {
            self.fdaCheckClosure = fdaCheck
            self.statusCheckClosure = { fdaCheck() ? .full : .none }
        } else {
            self.statusCheckClosure = { FDAAccessMatrix.evaluate() }
            self.fdaCheckClosure = { FDAAccessMatrix.evaluate().isFull }
        }
        self.guidanceDismissed = userDefaults.bool(forKey: userDefaultsKey)
        self.fdaEverGranted = userDefaults.bool(forKey: fdaGrantedKey)

        applyStatus(statusCheckClosure())
        if hasFullDiskAccess {
            persistFDAState()
        }
    }
    
    /// Target paths guarded by macOS TCC that only succeed when Full Disk Access is granted.
    static func fdaProbeTargets(homeDirectory: String) -> (files: [String], directories: [String]) {
        let files = [
            "/Library/Application Support/com.apple.TCC/TCC.db",
            homeDirectory + "/Library/Safari/CloudTabs.db",
            homeDirectory + "/Library/Safari/Bookmarks.plist",
        ]
        let directories = [
            homeDirectory + "/Library/Suggestions",
            homeDirectory + "/Library/Mail",
            homeDirectory + "/Library/Safari",
        ]
        return (files, directories)
    }

    /// Checks if the application has Full Disk Access. Partial FDA is not treated as granted.
    public static func checkFullDiskAccess(
        homeDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> Bool {
        FDAAccessMatrix.evaluate(homeDirectory: homeDirectory).isFull
    }
    
    /// Refreshes Full Disk Access status.
    public func refresh() {
        let previous = hasFullDiskAccess
        applyStatus(statusCheckClosure())
        if hasFullDiskAccess {
            persistFDAState()
        }
        if hasFullDiskAccess != previous {
            Logger.permissions.info("Full Disk Access status changed: granted=\(self.hasFullDiskAccess, privacy: .public)")
        }

        if hasFullDiskAccess && showGuidance {
            showGuidance = false
        }
    }

    private func applyStatus(_ status: FDAAccessStatus) {
        accessStatus = status
        hasFullDiskAccess = status.isFull
        switch status {
        case .full:
            grantedScopes = Set(FDAScope.allCases)
            deniedScopes = []
        case .partial(let granted, let denied):
            grantedScopes = granted
            deniedScopes = denied
        case .none:
            grantedScopes = []
            deniedScopes = []
        }
    }

    /// Persists the Full Disk Access grant so the app remembers it across launches.
    private func persistFDAState() {
        guard !fdaEverGranted else { return }
        fdaEverGranted = true
        userDefaults.set(true, forKey: fdaGrantedKey)
        Logger.permissions.info("Full Disk Access persisted as granted")
    }
    
    /// Opens the Full Disk Access section in System Settings.
    public func openFullDiskAccessSettings() {
        openPrivacySettings(anchor: "Privacy_AllFiles")
    }

    /// Opens Privacy & Security → App Management (`kTCCServiceSystemPolicyAppBundles`).
    public func openAppManagementSettings() {
        openPrivacySettings(anchor: "Privacy_AppBundles")
    }

    /// Ordered URL candidates for opening Privacy & Security in System Settings.
    /// The legacy security anchor is tried first because it routes deeper to sub-panes
    /// on macOS versions where the modern extension anchor falls back to the root pane.
    static func privacySettingsURLs(anchor: String?) -> [String] {
        var urls: [String] = []
        if let anchor, !anchor.isEmpty {
            urls.append("x-apple.systempreferences:com.apple.preference.security?\(anchor)")
            urls.append("x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)")
        }
        urls.append("x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension")
        urls.append("x-apple.systempreferences:com.apple.preference.security")
        return urls
    }

    /// Opens Privacy & Security in System Settings, optionally targeting a specific TCC anchor.
    public func openPrivacySettings(anchor: String? = nil) {
        guard !AppQuitter.isRunningUnderTests else { return }
        for urlString in Self.privacySettingsURLs(anchor: anchor) {
            if let url = URL(string: urlString), NSWorkspace.shared.open(url) {
                Logger.permissions.info("Opened Privacy settings via: \(urlString, privacy: .public)")
                return
            }
        }
    }

    /// Reveals the running app bundle in Finder so users can drag it into Full Disk Access.
    public func revealCurrentAppInFinder() {
        guard !AppQuitter.isRunningUnderTests else { return }
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }
    
    /// Shows the guidance panel to the user if access has not yet been granted.
    /// Once permission is granted (or remembered), the prompt is one-time and not shown again.
    /// If permission has not been obtained, continues asking on launch until granted.
    public func showGuidanceIfNeeded() {
        let revokedAfterGrant = fdaEverGranted && accessStatus != .full
        if revokedAfterGrant {
            guidanceDismissed = false
            userDefaults.set(false, forKey: userDefaultsKey)
        }
        guard !guidanceDismissed else { return }
        guard accessStatus == .none || revokedAfterGrant else { return }
        showGuidance = true
    }
    
    /// Permanently dismisses the guidance (user preference).
    public func dismissGuidancePermanently() {
        guidanceDismissed = true
        showGuidance = false
        userDefaults.set(true, forKey: userDefaultsKey)
        Logger.permissions.info("Guidance permanently dismissed by user")
    }
    
    /// Temporarily dismisses the guidance (will show again next launch if permission not obtained).
    public func dismissGuidanceTemporarily() {
        showGuidance = false
    }

    /// Re-enables the permission guidance after a permanent dismissal and shows it,
    /// for when the user changes their mind (e.g. from Settings).
    public func requestGuidanceAgain() {
        guidanceDismissed = false
        userDefaults.set(false, forKey: userDefaultsKey)
        fdaEverGranted = false
        userDefaults.set(false, forKey: fdaGrantedKey)
        refresh()
        if !hasFullDiskAccess {
            showGuidance = true
        }
        Logger.permissions.info("Guidance re-enabled by user")
    }
}
