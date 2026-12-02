import Foundation

public actor ProcessCleanupActor {
    private let commandRunner: any CommandRunning
    private let commandCache: CommandCache
    private let shellEnvironment: UserShellEnvironment

    public init(
        commandRunner: any CommandRunning = CommandRunner(),
        commandCache: CommandCache = CommandCache(),
        shellEnvironment: UserShellEnvironment = .shared
    ) {
        self.commandRunner = commandRunner
        self.commandCache = commandCache
        self.shellEnvironment = shellEnvironment
    }

    public func commandExists(_ command: String) async -> Bool {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return await commandCache.resolve(trimmed, runner: commandRunner)
    }

    public func run(
        command: String,
        arguments: [String],
        timeout: Duration = .seconds(30)
    ) async throws -> CommandResult {
        try await commandRunner.run(
            command: command,
            arguments: arguments,
            environment: nil,
            qualityOfService: ScanResourcePolicy.current.qualityOfService,
            timeout: timeout
        )
    }

    /// Runs a CLI tool with the full resolved user shell environment (`PATH`, `HOMEBREW_*`,
    /// `GOCACHE`, `GOPATH`, `npm_config_*`, etc.) and current QoS.
    /// Shell-only functions/aliases (e.g., lazy `nvm`) and fish/nushell run via their shell.
    /// Read-only probes may pass `retryOnTimeout: true` to retry once with double timeout.
    public func runTool(
        _ tool: String,
        arguments: [String],
        timeout: Duration = .seconds(30),
        retryOnTimeout: Bool = false
    ) async throws -> CommandResult {
        do {
            return try await executeToolOnce(tool, arguments: arguments, timeout: timeout)
        } catch CommandRunnerError.timeout where retryOnTimeout && !Task.isCancelled {
            return try await executeToolOnce(tool, arguments: arguments, timeout: timeout * 2)
        } catch CleanupEngineError.timeout where retryOnTimeout && !Task.isCancelled {
            return try await executeToolOnce(tool, arguments: arguments, timeout: timeout * 2)
        }
    }

    private func executeToolOnce(
        _ tool: String,
        arguments: [String],
        timeout: Duration
    ) async throws -> CommandResult {
        let qos = ScanResourcePolicy.current.qualityOfService
        let shell = await shellEnvironment.userShell

        if shell.kind == .fish || shell.kind == .nu {
            let env = await shellEnvironment.resolvedEnvironment()
            return try await runViaShell(
                shell: shell,
                tool: tool,
                arguments: arguments,
                environment: env,
                qualityOfService: qos,
                timeout: timeout
            )
        }

        let (resolution, env) = await shellEnvironment.resolveInvocation(tool)
        if resolution == .shellFunction {
            return try await runViaShell(
                shell: shell,
                tool: tool,
                arguments: arguments,
                environment: env,
                qualityOfService: qos,
                timeout: timeout
            )
        }

        return try await commandRunner.run(
            command: "/usr/bin/env",
            arguments: [tool] + arguments,
            environment: env,
            qualityOfService: qos,
            timeout: timeout
        )
    }

    private func runViaShell(
        shell: UserShell,
        tool: String,
        arguments: [String],
        environment: [String: String],
        qualityOfService: QualityOfService,
        timeout: Duration
    ) async throws -> CommandResult {
        let commandLine: String
        let shellArguments: [String]
        switch shell.kind {
        case .posix:
            commandLine = ([tool] + arguments).map { ShellQuoting.shellQuoted($0) }.joined(separator: " ")
            shellArguments = ["-ilc", commandLine]
        case .fish:
            commandLine = ([tool] + arguments).map { ShellQuoting.fishQuoted($0) }.joined(separator: " ")
            shellArguments = ["-l", "-c", commandLine]
        case .nu:
            guard ShellQuoting.isSafeNuCommandName(tool) else {
                throw CommandRunnerError.invalidExecutable
            }
            let quotedArgs = arguments.map { ShellQuoting.nuQuoted($0) }.joined(separator: " ")
            commandLine = quotedArgs.isEmpty ? tool : "\(tool) \(quotedArgs)"
            shellArguments = ["-l", "-c", commandLine]
        }

        return try await commandRunner.run(
            command: shell.path,
            arguments: shellArguments,
            environment: environment,
            qualityOfService: qualityOfService,
            timeout: timeout
        )
    }
}
