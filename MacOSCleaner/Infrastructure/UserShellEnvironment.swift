import Foundation
import OSLog

private extension Logger {
    static let shellEnv = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner",
        category: "UserShellEnvironment"
    )
}

/// Identifies the user's configured login shell and its syntax family.
public struct UserShell: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case posix
        case fish
        case nu
    }

    public let path: String
    public let name: String
    public let kind: Kind

    public init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let raw = environment["SHELL"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedPath = (raw?.isEmpty == false) ? raw! : "/bin/zsh"
        let resolvedName = (resolvedPath as NSString).lastPathComponent.lowercased()
        self.path = resolvedPath
        self.name = resolvedName
        switch resolvedName {
        case "fish":
            self.kind = .fish
        case "nushell", "nu":
            self.kind = .nu
        default:
            self.kind = .posix
        }
    }
}

public enum ShellToolResolution: Sendable, Equatable {
    case executable(String)
    case shellFunction
    case missing
}

/// Resolves and session-caches the user's interactive login shell environment (`PATH`,
/// `HOMEBREW_CACHE`, `GOCACHE`, `GOPATH`, `npm_config_cache`, etc.) and shell functions/aliases.
/// Timeout/error fallbacks are never cached so subsequent calls can retry.
public actor UserShellEnvironment {
    public static let shared = UserShellEnvironment()

    public typealias Probe = @Sendable (
        _ command: String,
        _ arguments: [String],
        _ environment: [String: String]?,
        _ qualityOfService: QualityOfService,
        _ timeout: Duration
    ) async throws -> CommandResult

    static let envStartMarker = "__MC_ENV_START__"
    static let envEndMarker = "__MC_ENV_END__"
    static let fnStartMarker = "__MC_FN_START__"
    static let fnEndMarker = "__MC_FN_END__"
    static let probeTimeout: Duration = .seconds(10)

    public struct Snapshot: Sendable, Equatable {
        public let environment: [String: String]
        public let functions: Set<String>
        public let isFromProbe: Bool
    }

    private let baseEnvironment: [String: String]
    private let homeDirectory: String
    private let shell: UserShell
    private let probe: Probe
    private let fallbackRetryInterval: Duration
    private let clock = ContinuousClock()

    private var cachedSnapshot: Snapshot?
    private var fallbackValidUntil: ContinuousClock.Instant?
    private var inFlightTask: Task<Snapshot, Never>?
    private var cachedToolResolutions: [String: ShellToolResolution] = [:]

    public init(
        baseEnvironment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path,
        fallbackRetryInterval: Duration = .seconds(60),
        probe: Probe? = nil
    ) {
        self.baseEnvironment = baseEnvironment
        self.homeDirectory = homeDirectory
        self.fallbackRetryInterval = fallbackRetryInterval
        self.shell = UserShell(environment: baseEnvironment)
        if let probe {
            self.probe = probe
        } else {
            let runner = CommandRunner()
            self.probe = { command, arguments, environment, qos, timeout in
                try await runner.run(
                    command: command,
                    arguments: arguments,
                    environment: environment,
                    qualityOfService: qos,
                    timeout: timeout
                )
            }
        }
    }

    public var userShell: UserShell { shell }

    public func prewarm() async {
        _ = await resolvedSnapshot()
    }

    public func resolvedEnvironment() async -> [String: String] {
        await resolvedSnapshot().environment
    }

    public func resolvedPath() async -> String {
        (await resolvedEnvironment())["PATH"] ?? ""
    }

    public func resolvedSnapshot() async -> Snapshot {
        if let fresh = freshSnapshot() {
            return fresh
        }

        let task: Task<Snapshot, Never>
        if let existing = inFlightTask {
            task = existing
        } else {
            let created = Task.detached(priority: .userInitiated) { [weak self] in
                guard let self else {
                    return Snapshot(environment: [:], functions: [], isFromProbe: false)
                }
                return await self.performProbe()
            }
            inFlightTask = created
            task = created
        }

        let snapshot = await task.value
        // Only the caller that still owns this probe publishes it. A later probe must not be cleared or overwritten.
        if inFlightTask == task {
            inFlightTask = nil
            store(snapshot)
        }
        return snapshot
    }

    /// Resolves a tool and the shell environment from a single snapshot.
    public func resolveInvocation(_ tool: String) async -> (ShellToolResolution, [String: String]) {
        let trimmed = tool.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshot = await resolvedSnapshot()
        guard !trimmed.isEmpty else { return (.missing, snapshot.environment) }
        let resolution = await resolution(for: trimmed, snapshot: snapshot)
        return (resolution, snapshot.environment)
    }

    public func resolveTool(_ command: String) async -> ShellToolResolution {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .missing }
        if let cached = cachedToolResolutions[trimmed] {
            return cached
        }
        if trimmed.contains("/") {
            return await resolution(for: trimmed, snapshot: Snapshot(environment: [:], functions: [], isFromProbe: false))
        }
        let snapshot = await resolvedSnapshot()
        return await resolution(for: trimmed, snapshot: snapshot)
    }

    private func freshSnapshot() -> Snapshot? {
        guard let cachedSnapshot else { return nil }
        if cachedSnapshot.isFromProbe { return cachedSnapshot }
        if let fallbackValidUntil, clock.now < fallbackValidUntil {
            return cachedSnapshot
        }
        return nil
    }

    private func store(_ snapshot: Snapshot) {
        cachedSnapshot = snapshot
        if snapshot.isFromProbe {
            fallbackValidUntil = nil
        } else {
            fallbackValidUntil = clock.now.advanced(by: fallbackRetryInterval)
        }
    }

    private func resolution(for trimmed: String, snapshot: Snapshot) async -> ShellToolResolution {
        if let cached = cachedToolResolutions[trimmed] {
            return cached
        }

        if trimmed.contains("/") {
            let resolution: ShellToolResolution = Self.isExecutableFile(trimmed) ? .executable(trimmed) : .missing
            cachedToolResolutions[trimmed] = resolution
            return resolution
        }

        let pathString = snapshot.environment["PATH"] ?? ""
        if let execPath = Self.executablePath(for: trimmed, inPath: pathString) {
            let resolution = ShellToolResolution.executable(execPath)
            if snapshot.isFromProbe {
                cachedToolResolutions[trimmed] = resolution
            }
            return resolution
        }

        switch shell.kind {
        case .posix:
            if snapshot.functions.contains(trimmed) {
                let resolution = ShellToolResolution.shellFunction
                if snapshot.isFromProbe {
                    cachedToolResolutions[trimmed] = resolution
                }
                return resolution
            }
            if snapshot.isFromProbe {
                cachedToolResolutions[trimmed] = .missing
            }
            return .missing

        case .fish:
            let quoted = ShellQuoting.fishQuoted(trimmed)
            do {
                let result = try await probe(
                    shell.path,
                    ["-l", "-c", "command -v \(quoted) >/dev/null 2>&1"],
                    nil,
                    .userInitiated,
                    .seconds(5)
                )
                let resolution: ShellToolResolution = result.exitCode == 0 ? .shellFunction : .missing
                cachedToolResolutions[trimmed] = resolution
                return resolution
            } catch {
                Logger.shellEnv.warning("fish tool probe failed for \(trimmed, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return .missing
            }

        case .nu:
            let quoted = ShellQuoting.nuQuoted(trimmed)
            do {
                let result = try await probe(
                    shell.path,
                    ["-l", "-c", "which \(quoted) | is-not-empty"],
                    nil,
                    .userInitiated,
                    .seconds(5)
                )
                let found = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "true"
                let resolution: ShellToolResolution = found ? .shellFunction : .missing
                cachedToolResolutions[trimmed] = resolution
                return resolution
            } catch {
                Logger.shellEnv.warning("nushell tool probe failed for \(trimmed, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return .missing
            }
        }
    }

    public func commandExists(_ command: String) async -> Bool {
        await resolveTool(command) != .missing
    }

    // MARK: - Probe Execution

    private func performProbe() async -> Snapshot {
        let fallbackEnv = makeFallbackEnvironment()
        guard shell.kind == .posix else {
            return Snapshot(environment: fallbackEnv, functions: [], isFromProbe: true)
        }

        let probeScript = """
        printf '\(Self.envStartMarker)'; /usr/bin/env -0; printf '\(Self.envEndMarker)'; \
        printf '\(Self.fnStartMarker)'; \
        if [ -n "${ZSH_VERSION:-}" ]; then typeset +f 2>/dev/null; alias + 2>/dev/null; \
        else declare -F 2>/dev/null | awk '{print $3}'; compgen -A alias 2>/dev/null; fi; \
        printf '\(Self.fnEndMarker)'
        """

        do {
            let result = try await probe(
                shell.path,
                ["-ilc", probeScript],
                nil,
                .userInitiated,
                Self.probeTimeout
            )
            guard result.exitCode == 0,
                  let parsedEnv = Self.extractMarkedEnvironment(from: result.stdout),
                  !parsedEnv.isEmpty else {
                Logger.shellEnv.warning("Shell env probe invalid (exit=\(result.exitCode, privacy: .public)); using fallback until retry interval")
                return Snapshot(environment: fallbackEnv, functions: [], isFromProbe: false)
            }

            let mergedEnv = mergeEnvironment(shellEnv: parsedEnv)
            let functions = Self.extractMarkedFunctions(from: result.stdout)
            return Snapshot(environment: mergedEnv, functions: functions, isFromProbe: true)
        } catch {
            Logger.shellEnv.warning("Shell env probe failed (\(error.localizedDescription, privacy: .public)); using fallback until retry interval")
            return Snapshot(environment: fallbackEnv, functions: [], isFromProbe: false)
        }
    }

    private func makeFallbackEnvironment() -> [String: String] {
        var env = baseEnvironment
        let fallbackEntries = Self.fallbackPathEntries(
            homeDirectory: homeDirectory,
            environmentPath: baseEnvironment["PATH"]
        )
        env["PATH"] = Self.deduplicatePathEntries(fallbackEntries).joined(separator: ":")
        return env
    }

    private func mergeEnvironment(shellEnv: [String: String]) -> [String: String] {
        var merged = baseEnvironment.merging(shellEnv) { _, shellValue in shellValue }
        let shellPathEntries = Self.splitPathEntries(shellEnv["PATH"] ?? "")
        let fallbackEntries = Self.fallbackPathEntries(
            homeDirectory: homeDirectory,
            environmentPath: baseEnvironment["PATH"]
        )
        merged["PATH"] = Self.deduplicatePathEntries(shellPathEntries + fallbackEntries).joined(separator: ":")
        return merged
    }

    // MARK: - Parsing & Path Helpers

    nonisolated static func extractMarkedEnvironment(from output: String) -> [String: String]? {
        guard let startRange = output.range(of: envStartMarker),
              let endRange = output.range(of: envEndMarker, range: startRange.upperBound..<output.endIndex) else {
            return nil
        }
        let payload = output[startRange.upperBound..<endRange.lowerBound]
        var result: [String: String] = [:]
        for entry in payload.split(separator: "\0", omittingEmptySubsequences: true) {
            guard let eqIndex = entry.firstIndex(of: "=") else { continue }
            let key = String(entry[..<eqIndex])
            guard !key.isEmpty else { continue }
            let value = String(entry[entry.index(after: eqIndex)...])
            result[key] = value
        }
        return result.isEmpty ? nil : result
    }

    nonisolated static func extractMarkedFunctions(from output: String) -> Set<String> {
        guard let startRange = output.range(of: fnStartMarker),
              let endRange = output.range(of: fnEndMarker, range: startRange.upperBound..<output.endIndex) else {
            return []
        }
        let payload = output[startRange.upperBound..<endRange.lowerBound]
        var names = Set<String>()
        for line in payload.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            names.insert(trimmed)
        }
        return names
    }

    public nonisolated static func executableExists(
        _ command: String,
        inPath pathString: String,
        fileManager: FileManager = .default
    ) -> Bool {
        executablePath(for: command, inPath: pathString, fileManager: fileManager) != nil
    }

    public nonisolated static func executablePath(
        for command: String,
        inPath pathString: String,
        fileManager: FileManager = .default
    ) -> String? {
        if command.contains("/") {
            return isExecutableFile(command, fileManager: fileManager) ? command : nil
        }

        for dir in pathString.split(separator: ":") {
            let trimmedDir = dir.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedDir.isEmpty else { continue }
            let candidate = trimmedDir.hasSuffix("/")
                ? "\(trimmedDir)\(command)"
                : "\(trimmedDir)/\(command)"
            if isExecutableFile(candidate, fileManager: fileManager) {
                return candidate
            }
        }
        return nil
    }

    nonisolated static func isExecutableFile(_ path: String, fileManager: FileManager = .default) -> Bool {
        var isDir: ObjCBool = false
        return fileManager.fileExists(atPath: path, isDirectory: &isDir)
            && !isDir.boolValue
            && fileManager.isExecutableFile(atPath: path)
    }

    nonisolated static func fallbackPathEntries(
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

    private nonisolated static func splitPathEntries(_ raw: String) -> [String] {
        raw.split(separator: ":").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private nonisolated static func deduplicatePathEntries(_ entries: [String]) -> [String] {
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
