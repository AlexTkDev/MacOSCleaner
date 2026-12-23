import AppKit
import Foundation

/// Asks apps to quit and reports the ones that stayed. Never force-terminates: an app that does not
/// quit in time is usually showing a "save changes?" dialog, and killing it loses the user's work.
@MainActor
public enum AppQuitter {
    public struct Handle: @unchecked Sendable {
        public let name: String
        let terminate: () -> Bool
        let isTerminated: () -> Bool

        public init(
            name: String,
            terminate: @escaping () -> Bool,
            isTerminated: @escaping () -> Bool
        ) {
            self.name = name
            self.terminate = terminate
            self.isTerminated = isTerminated
        }

        public init(application: NSRunningApplication) {
            self.init(
                name: application.localizedName ?? "Unknown",
                terminate: { application.terminate() },
                isTerminated: { application.isTerminated }
            )
        }
    }

    public struct Outcome: Sendable {
        public let stillRunning: [String]
    }

    public static func quit(
        _ apps: [Handle],
        gracefulTimeout: Duration = .seconds(10),
        pollInterval: Duration = .milliseconds(100)
    ) async -> Outcome {
        let targets = apps.filter { !$0.isTerminated() }
        guard !targets.isEmpty else {
            return Outcome(stillRunning: [])
        }

        for app in targets {
            _ = app.terminate()
        }

        _ = await waitUntilTerminated(targets, timeout: gracefulTimeout, pollInterval: pollInterval)
        return Outcome(stillRunning: targets.filter { !$0.isTerminated() }.map(\.name))
    }

    nonisolated public static var isRunningUnderTests: Bool {
        NSClassFromString("XCTestCase") != nil
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil
    }

    /// Regular, non-Apple, policy-allowed apps. Shared by cleanup so the policy filter lives in one place.
    public static func cleanupTargets(policy: ProcessSafetyPolicy = .stored()) -> [Handle] {
        // Unit tests call executeCleanup against an isolated filesystem. Quitting live apps there
        // would kill the developer's session.
        guard !isRunningUnderTests else {
            return []
        }
        return NSWorkspace.shared.runningApplications.compactMap { application in
            guard application.activationPolicy == .regular else { return nil }
            let bundleID = application.bundleIdentifier ?? ""
            guard bundleID != Bundle.main.bundleIdentifier, !bundleID.hasPrefix("com.apple.") else {
                return nil
            }
            let process = RunningProcess(application: application)
            guard case .allowed = policy.isKillable(process) else { return nil }
            return Handle(application: application)
        }
    }

    private static func waitUntilTerminated(
        _ targets: [Handle],
        timeout: Duration,
        pollInterval: Duration
    ) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while ContinuousClock.now < deadline {
            if Task.isCancelled { return false }
            if targets.allSatisfy({ $0.isTerminated() }) { return true }
            do {
                try await Task.sleep(for: pollInterval)
            } catch is CancellationError {
                return false
            } catch {
                return false
            }
        }
        return targets.allSatisfy { $0.isTerminated() }
    }
}

extension RunningProcess {
    @MainActor
    init(application: NSRunningApplication) {
        self.init(
            pid: application.processIdentifier,
            name: application.localizedName ?? "Unknown",
            path: application.bundleURL?.path,
            bundleID: application.bundleIdentifier
        )
    }
}
