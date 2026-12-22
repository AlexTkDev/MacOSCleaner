import SwiftUI

// MARK: - Disk Rings Chart View (Apple Watch Activity Rings Style)

public struct DiskRingsChartView: View {
    let items: [DiskCategoryItem]
    let totalUsed: Int64
    let totalDisk: Int64
    let availableDisk: Int64
    let freeDiskBytes: Int64
    let purgeableDisk: Int64
    let volumeSubtitle: String
    let isScanning: Bool
    let completedCategories: Int
    let totalCategories: Int
    let isCleanupRunning: Bool
    let onManageStorage: () -> Void
    let onCleanPurgeable: () -> Void

    @State private var hoveredID: String? = nil
    @State private var selectedID: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        items: [DiskCategoryItem],
        totalUsed: Int64,
        totalDisk: Int64,
        availableDisk: Int64 = 0,
        freeDiskBytes: Int64 = 0,
        purgeableDisk: Int64 = 0,
        volumeSubtitle: String = "",
        isScanning: Bool = false,
        completedCategories: Int = 0,
        totalCategories: Int = 0,
        isCleanupRunning: Bool = false,
        onManageStorage: @escaping () -> Void = {},
        onCleanPurgeable: @escaping () -> Void = {}
    ) {
        self.items = items
        self.totalUsed = totalUsed
        self.totalDisk = totalDisk
        self.availableDisk = availableDisk
        self.freeDiskBytes = freeDiskBytes
        self.purgeableDisk = purgeableDisk
        self.volumeSubtitle = volumeSubtitle
        self.isScanning = isScanning
        self.completedCategories = completedCategories
        self.totalCategories = totalCategories
        self.isCleanupRunning = isCleanupRunning
        self.onManageStorage = onManageStorage
        self.onCleanPurgeable = onCleanPurgeable
    }

    private var displayItems: [DiskCategoryItem] {
        // Keep category order fixed while scanning so live size updates do not reorder rows.
        if isScanning {
            return items
        }
        return items.filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
    }

    private var displayedAvailable: Int64 {
        availableDisk > 0 ? availableDisk : max(0, totalDisk - totalUsed)
    }

    private var usedPercent: Int {
        guard totalDisk > 0 else { return 0 }
        return Int((Double(totalUsed) / Double(totalDisk)) * 100)
    }

    private func formattedCategoryPercent(for bytes: Int64) -> String {
        guard totalUsed > 0, bytes > 0 else { return "0%" }
        let raw = (Double(bytes) / Double(totalUsed)) * 100.0
        let rounded = Int(round(raw))
        if rounded == 0 {
            return "<1%"
        } else {
            return "\(rounded)%"
        }
    }

    private var activeID: String? {
        hoveredID ?? selectedID
    }

    private var hoveredItem: DiskCategoryItem? {
        displayItems.first { $0.id == activeID }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardHeader
            metricsRow
            Divider()
                .opacity(0.35)

            GeometryReader { geo in
                let legendWidth: CGFloat = 250
                let spacing: CGFloat = 20
                let ringSize = min(270, geo.size.height, max(160, geo.size.width - legendWidth - spacing))

                HStack(alignment: .center, spacing: spacing) {
                    legendGrid
                        .frame(width: legendWidth)

                    Spacer(minLength: 8)

                    ringsChart
                        .frame(width: ringSize, height: ringSize)
                        .clipped()
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .padding(.bottom, 4)
        .frame(maxHeight: .infinity)
    }

    // MARK: - Card Header

    private var cardHeader: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "internaldrive.fill")
                    .font(.title3)
                    .foregroundColor(.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("dashboard_disk_usage".localized)
                            .font(.headline)

                        if isScanning {
                            scanningBadge
                                .transition(.opacity)
                        }
                    }

                    if !volumeSubtitle.isEmpty {
                        Text(volumeSubtitle)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: isScanning)

            Spacer(minLength: 8)

            Button(action: onManageStorage) {
                HStack(spacing: 4) {
                    Text("dashboard_manage_storage".localized)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                }
            }
            .rowButtonStyle()
            .controlSize(.small)
            .help("dashboard_manage_storage_help".localized)
        }
    }

    private var metricsRow: some View {
        DiskMetricsRow(
            usedValue: formattedMetric(totalUsed),
            usedPercent: formattedPercent(totalUsed),
            freeValue: formattedMetric(freeDiskBytes),
            freePercent: formattedPercent(freeDiskBytes),
            purgeableValue: formattedMetric(purgeableDisk),
            purgeableSubtitle: "\(formattedPercent(purgeableDisk)) · \("dashboard_reclaimable".localized)",
            availableValue: formattedMetric(displayedAvailable),
            availableSubtitle: "\(formattedPercent(displayedAvailable)) \("dashboard_total_free".localized)",
            purgeableBytes: purgeableDisk,
            isCleanupRunning: isCleanupRunning,
            onCleanPurgeable: onCleanPurgeable
        )
    }

    private func formattedMetric(_ bytes: Int64) -> String {
        totalDisk > 0 ? bytes.formattedByteCount() : "—"
    }

    private func formattedPercent(_ bytes: Int64) -> String {
        let value = DiskSpaceMetrics.percent(of: bytes, total: totalDisk)
        let number = value.formatted(
            .number
                .precision(.fractionLength(1))
                .locale(LanguageManager.shared.currentLocale)
        )
        return "\(number)%"
    }

    private var scanningBadge: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isScanning || reduceMotion)) { timeline in
            let pulse = reduceMotion
                ? 0.9
                : 0.45 + 0.55 * (0.5 + 0.5 * sin(timeline.date.timeIntervalSince1970 * 4.0))

            HStack(spacing: 6) {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 6, height: 6)
                    .opacity(pulse)

                Text("disk_analyzer_scanning".localized)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(.accentColor)

                if totalCategories > 0 {
                    Text("\(completedCategories)/\(totalCategories)")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundColor(.accentColor.opacity(0.85))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(Color.accentColor.opacity(0.12))
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.accentColor.opacity(0.25), lineWidth: 1)
            )
        }
    }

    // MARK: - Rings Chart

    private var ringsChart: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let centerHoleRadius: CGFloat = 31
            let availableRadius = (size / 2) - centerHoleRadius
            let ringCount = CGFloat(max(1, displayItems.count))
            let spacing: CGFloat = 3.0
            let ringWidth = max(10, min(30, (availableRadius - spacing * ringCount) / ringCount))

            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isScanning || reduceMotion)) { timeline in
                let elapsed = timeline.date.timeIntervalSince1970

                ZStack {
                    ringCenterContent(centerHoleRadius: centerHoleRadius)

                    ForEach(Array(displayItems.enumerated()), id: \.element.id) { index, item in
                        let radius = (size / 2) - CGFloat(index) * (ringWidth + spacing) - ringWidth / 2
                        ringRow(
                            index: index,
                            item: item,
                            radius: radius,
                            ringWidth: ringWidth,
                            elapsed: elapsed
                        )
                    }
                }
                .frame(width: size, height: size)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
        }
    }

    @ViewBuilder
    private func ringCenterContent(centerHoleRadius: CGFloat) -> some View {
        ZStack {
            if isScanning && totalCategories > 0 && hoveredItem == nil {
                let scanFraction = CGFloat(completedCategories) / CGFloat(totalCategories)
                let innerDiameter = max(20, (centerHoleRadius * 2) - 4)
                Circle()
                    .stroke(Color.accentColor.opacity(0.16), lineWidth: 2.5)
                    .frame(width: innerDiameter, height: innerDiameter)
                Circle()
                    .trim(from: 0, to: max(0.04, scanFraction))
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .frame(width: innerDiameter, height: innerDiameter)
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.35, dampingFraction: 0.8), value: scanFraction)
            }

            VStack(spacing: 1) {
                if let hovered = hoveredItem {
                    let valueText = hovered.isScanning && hovered.bytes == 0
                        ? "..."
                        : formattedCategoryPercent(for: hovered.bytes)
                    Text(valueText)
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(hovered.color)
                        .transition(.opacity)
                    Text(hovered.label)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: centerHoleRadius * 1.6)
                        .transition(.opacity)
                } else {
                    Text("\(usedPercent)%")
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.primary)
                        .transition(.opacity)
                    Text("dashboard_used".localized)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.secondary.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: centerHoleRadius * 1.6)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.15), value: activeID)
        }
    }

    private func ringRow(
        index: Int,
        item: DiskCategoryItem,
        radius: CGFloat,
        ringWidth: CGFloat,
        elapsed: TimeInterval
    ) -> some View {
        let progress = totalUsed > 0 ? max(0.015, Double(item.bytes) / Double(totalUsed)) : 0.0
        let isHovered = activeID == item.id
        let isDimmed = activeID != nil && !isHovered

        return ZStack {
            Circle()
                .stroke(item.color.opacity(item.isScanning ? 0.16 : 0.12), lineWidth: ringWidth)

            if item.isScanning {
                if item.bytes > 0 && totalUsed > 0 {
                    let liveProgress = min(1.0, max(0.02, Double(item.bytes) / Double(totalUsed)))
                    Circle()
                        .trim(from: 0, to: CGFloat(liveProgress))
                        .stroke(
                            LinearGradient(colors: item.gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing),
                            style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .opacity(0.65)
                        .animation(.easeOut(duration: 0.25), value: liveProgress)
                }

                if !reduceMotion {
                    scanningRingSweep(index: index, item: item, ringWidth: ringWidth, elapsed: elapsed)
                }
            } else {
                Circle()
                    .trim(from: 0, to: CGFloat(progress))
                    .stroke(
                        LinearGradient(colors: item.gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: isHovered ? item.color.opacity(0.65) : item.color.opacity(0.15), radius: isHovered ? 5 : 1, x: 0, y: 1)
                    .animation(.spring(response: 0.5, dampingFraction: 0.82), value: progress)
            }
        }
        .frame(width: max(10, radius * 2), height: max(10, radius * 2))
        .opacity(isDimmed ? 0.35 : 1.0)
        .scaleEffect(isHovered ? 1.03 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isHovered)
        .contentShape(Circle().stroke(lineWidth: ringWidth + 4))
        .onHover { hover in
            withAnimation(.easeInOut(duration: 0.15)) {
                hoveredID = hover ? item.id : nil
            }
        }
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.15)) {
                selectedID = (selectedID == item.id) ? nil : item.id
            }
        }
    }

    private func scanningRingSweep(
        index: Int,
        item: DiskCategoryItem,
        ringWidth: CGFloat,
        elapsed: TimeInterval
    ) -> some View {
        let sweepAngle = (elapsed * (95 + Double(index) * 18) + Double(index) * 55).truncatingRemainder(dividingBy: 360)
        return Circle()
            .trim(from: 0, to: 0.18)
            .stroke(
                AngularGradient(
                    gradient: Gradient(colors: [
                        item.color.opacity(0.0),
                        (item.gradientColors.first ?? item.color).opacity(0.45),
                        item.gradientColors.last ?? item.color
                    ]),
                    center: .center,
                    startAngle: .degrees(0),
                    endAngle: .degrees(65)
                ),
                style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
            )
            .rotationEffect(.degrees(sweepAngle))
    }

    // MARK: - Legend Grid (Single Column Left Layout)

    private var legendGrid: some View {
        VStack(spacing: 6) {
            ForEach(displayItems) { item in
                legendCard(item: item)
            }
        }
    }

    private func legendCard(item: DiskCategoryItem) -> some View {
        let isHovered = activeID == item.id
        let isDimmed = activeID != nil && !isHovered
        let pctString = formattedCategoryPercent(for: item.bytes)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(LinearGradient(colors: item.gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 24, height: 24)
                    .overlay(
                        Image(systemName: item.iconName)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(item.label)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Spacer(minLength: 0)

                        if item.isScanning {
                            if reduceMotion {
                                Circle()
                                    .fill(item.color.opacity(0.75))
                                    .frame(width: 7, height: 7)
                            } else {
                                ProgressView()
                                    .controlSize(.mini)
                                    .scaleEffect(0.65)
                                    .frame(width: 14, height: 14)
                            }
                        } else {
                            Text(pctString)
                                .font(.subheadline)
                                .fontWeight(.bold)
                                .monospacedDigit()
                                .foregroundColor(isHovered ? item.color : .primary)
                        }
                    }

                    if item.isScanning && item.bytes == 0 {
                        Text("disk_analyzer_scanning".localized)
                            .font(.caption)
                            .foregroundColor(.secondary.opacity(0.75))
                            .lineLimit(1)
                    } else {
                        Text(item.formattedValue)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundColor(.secondary.opacity(0.95))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }

            if item.isScanning {
                scanningBar(color: item.color)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .opacity(isDimmed ? 0.4 : 1.0)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? item.color.opacity(0.22) : Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isHovered ? item.color.opacity(0.65) : Color.white.opacity(0.09), lineWidth: 1)
        )
        .animation(.easeInOut(duration: 0.2), value: item.isScanning)
        .contentShape(Rectangle())
        .onHover { isHover in
            withAnimation(.easeInOut(duration: 0.15)) {
                hoveredID = isHover ? item.id : nil
            }
        }
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.15)) {
                selectedID = (selectedID == item.id) ? nil : item.id
            }
        }
    }

    private func scanningBar(color: Color) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isScanning || reduceMotion)) { timeline in
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let barWidth = width * 0.42
                let phase = reduceMotion
                    ? 0.3
                    : (timeline.date.timeIntervalSince1970 * 0.75).truncatingRemainder(dividingBy: 1.0)
                let offsetX = (width + barWidth) * CGFloat(phase) - barWidth

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(color.opacity(0.15))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [color.opacity(0.15), color.opacity(0.85), color.opacity(0.15)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: reduceMotion ? width * 0.35 : barWidth)
                        .offset(x: reduceMotion ? 0 : offsetX)
                }
                .clipShape(Capsule())
            }
            .frame(height: 2)
        }
    }
}

// MARK: - Disk Metrics Row

private struct DiskMetricsRow: View {
    let usedValue: String
    let usedPercent: String
    let freeValue: String
    let freePercent: String
    let purgeableValue: String
    let purgeableSubtitle: String
    let availableValue: String
    let availableSubtitle: String
    let purgeableBytes: Int64
    let isCleanupRunning: Bool
    let onCleanPurgeable: () -> Void

    @State private var isCleanHovered = false

    var body: some View {
        // Ideal width of the 4-across row is the content width; fall back to 2×2 when it does not fit.
        ViewThatFits(in: .horizontal) {
            DiskMetricsWideLayout(spacing: 8) {
                usedCard(expands: true)
                freeCard(expands: true)
                purgeableCard(expands: true)
                availableCard(expands: true)
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8),
                ],
                spacing: 8
            ) {
                usedCard(expands: true)
                freeCard(expands: true)
                purgeableCard(expands: true)
                availableCard(expands: true)
            }
        }
    }

    private func usedCard(expands: Bool) -> some View {
        DiskMetricCard(
            color: .accentColor,
            title: "dashboard_used".localized,
            value: usedValue,
            subtitle: usedPercent,
            expands: expands
        )
    }

    private func freeCard(expands: Bool) -> some View {
        DiskMetricCard(
            color: .green,
            title: "dashboard_free".localized,
            value: freeValue,
            subtitle: freePercent,
            helpText: "dashboard_free_help".localized,
            expands: expands
        )
    }

    private func purgeableCard(expands: Bool) -> some View {
        DiskMetricCard(
            color: .orange,
            title: "dashboard_purgeable".localized,
            value: purgeableValue,
            subtitle: purgeableSubtitle,
            helpText: "dashboard_purgeable_help".localized,
            expands: expands
        ) {
            cleanControl
        }
    }

    private func availableCard(expands: Bool) -> some View {
        DiskMetricCard(
            color: .teal,
            title: "dashboard_available".localized,
            value: availableValue,
            subtitle: availableSubtitle,
            helpText: "dashboard_available_help".localized,
            expands: expands
        )
    }

    private var canCleanPurgeable: Bool {
        purgeableBytes > 0 && !isCleanupRunning
    }

    @ViewBuilder
    private var cleanControl: some View {
        if isCleanupRunning {
            ProgressView()
                .controlSize(.small)
                .frame(width: 44, height: 22)
        } else {
            Button(action: onCleanPurgeable) {
                Text("dashboard_clean".localized)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(isCleanHovered && canCleanPurgeable ? 0.12 : 0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canCleanPurgeable)
            .opacity(canCleanPurgeable ? 1 : 0.45)
            .onHover { isCleanHovered = $0 }
            .help("dashboard_clean_help".localized)
        }
    }
}

// MARK: - Disk Metric Card

private struct DiskMetricCard<Trailing: View>: View {
    let color: Color
    let title: String
    let value: String
    let subtitle: String
    var helpText: String? = nil
    var hasTrailing: Bool = true
    var expands: Bool = true
    @ViewBuilder var trailing: () -> Trailing

    init(
        color: Color,
        title: String,
        value: String,
        subtitle: String,
        helpText: String? = nil,
        hasTrailing: Bool = true,
        expands: Bool = true,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.color = color
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.helpText = helpText
        self.hasTrailing = hasTrailing
        self.expands = expands
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(color)
                        .frame(width: 7, height: 7)

                    Text("\(title):")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    Text(value)
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundColor(.primary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Text(subtitle)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.leading, 12)
            }

            if hasTrailing {
                Spacer(minLength: 8)
                trailing()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: expands ? .infinity : nil, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5)
        )
        .modifier(OptionalHelpModifier(text: helpText))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title), \(value), \(subtitle)")
    }
}

private struct OptionalHelpModifier: ViewModifier {
    let text: String?

    func body(content: Content) -> some View {
        if let text, !text.isEmpty {
            content.help(text)
        } else {
            content
        }
    }
}

private extension DiskMetricCard where Trailing == EmptyView {
    init(
        color: Color,
        title: String,
        value: String,
        subtitle: String,
        helpText: String? = nil,
        expands: Bool = true
    ) {
        self.init(
            color: color,
            title: title,
            value: value,
            subtitle: subtitle,
            helpText: helpText,
            hasTrailing: false,
            expands: expands,
            trailing: { EmptyView() }
        )
    }
}

/// Reports content width as the ideal size so `ViewThatFits` can reject a clipped 4-across row.
private struct DiskMetricsWideLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let contentWidth = ideal.map(\.width).reduce(0, +) + spacing * CGFloat(max(subviews.count - 1, 0))
        let height = ideal.map(\.height).max() ?? 0
        guard let proposed = proposal.width else {
            return CGSize(width: contentWidth, height: height)
        }
        return CGSize(width: max(proposed, contentWidth), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let contentWidth = ideal.map(\.width).reduce(0, +) + spacing * CGFloat(max(subviews.count - 1, 0))
        let extra = max(0, bounds.width - contentWidth)
        let extraEach = subviews.isEmpty ? 0 : extra / CGFloat(subviews.count)
        var x = bounds.minX
        for (index, subview) in subviews.enumerated() {
            let width = ideal[index].width + extraEach
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
            x += width + spacing
        }
    }
}
