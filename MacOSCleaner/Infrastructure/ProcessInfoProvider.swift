import Foundation
import os

public actor ProcessInfoProvider {
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "input.MacOSCleaner",
        category: "ProcessInfoProvider"
    )

    public init() {}

    public func listAllProcesses() async throws -> [RunningProcess] {
        let pids = try listPIDs()
        // CPU load is a rate, so it needs two readings.
        let firstTicks = Dictionary(pids.compactMap { pid in cpuTicks(for: pid).map { (pid, $0) } }, uniquingKeysWith: { $1 })
        let start = DispatchTime.now().uptimeNanoseconds
        try await Task.sleep(for: .milliseconds(200))
        let elapsed = max(1, Double(DispatchTime.now().uptimeNanoseconds - start))
        let cpuByPID = firstTicks.reduce(into: [pid_t: Double]()) { result, entry in
            guard let ticks = cpuTicks(for: entry.key), ticks >= entry.value else { return }
            result[entry.key] = MachTime.nanoseconds(fromTicks: ticks - entry.value) / elapsed * 100
        }
        return try await withThrowingTaskGroup(of: RunningProcess?.self) { group in
            for pid in pids {
                group.addTask { [self] in
                    try await self.processInfo(for: pid, cpuPercent: cpuByPID[pid] ?? 0)
                }
            }
            var results: [RunningProcess] = []
            for try await info in group {
                if let info {
                    results.append(info)
                }
            }
            return results.sorted { $0.pid < $1.pid }
        }
    }

    private func listPIDs() throws -> [pid_t] {
        let bufferSize = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0) / Int32(MemoryLayout<pid_t>.size)
        guard bufferSize > 0 else {
            logger.error("proc_listpids returned 0 buffer size")
            throw ProcessInfoError.listPIDsFailed
        }

        var pidBuffer = [pid_t](repeating: 0, count: Int(bufferSize))
        let actualSize = proc_listpids(
            UInt32(PROC_ALL_PIDS), 0,
            &pidBuffer, Int32(bufferSize * Int32(MemoryLayout<pid_t>.size))
        )
        
        guard actualSize > 0 else {
            logger.error("proc_listpids returned 0 actual size")
            throw ProcessInfoError.listPIDsFailed
        }
        
        let count = Int(actualSize) / MemoryLayout<pid_t>.size
        guard count > 0 else {
            logger.error("proc_listpids returned no PIDs")
            throw ProcessInfoError.listPIDsFailed
        }

        return Array(pidBuffer.prefix(count))
    }

    private func cpuTicks(for pid: pid_t) -> UInt64? {
        getTaskInfo(for: pid).map { $0.pti_total_user &+ $0.pti_total_system }
    }

    private func processInfo(for pid: pid_t, cpuPercent: Double) async throws -> RunningProcess? {
        guard pid > 0 else { return nil }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        guard pid != currentPID else { return nil }

        let bsdInfo = getBSDInfo(for: pid)
        let path = getPath(for: pid)
        if bsdInfo == nil && path == nil {
            return nil
        }
        let taskInfo = getTaskInfo(for: pid)

        let name: String
        if let bsdInfo {
            name = withUnsafePointer(to: bsdInfo.pbi_comm) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN)) {
                    String(cString: $0)
                }
            }
        } else if let path {
            name = URL(fileURLWithPath: path).lastPathComponent
        } else {
            return nil
        }

        let memoryBytes: UInt64 = {
            guard let info = taskInfo else { return 0 }
            return info.pti_resident_size
        }()

        let threadCount: Int = {
            guard let info = taskInfo else { return 0 }
            return Int(info.pti_threadnum)
        }()

        let startTime: Date? = {
            guard let info = bsdInfo else { return nil }
            let seconds = info.pbi_start_tvsec
            let microseconds = info.pbi_start_tvusec
            return Date(timeIntervalSince1970: TimeInterval(seconds) + TimeInterval(microseconds) / 1_000_000.0)
        }()

        let parentPID: pid_t = {
            guard let info = bsdInfo else { return 0 }
            return pid_t(info.pbi_ppid)
        }()

        let bundleID: String? = {
            guard let path else { return nil }
            return getBundleID(for: path)
        }()

        return RunningProcess(
            pid: pid,
            name: name,
            path: path,
            user: nil,
            cpuPercent: cpuPercent,
            memoryBytes: memoryBytes,
            threadCount: threadCount,
            startTime: startTime,
            parentPID: parentPID,
            bundleID: bundleID,
            uid: bsdInfo.map { uid_t($0.pbi_uid) }
        )
    }

    private func getPath(for pid: pid_t) -> String? {
        let pathSize = 4 * Int(MAXPATHLEN)
        let pathBuffer = UnsafeMutablePointer<CChar>.allocate(capacity: pathSize)
        defer { pathBuffer.deallocate() }

        let pathLength = proc_pidpath(pid, pathBuffer, UInt32(pathSize))
        guard pathLength > 0 else { return nil }

        return String(cString: pathBuffer)
    }

    private func getTaskInfo(for pid: pid_t) -> proc_taskinfo? {
        var info = proc_taskinfo()
        let size = proc_pidinfo(
            pid, PROC_PIDTASKINFO, 0,
            &info, Int32(MemoryLayout<proc_taskinfo>.size)
        )
        guard size == Int32(MemoryLayout<proc_taskinfo>.size) else {
            return nil
        }
        return info
    }

    private func getBSDInfo(for pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = proc_pidinfo(
            pid, PROC_PIDTBSDINFO, 0,
            &info, Int32(MemoryLayout<proc_bsdinfo>.size)
        )
        guard size == Int32(MemoryLayout<proc_bsdinfo>.size) else {
            return nil
        }
        return info
    }

    private func getBundleID(for path: String) -> String? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        return Bundle(path: path)?.bundleIdentifier
    }
}

public enum ProcessInfoError: Error, LocalizedError {
    case listPIDsFailed

    public var errorDescription: String? {
        switch self {
        case .listPIDsFailed:
            return "Failed to list process IDs"
        }
    }
}
