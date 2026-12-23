import SwiftUI

struct FDAAccessBanner: View {
    @Bindable var permissionsManager: PermissionsManager

    var body: some View {
        if permissionsManager.accessStatus != .full {
            HStack(spacing: 10) {
                Label("scan_incomplete_without_fda".localized, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("fda_banner_open".localized) {
                    permissionsManager.showGuidance = true
                }
                .secondaryGlassButtonStyle()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }
}
