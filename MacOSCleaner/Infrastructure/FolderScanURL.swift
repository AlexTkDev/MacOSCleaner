// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import Foundation

enum FolderScanURL {
    nonisolated static func isExistingDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// First existing directory in the dropped list. Files are ignored.
    nonisolated static func firstDirectory(from urls: [URL]) -> URL? {
        for raw in urls {
            let accessed = raw.startAccessingSecurityScopedResource()
            defer {
                if accessed {
                    raw.stopAccessingSecurityScopedResource()
                }
            }
            let url = raw.standardizedFileURL
            if isExistingDirectory(url) {
                return url
            }
        }
        return nil
    }

    /// First dropped directory wins. A file resolves to its parent folder.
    nonisolated static func resolvedScanDirectory(from urls: [URL]) -> URL? {
        for raw in urls {
            let accessed = raw.startAccessingSecurityScopedResource()
            defer {
                if accessed {
                    raw.stopAccessingSecurityScopedResource()
                }
            }
            let url = raw.standardizedFileURL
            if isExistingDirectory(url) {
                return url
            }
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue {
                let parent = url.deletingLastPathComponent()
                if isExistingDirectory(parent) {
                    return parent
                }
            }
        }
        return nil
    }

    nonisolated static func abbreviatedPath(_ url: URL) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        if path == home {
            return path
        }
        if path.hasPrefix(home + "/") {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    nonisolated static var isAppSandboxed: Bool {
        ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }

    nonisolated static func canScanDirectly(_ url: URL) -> Bool {
        guard isExistingDirectory(url) else { return false }
        if !isAppSandboxed { return true }
        return FileManager.default.isReadableFile(atPath: url.path)
    }
}
