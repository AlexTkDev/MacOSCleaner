import Foundation
import os.log

private extension Logger {
    static let privileged = Logger(subsystem: "com.macoscleaner", category: "PrivilegedTaskRunner")
}

/// Runs a privileged shell command. Injected in tests so AppleScript never appears.
public typealias PrivilegedCommandRunning = @Sendable (String) async throws -> String

/// Executes a shell command with administrator privileges via NSAppleScript.
public actor PrivilegedTaskRunner {
    public enum PrivilegedError: Error, Equatable, LocalizedError {
        case appleScriptFailed(String)
        case executionFailed
        case invalidCommand
        case cancelled

        public var errorDescription: String? {
            switch self {
            case .appleScriptFailed(let message):
                return message
            case .executionFailed:
                return "Privileged command failed"
            case .invalidCommand:
                return "Invalid privileged command"
            case .cancelled:
                return "trash_error_admin_cancelled".localized
            }
        }
    }

    public static func isCancellation(_ error: Error) -> Bool {
        if let privileged = error as? PrivilegedError {
            switch privileged {
            case .cancelled:
                return true
            case .appleScriptFailed(let message):
                return isCancellationMessage(message)
            case .executionFailed, .invalidCommand:
                return false
            }
        }
        let nsError = error as NSError
        if nsError.code == -128 { return true }
        return isCancellationMessage(error.localizedDescription)
    }

    private static func isCancellationMessage(_ message: String) -> Bool {
        let lower = message.lowercased()
        return lower.contains("user canceled")
            || lower.contains("user cancelled")
            || lower.contains("(-128)")
            || lower.contains("error -128")
    }

    /// `/bin/mv -- src dst && /usr/sbin/chown -R uid:gid dst` for each pair.
    public static func trashMoveAsAdminCommand(
        moves: [(source: String, destination: String)],
        uid: uid_t = getuid(),
        gid: gid_t = getgid()
    ) throws -> String {
        guard !moves.isEmpty else { throw PrivilegedError.invalidCommand }
        return moves.map { move in
            let source = ShellQuoting.shellQuoted(move.source)
            let destination = ShellQuoting.shellQuoted(move.destination)
            return "/bin/mv -- \(source) \(destination) && /usr/sbin/chown -R \(uid):\(gid) \(destination)"
        }.joined(separator: " && ")
    }

    public static func removeAsAdminCommand(_ urls: [URL]) throws -> String {
        guard !urls.isEmpty else { throw PrivilegedError.invalidCommand }
        return (["/bin/rm", "-rf", "--"] + urls.map { ShellQuoting.shellQuoted($0.path) }).joined(separator: " ")
    }

    /// Prefix commands run even if a later step fails (`launchctl bootout`); body and suffix chain with `&&`.
    public static func joinedAdminCommand(
        prefix: [String] = [],
        body: String,
        suffix: [String] = []
    ) -> String {
        let trimmedPrefix = prefix.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSuffix = suffix.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

        var bodyAndSuffixParts: [String] = []
        if !trimmedBody.isEmpty {
            bodyAndSuffixParts.append(trimmedBody)
        }
        if !trimmedSuffix.isEmpty {
            bodyAndSuffixParts.append(trimmedSuffix.joined(separator: " && "))
        }
        let bodyAndSuffix = bodyAndSuffixParts.joined(separator: " && ")

        var parts: [String] = []
        if !trimmedPrefix.isEmpty {
            parts.append(trimmedPrefix.joined(separator: "; "))
        }
        if !bodyAndSuffix.isEmpty {
            parts.append(bodyAndSuffix)
        }
        return parts.joined(separator: "; ")
    }

    /// Escapes a shell command for the double-quoted string inside `do shell script "..."`.
    /// `$` and backticks stay literal: callers quote paths with `ShellQuoting.shellQuoted`.
    /// Newlines and NUL are rejected so a path cannot be rewritten into a different command.
    public nonisolated static func escapedForAppleScriptString(_ command: String) throws -> String {
        if command.contains("\n") || command.contains("\r") || command.contains("\0") {
            throw PrivilegedError.invalidCommand
        }
        return command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    public nonisolated static func appleScriptSource(command: String, administrator: Bool = true) throws -> String {
        let escaped = try escapedForAppleScriptString(command)
        let privileges = administrator ? " with administrator privileges" : ""
        return "do shell script \"\(escaped)\"\(privileges)"
    }

    public static func runAsAdmin(command: String) async throws -> String {
        try Task.checkCancellation()
        let scriptSource = try appleScriptSource(command: command, administrator: true)
        let runnerTask = Task.detached {
            try Task.checkCancellation()
            guard let appleScript = NSAppleScript(source: scriptSource) else {
                throw PrivilegedError.executionFailed
            }

            try Task.checkCancellation()
            var error: NSDictionary?
            let result = appleScript.executeAndReturnError(&error)

            if let error {
                let errorMessage = error[NSAppleScript.errorMessage] as? String ?? "Unknown AppleScript error"
                Logger.privileged.error("AppleScript privileged execution failed: \(errorMessage, privacy: .public)")
                if isCancellationMessage(errorMessage) || (error[NSAppleScript.errorNumber] as? Int) == -128 {
                    throw PrivilegedError.cancelled
                }
                throw PrivilegedError.appleScriptFailed(errorMessage)
            }

            return result.stringValue ?? ""
        }

        return try await withTaskCancellationHandler {
            try await runnerTask.value
        } onCancel: {
            runnerTask.cancel()
        }
    }

    /// `/bin/rm -rf` as admin. Returns URLs that are still on disk.
    public static func removeAsAdmin(_ urls: [URL]) async throws -> [URL] {
        guard !urls.isEmpty else { return [] }
        let command = try removeAsAdminCommand(urls)
        _ = try await runAsAdmin(command: command)
        return urls.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    public static func liveRunner() -> PrivilegedCommandRunning {
        { command in
            try await PrivilegedTaskRunner.runAsAdmin(command: command)
        }
    }
}
