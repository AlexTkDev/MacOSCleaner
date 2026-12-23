import Foundation

public struct OperationBreakdownItem: Codable, Sendable, Equatable {
    public let name: String
    public let bytes: Int64

    public init(name: String, bytes: Int64) {
        self.name = name
        self.bytes = bytes
    }

    public static func make(from operations: [OperationRecord]) -> [OperationBreakdownItem] {
        operations
            .filter { $0.bytesFreed > 0 && !$0.itemPath.isEmpty }
            .map { OperationBreakdownItem(name: $0.itemPath, bytes: $0.bytesFreed) }
            .sorted { $0.bytes > $1.bytes }
    }
}

public struct CleanupTransaction: Identifiable, Codable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let operations: [OperationRecord]
    public let trigger: CleanupRecord.Trigger?
    public let scannedBytes: Int64?
    public let scopeName: String?
    public let breakdown: [OperationBreakdownItem]?

    public init(
        id: UUID,
        timestamp: Date,
        operations: [OperationRecord],
        trigger: CleanupRecord.Trigger? = nil,
        scannedBytes: Int64? = nil,
        scopeName: String? = nil,
        breakdown: [OperationBreakdownItem]? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.operations = operations
        self.trigger = trigger
        self.scannedBytes = scannedBytes
        self.scopeName = scopeName
        self.breakdown = breakdown
    }

    /// New cleanups persist real selected size, scope, and per-operation breakdown.
    public init(
        operations: [OperationRecord],
        trigger: CleanupRecord.Trigger? = nil,
        scannedBytes: Int64? = nil,
        scopeName: String? = nil
    ) {
        let items = OperationBreakdownItem.make(from: operations)
        self.init(
            id: UUID(),
            timestamp: Date(),
            operations: operations,
            trigger: trigger,
            scannedBytes: (scannedBytes ?? 0) > 0 ? scannedBytes : nil,
            scopeName: scopeName,
            breakdown: items.isEmpty ? nil : items
        )
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
        self.operations = try container.decode([OperationRecord].self, forKey: .operations)
        self.trigger = try container.decodeIfPresent(CleanupRecord.Trigger.self, forKey: .trigger)
        self.scannedBytes = try container.decodeIfPresent(Int64.self, forKey: .scannedBytes)
        self.scopeName = try container.decodeIfPresent(String.self, forKey: .scopeName)
        self.breakdown = try container.decodeIfPresent([OperationBreakdownItem].self, forKey: .breakdown)
    }
}
