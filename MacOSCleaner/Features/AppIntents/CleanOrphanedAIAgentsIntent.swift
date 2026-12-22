import AppIntents
import Foundation

public struct CleanOrphanedAIAgentsIntent: AppIntent, Sendable {
    public static let title: LocalizedStringResource = "Reclaim Orphaned AI & MCP Memory"
    public static let description = IntentDescription("Finds and terminates orphaned MCP servers, IDE workers, and optionally idle CLI AI agents.")
    public static let openAppWhenRun: Bool = false
    public static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    @Parameter(title: "Include Idle CLI Agents", default: false)
    public var includeIdleAgents: Bool

    @Parameter(title: "Dry Run Mode", default: false)
    public var dryRun: Bool

    public init() {
        self.includeIdleAgents = false
        self.dryRun = false
    }

    public init(includeIdleAgents: Bool = false, dryRun: Bool = false) {
        self.includeIdleAgents = includeIdleAgents
        self.dryRun = dryRun
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let shouldDryRun = dryRun || IntentCleanupRunner.isRunningInTests
        let scanner = AIProcessScanner()
        // Same threshold and protected list as the Processes screen; `never` (0) disables idle agents.
        let storedThreshold = UserDefaults.standard.object(forKey: "settings_aiProcessIdleThreshold") as? Int
        let threshold = storedThreshold.flatMap(AIProcessIdleThreshold.init(rawValue:)) ?? .hours4
        let nodes = await scanner.scan(
            idleThresholdHours: includeIdleAgents ? threshold.rawValue : 0,
            excludedTerms: ProcessSafetyPolicy.stored().whitelist
        )
        let targets = nodes.filter { includeIdleAgents ? $0.health.isActionable : $0.health.isOrphan }

        guard !targets.isEmpty else {
            return .result(dialog: "No orphaned AI or MCP processes found.")
        }

        let estimated = targets.reduce(UInt64(0)) { $0 + $1.subtreeFootprintBytes }
        let formatted = ByteCountFormatter.localizedString(fromByteCount: Int64(estimated), countStyle: .memory)

        if shouldDryRun {
            return .result(dialog: "[Preview] Found \(targets.count) process tree(s) holding \(formatted).")
        }

        let terminator = AIProcessTerminator()
        let result = await terminator.terminate(targets, allowForceKill: !includeIdleAgents, logToJournal: true)
        let reclaimed = ByteCountFormatter.localizedString(fromByteCount: Int64(result.reclaimedBytes), countStyle: .memory)
        return .result(dialog: "Terminated \(result.terminatedCount) orphaned AI/MCP process(es), reclaiming \(reclaimed).")
    }
}
