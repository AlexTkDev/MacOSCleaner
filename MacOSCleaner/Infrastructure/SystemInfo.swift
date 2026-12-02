import Foundation
import os

public struct HardwareProfile: Sendable, Equatable {
    public let processorName: String
    public let isAppleSilicon: Bool
    public let pCoreCount: Int
    public let eCoreCount: Int
    public let hasPerfLevels: Bool
    public let physicalMemoryBytes: UInt64

    public var ramGB: Int {
        Int((physicalMemoryBytes + (512 * 1024 * 1024)) / (1024 * 1024 * 1024))
    }

    public var totalPhysicalCores: Int {
        max(1, pCoreCount + eCoreCount)
    }

    public init(
        processorName: String,
        isAppleSilicon: Bool,
        pCoreCount: Int,
        eCoreCount: Int,
        hasPerfLevels: Bool = true,
        physicalMemoryBytes: UInt64
    ) {
        self.processorName = processorName
        self.isAppleSilicon = isAppleSilicon
        self.pCoreCount = max(1, pCoreCount)
        self.eCoreCount = max(0, eCoreCount)
        self.hasPerfLevels = hasPerfLevels
        self.physicalMemoryBytes = physicalMemoryBytes
    }

    /// Reference profile for a base Apple M1 Mac (4P + 4E, 8 GB RAM).
    public static let baseM1 = HardwareProfile(
        processorName: "Apple M1",
        isAppleSilicon: true,
        pCoreCount: 4,
        eCoreCount: 4,
        hasPerfLevels: true,
        physicalMemoryBytes: 8 * 1024 * 1024 * 1024
    )

    /// Reference profile for an Intel Mac (4 cores, no Apple Silicon perf levels, 16 GB RAM).
    public static let intel = HardwareProfile(
        processorName: "Intel Core i5",
        isAppleSilicon: false,
        pCoreCount: 4,
        eCoreCount: 0,
        hasPerfLevels: false,
        physicalMemoryBytes: 16 * 1024 * 1024 * 1024
    )

    private static let detected: HardwareProfile = detect(
        sysctlInt: { SystemInfo.sysctlInt($0) },
        sysctlString: { SystemInfo.sysctlString($0) },
        physicalMemory: ProcessInfo.processInfo.physicalMemory,
        fallbackProcessorCount: ProcessInfo.processInfo.activeProcessorCount
    )

    public static var current: HardwareProfile {
        #if DEBUG
        if let simulated = HardwareSimulation.activeProfile() {
            return simulated
        }
        #endif
        return detected
    }

    public static func detect(
        sysctlInt: (String) -> Int?,
        sysctlString: (String) -> String?,
        physicalMemory: UInt64,
        fallbackProcessorCount: Int = ProcessInfo.processInfo.activeProcessorCount
    ) -> HardwareProfile {
        let brand = sysctlString("machdep.cpu.brand_string")
        let machine = sysctlString("hw.machine")
        let processorName: String
        if let brand, !brand.isEmpty {
            processorName = brand
        } else if let machine, !machine.isEmpty {
            processorName = machine
        } else {
            processorName = "Mac"
        }

        let arm64Flag = sysctlInt("hw.optional.arm64") == 1
        let isAppleSilicon = arm64Flag || processorName.lowercased().contains("apple") || machine == "arm64"

        let perf0 = sysctlInt("hw.perflevel0.physicalcpu").flatMap { $0 > 0 ? $0 : nil }
        let perf1 = sysctlInt("hw.perflevel1.physicalcpu").flatMap { $0 >= 0 ? $0 : nil }
        let physicalCPU = sysctlInt("hw.physicalcpu").flatMap { $0 > 0 ? $0 : nil }
            ?? max(1, fallbackProcessorCount)

        let hasPerfLevels = perf0 != nil
        let pCoreCount = perf0 ?? physicalCPU
        let eCoreCount = hasPerfLevels ? (perf1 ?? 0) : 0

        return HardwareProfile(
            processorName: processorName,
            isAppleSilicon: isAppleSilicon,
            pCoreCount: pCoreCount,
            eCoreCount: eCoreCount,
            hasPerfLevels: hasPerfLevels,
            physicalMemoryBytes: physicalMemory
        )
    }
}

#if DEBUG
public enum HardwareSimulation {
    private static let overrideLock = OSAllocatedUnfairLock<HardwareProfile?>(initialState: nil)

    public static func setOverride(_ profile: HardwareProfile?) {
        overrideLock.withLock { $0 = profile }
    }

    public static func activeProfile(arguments: [String] = ProcessInfo.processInfo.arguments) -> HardwareProfile? {
        if let override = overrideLock.withLock({ $0 }) {
            return override
        }
        guard let idx = arguments.firstIndex(of: "-simulateHardware"),
              arguments.indices.contains(idx + 1) else {
            return nil
        }
        switch arguments[idx + 1].lowercased() {
        case "basem1", "m1":
            return .baseM1
        case "intel":
            return .intel
        default:
            return nil
        }
    }
}
#endif

public struct SystemInfo: Sendable {
    public let model: String
    public let osVersion: String
    public let processor: String
    public let memory: String
    public let hardware: HardwareProfile

    public init(
        model: String,
        osVersion: String,
        processor: String,
        memory: String,
        hardware: HardwareProfile = .current
    ) {
        self.model = model
        self.osVersion = osVersion
        self.processor = processor
        self.memory = memory
        self.hardware = hardware
    }

    public static var current: SystemInfo {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osString = String(format: "os_version_format".localized, os.majorVersion, os.minorVersion, os.patchVersion)
        let hardware = HardwareProfile.current
        let memoryString = ByteCountFormatter.localizedString(
            fromByteCount: Int64(hardware.physicalMemoryBytes),
            countStyle: .memory
        )

        return SystemInfo(
            model: getModelIdentifier(),
            osVersion: osString,
            processor: hardware.processorName,
            memory: memoryString,
            hardware: hardware
        )
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        let bytes = buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    private static func getModelIdentifier() -> String {
        sysctlString("hw.model") ?? ""
    }
}
