import SwiftUI

struct PermissionsView: View {
    @Bindable var permissionsManager: PermissionsManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GlassEffectContainer {
            VStack(spacing: 0) {
                headerSection

                VStack(alignment: .leading, spacing: 14) {
                    statusCard
                    if case .partial = permissionsManager.accessStatus {
                        fdaScopeMatrix
                    }
                    dragAppCard
                    instructionsCard
                    actionButtons
                }
                .padding(20)

                dismissBar
            }
            .frame(width: 520)
            .fixedSize(horizontal: false, vertical: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissionsManager.refresh()
            if permissionsManager.hasFullDiskAccess {
                dismiss()
            }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "lock.shield")
                .font(.system(size: 40))
                .foregroundColor(.white)

            VStack(alignment: .leading, spacing: 4) {
                Text("permissions_title".localized)
                    .font(.title2)
                    .fontWeight(.bold)
                Text("permissions_subtitle".localized)
                    .font(.subheadline)
                    .opacity(0.85)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundColor(.white.opacity(0.7))
            }
            .buttonStyle(.plain)
            .help("close".localized)
        }
        .foregroundColor(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background {
            LinearGradient(
                colors: [
                    .accentColor.opacity(colorScheme == .dark ? 0.8 : 0.65),
                    .accentColor.opacity(colorScheme == .dark ? 0.3 : 0.15),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    // MARK: - Status Card

    private var statusCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "externaldrive.badge.checkmark")
                .font(.title2)
                .foregroundColor(permissionsManager.hasFullDiskAccess ? .green : .orange)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("permissions.full_disk_access".localized)
                        .font(.headline)
                    Spacer()
                    statusBadge(isGranted: permissionsManager.hasFullDiskAccess)
                }
                Text("permissions_fda_description".localized)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 12)
    }

    private var fdaScopeMatrix: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("fda_matrix_title".localized)
                .font(.headline)
            ForEach(FDAScope.allCases) { scope in
                let granted = permissionsManager.grantedScopes.contains(scope)
                let denied = permissionsManager.deniedScopes.contains(scope)
                if granted || denied {
                    HStack {
                        Image(systemName: granted ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(granted ? Color.green : Color.orange)
                        Text(scope.localizationKey.localized)
                            .font(.caption)
                        Spacer()
                        Text(granted ? "status_granted".localized : "status_required".localized)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Button("permissions_open_settings".localized) {
                permissionsManager.openFullDiskAccessSettings()
            }
            .rowButtonStyle()
        }
        .padding(14)
        .glassCard(cornerRadius: 12)
    }

    // MARK: - Drag App Card

    private var dragAppCard: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(Bundle.main.bundleURL.lastPathComponent)
                        .font(.subheadline.weight(.semibold))
                    Text("permissions_drag_hint".localized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Image(systemName: "hand.draw")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .help(Bundle.main.bundleURL.path)
            .draggable(Bundle.main.bundleURL)

            Button {
                permissionsManager.revealCurrentAppInFinder()
            } label: {
                Label("startup_show_in_finder".localized, systemImage: "folder")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .rowButtonStyle()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 12)
    }

    // MARK: - Instructions Card

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("permissions_instructions_title".localized)
                .font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                instructionStep(number: 1, text: "permissions_step1".localized)
                instructionStep(number: 2, text: "permissions_step2".localized)
                instructionStep(number: 3, text: "permissions_step3".localized)
                instructionStep(number: 4, text: "permissions_step4".localized)
            }

            Divider()
                .opacity(0.5)

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.top, 1)
                Text("permissions_update_tip".localized)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 12)
    }

    // MARK: - Buttons

    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button {
                permissionsManager.openFullDiskAccessSettings()
            } label: {
                Label("permissions_open_settings".localized, systemImage: "gear")
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
            }
            .glassButtonStyle()
            .controlSize(.large)

            Button {
                permissionsManager.refresh()
            } label: {
                Label("permissions_check_status".localized, systemImage: "arrow.clockwise")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
            }
            .glassButtonStyle()
            .controlSize(.large)
        }
    }

    private var dismissBar: some View {
        HStack {
            Button("permissions_dismiss_temp".localized) {
                permissionsManager.dismissGuidanceTemporarily()
                dismiss()
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundColor(.secondary)

            Spacer()

            Button("permissions_dismiss_permanent".localized) {
                GlassOverlayManager.shared.showAlert(
                    title: "permissions_warning_title".localized,
                    message: "permissions_warning_message".localized,
                    type: .warning,
                    primaryButtonTitle: "permissions_warning_confirm".localized,
                    primaryAction: {
                        permissionsManager.dismissGuidancePermanently()
                        dismiss()
                    }
                )
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - Components

    private func statusBadge(isGranted: Bool) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(isGranted ? Color.green : Color.orange)
                .frame(width: 6, height: 6)

            Text(isGranted ? "permissions_status_granted".localized : "permissions_status_required".localized)
                .font(.caption2)
                .fontWeight(.medium)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(isGranted ? Color.green.opacity(0.12) : Color.orange.opacity(0.12))
        .cornerRadius(6)
    }

    private func instructionStep(number: Int, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundColor(.accentColor)
                .frame(width: 18, height: 18)
                .background(Color.accentColor.opacity(0.15))
                .clipShape(Circle())

            Text(text)
                .font(.callout)
                .foregroundColor(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    let manager = PermissionsManager()
    manager.showGuidance = true
    return PermissionsView(permissionsManager: manager)
}
