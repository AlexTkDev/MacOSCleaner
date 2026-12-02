import Foundation

/// Protocol abstracting command execution for testability.
public protocol CommandRunning: Sendable {
    func run(command: String, arguments: [String], timeout: Duration) async throws -> CommandResult
    func run(
        command: String,
        arguments: [String],
        environment: [String: String]?,
        qualityOfService: QualityOfService?,
        timeout: Duration
    ) async throws -> CommandResult
    func commandExists(_ command: String) async -> Bool
}

extension CommandRunning {
    public func run(command: String, arguments: [String]) async throws -> CommandResult {
        try await run(command: command, arguments: arguments, timeout: .seconds(30))
    }

    public func run(
        command: String,
        arguments: [String],
        environment: [String: String]?,
        qualityOfService: QualityOfService?,
        timeout: Duration
    ) async throws -> CommandResult {
        try await run(command: command, arguments: arguments, timeout: timeout)
    }
}

extension CommandRunner: CommandRunning {
    public func commandExists(_ command: String) async -> Bool {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        let path = await UserShellPathStore.shared.resolvePath(using: self)
        if ProcessCleanupActor.executableExists(trimmed, inPath: path) {
            return true
        }

        // Only fish and nushell rely on non-POSIX profile PATH setup that `-ilc` does not evaluate.
        let shellPath = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let shellName = (shellPath as NSString).lastPathComponent
        guard shellName == "fish" || shellName == "nushell" || shellName == "nu" else {
            return false
        }

        let quoted = ShellQuoting.shellQuoted(trimmed)
        if shellName == "fish" {
            let result = try? await run(
                command: shellPath,
                arguments: ["-c", "command -v \(quoted) >/dev/null 2>&1"],
                timeout: .seconds(5)
            )
            return result?.exitCode == 0
        }
        let result = try? await run(
            command: shellPath,
            arguments: ["-c", "which \(quoted) | is-not-empty"],
            timeout: .seconds(5)
        )
        return result?.exitCode == 0
    }
}
