import SwiftUI

public struct DiskCategoryItem: Identifiable, Sendable, Hashable {
    public let id: String
    public let labelKey: String
    public let bytes: Int64
    public let color: Color
    public let gradientColors: [Color]
    public let iconName: String
    public let isScanning: Bool
    /// 0...1 fill while this category is still scanning.
    public let scanProgress: Double

    /// Resolved at read time so a language switch updates the legend without a rescan.
    public var label: String {
        labelKey.localized
    }

    public init(
        id: String = UUID().uuidString,
        labelKey: String,
        bytes: Int64,
        color: Color,
        gradientColors: [Color] = [],
        iconName: String = "circle.fill",
        isScanning: Bool = false,
        scanProgress: Double = 0
    ) {
        self.id = id
        self.labelKey = labelKey
        self.bytes = bytes
        self.color = color
        self.gradientColors = gradientColors.isEmpty ? [color.opacity(0.8), color] : gradientColors
        self.iconName = iconName
        self.isScanning = isScanning
        self.scanProgress = min(1, max(0, scanProgress))
    }

    public var formattedValue: String {
        bytes.formattedByteCount()
    }
}
