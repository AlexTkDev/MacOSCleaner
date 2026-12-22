import Darwin
import Foundation
import os

/// Safe 3-stage process subtree terminator with PID-reuse protection (`pbi_start_tvsec`).
public actor AIProcessTerminator {
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "input.MacOSCleaner",
        category: "AIProcessTerminator"
    )

    public init() {}

    public func terminate(
        _ nodes: [AIProcessNode],
        allowForceKill: Bool = true,
        logToJournal: Bool = true
    ) async -> AIProcessTerminationResult {
        var targets: [(pid: pid_t, startTimeSec: UInt64, footprintBytes: UInt64)] = []
        var seen = Set<pid_t>()
        for node in nodes {
            for target in node.allSubtreeTargetsBottomUp where seen.insert(target.pid).inserted {
                targets.append(target)
            }
        }

        var terminated = 0
        var failed = 0
        var reclaimed: UInt64 = 0

        for target in targets {
            let outcome = await terminateSingle(
                pid: target.pid,
                expectedStartTimeSec: target.startTimeSec,
                allowForceKill: allowForceKill
            )
            if outcome {
                terminated += 1
                reclaimed &+= target.footprintBytes
            } else {
                failed += 1
            }
        }

        if logToJournal && terminated > 0 {
            let record = OperationRecord(
                id: UUID(),
                itemPath: "AI & MCP Processes (\(terminated))",
                status: failed == 0 ? "success" : "partial",
                bytesFreed: Int64(reclaimed),
                categoryCode: "ai_process_reclaim",
                deletionMode: OperationRecord.DeletionMode.permanent.rawValue,
                skipped: 0,
                failed: failed
            )
            let journal = TransactionJournal()
            try? await journal.log(transaction: CleanupTransaction(operations: [record], scopeName: "total"))
        }

        return AIProcessTerminationResult(
            terminatedCount: terminated,
            failedCount: failed,
            reclaimedBytes: reclaimed
        )
    }

    public func terminateSingle(
        pid: pid_t,
        expectedStartTimeSec: UInt64,
        allowForceKill: Bool = true,
        gracePeriod: Duration = .seconds(3)
    ) async -> Bool {
        guard pid > 1 else { return false }
        guard let currentStart = AIProcessScanner.currentStartTimeSec(for: pid) else {
            return true // Process already exited.
        }
        guard currentStart == expectedStartTimeSec else {
            logger.warning("Skipping PID \(pid): start time mismatch (possible PID reuse)")
            return false
        }

        let termRC = Darwin.kill(pid, SIGTERM)
        if termRC != 0 {
            if errno == ESRCH { return true }
            logger.error("SIGTERM failed for PID \(pid): errno=\(errno)")
            return false
        }

        if await waitForExit(pid: pid, timeout: gracePeriod) {
            return true
        }

        guard allowForceKill else { return false }
        guard let recheckStart = AIProcessScanner.currentStartTimeSec(for: pid) else {
            return true
        }
        guard recheckStart == expectedStartTimeSec else {
            logger.warning("Aborting SIGKILL for PID \(pid): start time mismatch")
            return false
        }

        let killRC = Darwin.kill(pid, SIGKILL)
        if killRC != 0 && errno != ESRCH {
            logger.error("SIGKILL failed for PID \(pid): errno=\(errno)")
            return false
        }
        return await waitForExit(pid: pid, timeout: .milliseconds(500))
    }

    private func waitForExit(pid: pid_t, timeout: Duration) async -> Bool {
        await withCheckedContinuation { continuation in
            let resumed = OSAllocatedUnfairLock(initialState: false)
            let source = DispatchSource.makeProcessSource(
                identifier: pid,
                eventMask: .exit,
                queue: .global(qos: .userInitiated)
            )
            let timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInitiated))

            let finish: @Sendable (Bool) -> Void = { exited in
                let shouldResume = resumed.withLock { done -> Bool in
                    if done { return false }
                    done = true
                    return true
                }
                guard shouldResume else { return }
                timer.cancel()
                source.cancel()
                continuation.resume(returning: exited)
            }

            source.setEventHandler { finish(true) }
            timer.schedule(deadline: .now() + .nanoseconds(Int(timeout.components.seconds * 1_000_000_000 + timeout.components.attoseconds / 1_000_000_000)))
            timer.setEventHandler { finish(false) }

            source.resume()
            timer.resume()

            // Close race where process exited right before event source registration.
            if Darwin.kill(pid, 0) != 0 && errno == ESRCH {
                finish(true)
            }
        }
    }
}
