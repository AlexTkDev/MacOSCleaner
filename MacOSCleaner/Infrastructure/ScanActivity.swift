import Foundation

/// Wraps long-running scan and cleanup operations in `ProcessInfo.beginActivity` / `endActivity`
/// so App Nap does not throttle background I/O.
public enum ScanActivity {
    public static func run<T>(
        policy: ScanResourcePolicy,
        reason: String,
        isolation: isolated (any Actor)? = #isolation,
        _ operation: () async throws -> T
    ) async rethrows -> T {
        let token = ProcessInfo.processInfo.beginActivity(
            options: policy.activityOptions,
            reason: reason
        )
        defer {
            ProcessInfo.processInfo.endActivity(token)
        }
        return try await operation()
    }
}
