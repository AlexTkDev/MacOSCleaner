import Foundation

public enum AIProcessMatchKind: Sendable, Equatable {
    case mcpServer
    case cliAgent
    case ideWorker
    case allowlistedDaemon
}

/// Declarative matcher for AI CLI agents, MCP stdio servers, orphaned IDE workers, and allowlisted daemons.
public enum ProcessSignatureRegistry {
    public static let directAgentBinaries: Set<String> = [
        "claude", "codex", "gemini", "opencode", "aider",
        "goose", "goosed", "amp", "junie", "cursor-agent",
        "windsurf", "cline",
    ]

    public static let runtimeWrappers: Set<String> = [
        "node", "bun", "deno", "python", "python3",
        "uv", "uvx", "npx", "sh", "bash", "zsh",
    ]

    public static let mcpArgvPatterns: [String] = [
        "@modelcontextprotocol/",
        "mcp-server-",
        "-mcp-server",
        "/mcp/",
        "fastmcp",
        "mcp-remote",
        "supergateway",
        "mcp-proxy",
        "--mcp",
    ]

    public static let agentArgvPatterns: [String] = [
        "@anthropic-ai/claude-code",
        "@openai/codex",
        "@google/gemini-cli",
        "opencode-ai",
        "aider-chat",
        "codex app-server",
    ]

    public static let ideWorkerBinaries: Set<String> = [
        "language_server_macos_arm",
        "cursor-retrieval",
    ]

    public static let allowlistedDaemons: Set<String> = [
        "ollama",
        "lms",
        "orbstack",
        "docker",
        "containerd",
        "generativeexperiencesd",
        "intelligenceplatformd",
        "modelcatalogd",
    ]

    public static func isRuntimeWrapper(_ executableName: String) -> Bool {
        let lower = executableName.lowercased()
        if runtimeWrappers.contains(lower) { return true }
        return lower.hasPrefix("python3.")
    }

    public static func isCandidateExecutable(_ executableName: String) -> Bool {
        let lower = executableName.lowercased()
        if directAgentBinaries.contains(lower) { return true }
        if ideWorkerBinaries.contains(lower) { return true }
        if allowlistedDaemons.contains(lower) { return true }
        if isRuntimeWrapper(lower) { return true }
        return lower == "rg"
    }

    public static func match(
        executableName: String,
        argv: [String],
        ppid: pid_t
    ) -> (kind: AIProcessMatchKind, displayName: String)? {
        let lower = executableName.lowercased()

        if allowlistedDaemons.contains(lower) {
            return (.allowlistedDaemon, executableName)
        }

        if ideWorkerBinaries.contains(lower) {
            return (.ideWorker, executableName)
        }

        if lower == "rg" {
            if ppid == 1 && argv.contains("--files") {
                return (.ideWorker, "rg --files")
            }
            return nil
        }

        let joinedLower = argv.joined(separator: " ").lowercased()

        if let mcpToken = mcpArgvPatterns.first(where: { joinedLower.contains($0) }) {
            let label = bestLabel(from: argv, fallback: mcpToken, executableName: executableName)
            return (.mcpServer, label)
        }

        if directAgentBinaries.contains(lower) {
            return (.cliAgent, executableName)
        }

        if let agentToken = agentArgvPatterns.first(where: { joinedLower.contains($0) }) {
            let label = bestLabel(from: argv, fallback: agentToken, executableName: executableName)
            return (.cliAgent, label)
        }

        return nil
    }

    private static func bestLabel(from argv: [String], fallback: String, executableName: String) -> String {
        for arg in argv.dropFirst() {
            let lower = arg.lowercased()
            if lower.contains("mcp") || lower.contains("claude-code") || lower.contains("codex")
                || lower.contains("gemini-cli") || lower.contains("opencode") || lower.contains("aider") {
                let last = (arg as NSString).lastPathComponent
                if !last.isEmpty && last != "-" {
                    return "\(last) (via \(executableName))"
                }
            }
        }
        return "\(fallback) (via \(executableName))"
    }
}
