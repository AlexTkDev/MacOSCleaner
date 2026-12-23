import SwiftUI
import AppKit

struct SettingsCleanupView: View {
    @Bindable var settings: AppSettings
    @State private var trashManager = TrashManager()

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    scanPerformanceSection
                        .id("scanPerformance")
                    scanSection
                        .id("uninstallerScanMode")
                    exclusionsSection
                    deletionSection
                        .id("emptyTrash")
                }
                .padding(20)
            }
            .onAppear {
                scrollIfRequested(proxy: proxy)
            }
            .onChange(of: settings.pendingSettingsNavigation) { _, _ in
                scrollIfRequested(proxy: proxy)
            }
        }
    }

    private func scrollIfRequested(proxy: ScrollViewProxy) {
        let target: String?
        switch settings.pendingSettingsNavigation {
        case .cleanupScanPerformance: target = "scanPerformance"
        case .cleanupTrash: target = "emptyTrash"
        case .uninstallerScanMode: target = "uninstallerScanMode"
        case nil: target = nil
        }
        guard let target else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            proxy.scrollTo(target, anchor: .top)
        }
        settings.pendingSettingsNavigation = nil
    }

    private var scanPerformanceSection: some View {
        let recommended = settings.recommendedResourceMode
        let modeBinding = Binding<ScanResourceMode>(
            get: { settings.scanResourceMode },
            set: { settings.selectScanResourceMode($0) }
        )

        return GlassCard(
            header: {
                SettingsSectionHeader(
                    "settings_scan_perf_title".localized,
                    subtitle: "settings_scan_perf_sub".localized,
                    iconName: "gauge.with.dots.needle.33percent",
                    iconColor: .green
                )
            },
            content: {
                VStack(alignment: .leading, spacing: 14) {
                    SettingsLabeledControl(
                        "settings_scan_perf_mode_label".localized,
                        subtitle: "settings_scan_perf_mode_sub".localized
                    ) {
                        GlassPillPicker(
                            items: ScanResourceMode.allCases,
                            selection: modeBinding,
                            surface: .content,
                            label: { $0.localizedName }
                        )
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(ScanResourceMode.allCases) { mode in
                            let isSelected = settings.scanResourceMode == mode
                            let tintColor: Color = switch mode {
                            case .economy: .green
                            case .power: .orange
                            }

                            Button {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    settings.selectScanResourceMode(mode)
                                }
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isSelected ? tintColor : Color.secondary)
                                        .font(.subheadline)
                                        .padding(.top, 2)

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(mode.localizedName)
                                                .font(.callout.weight(.medium))
                                                .foregroundStyle(isSelected ? .primary : .secondary)

                                            if mode == recommended {
                                                Text("settings_scan_perf_recommended".localized)
                                                    .font(.caption2.bold())
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.green.opacity(0.15))
                                                    .foregroundStyle(.green)
                                                    .clipShape(Capsule())
                                            }
                                        }

                                        Text(mode.localizedDescription)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(isSelected ? Color.primary.opacity(0.04) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }

                    if settings.scanResourceMode == .power && recommended == .economy {
                        let warningKey = settings.hardwareProfile.isAppleSilicon
                            ? "settings_scan_perf_power_warning"
                            : "settings_scan_perf_power_warning_intel"
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .padding(.top, 1)
                            Text(warningKey.localized)
                                .font(.caption)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    SettingsDivider()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("settings_scan_perf_limits_title".localized)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        limitationRow("settings_scan_perf_limit_disk".localized)
                        limitationRow("settings_scan_perf_limit_fda".localized)
                        limitationRow("settings_scan_perf_limit_next_scan".localized)
                    }
                }
            }
        )
    }

    private func limitationRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text("•")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var scanSection: some View {
        GlassCard(
            header: {
                SettingsSectionHeader("settings_scan_config".localized, subtitle: "settings_scan_config_sub".localized, iconName: "slider.horizontal.3", iconColor: .teal)
            },
            content: {
                VStack(alignment: .leading, spacing: 14) {
                    SettingsLabeledControl(
                        "scan_mode".localized,
                        subtitle: "settings_scan_mode_sub".localized
                    ) {
                        GlassPillPicker(
                            items: ScanMode.allCases,
                            selection: $settings.uninstallerScanMode,
                            surface: .content,
                            label: { $0.localizedName }
                        )
                    }

                    // Detailed mode descriptions
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(ScanMode.allCases) { mode in
                            let isSelected = settings.uninstallerScanMode == mode
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isSelected ? (mode == .safe ? Color.blue : Color.green) : Color.secondary)
                                    .font(.subheadline)
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(mode.localizedName)
                                            .font(.callout.weight(.medium))
                                            .foregroundStyle(isSelected ? .primary : .secondary)

                                        if mode == .balanced {
                                            Text("scan_mode.balanced.default".localized)
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.green.opacity(0.15))
                                                .foregroundStyle(.green)
                                                .clipShape(Capsule())
                                        }
                                    }

                                    Text(mode.localizedDescription)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(10)
                            .background(isSelected ? Color.primary.opacity(0.04) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    settings.uninstallerScanMode = mode
                                }
                            }
                        }
                    }

                    SettingsDivider()

                    SettingsToggleRow(
                        "settings_auto_scan".localized,
                        subtitle: "settings_auto_scan_sub".localized,
                        isOn: $settings.autoScanOnStartup
                    )

                    SettingsDivider()

                    SettingsLabeledControl(
                        "settings_project_artifacts_age".localized,
                        subtitle: "settings_project_artifacts_age_sub".localized
                    ) {
                        GlassPillPicker(
                            items: ProjectArtifactsAgeLimit.allCases,
                            selection: Binding(
                                get: { ProjectArtifactsAgeLimit(rawValue: settings.projectArtifactsOlderThanDays) ?? .days60 },
                                set: { settings.projectArtifactsOlderThanDays = $0.rawValue }
                            ),
                            surface: .content,
                            label: { $0.localizedName }
                        )
                    }

                    SettingsLabeledControl(
                        "cleanup_large_threshold_label".localized,
                        subtitle: "cleanup_large_threshold_sub".localized
                    ) {
                        GlassPillPicker(
                            items: LargeFileSizeThreshold.allCases,
                            selection: $settings.largeFileSizeThreshold,
                            surface: .content,
                            label: { $0.localizedName }
                        )
                    }

                    SettingsDivider()

                    SettingsToggleRow(
                        "settings_show_related".localized,
                        subtitle: "settings_show_related_sub".localized,
                        isOn: $settings.showRelatedFiles
                    )
                }
            }
        )
    }

    private var exclusionsSection: some View {
        GlassCard(
            header: {
                SettingsSectionHeader(
                    "settings_scan_exclusions_title".localized,
                    subtitle: "settings_scan_exclusions_sub".localized,
                    iconName: "folder.badge.minus",
                    iconColor: .orange
                )
            },
            content: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Button("settings_scan_exclusions_add".localized) {
                            addExclusionFolder()
                        }
                        .rowButtonStyle(prominent: true, tint: .accentColor)

                        Menu("settings_scan_exclusions_presets".localized) {
                            ForEach(Self.partialFDAPresets, id: \.self) { path in
                                Button(path) {
                                    settings.addUserExcludedPath(path)
                                }
                            }
                        }
                    }

                    if settings.userExcludedPaths.isEmpty {
                        Text("settings_scan_exclusions_empty".localized)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(settings.userExcludedPaths, id: \.self) { path in
                            HStack {
                                Text(path)
                                    .font(.caption.monospaced())
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Button {
                                    settings.removeUserExcludedPath(path)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("settings_scan_exclusions_remove".localized)
                            }
                        }
                    }
                }
            }
        )
    }

    private static var partialFDAPresets: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [
            FDAScope.mail.rootPath(homeDirectory: home),
            FDAScope.messages.rootPath(homeDirectory: home),
            FDAScope.iosBackups.rootPath(homeDirectory: home),
            FDAScope.appContainers.rootPath(homeDirectory: home),
        ]
    }

    private func addExclusionFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "settings_scan_exclusions_add".localized
        if panel.runModal() == .OK {
            for url in panel.urls {
                settings.addUserExcludedPath(url.path)
            }
        }
    }

    private var deletionSection: some View {
        GlassCard(
            header: {
                SettingsSectionHeader("settings_deletion_behavior".localized, subtitle: "settings_deletion_behavior_sub".localized, iconName: "trash.circle.fill", iconColor: .orange)
            },
            content: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                        Text("settings_trash_safety_note".localized)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    SettingsDivider()

                    SettingsToggleRow(
                        "settings_empty_trash_during_cleanup".localized,
                        subtitle: "settings_empty_trash_cleanup_sub".localized,
                        isOn: $settings.emptyTrashDuringCleanup
                    )
                    .onChange(of: settings.emptyTrashDuringCleanup) { _, newValue in
                        if newValue {
                            Task {
                                do {
                                    try await trashManager.requestTrashAccess()
                                } catch {
                                    settings.emptyTrashDuringCleanup = false
                                }
                            }
                        }
                    }

                    SettingsDivider()

                    SettingsToggleRow(
                        "settings_bypass_trash_on_uninstall".localized,
                        subtitle: "settings_bypass_trash_sub".localized,
                        isOn: $settings.bypassTrashOnUninstall
                    )

                    SettingsDivider()

                    SettingsToggleRow(
                        "settings_remove_from_dock".localized,
                        subtitle: "settings_remove_from_dock_sub".localized,
                        isOn: $settings.removeFromDockOnUninstall
                    )
                }
            }
        )
    }
}
