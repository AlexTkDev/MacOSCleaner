import Foundation

public enum AIProcessHealth: String, Sendable, Codable, Hashable {
    case orphanedMCP
    case orphanedWorker
    case staleAgent
    case active

    public var isActionable: Bool { self != .active }
    public var isOrphan: Bool { self == .orphanedMCP || self == .orphanedWorker }
}

public enum AIProcessIdleThreshold: Int, CaseIterable, Identifiable, Sendable {
    case hours2 = 2
    case hours4 = 4
    case hours8 = 8
    case never = 0

    public var id: Int { rawValue }

    public var localizedName: String {
        switch self {
        case .hours2: return String(format: "settings_ai_idle_hours".localized, 2)
        case .hours4: return String(format: "settings_ai_idle_hours".localized, 4)
        case .hours8: return String(format: "settings_ai_idle_hours".localized, 8)
        case .never: return "settings_ai_idle_never".localized
        }
    }
}

public struct AIProcessNode: Identifiable, Sendable, Hashable {
    public let id: pid_t
    public let pid: pid_t
    public let ppid: pid_t
    public let pgid: pid_t
    public let startTimeSec: UInt64
    public let executablePath: String
    public let displayName: String
    public let projectWorkingDir: String?
    public let ttyName: String?
    public let ttyIdleDuration: TimeInterval?
    public let hasBrokenStdioPipe: Bool
    public let physicalFootprintBytes: UInt64
    public let cpuPercent: Double
    public let health: AIProcessHealth
    public let children: [AIProcessNode]

    public init(
        pid: pid_t,
        ppid: pid_t,
        pgid: pid_t,
        startTimeSec: UInt64,
        executablePath: String,
        displayName: String,
        projectWorkingDir: String? = nil,
        ttyName: String? = nil,
        ttyIdleDuration: TimeInterval? = nil,
        hasBrokenStdioPipe: Bool = false,
        physicalFootprintBytes: UInt64 = 0,
        cpuPercent: Double = 0,
        health: AIProcessHealth,
        children: [AIProcessNode] = []
    ) {
        self.id = pid
        self.pid = pid
        self.ppid = ppid
        self.pgid = pgid
        self.startTimeSec = startTimeSec
        self.executablePath = executablePath
        self.displayName = displayName
        self.projectWorkingDir = projectWorkingDir
        self.ttyName = ttyName
        self.ttyIdleDuration = ttyIdleDuration
        self.hasBrokenStdioPipe = hasBrokenStdioPipe
        self.physicalFootprintBytes = physicalFootprintBytes
        self.cpuPercent = cpuPercent
        self.health = health
        self.children = children
    }

    public var subtreeFootprintBytes: UInt64 {
        children.reduce(physicalFootprintBytes) { $0 + $1.subtreeFootprintBytes }
    }

    public var subtreeCount: Int {
        children.reduce(1) { $0 + $1.subtreeCount }
    }

    public var subtreeFootprintFormatted: String {
        ByteCountFormatter.localizedString(fromByteCount: Int64(subtreeFootprintBytes), countStyle: .memory)
    }

    /// Leaves first, then root, so child workers are terminated before their parent wrapper.
    public var allSubtreeTargetsBottomUp: [(pid: pid_t, startTimeSec: UInt64, footprintBytes: UInt64)] {
        var targets: [(pid: pid_t, startTimeSec: UInt64, footprintBytes: UInt64)] = []
        for child in children {
            targets.append(contentsOf: child.allSubtreeTargetsBottomUp)
        }
        targets.append((pid: pid, startTimeSec: startTimeSec, footprintBytes: physicalFootprintBytes))
        return targets
    }
}

public struct AIProcessTerminationResult: Sendable, Equatable {
    public let terminatedCount: Int
    public let failedCount: Int
    public let reclaimedBytes: UInt64

    public init(terminatedCount: Int, failedCount: Int, reclaimedBytes: UInt64) {
        self.terminatedCount = terminatedCount
        self.failedCount = failedCount
        self.reclaimedBytes = reclaimedBytes
    }
}
