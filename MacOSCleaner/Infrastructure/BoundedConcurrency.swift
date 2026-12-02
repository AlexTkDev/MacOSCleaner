import Foundation

/// Runs asynchronous work over a sequence with an explicit upper bound on concurrent tasks.
public enum BoundedConcurrency {
    public static func map<S: Sequence, Output: Sendable>(
        _ items: S,
        maxConcurrent: Int,
        priority: TaskPriority? = nil,
        operation: @Sendable @escaping (S.Element) async throws -> Output
    ) async throws -> [Output] where S.Element: Sendable {
        let array = Array(items)
        guard !array.isEmpty else { return [] }
        let limit = max(1, maxConcurrent)
        return try await withThrowingTaskGroup(of: Output.self) { group in
            var iterator = array.makeIterator()
            for _ in 0..<min(limit, array.count) {
                guard let next = iterator.next() else { break }
                group.addTask(priority: priority) {
                    try await operation(next)
                }
            }

            var results: [Output] = []
            results.reserveCapacity(array.count)
            while let value = try await group.next() {
                results.append(value)
                try Task.checkCancellation()
                if let next = iterator.next() {
                    group.addTask(priority: priority) {
                        try await operation(next)
                    }
                }
            }
            return results
        }
    }

    public static func forEach<S: Sequence>(
        _ items: S,
        maxConcurrent: Int,
        priority: TaskPriority? = nil,
        operation: @Sendable @escaping (S.Element) async -> Void
    ) async where S.Element: Sendable {
        let array = Array(items)
        guard !array.isEmpty else { return }
        let limit = max(1, maxConcurrent)
        await withTaskGroup(of: Void.self) { group in
            var iterator = array.makeIterator()
            for _ in 0..<min(limit, array.count) {
                guard let next = iterator.next() else { break }
                group.addTask(priority: priority) {
                    await operation(next)
                }
            }

            for await _ in group {
                if Task.isCancelled {
                    group.cancelAll()
                    break
                }
                if let next = iterator.next() {
                    group.addTask(priority: priority) {
                        await operation(next)
                    }
                }
            }
        }
    }
}
