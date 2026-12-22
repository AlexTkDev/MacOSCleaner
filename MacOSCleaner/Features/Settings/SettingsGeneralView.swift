import SwiftUI
import UserNotifications

struct SettingsGeneralView: View {
    @Bindable var settings: AppSettings
    let permissionsManager: PermissionsManager
    @Binding var availableUpdate: AvailableUpdate?
    let onForget: () -> Void

    @State private var isCheckingForUpdates = false
    @State private var hasCheckedForUpdates = false
    @State private var showResetConfirmation = false
    @State private var showInstructionSheet = false
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var maintenanceService = SystemMaintenanceService()
    @State private var touchIDCommandCopied = false
    @State private var copyHintTask: Task<Void, Never>?
    @State private var maintenanceAlertMessage: String? = nil
    @State private var showMaintenanceAlert = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                fullDiskAccessCard
                appearanceCard
                systemMaintenanceCard
                notificationsCard
                updatesCard
                resetCard
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear {
            updateNotificationStatus()
            maintenanceService.refreshTouchIDStatus()
        }
        .onDisappear {
            copyHintTask?.cancel()
            copyHintTask = nil
        }
        .sheet(isPresented: $showInstructionSheet) {
            PermissionsView(permissionsManager: permissionsManager)
        }
        .alert("error".localized, isPresented: $showMaintenanceAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            if let msg = maintenanceAlertMessage {
                Text(msg)
            }
        }
        .confirmationDialog(
            "settings_reset_confirm_title".localized,
            isPresented: $showResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("settings_reset_confirm_button".localized, role: .destructive) {
                settings.resetAll()
                onForget()
            }
            Button("cancel".localized, role: .cancel) { }
        } message: {
            Text("settings_reset_confirm_message".localized)
        }
    }

    private var appearanceCard: some View {
        GlassCard(
            header: {
                SettingsSectionHeader("settings_appearance_language".localized, subtitle: "settings_appearance_language_sub".localized, iconName: "gearshape.fill", iconColor: .gray)
            },
            content: {
                VStack(spacing: 12) {
                    SettingsLabeledControl(
                        "settings_language".localized,
                        subtitle: "settings_language_sub".localized
                    ) {
                        Picker("", selection: $settings.language) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text(lang.displayName).tag(lang)
                            }
                        }
                        .labelsHidden()
                    }

                    SettingsDivider()

                    SettingsLabeledControl(
                        "settings_theme".localized,
                        subtitle: "settings_theme_sub".localized
                    ) {
                        GlassPillPicker(
                            items: AppTheme.allCases,
                            selection: $settings.theme,
                            surface: .content,
                            label: { $0.localizedName }
                        )
                    }
                }
            }
        )
    }

    private var updatesCard: some View {
        GlassCard(
            header: {
                SettingsSectionHeader("settings_software_updates".localized, subtitle: "settings_software_updates_sub".localized, iconName: "arrow.clockwise.circle.fill", iconColor: .blue)
            },
            content: {
                VStack(alignment: .leading, spacing: 12) {
                    SettingsLabeledControl(
                        "settings_current_version".localized,
                        subtitle: "v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.2.0")"
                    ) {
                        if isCheckingForUpdates {
                            ProgressView().controlSize(.small)
                        } else if let update = availableUpdate {
                            Button(String(format: "update.available".localized, update.version)) {
                                UpdatePromptController.open(update)
                            }
                            .rowButtonStyle(prominent: true, tint: .orange)
                        } else {
                            Button(hasCheckedForUpdates ? "update.up_to_date".localized : "update.check".localized) {
                                Task {
                                    isCheckingForUpdates = true
                                    availableUpdate = await UpdateChecker().checkForUpdate()
                                    hasCheckedForUpdates = true
                                    isCheckingForUpdates = false
                                }
                            }
                            .rowButtonStyle(prominent: true, tint: hasCheckedForUpdates ? .green : .accentColor)
                        }
                    }

                    SettingsDivider()

                    SettingsToggleRow(
                        "settings_auto_check_updates".localized,
                        subtitle: "settings_auto_check_updates_sub".localized,
                        isOn: $settings.automaticallyCheckForUpdates
                    )
                }
            }
        )
    }

    private var resetCard: some View {
        GlassCard(
            header: {
                SettingsSectionHeader("settings_data".localized, subtitle: "settings_forget_description".localized, iconName: "arrow.counterclockwise.circle.fill", iconColor: .red)
            },
            content: {
                SettingsActionRow(
                    "settings_forget_everything".localized,
                    subtitle: "settings_forget_description".localized,
                    iconName: "trash",
                    buttonTitle: "settings_reset_button".localized,
                    buttonIcon: "trash.fill",
                    isDestructive: true
                ) {
                    showResetConfirmation = true
                }
            },
            isDestructive: true
        )
    }

    private var fullDiskAccessCard: some View {
        GlassCard(
            header: {
                SettingsSectionHeader("settings_fda_title".localized, subtitle: "settings_permissions_sub".localized, iconName: "shield.lefthalf.filled", iconColor: permissionsManager.hasFullDiskAccess ? .green : .orange)
            },
            content: {
                VStack(alignment: .leading, spacing: 12) {
                    SettingsLabeledControl(
                        "permissions.full_disk_access".localized,
                        subtitle: "settings_fda_body".localized
                    ) {
                        StatusPill(
                            permissionsManager.hasFullDiskAccess ? "status_granted".localized : "status_required".localized,
                            iconName: permissionsManager.hasFullDiskAccess ? "checkmark.circle.fill" : "exclamationmark.circle.fill",
                            style: permissionsManager.hasFullDiskAccess ? .success : .error,
                            size: .small
                        )
                    }

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            fdaButtons
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            fdaButtons
                        }
                    }

                    if case .partial = permissionsManager.accessStatus {
                        fdaScopeMatrix
                    }

                    if !permissionsManager.hasFullDiskAccess {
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
                }
            }
        )
    }

    @ViewBuilder
    private var fdaButtons: some View {
        Button("settings_open_privacy_settings".localized) {
            permissionsManager.openFullDiskAccessSettings()
        }
        .rowButtonStyle(prominent: true, tint: .accentColor)

        Button("settings_check_status".localized) {
            permissionsManager.refresh()
        }
        .rowButtonStyle()

        if !permissionsManager.hasFullDiskAccess {
            Button("startup_show_in_finder".localized) {
                permissionsManager.revealCurrentAppInFinder()
            }
            .rowButtonStyle()
        }

        Button("settings_permission_guide".localized) {
            showInstructionSheet = true
        }
        .rowButtonStyle()
    }

    private var fdaScopeMatrix: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("fda_matrix_title".localized)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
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
        }
    }

    private var notificationsCard: some View {
        GlassCard(
            header: {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("settings_notifications".localized)
                            .font(.headline)
                        Spacer(minLength: 8)
                        StatusPill(
                            notificationStatus == .authorized ? "status_granted".localized : "status_disabled".localized,
                            style: notificationStatus == .authorized ? .success : .neutral
                        )
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("settings_notifications".localized)
                            .font(.headline)
                        StatusPill(
                            notificationStatus == .authorized ? "status_granted".localized : "status_disabled".localized,
                            style: notificationStatus == .authorized ? .success : .neutral
                        )
                    }
                }
            },
            content: {
                VStack(alignment: .leading, spacing: 12) {
                    SettingsToggleRow(
                        "settings_notifications_enable".localized,
                        subtitle: "settings_notifications_enable_sub".localized,
                        isOn: $settings.showNotifications
                    )

                    if notificationStatus == .denied {
                        SettingsDivider()
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .center, spacing: 12) {
                                Text("settings_notifications_denied_body".localized)
                                    .font(.caption)
                                    .foregroundStyle(.red)
                                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                                Button("settings_open_settings".localized) {
                                    NotificationManager.shared.openNotificationSettings()
                                }
                                .rowButtonStyle()
                                .fixedSize()
                                .layoutPriority(1)
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                Text("settings_notifications_denied_body".localized)
                                    .font(.caption)
                                    .foregroundStyle(.red)
                                Button("settings_open_settings".localized) {
                                    NotificationManager.shared.openNotificationSettings()
                                }
                                .rowButtonStyle()
                            }
                        }
                    }
                }
            }
        )
    }

    private var systemMaintenanceCard: some View {
        GlassCard(
            header: {
                SettingsSectionHeader(
                    "settings_system_maintenance_title".localized,
                    subtitle: "settings_system_maintenance_sub".localized,
                    iconName: "wrench.and.screwdriver.fill",
                    iconColor: .indigo
                )
            },
            content: {
                VStack(spacing: 12) {
                    // Touch ID for sudo
                    // SIP on macOS 26 blocks writing /private/etc/pam.d/sudo_local even as root via AppleScript.
                    // The only reliable method is to have the user run the command themselves in Terminal.
                    if maintenanceService.isTouchIDHardwareAvailable {
                        VStack(alignment: .leading, spacing: 8) {
                            SettingsLabeledControl(
                                "settings_touchid_sudo_title".localized,
                                subtitle: "settings_touchid_sudo_sub".localized
                            ) {
                                if maintenanceService.isTouchIDForSudoEnabled {
                                    StatusPill(
                                        "settings_touchid_sudo_enabled".localized,
                                        iconName: "checkmark.circle.fill",
                                        style: .success,
                                        size: .small
                                    )
                                } else {
                                    HStack(spacing: 8) {
                                        Button {
                                            let cmd = touchIDEnableCommand
                                            NSPasteboard.general.clearContents()
                                            NSPasteboard.general.setString(cmd, forType: .string)
                                            touchIDCommandCopied = true
                                            copyHintTask?.cancel()
                                            copyHintTask = Task {
                                                try? await Task.sleep(for: .seconds(2))
                                                guard !Task.isCancelled else { return }
                                                touchIDCommandCopied = false
                                            }
                                        } label: {
                                            Label(
                                                touchIDCommandCopied
                                                    ? "settings_touchid_sudo_copied".localized
                                                    : "settings_touchid_sudo_copy_cmd".localized,
                                                systemImage: touchIDCommandCopied ? "checkmark" : "doc.on.doc"
                                            )
                                        }
                                        .rowButtonStyle()

                                        Button {
                                            maintenanceService.refreshTouchIDStatus()
                                        } label: {
                                            Label(
                                                "settings_touchid_sudo_check_status".localized,
                                                systemImage: "arrow.clockwise"
                                            )
                                        }
                                        .rowButtonStyle()
                                    }
                                }
                            }
                            if !maintenanceService.isTouchIDForSudoEnabled {
                                Text("settings_touchid_sudo_hint".localized)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        SettingsDivider()
                    }

                    // Spotlight Reindexing
                    SettingsLabeledControl(
                        "settings_spotlight_reindex_title".localized,
                        subtitle: "settings_spotlight_reindex_sub".localized
                    ) {
                        HStack(spacing: 8) {
                            if let status = maintenanceService.spotlightStatusMessage {
                                Text(status)
                                    .font(.caption)
                                    .foregroundStyle(.green)
                            }
                            Button {
                                reindexSpotlight()
                            } label: {
                                HStack(spacing: 6) {
                                    if maintenanceService.isReindexingSpotlight {
                                        ProgressView()
                                            .controlSize(.small)
                                    }
                                    Text(maintenanceService.isReindexingSpotlight
                                         ? "settings_spotlight_reindexing".localized
                                         : "settings_spotlight_reindex_button".localized)
                                }
                                .frame(minWidth: 140)
                            }
                            .rowButtonStyle(prominent: true, tint: .accentColor)
                            .disabled(maintenanceService.isReindexingSpotlight)
                        }
                    }

                    SettingsDivider()

                    // Gatekeeper Assessment Cache Purge
                    SettingsLabeledControl(
                        "settings_spctl_purge_title".localized,
                        subtitle: "settings_spctl_purge_sub".localized
                    ) {
                        HStack(spacing: 8) {
                            if let status = maintenanceService.assessmentCacheStatusMessage {
                                Text(status)
                                    .font(.caption)
                                    .foregroundStyle(.green)
                            }
                            Button {
                                purgeAssessmentCache()
                            } label: {
                                HStack(spacing: 6) {
                                    if maintenanceService.isPurgingAssessmentCache {
                                        ProgressView()
                                            .controlSize(.small)
                                    }
                                    Text(maintenanceService.isPurgingAssessmentCache
                                         ? "settings_spctl_purging".localized
                                         : "settings_spctl_purge_button".localized)
                                }
                                .frame(minWidth: 140)
                            }
                            .rowButtonStyle(prominent: true, tint: .accentColor)
                            .disabled(maintenanceService.isPurgingAssessmentCache)
                        }
                    }
                }
            }
        )
    }

    // The command that enables Touch ID for sudo.
    // /private/etc/pam.d is SIP-protected on macOS 26: cannot be written by any sandboxed process,
    // even with root via AppleScript. User must run this in Terminal directly.
    private var touchIDEnableCommand: String {
        "sudo cp /etc/pam.d/sudo_local.template /etc/pam.d/sudo_local && sudo sed -i '' 's/^#auth/auth/' /etc/pam.d/sudo_local"
    }

    private func reindexSpotlight() {
        Task {
            do {
                try await maintenanceService.rebuildSpotlightIndex()
            } catch {
                maintenanceAlertMessage = error.localizedDescription
                showMaintenanceAlert = true
            }
        }
    }

    private func purgeAssessmentCache() {
        Task {
            do {
                try await maintenanceService.purgeAssessmentCache()
            } catch {
                maintenanceAlertMessage = error.localizedDescription
                showMaintenanceAlert = true
            }
        }
    }

    private func updateNotificationStatus() {
        Task {
            let status = await NotificationManager.shared.checkAuthorizationStatus()
            await MainActor.run {
                notificationStatus = status
            }
        }
    }
}
