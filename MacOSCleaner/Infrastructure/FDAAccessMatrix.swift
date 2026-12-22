import Foundation

/// TCC-protected domains probed independently so Partial FDA is not reported as full access.
public enum FDAScope: String, CaseIterable, Sendable, Identifiable {
    case safari
    case mail
    case messages
    case iosBackups
    case appContainers
    case systemTCC

    public var id: String { rawValue }

    public var localizationKey: String {
        "fda_scope_\(rawValue)"
    }

    /// Canonical root used both for probing and as a Partial FDA exclusion preset.
    public func rootPath(homeDirectory: String) -> String {
        switch self {
        case .safari:
            return homeDirectory + "/Library/Safari"
        case .mail:
            return homeDirectory + "/Library/Mail"
        case .messages:
            return homeDirectory + "/Library/Messages"
        case .iosBackups:
            return homeDirectory + "/Library/Application Support/MobileSync/Backup"
        case .appContainers:
            return homeDirectory + "/Library/Containers"
        case .systemTCC:
            return "/Library/Application Support/com.apple.TCC"
        }
    }

    public func probeTargets(homeDirectory: String) -> (files: [String], directories: [String]) {
        switch self {
        case .safari:
            return (
                [
                    homeDirectory + "/Library/Safari/CloudTabs.db",
                    homeDirectory + "/Library/Safari/Bookmarks.plist",
                ],
                [homeDirectory + "/Library/Safari"]
            )
        case .mail:
            return ([], [homeDirectory + "/Library/Mail"])
        case .messages:
            return ([], [homeDirectory + "/Library/Messages"])
        case .iosBackups:
            return ([], [homeDirectory + "/Library/Application Support/MobileSync/Backup"])
        case .appContainers:
            return (
                [],
                [
                    homeDirectory + "/Library/Containers/com.apple.Safari/Data/Library/Safari",
                    homeDirectory + "/Library/Containers/com.apple.mail/Data",
                    homeDirectory + "/Library/Containers/com.apple.Notes/Data",
                ]
            )
        case .systemTCC:
            return (
                ["/Library/Application Support/com.apple.TCC/TCC.db"],
                ["/Library/Application Support/com.apple.TCC"]
            )
        }
    }
}

public enum FDAScopeProbeResult: Sendable, Equatable {
    case absent
    case granted
    case denied
}

public enum FDAAccessStatus: Sendable, Equatable {
    case full
    case partial(granted: Set<FDAScope>, denied: Set<FDAScope>)
    case none

    public var isFull: Bool {
        if case .full = self { return true }
        return false
    }
}

public enum FDAAccessMatrix {
    public static func evaluate(
        homeDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path,
        excludedPaths: [String] = UserScanExclusions.paths(),
        probe: (FDAScope, String) -> FDAScopeProbeResult = liveProbe
    ) -> FDAAccessStatus {
        var granted = Set<FDAScope>()
        var denied = Set<FDAScope>()

        for scope in FDAScope.allCases {
            let root = scope.rootPath(homeDirectory: homeDirectory)
            if UserScanExclusions.isExcluded(root, excludedPaths: excludedPaths) {
                continue
            }
            switch probe(scope, homeDirectory) {
            case .absent:
                continue
            case .granted:
                granted.insert(scope)
            case .denied:
                denied.insert(scope)
            }
        }

        if granted.isEmpty && denied.isEmpty {
            return .none
        }
        if denied.isEmpty {
            return .full
        }
        if granted.isEmpty {
            return .none
        }
        return .partial(granted: granted, denied: denied)
    }

    public static func liveProbe(scope: FDAScope, homeDirectory: String) -> FDAScopeProbeResult {
        let fm = FileManager.default
        let targets = scope.probeTargets(homeDirectory: homeDirectory)
        var sawExisting = false

        for file in targets.files {
            guard fm.fileExists(atPath: file) else { continue }
            sawExisting = true
            if let handle = FileHandle(forReadingAtPath: file) {
                try? handle.close()
                return .granted
            }
        }

        for dir in targets.directories {
            guard fm.fileExists(atPath: dir) else { continue }
            sawExisting = true
            do {
                _ = try fm.contentsOfDirectory(atPath: dir)
                return .granted
            } catch {
                continue
            }
        }

        return sawExisting ? .denied : .absent
    }
}
