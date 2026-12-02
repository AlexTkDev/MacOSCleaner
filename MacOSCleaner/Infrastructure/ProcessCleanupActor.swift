import Foundation

/// Session-wide cache for the user's resolved shell `PATH` (used by `CommandRunner.commandExists`).
actor UserShellPathStore {
    static let shared = UserShellPathStore()
    private var cachedPath: String?

    func resolvePath(using runner: any CommandRunning) async -> String {
        if let cachedPath {
            return cachedPath
        }
        let resolved = await ProcessCleanupActor.resolveShellPath(
            runner: runner,
            environment: ProcessInfo.processInfo.environment,
            homeDirectory: FileManager.default.homeDirectoryForCurrentUser.path
        )
        cachedPath = resolved
        return resolved
    }
}

public actor ProcessCleanupActor {
    private static let pathStartMarker = "__MC_PATH_START__"
    private static let pathEndMarker = "__MC_PATH_END__"

    private let commandRunner: any CommandRunning
    private let commandCache: CommandCache
    private let environment: [String: String]
    private let homeDirectory: String
    private let useDirectPathLookup: Bool
    private var cachedUserPath: String?

    public init(
        commandRunner: any CommandRunning = CommandRunner(),
        commandCache: CommandCache = CommandCache(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path,
        useDirectPathLookup: Bool? = nil
    ) {
        self.commandRunner = commandRunner
        self.commandCache = commandCache
        self.environment = environment
        self.homeDirectory = homeDirectory
        self.useDirectPathLookup = useDirectPathLookup ?? (commandRunner is CommandRunner)
    }

    private var shellPath: String {
        environment["SHELL"] ?? "/bin/zsh"
    }

    private var shellName: String {
        (shellPath as NSString).lastPathComponent
    }

    private var usesNonPosixShell: Bool {
        shellName == "fish" || shellName == "nushell" || shellName == "nu"
    }

    public func resolvedUserPath() async -> String {
        if let cachedUserPath {
            return cachedUserPath
        }
        let path: String
        if commandRunner is CommandRunner && environment["SHELL"] == ProcessInfo.processInfo.environment["SHELL"] {
            path = await UserShellPathStore.shared.resolvePath(using: commandRunner)
        } else {
            path = await Self.resolveShellPath(
                runner: commandRunner,
                environment: environment,
                homeDirectory: homeDirectory
            )
        }
        cachedUserPath = path
        return path
    }

    public func commandExists(_ command: String) async -> Bool {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        if let cached = await commandCache.cachedValue(for: trimmed) {
            return cached
        }

        if useDirectPathLookup {
            let path = await resolvedUserPath()
            if Self.executableExists(trimmed, inPath: path) {
                await commandCache.store(true, for: trimmed)
                return true
            }
            if !usesNonPosixShell {
                await commandCache.store(false, for: trimmed)
                return false
            }
        }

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

    /// Runs a CLI tool directly via `/usr/bin/env` with the cached user `PATH` and current QoS,
    /// avoiding `bash -> zsh -> source ~/.zshrc` on every invocation. Fish and nushell retain their shell path.
    public func runTool(
        _ tool: String,
        arguments: [String],
        timeout: Duration = .seconds(30)
    ) async throws -> CommandResult {
        let qos = ScanResourcePolicy.current.qualityOfService
        if usesNonPosixShell {
            let joined = ([tool] + arguments).map { ShellQuoting.shellQuoted($0) }.joined(separator: " ")
            return try await commandRunner.run(
                command: "/bin/bash",
                arguments: ["-c", withUserPath(joined)],
                environment: nil,
                qualityOfService: qos,
                timeout: timeout
            )
        }

        let path = await resolvedUserPath()
        var mergedEnv = environment
        mergedEnv["PATH"] = path
        return try await commandRunner.run(
            command: "/usr/bin/env",
            arguments: [tool] + arguments,
            environment: mergedEnv,
            qualityOfService: qos,
            timeout: timeout
        )
    }

    func withUserPath(_ command: String) -> String {
        let home = homeDirectory
        let defaultPathPrefix = "export PATH=\"/opt/homebrew/bin:/usr/local/bin:\(home)/.local/bin:$PATH\""

        switch shellName {
        case "fish":
            return "fish -c 'source \"\(home)/.config/fish/config.fish\" 2>/dev/null; \(command.replacingOccurrences(of: "'", with: "\\'"))' </dev/null"
        case "nushell", "nu":
            return "nu -c 'source \"\(home)/.config/nushell/env.nu\" 2>/dev/null; source \"\(home)/.config/nushell/config.nu\" 2>/dev/null; \(command.replacingOccurrences(of: "'", with: "\\'"))' </dev/null"
        case "bash":
            return """
            \(defaultPathPrefix); \
            if [ -f "\(home)/.bash_profile" ]; then source "\(home)/.bash_profile" 2>/dev/null; \
            elif [ -f "\(home)/.bashrc" ]; then source "\(home)/.bashrc" 2>/dev/null; fi; \
            \(command) </dev/null
            """
        default:
            let escaped = command.replacingOccurrences(of: "'", with: "'\\''")
            return "\(defaultPathPrefix); zsh -c 'if [ -f \"\(home)/.zprofile\" ]; then source \"\(home)/.zprofile\" 2>/dev/null; fi; if [ -f \"\(home)/.zshrc\" ]; then source \"\(home)/.zshrc\" 2>/dev/null; fi; \(escaped)' </dev/null"
        }
    }

    // MARK: - Path Resolution Helpers

    public nonisolated static func executableExists(
        _ command: String,
        inPath pathString: String,
        fileManager: FileManager = .default
    ) -> Bool {
        if command.contains("/") {
            var isDir: ObjCBool = false
            return fileManager.fileExists(atPath: command, isDirectory: &isDir)
                && !isDir.boolValue
                && fileManager.isExecutableFile(atPath: command)
        }

        for dir in pathString.split(separator: ":") {
            let trimmedDir = dir.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedDir.isEmpty else { continue }
            let candidate = trimmedDir.hasSuffix("/")
                ? "\(trimmedDir)\(command)"
                : "\(trimmedDir)/\(command)"
            var isDir: ObjCBool = false
            if fileManager.fileExists(atPath: candidate, isDirectory: &isDir),
               !isDir.boolValue,
               fileManager.isExecutableFile(atPath: candidate) {
                return true
            }
        }
        return false
    }

    static func resolveShellPath(
        runner: any CommandRunning,
        environment: [String: String],
        homeDirectory: String,
        fileManager: FileManager = .default
    ) async -> String {
        let shellPath = environment["SHELL"] ?? "/bin/zsh"
        let shellName = (shellPath as NSString).lastPathComponent
        var collectedEntries: [String] = []

        if shellName != "fish" && shellName != "nushell" && shellName != "nu" {
            let probeScript = "printf '\(pathStartMarker)%s\(pathEndMarker)' \"$PATH\""
            if let result = try? await runner.run(
                command: shellPath,
                arguments: ["-ilc", probeScript],
                environment: nil,
                qualityOfService: ScanResourcePolicy.current.qualityOfService,
                timeout: .seconds(3)
            ), result.exitCode == 0 {
                if let extracted = extractMarkedPath(from: result.stdout) {
                    collectedEntries.append(contentsOf: splitPathEntries(extracted))
                }
            }
        }

        collectedEntries.append(contentsOf: fallbackPathEntries(
            homeDirectory: homeDirectory,
            environmentPath: environment["PATH"],
            fileManager: fileManager
        ))

        return deduplicatePathEntries(collectedEntries).joined(separator: ":")
    }

    static func extractMarkedPath(from output: String) -> String? {
        guard let startRange = output.range(of: pathStartMarker),
              let endRange = output.range(of: pathEndMarker, range: startRange.upperBound..<output.endIndex) else {
            return nil
        }
        let value = String(output[startRange.upperBound..<endRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    static func fallbackPathEntries(
        homeDirectory: String,
        environmentPath: String?,
        fileManager: FileManager = .default
    ) -> [String] {
        var entries: [String] = [
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "/usr/local/sbin",
            "\(homeDirectory)/.local/bin"
        ]

        if let etcPaths = try? String(contentsOfFile: "/etc/paths", encoding: .utf8) {
            entries.append(contentsOf: etcPaths.split(whereSeparator: \.isNewline).map(String.init))
        }

        if let dirFiles = try? fileManager.contentsOfDirectory(atPath: "/etc/paths.d").sorted() {
            for file in dirFiles {
                if let content = try? String(contentsOfFile: "/etc/paths.d/\(file)", encoding: .utf8) {
                    entries.append(contentsOf: content.split(whereSeparator: \.isNewline).map(String.init))
                }
            }
        }

        if let environmentPath {
            entries.append(contentsOf: splitPathEntries(environmentPath))
        }

        entries.append(contentsOf: ["/usr/bin", "/bin", "/usr/sbin", "/sbin"])
        return entries
    }

    private static func splitPathEntries(_ raw: String) -> [String] {
        raw.split(separator: ":").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private static func deduplicatePathEntries(_ entries: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for entry in entries {
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }
}
