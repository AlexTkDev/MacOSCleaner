import Foundation

public actor CommandCache {
    private var known: Set<String> = []

    public init() {}

    /// Caches only confirmed tools. A miss is not stored: a later install or a recovered shell probe must be visible.
    public func resolve(_ command: String, runner: any CommandRunning) async -> Bool {
        if known.contains(command) { return true }
        let result = await runner.commandExists(command)
        if result {
            known.insert(command)
        }
        return result
    }
}
