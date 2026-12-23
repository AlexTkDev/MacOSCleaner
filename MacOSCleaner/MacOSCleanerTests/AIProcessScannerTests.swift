import XCTest
@testable import MacOSCleaner

final class AIProcessScannerTests: XCTestCase {
    func test_signatureRegistry_matchesAgentsMCPWorkersAndAllowlist() {
        let mcp = ProcessSignatureRegistry.match(
            executableName: "node",
            argv: ["node", "/usr/local/bin/npx", "@modelcontextprotocol/server-filesystem"],
            ppid: 1
        )
        XCTAssertEqual(mcp?.kind, .mcpServer)

        let agent = ProcessSignatureRegistry.match(
            executableName: "claude",
            argv: ["claude", "--resume"],
            ppid: 500
        )
        XCTAssertEqual(agent?.kind, .cliAgent)

        let rgOrphan = ProcessSignatureRegistry.match(
            executableName: "rg",
            argv: ["rg", "--files"],
            ppid: 1
        )
        XCTAssertEqual(rgOrphan?.kind, .ideWorker)

        let rgActive = ProcessSignatureRegistry.match(
            executableName: "rg",
            argv: ["rg", "--files"],
            ppid: 1234
        )
        XCTAssertNil(rgActive)

        let ollama = ProcessSignatureRegistry.match(
            executableName: "ollama",
            argv: ["ollama", "serve"],
            ppid: 1
        )
        XCTAssertEqual(ollama?.kind, .allowlistedDaemon)
    }

    func test_readArgvOnly_excludesEnvSecrets() throws {
        let secret = "sk-test-secret-never-leak-12345"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = ["-c", "import time; time.sleep(30)"]
        var env = ProcessInfo.processInfo.environment
        env["ANTHROPIC_API_KEY"] = secret
        process.environment = env
        try process.run()
        defer {
            if process.isRunning { process.terminate() }
        }

        let argv = try XCTUnwrap(AIProcessScanner.readArgvOnly(pid: process.processIdentifier))
        XCTAssertTrue(argv.contains("-c"))
        XCTAssertFalse(argv.joined(separator: " ").contains(secret), "envp secret must never appear in argv")
    }

    func test_terminator_refusesPIDReuseAndTerminatesMatchingProcess() async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = ["-c", "import time; time.sleep(30)"]
        try process.run()
        let pid = process.processIdentifier
        let realStart = try XCTUnwrap(AIProcessScanner.currentStartTimeSec(for: pid))
        defer {
            if process.isRunning { process.terminate() }
        }

        let terminator = AIProcessTerminator()
        let wrongStart = await terminator.terminateSingle(
            pid: pid,
            expectedStartTimeSec: realStart + 999,
            allowForceKill: false,
            gracePeriod: .milliseconds(200)
        )
        XCTAssertFalse(wrongStart)
        XCTAssertTrue(process.isRunning, "Process must stay alive on start-time mismatch")

        let node = AIProcessNode(
            pid: pid,
            ppid: 1,
            pgid: pid,
            startTimeSec: realStart,
            executablePath: "/usr/bin/python3",
            displayName: "test-mcp",
            physicalFootprintBytes: 4096,
            health: .orphanedMCP
        )
        let result = await terminator.terminate([node], allowForceKill: true, logToJournal: false)
        XCTAssertEqual(result.terminatedCount, 1)
        XCTAssertEqual(result.failedCount, 0)
        XCTAssertEqual(result.reclaimedBytes, 4096)
    }
}
