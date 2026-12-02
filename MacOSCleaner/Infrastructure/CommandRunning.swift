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
        await UserShellEnvironment.shared.commandExists(command)
    }
}
