import SwiftUI

enum ResourceModeBannerPolicy {
    static let eligibleSections: Set<NavigationItem> = [
        .cleanup,
        .uninstaller,
        .diskSpace,
        .duplicates
    ]

    /// Pure visibility predicate for the one-time Economy mode banner.
    static func shouldShow(
        selectedItem: NavigationItem,
        mode: ScanResourceMode,
        isAutoAssigned: Bool,
        hasShownBanner: Bool,
        isFDASheetPresented: Bool,
        isUpdateSheetPresented: Bool
    ) -> Bool {
        eligibleSections.contains(selectedItem)
            && isAutoAssigned
            && mode == .economy
            && !hasShownBanner
            && !isFDASheetPresented
            && !isUpdateSheetPresented
    }

    static func message(for hardware: HardwareProfile) -> String {
        guard hardware.isAppleSilicon else {
            return String(
                format: "resource_mode_banner_message_intel".localized,
                hardware.processorName
            )
        }
        return String(
            format: "resource_mode_banner_message".localized,
            hardware.processorName,
            hardware.pCoreCount
        )
    }
}

struct ResourceModeBannerView: View {
    let hardware: HardwareProfile
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "leaf.circle.fill")
                .font(.title3)
                .foregroundStyle(.green)

            Text(ResourceModeBannerPolicy.message(for: hardware))
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button("resource_mode_banner_open_settings".localized, action: onOpenSettings)
                .rowButtonStyle()
                .controlSize(.small)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("close".localized)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.green.opacity(0.09))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.green.opacity(0.22), lineWidth: 1)
                )
        )
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}
