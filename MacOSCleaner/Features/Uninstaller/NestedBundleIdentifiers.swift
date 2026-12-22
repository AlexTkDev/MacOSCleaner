import Foundation

/// Identifiers of everything shipped inside an installed app: login items, XPC services,
/// privileged helpers, launchd jobs. Used only to decide what is still owned.
///
/// Do not merge these into `AppIdentity.embeddedBundleIDs`: that set drives what an uninstall
/// deletes, and nested third-party updaters would drag in data shared with other apps.
enum NestedBundleIdentifiers {
    private static let maxDepth = 3
    private static let bundleExtensions: Set<String> = ["app", "xpc", "appex", "bundle", "systemextension"]
    private static let bundleContainers = [
        "Contents/PlugIns", "Contents/XPCServices", "Contents/Helpers", "Contents/MacOS",
        "Contents/Library/LoginItems", "Contents/Library/SystemExtensions", "Contents/Library/LaunchServices",
    ]
    private static let launchdContainers = ["Contents/Library/LaunchAgents", "Contents/Library/LaunchDaemons"]

    static func collect(in appURL: URL, fileManager: FileManager = .default) -> Set<String> {
        var ids = Set<String>()
        collect(bundle: appURL, depth: 0, fileManager: fileManager, into: &ids)
        return ids
    }

    private static func collect(bundle: URL, depth: Int, fileManager: FileManager, into ids: inout Set<String>) {
        guard depth < maxDepth else { return }
        for container in bundleContainers {
            addBundles(in: bundle.appendingPathComponent(container), depth: depth, fileManager: fileManager, into: &ids)
        }
        // Privileged helpers are bare executables named after their launchd label.
        for item in children(of: bundle.appendingPathComponent("Contents/Library/LaunchServices"), fileManager) {
            insert(item.lastPathComponent, into: &ids)
        }
        for container in launchdContainers {
            for item in children(of: bundle.appendingPathComponent(container), fileManager)
            where item.pathExtension.lowercased() == "plist" {
                insert(plistValue("Label", at: item), into: &ids)
            }
        }
        for framework in children(of: bundle.appendingPathComponent("Contents/Frameworks"), fileManager) {
            if framework.pathExtension.lowercased() == "framework" {
                let current = framework.appendingPathComponent("Versions/Current")
                for relative in ["", "XPCServices", "Helpers", "Resources"] {
                    let directory = relative.isEmpty ? current : current.appendingPathComponent(relative)
                    addBundles(in: directory, depth: depth, fileManager: fileManager, into: &ids)
                }
            }
        }
        addBundles(in: bundle.appendingPathComponent("Contents/Frameworks"), depth: depth, fileManager: fileManager, into: &ids)
    }

    private static func addBundles(in directory: URL, depth: Int, fileManager: FileManager, into ids: inout Set<String>) {
        for item in children(of: directory, fileManager)
        where bundleExtensions.contains(item.pathExtension.lowercased()) {
            insert(plistValue("CFBundleIdentifier", at: item.appendingPathComponent("Contents/Info.plist")), into: &ids)
            collect(bundle: item, depth: depth + 1, fileManager: fileManager, into: &ids)
        }
    }

    private static func children(of directory: URL, _ fileManager: FileManager) -> [URL] {
        (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    }

    private static func insert(_ raw: String?, into ids: inout Set<String>) {
        guard let id = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              id.split(separator: ".").count >= 3 else { return }
        ids.insert(id)
    }

    private static func plistValue(_ key: String, at url: URL) -> String? {
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        return plist[key] as? String
    }
}
