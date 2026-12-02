import Foundation

public actor CommandCache {
    private var known: Set<String> = []
    private var checked: Set<String> = []

    public init() {}

    public func cachedValue(for command: String) -> Bool? {
        if known.contains(command) { return true }
        if checked.contains(command) { return false }
        return nil
    }

    public func store(_ exists: Bool, for command: String) {
        if exists {
            known.insert(command)
        } else {
            known.remove(command)
        }
        checked.insert(command)
    }

    public func resolve(_ command: String, runner: any CommandRunning) async -> Bool {
        if known.contains(command) { return true }
        if checked.contains(command) { return false }
        let result = await runner.commandExists(command)
        store(result, for: command)
        return result
    }
}
