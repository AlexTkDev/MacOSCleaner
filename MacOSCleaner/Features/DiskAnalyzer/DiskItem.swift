import Foundation

public enum FileCategory: String, CaseIterable, Sendable {
    case all
    case video
    case audio
    case photo
    case apps
    case docs
    case archives
    
    public var localizedName: String {
        switch self {
        case .all: return "disk_analyzer_category_all".localized
        case .video: return "disk_analyzer_category_video".localized
        case .audio: return "disk_analyzer_category_audio".localized
        case .photo: return "disk_analyzer_category_photo".localized
        case .apps: return "disk_analyzer_category_apps".localized
        case .docs: return "disk_analyzer_category_docs".localized
        case .archives: return "disk_analyzer_category_archives".localized
        }
    }
    
    public static func from(url: URL) -> FileCategory {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "mp4", "mkv", "mov", "avi", "m4v", "webm", "flv":
            return .video
        case "mp3", "wav", "flac", "m4a", "aac", "ogg", "wma":
            return .audio
        case "jpg", "jpeg", "png", "gif", "heic", "heif", "tiff", "bmp", "raw", "svg", "webp":
            return .photo
        case "app", "dmg", "pkg", "ipa":
            return .apps
        case "pdf", "docx", "doc", "txt", "xlsx", "xls", "pptx", "ppt", "pages", "numbers", "key", "rtf", "rtfd", "odt":
            return .docs
        case "zip", "tar", "gz", "rar", "7z", "bz2", "xz":
            return .archives
        default:
            return .all
        }
    }
}

public struct DiskItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public let isPackage: Bool
    public var size: Int64
    public var fileCount: Int
    public var children: [DiskItem]?
    public let fileType: FileCategory
    public let parentURL: URL?
    
    public init(
        id: UUID = UUID(),
        url: URL,
        name: String,
        isDirectory: Bool,
        isPackage: Bool = false,
        size: Int64,
        fileCount: Int = 0,
        children: [DiskItem]? = nil,
        fileType: FileCategory,
        parentURL: URL? = nil
    ) {
        self.id = id
        self.url = url
        self.name = name
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.size = size
        self.fileCount = fileCount
        self.children = children
        self.fileType = fileType
        self.parentURL = parentURL
    }
    
    /// Recursively gathers all leaf files/packages under this item matching an optional category.
    public func allDescendantFiles(matching category: FileCategory? = nil) -> [DiskItem] {
        var results: [DiskItem] = []
        
        func traverse(_ item: DiskItem) {
            if !item.isDirectory || item.isPackage {
                if category == nil || category == .all || item.fileType == category {
                    results.append(item)
                }
            } else if let children = item.children {
                for child in children {
                    traverse(child)
                }
            }
        }
        
        traverse(self)
        return results.sorted { $0.size > $1.size }
    }

    private static func isStrictAncestor(_ ancestorPath: String, of targetPath: String) -> Bool {
        if ancestorPath == "/" {
            return targetPath.hasPrefix("/") && targetPath != "/"
        }
        return targetPath.hasPrefix(ancestorPath + "/")
    }

    /// Recursively removes a descendant node matching `targetURL`, updating size and file count on each ancestor.
    public mutating func removeDescendant(at targetURL: URL) -> (removedSize: Int64, removedFiles: Int)? {
        let targetPath = targetURL.standardizedFileURL.path
        return removeDescendant(atPath: targetPath)
    }

    private mutating func removeDescendant(atPath targetPath: String) -> (removedSize: Int64, removedFiles: Int)? {
        guard children != nil else { return nil }

        if let directIndex = children?.firstIndex(where: { $0.url.standardizedFileURL.path == targetPath }),
           let removed = children?.remove(at: directIndex) {
            let removedSize = removed.size
            let removedFiles = removed.isDirectory ? removed.fileCount : 1
            size = max(0, size - removedSize)
            fileCount = max(0, fileCount - removedFiles)
            return (removedSize, removedFiles)
        }

        guard let childIndex = children?.firstIndex(where: {
            $0.isDirectory && !$0.isPackage && Self.isStrictAncestor($0.url.standardizedFileURL.path, of: targetPath)
        }) else {
            return nil
        }

        guard let result = children?[childIndex].removeDescendant(atPath: targetPath) else {
            return nil
        }

        size = max(0, size - result.removedSize)
        fileCount = max(0, fileCount - result.removedFiles)
        children?.sort { $0.size > $1.size }
        return result
    }

    /// Finds the node matching `targetURL` anywhere in this subtree.
    public func findItem(at targetURL: URL) -> DiskItem? {
        let targetPath = targetURL.standardizedFileURL.path
        return findItem(atPath: targetPath)
    }

    private func findItem(atPath targetPath: String) -> DiskItem? {
        if url.standardizedFileURL.path == targetPath {
            return self
        }
        guard isDirectory && !isPackage, let children else {
            return nil
        }
        if let direct = children.first(where: { $0.url.standardizedFileURL.path == targetPath }) {
            return direct
        }
        if let ancestor = children.first(where: {
            $0.isDirectory && !$0.isPackage && Self.isStrictAncestor($0.url.standardizedFileURL.path, of: targetPath)
        }) {
            return ancestor.findItem(atPath: targetPath)
        }
        return nil
    }
}
