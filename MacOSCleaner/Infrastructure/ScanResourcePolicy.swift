import Foundation
import os

// MARK: - Scan Resource Mode

public enum ScanResourceMode: String, CaseIterable, Identifiable, Sendable {
    case economy
    case balanced
    case power

    public var id: String { rawValue }

    public var localizedName: String {
        switch self {
        case .economy: return "scan_resource_mode.economy".localized
        case .balanced: return "scan_resource_mode.balanced".localized
        case .power: return "scan_resource_mode.power".localized
        }
    }

    public var localizedDescription: String {
        switch self {
        case .economy: return "scan_resource_mode.economy.desc".localized
        case .balanced: return "scan_resource_mode.balanced.desc".localized
        case .power: return "scan_resource_mode.power.desc".localized
        }
    }

    /// Pure hardware recommendation. Never auto-selects `.power`.
    public static func recommended(for hardware: HardwareProfile) -> ScanResourceMode {
        let eightGB: UInt64 = 8 * 1024 * 1024 * 1024
        if !hardware.isAppleSilicon
            || !hardware.hasPerfLevels
            || hardware.physicalMemoryBytes <= eightGB
            || hardware.pCoreCount <= 4 {
            return .economy
        }
        return .balanced
    }
}

// MARK: - System Power State

public struct SystemPowerState: Sendable, Equatable {
    public let isLowPowerModeEnabled: Bool
    public let thermalState: ProcessInfo.ThermalState

    public init(
        isLowPowerModeEnabled: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled,
        thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    ) {
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.thermalState = thermalState
    }

    public static var current: SystemPowerState {
        SystemPowerState(
            isLowPowerModeEnabled: ProcessInfo.processInfo.isLowPowerModeEnabled,
            thermalState: ProcessInfo.processInfo.thermalState
        )
    }

    public var isThermalSeriousOrHigher: Bool {
        switch thermalState {
        case .serious, .critical:
            return true
        case .nominal, .fair:
            return false
        @unknown default:
            return true
        }
    }
}

// MARK: - Scan Resource Policy

public struct ScanResourcePolicy: Sendable, Equatable {
    public let configuredMode: ScanResourceMode
    public let effectiveMode: ScanResourceMode
    public let hardware: HardwareProfile
    public let powerState: SystemPowerState

    public let maxParallelCategories: Int
    public let timeoutMultiplier: Int

    @TaskLocal public static var active: ScanResourcePolicy?

    public static var current: ScanResourcePolicy {
        active ?? ScanResourcePolicyCenter.shared.currentPolicy()
    }

    public init(
        mode: ScanResourceMode,
        hardware: HardwareProfile = .current,
        powerState: SystemPowerState = .current
    ) {
        self.configuredMode = mode
        self.hardware = hardware
        self.powerState = powerState
        let resolved = Self.resolveEffectiveMode(configured: mode, powerState: powerState)
        self.effectiveMode = resolved

        switch resolved {
        case .economy:
            self.maxParallelCategories = 1
            self.timeoutMultiplier = 4
        case .balanced:
            self.maxParallelCategories = min(4, max(2, hardware.totalPhysicalCores / 2))
            self.timeoutMultiplier = 2
        case .power:
            self.maxParallelCategories = min(8, max(1, hardware.pCoreCount))
            self.timeoutMultiplier = 1
        }
    }

    public var taskPriority: TaskPriority {
        switch effectiveMode {
        case .economy: return .background
        case .balanced: return .utility
        case .power: return .userInitiated
        }
    }

    public var dispatchQoS: DispatchQoS {
        switch effectiveMode {
        case .economy: return .background
        case .balanced: return .utility
        case .power: return .userInitiated
        }
    }

    public var qualityOfService: QualityOfService {
        switch effectiveMode {
        case .economy: return .background
        case .balanced: return .utility
        case .power: return .userInitiated
        }
    }

    public var activityOptions: ProcessInfo.ActivityOptions {
        switch effectiveMode {
        case .economy: return .background
        case .balanced: return .automaticTerminationDisabled
        case .power: return .userInitiated
        }
    }

    public static func resolveEffectiveMode(
        configured: ScanResourceMode,
        powerState: SystemPowerState
    ) -> ScanResourceMode {
        switch configured {
        case .economy:
            return .economy
        case .balanced:
            if powerState.isLowPowerModeEnabled || powerState.isThermalSeriousOrHigher {
                return .economy
            }
            return .balanced
        case .power:
            if powerState.thermalState == .critical {
                return .balanced
            }
            return .power
        }
    }
}

// MARK: - Policy Center

/// Thread-safe source of truth for the active resource policy so background actors
/// never hop to `@MainActor` `AppSettings` during scans.
public final class ScanResourcePolicyCenter: Sendable {
    public static let shared = ScanResourcePolicyCenter()

    private struct State: Sendable {
        var configuredMode: ScanResourceMode
        var hardwareProvider: @Sendable () -> HardwareProfile
        var powerStateProvider: @Sendable () -> SystemPowerState
    }

    private let state: OSAllocatedUnfairLock<State>

    public init(
        configuredMode: ScanResourceMode = ScanResourceMode.recommended(for: .current),
        hardwareProvider: @Sendable @escaping () -> HardwareProfile = { .current },
        powerStateProvider: @Sendable @escaping () -> SystemPowerState = { .current }
    ) {
        self.state = OSAllocatedUnfairLock(
            initialState: State(
                configuredMode: configuredMode,
                hardwareProvider: hardwareProvider,
                powerStateProvider: powerStateProvider
            )
        )
    }

    public func setConfiguredMode(_ mode: ScanResourceMode) {
        state.withLock { $0.configuredMode = mode }
    }

    public func currentPolicy() -> ScanResourcePolicy {
        let snapshot = state.withLock { $0 }
        return ScanResourcePolicy(
            mode: snapshot.configuredMode,
            hardware: snapshot.hardwareProvider(),
            powerState: snapshot.powerStateProvider()
        )
    }
}

// MARK: - Cancellation Flag & Blocking I/O Executor

/// Lightweight cancellation bridge for synchronous GCD blocks where `Task.isCancelled` is unavailable.
public final class CancellationFlag: Sendable {
    private let cancelled = OSAllocatedUnfairLock(initialState: false)

    public init() {}

    public var isCancelled: Bool {
        cancelled.withLock { $0 }
    }

    public func cancel() {
        cancelled.withLock { $0 = true }
    }
}

/// Runs blocking filesystem/POSIX calls off the Swift Concurrency cooperative thread pool
/// with the QoS dictated by `ScanResourcePolicy`.
public enum BlockingIO {
    private static let queue = DispatchQueue(
        label: "com.macos-cleaner.blocking-io",
        qos: .utility,
        attributes: .concurrent
    )

    public static func run<T: Sendable>(
        qos: DispatchQoS,
        _ work: @Sendable @escaping (CancellationFlag) -> T
    ) async -> T {
        let flag = CancellationFlag()
        return await withTaskCancellationHandler {
            if Task.isCancelled {
                flag.cancel()
            }
            return await withCheckedContinuation { continuation in
                queue.async(qos: qos) {
                    let result = work(flag)
                    continuation.resume(returning: result)
                }
            }
        } onCancel: {
            flag.cancel()
        }
    }

    public static func runThrowing<T: Sendable>(
        qos: DispatchQoS,
        _ work: @Sendable @escaping (CancellationFlag) throws -> T
    ) async throws -> T {
        let flag = CancellationFlag()
        return try await withTaskCancellationHandler {
            if Task.isCancelled {
                flag.cancel()
            }
            return try await withCheckedThrowingContinuation { continuation in
                queue.async(qos: qos) {
                    do {
                        let result = try work(flag)
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            flag.cancel()
        }
    }
}
