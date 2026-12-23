import Foundation

enum LaunchdControl {
    static func isSystemDaemonPlist(_ plistPath: String) -> Bool {
        plistPath.hasPrefix("/Library/LaunchDaemons/") && plistPath.hasSuffix(".plist")
    }

    /// `launchctl bootout system/<label>` for a system LaunchDaemon. Nil if the label is unsafe.
    static func systemBootoutCommand(plistPath: String, label explicitLabel: String? = nil) -> String? {
        guard isSystemDaemonPlist(plistPath) else { return nil }
        let label = explicitLabel
            ?? extractLabel(from: plistPath)
            ?? URL(fileURLWithPath: plistPath).deletingPathExtension().lastPathComponent
        guard isSafeLaunchdLabel(label) else { return nil }
        return "/bin/launchctl bootout \(ShellQuoting.shellQuoted("system/\(label)"))"
    }

    static func pkgutilForgetCommand(bundleID: String) -> String? {
        let trimmed = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSafeBundleID(trimmed) else { return nil }
        return "/usr/sbin/pkgutil --forget \(ShellQuoting.shellQuoted(trimmed))"
    }

    /// Unload a user LaunchAgent plist via modern `launchctl bootout` before removal.
    static func bootout(plistPath: String, label explicitLabel: String? = nil, runner: any CommandRunning) async {
        guard plistPath.hasSuffix(".plist"),
              plistPath.contains("LaunchAgents") || plistPath.contains("LaunchDaemons") else {
            return
        }
        // System daemons require root privileges; skip without elevation prompt.
        guard !plistPath.hasPrefix("/Library/LaunchDaemons/"),
              !plistPath.hasPrefix("/System/") else {
            return
        }

        let domain = "gui/\(getuid())"
        let label = explicitLabel
            ?? extractLabel(from: plistPath)
            ?? URL(fileURLWithPath: plistPath).deletingPathExtension().lastPathComponent
        let target = "\(domain)/\(label)"
        let byLabel = try? await runner.run(command: "/bin/launchctl", arguments: ["bootout", target])
        if byLabel?.exitCode != 0 {
            _ = try? await runner.run(command: "/bin/launchctl", arguments: ["bootout", domain, plistPath])
        }
    }

    static func isSafeLaunchdLabel(_ label: String) -> Bool {
        guard !label.isEmpty, label.count <= 256 else { return false }
        return label.unicodeScalars.allSatisfy { scalar in
            CharacterSet.alphanumerics.contains(scalar) || scalar == "." || scalar == "-" || scalar == "_"
        }
    }

    static func isSafeBundleID(_ bundleID: String) -> Bool {
        isSafeLaunchdLabel(bundleID)
    }

    private static func extractLabel(from plistPath: String) -> String? {
        let url = URL(fileURLWithPath: plistPath)
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let label = plist["Label"] as? String,
              !label.isEmpty else {
            return nil
        }
        return label
    }
}
