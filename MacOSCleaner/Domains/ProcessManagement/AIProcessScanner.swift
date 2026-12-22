import Darwin
import Foundation

/// On-demand Darwin/libproc scanner for orphaned MCP servers, IDE workers, and stale CLI AI agents.
public actor AIProcessScanner {
    private struct ProcessSnapshot: Sendable {
        let pid: pid_t
        let ppid: pid_t
        let pgid: pid_t
        let startTimeSec: UInt64
        let tdev: UInt32
        let comm: String
        let path: String
        let executableName: String
    }

    private struct UsageSample: Sendable {
        let footprintBytes: UInt64
        let totalCPUNs: Double
    }

    private static let multiplexerNames: Set<String> = ["tmux", "zellij", "screen"]
    private static let maxArgArgsBufferBytes = 256 * 1024
    private static let noDevValue = UInt32(bitPattern: -1)

    private let commandRunner: any CommandRunning

    public init(commandRunner: any CommandRunning = CommandRunner()) {
        self.commandRunner = commandRunner
    }

    public func scan(
        idleThresholdHours: Int = 4,
        excludedTerms: Set<String> = []
    ) async -> [AIProcessNode] {
        let snapshots = collectUserProcessSnapshots()
        guard !snapshots.isEmpty else { return [] }

        let byPID = Dictionary(uniqueKeysWithValues: snapshots.map { ($0.pid, $0) })
        var childrenByPPID: [pid_t: [pid_t]] = [:]
        for snap in snapshots {
            childrenByPPID[snap.ppid, default: []].append(snap.pid)
        }

        let launchdPIDs = await loadLaunchdPIDs()
        let lowerExclusions = excludedTerms
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }

        // Phase 1: identify candidate roots using cheap executable filter, then inspect argv (never envp).
        var matchedRoots: [pid_t: (kind: AIProcessMatchKind, displayName: String)] = [:]
        for snap in snapshots {
            guard ProcessSignatureRegistry.isCandidateExecutable(snap.executableName) else { continue }
            let argv: [String]
            if ProcessSignatureRegistry.isRuntimeWrapper(snap.executableName) || snap.executableName.lowercased() == "rg" {
                argv = Self.readArgvOnly(pid: snap.pid) ?? [snap.executableName]
            } else {
                argv = [snap.executableName]
            }
            if let match = ProcessSignatureRegistry.match(executableName: snap.executableName, argv: argv, ppid: snap.ppid) {
                matchedRoots[snap.pid] = match
            }
        }

        guard !matchedRoots.isEmpty else { return [] }

        // Collect roots + all descendants for two-sample CPU measurement.
        var inspectPIDs = Set<pid_t>()
        for rootPID in matchedRoots.keys {
            collectSubtreePIDs(rootPID, childrenByPPID: childrenByPPID, into: &inspectPIDs)
        }

        let sample1 = Dictionary(uniqueKeysWithValues: inspectPIDs.compactMap { pid in
            readRUsage(pid: pid).map { (pid, $0) }
        })
        let samplingStart = DispatchTime.now().uptimeNanoseconds
        try? await Task.sleep(for: .milliseconds(250))
        let elapsedNs = max(1, Double(DispatchTime.now().uptimeNanoseconds - samplingStart))
        let sample2 = Dictionary(uniqueKeysWithValues: inspectPIDs.compactMap { pid in
            readRUsage(pid: pid).map { (pid, $0) }
        })

        let cpuByPID: [pid_t: Double] = {
            var map: [pid_t: Double] = [:]
            for pid in inspectPIDs {
                if let s1 = sample1[pid], let s2 = sample2[pid], s2.totalCPUNs >= s1.totalCPUNs {
                    let delta = s2.totalCPUNs - s1.totalCPUNs
                    map[pid] = (delta / elapsedNs) * 100.0
                } else {
                    map[pid] = 0
                }
            }
            return map
        }()

        // Keep top-level matched roots (drop matched processes whose ancestor is also matched).
        let topLevelRootPIDs = matchedRoots.keys.filter { pid in
            !hasMatchedAncestor(pid, byPID: byPID, matched: matchedRoots)
        }.sorted()

        var nodes: [AIProcessNode] = []
        for rootPID in topLevelRootPIDs {
            guard let snap = byPID[rootPID], let match = matchedRoots[rootPID] else { continue }
            let node = buildNode(
                snap: snap,
                displayName: match.displayName,
                kind: match.kind,
                byPID: byPID,
                childrenByPPID: childrenByPPID,
                sample2: sample2,
                cpuByPID: cpuByPID,
                launchdPIDs: launchdPIDs,
                lowerExclusions: lowerExclusions,
                idleThresholdHours: idleThresholdHours,
                depth: 0
            )
            nodes.append(node)
        }

        return nodes.sorted { lhs, rhs in
            if lhs.health.isOrphan != rhs.health.isOrphan { return lhs.health.isOrphan && !rhs.health.isOrphan }
            if lhs.health.isActionable != rhs.health.isActionable { return lhs.health.isActionable && !rhs.health.isActionable }
            return lhs.subtreeFootprintBytes > rhs.subtreeFootprintBytes
        }
    }

    /// Reads strictly `argc` argv entries via `KERN_PROCARGS2` and stops before `envp` to avoid leaking secrets.
    public static func readArgvOnly(pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size: Int = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0, size >= MemoryLayout<Int32>.size else {
            return nil
        }
        let cappedSize = min(size, maxArgArgsBufferBytes)
        var buffer = [UInt8](repeating: 0, count: cappedSize)
        var actualSize = cappedSize
        guard sysctl(&mib, UInt32(mib.count), &buffer, &actualSize, nil, 0) == 0,
              actualSize >= MemoryLayout<Int32>.size else {
            return nil
        }

        let argc = buffer.withUnsafeBytes { raw -> Int32 in
            raw.load(fromByteOffset: 0, as: Int32.self)
        }
        guard argc > 0, argc < 4096 else { return nil }

        var idx = MemoryLayout<Int32>.size
        // Skip saved exec_path string.
        while idx < actualSize && buffer[idx] != 0 { idx += 1 }
        // Skip NUL padding between exec_path and argv[0].
        while idx < actualSize && buffer[idx] == 0 { idx += 1 }

        var args: [String] = []
        args.reserveCapacity(Int(argc))
        for _ in 0..<argc {
            guard idx < actualSize else { break }
            let start = idx
            while idx < actualSize && buffer[idx] != 0 { idx += 1 }
            let slice = buffer[start..<idx]
            if let arg = String(bytes: slice, encoding: .utf8) {
                args.append(arg)
            }
            idx += 1 // Skip trailing NUL; loop terminates before envp.
        }
        return args.isEmpty ? nil : args
    }

    public static func currentStartTimeSec(for pid: pid_t) -> UInt64? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        let read = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size)
        guard read == size else { return nil }
        return info.pbi_start_tvsec
    }

    private func buildNode(
        snap: ProcessSnapshot,
        displayName: String,
        kind: AIProcessMatchKind?,
        byPID: [pid_t: ProcessSnapshot],
        childrenByPPID: [pid_t: [pid_t]],
        sample2: [pid_t: UsageSample],
        cpuByPID: [pid_t: Double],
        launchdPIDs: Set<pid_t>?,
        lowerExclusions: [String],
        idleThresholdHours: Int,
        depth: Int
    ) -> AIProcessNode {
        let cwd = readCWD(pid: snap.pid)
        let footprint = sample2[snap.pid]?.footprintBytes ?? 0
        let cpu = cpuByPID[snap.pid] ?? 0
        let hasNoTTY = (snap.tdev == Self.noDevValue || snap.tdev == 0)
        let parentAlive = snap.ppid > 1 && byPID[snap.ppid] != nil
        let brokenPipe = hasBrokenStdinPipe(pid: snap.pid, parentAlive: parentAlive, hasNoTTY: hasNoTTY)
        let ttyInfo = hasNoTTY ? nil : readTTYInfo(pid: snap.pid)

        let health: AIProcessHealth
        if depth > 0 {
            health = .orphanedWorker
        } else if let kind {
            let isExcluded = isExcludedProcess(displayName: displayName, path: snap.path, cwd: cwd, exclusions: lowerExclusions)
            let managedByLaunchAgent = Self.isManagedByLaunchd(pid: snap.pid, ppid: snap.ppid, launchdPIDs: launchdPIDs)
            let insideMultiplexer = hasMultiplexerAncestor(snap.pid, byPID: byPID)

            if isExcluded || kind == .allowlistedDaemon || managedByLaunchAgent || insideMultiplexer {
                health = .active
            } else {
                switch kind {
                case .mcpServer:
                    health = (!parentAlive || brokenPipe) ? .orphanedMCP : .active
                case .ideWorker:
                    health = (!parentAlive || brokenPipe) ? .orphanedWorker : .active
                case .cliAgent:
                    if idleThresholdHours > 0,
                       let idle = ttyInfo?.idle,
                       idle >= TimeInterval(idleThresholdHours * 3600),
                       cpu < 0.2 {
                        health = .staleAgent
                    } else {
                        health = .active
                    }
                case .allowlistedDaemon:
                    health = .active
                }
            }
        } else {
            health = .active
        }

        let childNodes: [AIProcessNode]
        if depth < 4, let childPIDs = childrenByPPID[snap.pid] {
            childNodes = childPIDs.compactMap { childPID in
                guard let childSnap = byPID[childPID] else { return nil }
                return buildNode(
                    snap: childSnap,
                    displayName: childSnap.executableName,
                    kind: nil,
                    byPID: byPID,
                    childrenByPPID: childrenByPPID,
                    sample2: sample2,
                    cpuByPID: cpuByPID,
                    launchdPIDs: launchdPIDs,
                    lowerExclusions: lowerExclusions,
                    idleThresholdHours: idleThresholdHours,
                    depth: depth + 1
                )
            }
        } else {
            childNodes = []
        }

        return AIProcessNode(
            pid: snap.pid,
            ppid: snap.ppid,
            pgid: snap.pgid,
            startTimeSec: snap.startTimeSec,
            executablePath: snap.path,
            displayName: displayName,
            projectWorkingDir: cwd,
            ttyName: ttyInfo?.name,
            ttyIdleDuration: ttyInfo?.idle,
            hasBrokenStdioPipe: brokenPipe,
            physicalFootprintBytes: footprint,
            cpuPercent: cpu,
            health: health,
            children: childNodes
        )
    }

    private func collectUserProcessSnapshots() -> [ProcessSnapshot] {
        let uid = getuid()
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let estimatedCount = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0) / Int32(MemoryLayout<pid_t>.size)
        guard estimatedCount > 0 else { return [] }

        var pids = [pid_t](repeating: 0, count: Int(estimatedCount) + 64)
        let bytesRead = proc_listpids(
            UInt32(PROC_ALL_PIDS),
            0,
            &pids,
            Int32(pids.count * MemoryLayout<pid_t>.size)
        )
        guard bytesRead > 0 else { return [] }
        let count = Int(bytesRead) / MemoryLayout<pid_t>.size

        var result: [ProcessSnapshot] = []
        result.reserveCapacity(count)

        for i in 0..<count {
            let pid = pids[i]
            guard pid > 0, pid != selfPID else { continue }

            var bsd = proc_bsdinfo()
            let bsdSize = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, bsdSize) == bsdSize else { continue }
            guard bsd.pbi_uid == uid else { continue }

            let comm = withUnsafePointer(to: bsd.pbi_comm) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN)) {
                    String(cString: $0)
                }
            }
            let path = readPath(pid: pid) ?? comm
            let exeName = URL(fileURLWithPath: path).lastPathComponent

            result.append(ProcessSnapshot(
                pid: pid,
                ppid: pid_t(bsd.pbi_ppid),
                pgid: pid_t(bsd.pbi_pgid),
                startTimeSec: bsd.pbi_start_tvsec,
                tdev: bsd.e_tdev,
                comm: comm,
                path: path,
                executableName: exeName
            ))
        }
        return result
    }

    private func readPath(pid: pid_t) -> String? {
        let size = 4 * Int(MAXPATHLEN)
        var buffer = [CChar](repeating: 0, count: size)
        let length = proc_pidpath(pid, &buffer, UInt32(size))
        guard length > 0 else { return nil }
        let bytes = buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    private func readCWD(pid: pid_t) -> String? {
        var vnodeInfo = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vnodeInfo, size) == size else {
            return nil
        }
        let path = withUnsafePointer(to: vnodeInfo.pvi_cdir.vip_path) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) {
                String(cString: $0)
            }
        }
        return path.isEmpty ? nil : path
    }

    private func readRUsage(pid: pid_t) -> UsageSample? {
        var rusage = rusage_info_v4()
        let rc = withUnsafeMutablePointer(to: &rusage) { ptr -> Int32 in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { raw in
                proc_pid_rusage(pid, RUSAGE_INFO_V4, raw)
            }
        }
        guard rc == 0 else { return nil }
        return UsageSample(
            footprintBytes: rusage.ri_phys_footprint,
            totalCPUNs: MachTime.nanoseconds(fromTicks: rusage.ri_user_time &+ rusage.ri_system_time)
        )
    }

    private func hasBrokenStdinPipe(pid: pid_t, parentAlive: Bool, hasNoTTY: Bool) -> Bool {
        guard !parentAlive, hasNoTTY else { return false }
        var fdList = [proc_fdinfo](repeating: proc_fdinfo(), count: 64)
        let stride = MemoryLayout<proc_fdinfo>.stride
        let actual = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fdList, Int32(fdList.count * stride))
        guard actual > 0 else { return false }
        let count = Int(actual) / stride
        for i in 0..<count where fdList[i].proc_fd == 0 {
            let fdType = fdList[i].proc_fdtype
            if fdType == UInt32(PROX_FDTYPE_PIPE) {
                var pipeInfo = pipe_fdinfo()
                let pSize = Int32(MemoryLayout<pipe_fdinfo>.size)
                if proc_pidfdinfo(pid, 0, PROC_PIDFDPIPEINFO, &pipeInfo, pSize) == pSize {
                    return true
                }
            } else if fdType == UInt32(PROX_FDTYPE_VNODE) {
                var vnodeInfo = vnode_fdinfowithpath()
                let vSize = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
                if proc_pidfdinfo(pid, 0, PROC_PIDFDVNODEPATHINFO, &vnodeInfo, vSize) == vSize {
                    let path = withUnsafePointer(to: vnodeInfo.pvip.vip_path) {
                        $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
                    }
                    if path == "/dev/null" {
                        return true
                    }
                }
            }
        }
        return false
    }

    private func readTTYInfo(pid: pid_t) -> (name: String, idle: TimeInterval)? {
        for fd: Int32 in [0, 1, 2] {
            var vnodeInfo = vnode_fdinfowithpath()
            let vSize = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
            guard proc_pidfdinfo(pid, fd, PROC_PIDFDVNODEPATHINFO, &vnodeInfo, vSize) == vSize else { continue }
            let path = withUnsafePointer(to: vnodeInfo.pvip.vip_path) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
            }
            guard path.hasPrefix("/dev/ttys") else { continue }
            var st = stat()
            guard stat(path, &st) == 0 else { continue }
            let mtime = Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec) + TimeInterval(st.st_mtimespec.tv_nsec) / 1_000_000_000.0)
            let name = (path as NSString).lastPathComponent
            return (name, max(0, Date().timeIntervalSince(mtime)))
        }
        return nil
    }

    private func collectSubtreePIDs(_ root: pid_t, childrenByPPID: [pid_t: [pid_t]], into set: inout Set<pid_t>, depth: Int = 0) {
        guard depth <= 4, set.insert(root).inserted else { return }
        for child in childrenByPPID[root] ?? [] {
            collectSubtreePIDs(child, childrenByPPID: childrenByPPID, into: &set, depth: depth + 1)
        }
    }

    private func hasMatchedAncestor(_ pid: pid_t, byPID: [pid_t: ProcessSnapshot], matched: [pid_t: (AIProcessMatchKind, String)]) -> Bool {
        var current = byPID[pid]?.ppid ?? 0
        var visited = Set<pid_t>()
        while current > 1, visited.insert(current).inserted {
            if matched[current] != nil { return true }
            current = byPID[current]?.ppid ?? 0
        }
        return false
    }

    private func hasMultiplexerAncestor(_ pid: pid_t, byPID: [pid_t: ProcessSnapshot]) -> Bool {
        var current = byPID[pid]?.ppid ?? 0
        var visited = Set<pid_t>()
        while current > 1, visited.insert(current).inserted {
            guard let snap = byPID[current] else { break }
            if Self.multiplexerNames.contains(snap.executableName.lowercased()) {
                return true
            }
            current = snap.ppid
        }
        return false
    }

    /// PIDs started by launchd itself, or nil when launchctl gave no answer.
    private func loadLaunchdPIDs() async -> Set<pid_t>? {
        guard let result = try? await commandRunner.run(command: "/bin/launchctl", arguments: ["list"], timeout: .seconds(5)),
              result.exitCode == 0 else {
            return nil
        }
        return Self.parseLaunchctlPIDs(result.stdout)
    }

    static func parseLaunchctlPIDs(_ output: String) -> Set<pid_t> {
        Set(output.split(separator: "\n").dropFirst().compactMap { line in
            line.split(whereSeparator: \.isWhitespace).first.flatMap { pid_t($0) }
        })
    }

    /// Executable paths cannot be compared: `proc_pidpath` resolves symlinks and wrappers `exec` other binaries.
    /// Without an answer from launchctl a child of launchd counts as managed, so nothing is killed on a guess.
    static func isManagedByLaunchd(pid: pid_t, ppid: pid_t, launchdPIDs: Set<pid_t>?) -> Bool {
        guard ppid == 1 else { return false }
        guard let launchdPIDs else { return true }
        return launchdPIDs.contains(pid)
    }

    private func isExcludedProcess(displayName: String, path: String, cwd: String?, exclusions: [String]) -> Bool {
        guard !exclusions.isEmpty else { return false }
        let haystack = [displayName, path, cwd ?? ""].joined(separator: " ").lowercased()
        return exclusions.contains { haystack.contains($0) }
    }
}
