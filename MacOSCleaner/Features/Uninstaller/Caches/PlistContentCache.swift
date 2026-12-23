import Foundation

public actor PlistContentCache {
    private var cache: [String: String] = [:]
    private let maxEntries = 512

    public init() {}

    public func getContent(url: URL) async -> String? {
        let key = url.standardizedFileURL.path
        if let cached = cache[key] { return cached }

        let decoded: String? = autoreleasepool {
            do {
                let data = try Data(contentsOf: url)
                var format = PropertyListSerialization.PropertyListFormat.xml
                let plist = try PropertyListSerialization.propertyList(from: data, format: &format)
                let serialized = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
                return String(data: serialized, encoding: .utf8)
            } catch {
                return nil
            }
        }
        guard let str = decoded else { return nil }
        if cache.count >= maxEntries {
            cache.removeAll(keepingCapacity: true)
        }
        cache[key] = str
        return str
    }

    public struct LaunchdPlistInfo: Sendable {
        public let label: String?
        public let programPaths: [String]
    }

    /// Label + Program / ProgramArguments / BundleProgram paths from a launchd plist.
    public func launchdInfo(url: URL) async -> LaunchdPlistInfo? {
        _ = await getContent(url: url)
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        let label = (plist["Label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        var paths: [String] = []
        if let program = plist["Program"] as? String, !program.isEmpty {
            paths.append(program)
        }
        if let bundleProgram = plist["BundleProgram"] as? String, !bundleProgram.isEmpty {
            paths.append(bundleProgram)
        }
        if let args = plist["ProgramArguments"] as? [String], let first = args.first, !first.isEmpty {
            paths.append(first)
        }
        return LaunchdPlistInfo(
            label: (label?.isEmpty == false) ? label : nil,
            programPaths: paths
        )
    }
}
