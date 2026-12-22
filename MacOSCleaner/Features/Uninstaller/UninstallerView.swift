import SwiftUI
import UniformTypeIdentifiers
import AppKit
import OSLog

private extension Logger {
    static let uninstallerView = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.macos-cleaner", category: "UninstallerView")
}

enum UninstallerTab: String, CaseIterable, Identifiable {
    case applications
    case leftovers

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .applications: return "uninstaller_tab_apps".localized
        case .leftovers: return "uninstaller_tab_leftovers".localized
        }
    }

    var iconName: String {
        switch self {
        case .applications: return "square.grid.2x2"
        case .leftovers: return "shippingbox.and.arrow.backward"
        }
    }
}

struct UninstallerView: View {
    let settings: AppSettings
    @Bindable var viewModel: UninstallerViewModel
    let navigateToCleanup: () -> Void
    var navigateToPrivacy: ((String?) -> Void)? = nil
    var scanLimited: Bool = false
    @Bindable var permissionsManager: PermissionsManager
    var navigateToScanModeSettings: (() -> Void)? = nil
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isTargeted = false
    @State private var showingConfirmation = false
    @State private var showingResetConfirmation = false
    @State private var showingResetDataInfo = false
    @State private var versionToUninstall: UninstallerService.AppInfo?
    @State private var showingVersionConfirmation = false

    init(
        settings: AppSettings,
        viewModel: UninstallerViewModel = UninstallerViewModel(),
        navigateToCleanup: @escaping () -> Void,
        navigateToPrivacy: ((String?) -> Void)? = nil,
        scanLimited: Bool = false,
        permissionsManager: PermissionsManager = PermissionsManager(),
        navigateToScanModeSettings: (() -> Void)? = nil
    ) {
        self.settings = settings
        self.viewModel = viewModel
        self.navigateToCleanup = navigateToCleanup
        self.navigateToPrivacy = navigateToPrivacy
        self.scanLimited = scanLimited
        self.permissionsManager = permissionsManager
        self.navigateToScanModeSettings = navigateToScanModeSettings
    }

    private var formatter: ByteCountFormatter {
        let f = ByteCountFormatter.makeLocalized(countStyle: .file)
        f.allowedUnits = [.useAll]
        return f
    }

    var body: some View {
        VStack(spacing: 0) {
            uninstallerHeaderBar

            Divider()

            if !permissionsManager.hasFullDiskAccess {
                FullDiskAccessBanner(
                    subtitle: "duplicate_fda_skipped_results".localized,
                    compact: true
                ) {
                    permissionsManager.openFullDiskAccessSettings()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            if !viewModel.isSpotlightAvailable {
                UninstallerCompactBanner(
                    icon: "magnifyingglass",
                    text: "uninstaller_spotlight_disabled".localized
                )
            }
            if viewModel.showingRestartBanner {
                uninstallerRestartBanner
            }
            if viewModel.selectedTab == .applications {
                applicationsContentView
            } else {
                OrphanedResidualsView(viewModel: viewModel, settings: settings)
            }
        }
        .sheet(isPresented: $viewModel.showingPostUninstallSheet) {
            PostUninstallLeftoversSheet(
                report: $viewModel.postUninstallReport,
                onClean: { selectedItems in
                    viewModel.cleanPostUninstallLeftovers(selectedItems, settings: settings)
                },
                onDismiss: {
                    viewModel.showingPostUninstallSheet = false
                    viewModel.postUninstallReport = nil
                },
                onOpenAppManagement: { permissionsManager.openAppManagementSettings() },
                onOpenFullDiskAccess: { permissionsManager.openFullDiskAccessSettings() }
            )
        }
        .onAppear {
            permissionsManager.refresh()
            if settings.enableAI {
                AIExplanationService.shared.prewarm()
            }
            viewModel.loadAppsIfNeeded(mode: settings.uninstallerScanMode)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissionsManager.refresh()
        }
        .confirmationDialog(
            "uninstaller_reset_confirm_title".localized,
            isPresented: $showingResetConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                settings.bypassTrashOnUninstall
                    ? "uninstaller_delete_permanently".localized
                    : "uninstaller_move_trash".localized,
                role: .destructive
            ) {
                if let app = viewModel.selectedApp {
                    viewModel.resetApplicationData(app, settings: settings)
                }
            }
            Button("cancel".localized, role: .cancel) { }
        } message: {
            if let app = viewModel.selectedApp {
                let count = app.relatedFiles.filter(\.isSelected).count
                let base = settings.bypassTrashOnUninstall
                    ? String(format: "uninstaller_reset_confirm_perm".localized, app.name, Int64(count))
                    : String(format: "uninstaller_reset_confirm_trash".localized, app.name, Int64(count))
                if app.relatedFiles.contains(where: { $0.isSelected && $0.isBrowserData }) {
                    Text(base + "\n\n" + "uninstaller_browser_data_confirm_warning".localized)
                } else {
                    Text(base)
                }
            }
        }
        .confirmationDialog(
            settings.bypassTrashOnUninstall
                ? "uninstaller_confirm_perm_delete".localized
                : "uninstaller_confirm_move_trash".localized,
            isPresented: $showingConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                settings.bypassTrashOnUninstall
                    ? "uninstaller_delete_permanently".localized
                    : "uninstaller_move_trash".localized,
                role: .destructive
            ) {
                if let app = viewModel.selectedApp {
                    viewModel.uninstall(app, settings: settings)
                }
            }
            Button("cancel".localized, role: .cancel) { }
        } message: {
            if let app = viewModel.selectedApp {
                let count = app.relatedFiles.filter(\.isSelected).count + app.developerComponents.filter(\.isSelected).count
                let sizeToReclaim = settings.showRelatedFiles ? app.totalSize : app.size
                let formattedSize = ByteCountFormatter.localizedString(fromByteCount: sizeToReclaim, countStyle: .file)
                let baseWarning = settings.bypassTrashOnUninstall
                    ? String(format: "uninstaller_uninstall_app_warning_perm".localized, app.name, Int64(count)) + " (\(formattedSize))"
                    : String(format: "uninstaller_uninstall_app_warning_trash".localized, app.name, Int64(count))
                let hasSelectedBrowserData = app.relatedFiles.contains { $0.isSelected && $0.isBrowserData }
                if hasSelectedBrowserData {
                    Text(baseWarning + "\n\n" + "uninstaller_browser_data_confirm_warning".localized)
                } else {
                    Text(baseWarning)
                }
            }
        }
        .confirmationDialog(
            settings.bypassTrashOnUninstall
                ? "uninstaller_confirm_perm_delete".localized
                : "uninstaller_confirm_move_trash".localized,
            isPresented: $showingVersionConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                settings.bypassTrashOnUninstall
                    ? "uninstaller_delete_permanently".localized
                    : "uninstaller_move_trash".localized,
                role: .destructive
            ) {
                if let versionApp = versionToUninstall, let parentApp = viewModel.selectedApp {
                    viewModel.uninstallVersion(versionApp, from: parentApp, settings: settings)
                }
            }
            Button("cancel".localized, role: .cancel) { }
        } message: {
            if let versionApp = versionToUninstall, let parentApp = viewModel.selectedApp {
                let count = versionApp.relatedFiles.filter(\.isSelected).count + versionApp.developerComponents.filter(\.isSelected).count
                let sizeToReclaim = settings.showRelatedFiles ? versionApp.totalSize : versionApp.size
                let formattedSize = ByteCountFormatter.localizedString(fromByteCount: sizeToReclaim, countStyle: .file)
                let baseWarning = settings.bypassTrashOnUninstall
                    ? String(format: "uninstaller_uninstall_version_warning_perm".localized, versionApp.version, parentApp.name, Int64(count)) + " (\(formattedSize))"
                    : String(format: "uninstaller_uninstall_version_warning_trash".localized, versionApp.version, parentApp.name, Int64(count))
                let hasSelectedBrowserData = versionApp.relatedFiles.contains { $0.isSelected && $0.isBrowserData }
                if hasSelectedBrowserData {
                    Text(baseWarning + "\n\n" + "uninstaller_browser_data_confirm_warning".localized)
                } else {
                    Text(baseWarning)
                }
            }
        }
        .alert("error".localized, isPresented: $viewModel.showingUninstallErrorAlert) {
            if viewModel.uninstallErrorShowsPermissionActions {
                Button("uninstaller_open_app_management".localized) {
                    permissionsManager.openAppManagementSettings()
                    viewModel.uninstallErrorMessage = nil
                    viewModel.uninstallErrorShowsPermissionActions = false
                }
                Button("uninstaller_open_full_disk_access".localized) {
                    permissionsManager.openFullDiskAccessSettings()
                    viewModel.uninstallErrorMessage = nil
                    viewModel.uninstallErrorShowsPermissionActions = false
                }
            }
            Button("close".localized, role: .cancel) {
                viewModel.uninstallErrorMessage = nil
                viewModel.uninstallErrorShowsPermissionActions = false
            }
        } message: {
            if let message = viewModel.uninstallErrorMessage {
                Text(message)
            }
        }
    }

    private var uninstallerRestartBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("uninstaller_restart_recommended_title".localized)
                    .font(.callout.weight(.semibold))
                Text("uninstaller_restart_recommended_body".localized)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button {
                SystemMaintenanceService.requestSystemRestart()
            } label: {
                Label("restart_mac_button".localized, systemImage: "power")
                    .font(.callout.weight(.medium))
            }
            .rowButtonStyle(tint: .orange)

            Button {
                viewModel.showingRestartBanner = false
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("close".localized)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.orange.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var uninstallerHeaderBar: some View {
        GlassEffectContainer {
            WorkspaceHeaderBar {
                GlassPillPicker(
                    items: UninstallerTab.allCases,
                    selection: $viewModel.selectedTab,
                    icon: { $0.iconName },
                    label: { tab in
                        if tab == .leftovers, viewModel.hasScannedOrphans, !viewModel.orphanItems.isEmpty {
                            return "\(tab.localizedTitle) \(viewModel.orphanItems.count)"
                        }
                        return tab.localizedTitle
                    }
                )

                Spacer()

                scanModeCapsule

                if viewModel.selectedTab == .applications {
                    ScanStatusPill(lastUpdatedAt: viewModel.lastUpdatedAt)

                    Button(action: { viewModel.loadApps(mode: settings.uninstallerScanMode) }) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .glassButtonStyle()
                    .help("uninstaller_reload".localized)
                }
            }
        }
    }

    @ViewBuilder
    private var scanModeCapsule: some View {
        let capsule = HStack(spacing: 4) {
            Image(systemName: settings.uninstallerScanMode == .safe ? "shield.checkmark" : "scale.3d")
            Text(settings.uninstallerScanMode.localizedName)
        }
        .font(.caption)
        .fontWeight(.medium)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .foregroundStyle(
            settings.uninstallerScanMode == .safe ? Color.blue : Color.green
        )
        .background(
            Capsule().fill(settings.uninstallerScanMode == .safe ? Color.blue.opacity(0.1) : Color.green.opacity(0.1))
        )
        .overlay(
            Capsule().strokeBorder(settings.uninstallerScanMode == .safe ? Color.blue.opacity(0.3) : Color.green.opacity(0.3), lineWidth: 1)
        )
        .help(settings.uninstallerScanMode.localizedDescription)

        if let navigateToScanModeSettings {
            Button(action: navigateToScanModeSettings) {
                capsule
            }
            .buttonStyle(.plain)
        } else {
            capsule
        }
    }

    private var masterToolbar: some View {
        HStack(spacing: 8) {
            CompactSearchField(
                placeholder: "uninstaller_search".localized,
                text: $viewModel.searchText,
                width: nil
            )
            Menu {
                ForEach(AppSortOption.allCases) { option in
                    Button(option.localizedTitle) {
                        viewModel.sortOption = option
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
            }
            .secondaryGlassButtonStyle()
            .help(viewModel.sortOption.localizedTitle)
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private func compactFilterTitle(_ option: AppFilterOption) -> String {
        switch option {
        case .all: return "uninstaller_filter_all".localized
        case .unused(let months): return String(format: "uninstaller_filter_unused_short".localized, Int64(months))
        case .intelOnly: return "uninstaller_filter_intel_short".localized
        }
    }

    @ViewBuilder
    private var appFilterBar: some View {
        let chips = viewModel.visibleFilterOptions
        if chips.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(chips) { option in
                        let selected = viewModel.filterOption == option
                        Button {
                            viewModel.filterOption = option
                        } label: {
                            Text("\(compactFilterTitle(option)) (\(viewModel.filterCount(for: option)))")
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
        }
    }

    private var applicationsContentView: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                // Apps List
                VStack(spacing: 0) {
                    if viewModel.isLoading {
                        AnimatedScanView(
                            title: "uninstaller_scanning_apps".localized,
                            subtitle: viewModel.service.progress.message,
                            currentStep: viewModel.service.progress.currentStep,
                            totalSteps: viewModel.service.progress.totalSteps
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        VStack(spacing: 0) {
                            if viewModel.isDeepScanning {
                                VStack(spacing: 4) {
                                    ProgressView(
                                        value: Double(min(viewModel.deepScanCompleted, viewModel.deepScanTotal)),
                                        total: Double(max(1, viewModel.deepScanTotal))
                                    )
                                    .progressViewStyle(.linear)
                                    .padding(.horizontal, 8)
                                    Text(String(format: "uninstaller.deep_scanning_progress".localized, min(viewModel.deepScanCompleted, viewModel.deepScanTotal), viewModel.deepScanTotal))
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                .padding(.vertical, 6)
                                .background(Color(NSColor.controlBackgroundColor).opacity(reduceTransparency ? 1.0 : 0.15))
                            }
                            masterToolbar
                            appFilterBar
                            Text("\(UninstallerLocalizedCount.apps(viewModel.filteredApps.count)) · \(viewModel.filteredAppsTotalBytes.formattedByteCount())")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .padding(.horizontal, 12)
                                .padding(.bottom, 6)
                            ScrollView {
                                LazyVStack(spacing: 6) {
                                    ForEach(viewModel.filteredApps) { app in
                                        let unscan = app.scanState != .deepScanned
                                        let isThisAppUninstalling = viewModel.isUninstalling && (viewModel.selectedApp?.id == app.id)
                                        let isSelected = viewModel.selectedApp?.id == app.id
                                        Button {
                                            guard !viewModel.isUninstalling else { return }
                                            viewModel.selectApp(app, mode: settings.uninstallerScanMode)
                                        } label: {
                                            AppRowView(
                                                app: app,
                                                formatter: formatter,
                                                showRelatedFiles: settings.showRelatedFiles,
                                                isUnscannable: unscan,
                                                isUninstalling: isThisAppUninstalling
                                            )
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 6)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .background(
                                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                    .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.03))
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                    .strokeBorder(isSelected ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.08), lineWidth: 1)
                                            )
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(viewModel.isUninstalling)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.bottom, 8)
                            }
                        }
                        .onAppear {
                            viewModel.ensureValidFilterOption()
                        }
                        .onChange(of: viewModel.searchText) { _, _ in
                            viewModel.ensureValidFilterOption()
                        }
                        .onChange(of: viewModel.allApps.count) { _, _ in
                            viewModel.ensureValidFilterOption()
                        }
                        .onChange(of: viewModel.filterOption) { _, _ in
                            viewModel.syncSelectionWithVisibleApps()
                        }
                    }
                }
                .frame(width: max(260, geometry.size.width * 0.3))
                .background(reduceTransparency ? Color(NSColor.controlBackgroundColor) : Color.clear)
                .background(.ultraThinMaterial)

                Divider()

                // Detail Area
                ZStack {
                    if viewModel.isUninstalling {
                        VStack(spacing: 20) {
                            ProgressView()
                                .scaleEffect(1.4)
                                .controlSize(.large)
                                .padding(.bottom, 4)

                            VStack(spacing: 6) {
                                Text(String(format: "uninstaller_uninstalling_app".localized, viewModel.uninstallingAppName))
                                    .font(.title3)
                                    .fontWeight(.bold)
                                    .multilineTextAlignment(.center)

                                Text("uninstaller_uninstalling_sub".localized)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .glassCard(cornerRadius: 16)
                        .padding(24)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else if let app = viewModel.selectedApp {
                        appDetailView(app)
                            .frame(maxWidth: .infinity)
                    } else {
                        dropZoneView
                            .frame(maxWidth: .infinity)
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: viewModel.isUninstalling)
                .layoutPriority(1) // Occupy remaining space
            }
            .padding(.top, 4)
        }
    }

    private var dropZoneView: some View {
        VStack {
            Spacer()
            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.accentColor)
                        .frame(width: 60, height: 60)
                        .shadow(color: Color.accentColor.opacity(0.45), radius: 12, x: 0, y: 4)
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white)
                }

                Text("uninstaller_drop_title".localized)
                    .font(.title2.weight(.bold))

                Text("uninstaller_drop_subtitle".localized)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)

                Button("uninstaller_choose_app".localized) {
                    chooseAppBundle()
                }
                .secondaryGlassButtonStyle()
            }
            .frame(maxWidth: 520)
            .padding(.vertical, 36)
            .padding(.horizontal, 24)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(isTargeted ? Color.accentColor.opacity(0.08) : Color(NSColor.controlBackgroundColor).opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(
                        isTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                        style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                    )
            )
            .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
                guard let provider = providers.first else { return false }
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url, url.pathExtension == "app" else { return }
                    Task { @MainActor in
                        viewModel.dropApp(at: url, mode: settings.uninstallerScanMode)
                    }
                }
                return true
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private func chooseAppBundle() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.prompt = "select".localized
        if panel.runModal() == .OK, let url = panel.url, url.pathExtension == "app" {
            viewModel.dropApp(at: url, mode: settings.uninstallerScanMode)
        }
    }

    private func appDetailView(_ app: UninstallerService.AppInfo) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        AppDetailHeaderView(
                            app: app,
                            settings: settings,
                            onOpenPrivacy: navigateToPrivacy,
                            badges: {
                                ViewThatFits(in: .horizontal) {
                                    HStack(spacing: 8) { badges(for: app) }
                                    VStack(alignment: .leading, spacing: 8) { badges(for: app) }
                                }
                            }
                        )
                        .id(app.id)

                        AppMetadataSection(bundleID: app.bundleID)
                    }
                    .padding(14)
                    .glassCard(cornerRadius: 12)

                    if app.isGrouped {
                        multiVersionSection(app)
                    }

                    if settings.showRelatedFiles {
                        if app.scanState != .deepScanned {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("uninstaller_discovering_related".localized)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassCard(cornerRadius: 12)
                        } else {
                            relatedFilesSection(app)

                            if !app.developerComponents.isEmpty {
                                developerComponentsSection(app)
                            }
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            stickyActionBar(for: app)
        }
    }

    private func multiVersionSection(_ app: UninstallerService.AppInfo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .foregroundColor(.purple)
                    Text(String(format: "uninstaller_multiple_versions_found".localized, app.versions.count))
                        .font(.headline)
                }
                Spacer()
                if viewModel.selectedVersionID != nil {
                    Button(action: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            viewModel.selectedVersionID = nil
                        }
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "xmark.circle.fill")
                            Text(String(format: "uninstaller_all_versions_tab".localized, app.versions.count))
                        }
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(spacing: 8) {
                ForEach(app.versions) { versionApp in
                    let isSelectedVersion = viewModel.selectedVersionID == versionApp.id

                    HStack(alignment: .center, spacing: 12) {
                        CachedFileIconView(path: versionApp.url.path, size: 28, cornerRadius: 6) {
                            Image(systemName: "square.stack.3d.up")
                                .font(.system(size: 18))
                                .foregroundColor(.secondary)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text(String(format: "uninstaller_version_title".localized, versionApp.version))
                                    .font(.subheadline)
                                    .fontWeight(.bold)

                                Text(ByteCountFormatter.localizedString(fromByteCount: versionApp.totalSize, countStyle: .file))
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.secondary)

                                if isSelectedVersion {
                                    Text("✓")
                                        .font(.caption2)
                                        .fontWeight(.bold)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .foregroundColor(.white)
                                        .background(Capsule().fill(Color.accentColor))
                                }
                            }

                            Text(NormalizedPath.displayString(versionApp.url))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Button(action: {
                            versionToUninstall = versionApp
                            showingVersionConfirmation = true
                        }) {
                            Label("uninstaller_delete_this_version".localized, systemImage: "trash")
                                .font(.caption)
                        }
                        .rowButtonStyle(prominent: true, tint: .red)
                        .controlSize(.small)
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(isSelectedVersion ? Color.accentColor.opacity(0.12) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(isSelectedVersion ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: isSelectedVersion ? 1.5 : 1)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            if viewModel.selectedVersionID == versionApp.id {
                                viewModel.selectedVersionID = nil
                            } else {
                                viewModel.selectedVersionID = versionApp.id
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func badges(for app: UninstallerService.AppInfo) -> some View {
        if app.isGrouped {
            DetailBadge(title: "uninstaller_versions".localized, value: String(format: "uninstaller_versions_badge".localized, app.versions.count))
        } else {
            DetailBadge(title: "version".localized, value: app.version)
        }
        DetailBadge(title: "size".localized, value: ByteCountFormatter.localizedString(fromByteCount: settings.showRelatedFiles ? app.totalSize : app.size, countStyle: .file))
        if let lastUsed = app.lastUsed {
            DetailBadge(title: "last_used".localized, value: lastUsed.formatted(.dateTime.year().month().day().locale(LanguageManager.shared.currentLocale)))
        } else {
            DetailBadge(title: "last_used".localized, value: "process.unknown".localized)
        }
    }

    private func stickyActionBar(for app: UninstallerService.AppInfo) -> some View {
        let sizeToReclaim = settings.showRelatedFiles ? app.totalSize : app.size
        let relatedSelected = displayedRelatedFiles(for: app).filter(\.isSelected).count
            + displayedDeveloperComponents(for: app).filter(\.isSelected).count
        return UninstallerStickyBar {
            VStack(alignment: .leading, spacing: 3) {
                Text(settings.bypassTrashOnUninstall
                     ? "uninstaller_badge_permanent".localized
                     : "uninstaller_badge_reversible".localized)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(settings.bypassTrashOnUninstall ? Color.orange : Color.green)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill((settings.bypassTrashOnUninstall ? Color.orange : Color.green).opacity(0.14))
                    )
                Text(String(format: "uninstaller_reclaim_amount".localized, sizeToReclaim.formattedByteCount()))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Text(footerSubtitle(for: app, relatedSelected: relatedSelected))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        } trailing: {
            VStack(alignment: .trailing, spacing: 5) {
                HStack(spacing: 8) {
                    Button {
                        showingResetDataInfo.toggle()
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("uninstaller_reset_data".localized)
                    .popover(isPresented: $showingResetDataInfo, arrowEdge: .top) {
                        Text(resetDataHelp)
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: 280, alignment: .leading)
                            .padding(12)
                    }

                    Button("uninstaller_reset_data".localized) {
                        showingResetConfirmation = true
                    }
                    .rowButtonStyle(prominent: false, tint: .orange)
                    .disabled(viewModel.isUninstalling || app.relatedFiles.filter(\.isSelected).isEmpty)

                    Button {
                        showingConfirmation = true
                    } label: {
                        Label("uninstaller_button_uninstall_short".localized, systemImage: "trash")
                    }
                    .rowButtonStyle(prominent: true, tint: .red)
                    .disabled(viewModel.isUninstalling)
                }

                Text("uninstaller_reset_data_caption".localized)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 420, alignment: .trailing)
            }
        }
    }

    private func footerSubtitle(for app: UninstallerService.AppInfo, relatedSelected: Int) -> String {
        let appSize = app.size.formattedByteCount()
        if !settings.showRelatedFiles {
            return "uninstaller_footer_bundle_only".localized
        }
        if relatedSelected == 0 {
            return String(format: "uninstaller_footer_app_only".localized, appSize)
        }
        return String(format: "uninstaller_footer_app_plus_related".localized, appSize, Int64(relatedSelected))
    }

    private var resetDataHelp: String {
        settings.bypassTrashOnUninstall
            ? "uninstaller_reset_data_help_perm".localized
            : "uninstaller_reset_data_help_trash".localized
    }

    private func displayedRelatedFiles(for app: UninstallerService.AppInfo) -> [UninstallerService.RelatedFile] {
        guard app.isGrouped, let selectedID = viewModel.selectedVersionID,
              let selectedVersion = app.versions.first(where: { $0.id == selectedID }) else {
            return app.relatedFiles
        }

        let selectedKey = NormalizedPath.key(selectedVersion.url)
        let otherVersions = app.versions.filter { $0.id != selectedID }
        let otherKeys = Set(otherVersions.map { NormalizedPath.key($0.url) })

        return app.relatedFiles.filter { file in
            let fileKey = NormalizedPath.key(file.url)

            // 1. Exclude other versions' main app bundle or files under another version's bundle
            for otherKey in otherKeys {
                if fileKey == otherKey || fileKey.hasPrefix(otherKey + "/") {
                    return false
                }
            }

            // 2. Include files under selected version's bundle URL
            if fileKey == selectedKey || fileKey.hasPrefix(selectedKey + "/") {
                return true
            }

            // 3. Include files scanned specifically for selectedVersion
            return selectedVersion.relatedFiles.contains { NormalizedPath.key($0.url) == fileKey }
        }
    }

    private func displayedDeveloperComponents(for app: UninstallerService.AppInfo) -> [UninstallerService.RelatedCleanupComponent] {
        guard app.isGrouped, let selectedID = viewModel.selectedVersionID,
              let selectedVersion = app.versions.first(where: { $0.id == selectedID }) else {
            return app.developerComponents
        }

        let selectedKey = NormalizedPath.key(selectedVersion.url)
        let otherVersions = app.versions.filter { $0.id != selectedID }
        let otherKeys = Set(otherVersions.map { NormalizedPath.key($0.url) })

        return app.developerComponents.filter { comp in
            let compKey = NormalizedPath.key(comp.url)
            for otherKey in otherKeys {
                if compKey == otherKey || compKey.hasPrefix(otherKey + "/") {
                    return false
                }
            }
            if compKey == selectedKey || compKey.hasPrefix(selectedKey + "/") {
                return true
            }
            return selectedVersion.developerComponents.contains { NormalizedPath.key($0.url) == compKey }
        }
    }

    private func versionBadgeText(for fileURL: URL, in app: UninstallerService.AppInfo) -> String? {
        guard app.isGrouped, !app.versions.isEmpty else { return nil }
        let fileKey = NormalizedPath.key(fileURL)

        var matchingVersions: [UninstallerService.AppInfo] = []

        for v in app.versions {
            let vKey = NormalizedPath.key(v.url)
            if fileKey == vKey || fileKey.hasPrefix(vKey + "/") {
                matchingVersions.append(v)
                continue
            }

            let isUnderOther = app.versions.contains { other in
                other.id != v.id && (fileKey == NormalizedPath.key(other.url) || fileKey.hasPrefix(NormalizedPath.key(other.url) + "/"))
            }
            if !isUnderOther {
                let inRelated = v.relatedFiles.contains { NormalizedPath.key($0.url) == fileKey }
                let inDev = v.developerComponents.contains { NormalizedPath.key($0.url) == fileKey }
                if inRelated || inDev {
                    matchingVersions.append(v)
                }
            }
        }

        if matchingVersions.isEmpty || matchingVersions.count == app.versions.count {
            return nil
        } else {
            let versionNames = matchingVersions.map { "v" + ($0.version.isEmpty ? "1.0" : $0.version) }
            return versionNames.joined(separator: ", ")
        }
    }

    private func relatedFilesSection(_ app: UninstallerService.AppInfo) -> some View {
        let displayFiles = displayedRelatedFiles(for: app)
        let grouped = Dictionary(grouping: displayFiles) { $0.confidence }
        let allTiers = ConfidenceTier.allCases.filter { $0 != .ignore }.sorted(by: >)
        let visibleTiers = allTiers
        return VStack(alignment: .leading, spacing: 8) {
            if displayFiles.contains(where: \.isBrowserData) {
                Label("uninstaller_browser_data_warning".localized, systemImage: "exclamationmark.shield.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.1)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.orange.opacity(0.28), lineWidth: 1)
                    )
            }
            ForEach(visibleTiers, id: \.self) { tier in
                let files = grouped[tier] ?? []
                if !files.isEmpty {
                    relatedTierCard(app: app, tier: tier, files: files)
                }
            }
        }
        .onAppear {
            if let possible = grouped[.possible], possible.contains(where: \.isSelected) {
                viewModel.expandedConfidenceTiers.insert(.possible)
            }
        }
    }

    private func relatedTierCard(app: UninstallerService.AppInfo, tier: ConfidenceTier, files: [UninstallerService.RelatedFile]) -> some View {
        let selected = files.filter(\.isSelected)
        let selectedSize = selected.reduce(Int64(0)) { $0 + $1.size }
        let expanded = viewModel.expandedConfidenceTiers.contains(tier)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    if expanded {
                        viewModel.expandedConfidenceTiers.remove(tier)
                    } else {
                        viewModel.expandedConfidenceTiers.insert(tier)
                    }
                } label: {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14)
                }
                .buttonStyle(.plain)

                TriStateCheckbox(value: .from(selected: selected.count, total: files.count)) {
                    viewModel.setRelatedFilesSelection(in: app, tier: tier, selected: selected.count != files.count)
                }

                ConfidenceBadgeView(tier: tier)

                Spacer()

                Text(String(format: "uninstaller_tier_selected_summary".localized, Int64(selected.count), Int64(files.count), selectedSize.formattedByteCount()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            if expanded {
                Divider()
                VStack(spacing: 0) {
                    ForEach(Array(files.enumerated()), id: \.element.id) { index, file in
                        RelatedFileRow(
                            file: file,
                            appName: app.name,
                            settings: settings,
                            formatter: formatter,
                            versionBadge: versionBadgeText(for: file.url, in: app),
                            onToggle: { viewModel.toggleSelection(file, in: app) }
                        )
                        if index < files.count - 1 {
                            Divider().opacity(0.2)
                        }
                    }
                }
            }
        }
        .glassCard(cornerRadius: 12)
    }

    private func tierIcon(_ tier: ConfidenceTier) -> String {
        switch tier {
        case .guaranteed: return "checkmark.shield.fill"
        case .veryLikely: return "shield.fill"
        case .possible: return "questionmark.circle.fill"
        case .ignore: return "slash.circle"
        }
    }

    private func tierColor(_ tier: ConfidenceTier) -> Color {
        switch tier {
        case .guaranteed: return .green
        case .veryLikely: return .blue
        case .possible: return .orange
        case .ignore: return .gray
        }
    }

    private func developerComponentsSection(_ app: UninstallerService.AppInfo) -> some View {
        let displayComps = displayedDeveloperComponents(for: app)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "wrench.adjustable")
                    .font(.system(size: 11, weight: .semibold))
                Text("uninstaller_developer_components".localized)
                    .font(.subheadline)
                    .fontWeight(.semibold)
            }
            .foregroundColor(.primary)

            VStack(spacing: 0) {
                ForEach(Array(displayComps.enumerated()), id: \.element.id) { index, component in
                    HStack {
                        Toggle("", isOn: Binding(
                            get: { component.isSelected },
                            set: { newValue in
                                viewModel.toggleDeveloperComponent(in: app, at: index, value: newValue)
                            }
                        ))
                        .toggleStyle(.checkbox)

                        Image(systemName: "shippingbox")
                            .foregroundColor(.purple)
                            .font(.system(size: 13))

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(component.title)
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                if let badge = versionBadgeText(for: component.url, in: app) {
                                    Text(badge)
                                        .font(.caption2)
                                        .fontWeight(.semibold)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .foregroundStyle(Color.purple)
                                        .background(Capsule().fill(Color.purple.opacity(0.12)))
                                }
                            }
                            Text(component.category.localizedTitle)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Text(ByteCountFormatter.localizedString(fromByteCount: component.sizeBytes, countStyle: .file))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())

                    if index < displayComps.count - 1 {
                        Divider()
                            .opacity(0.2)
                    }
                }
            }
            .glassCard(cornerRadius: 12)

            HStack {
                Text("uninstaller_developer_components_description".localized)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Button("uninstaller_open_cleanup_chevron".localized) {
                    navigateToCleanup()
                }
                .rowButtonStyle()
                .controlSize(.small)
            }
            .padding(.top, 2)
        }
        .padding(.top, app.relatedFiles.isEmpty ? 0 : 4)
    }
}

struct AppRowView: View {
    let app: UninstallerService.AppInfo
    let formatter: ByteCountFormatter
    let showRelatedFiles: Bool
    let isUnscannable: Bool
    var isUninstalling: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            if isUninstalling {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 32, height: 32)
            } else {
                CachedFileIconView(path: app.url.path, size: 32, cornerRadius: 8) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.secondary.opacity(0.2))
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(.body)
                        .fontWeight(.medium)
                    if app.isGrouped {
                        Text(String(format: "uninstaller_versions_badge".localized, app.versions.count))
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .foregroundStyle(Color.purple)
                            .background(Capsule().fill(Color.purple.opacity(0.15)))
                    }
                    if app.isIntelOnly {
                        Text("Intel")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .foregroundStyle(Color.orange)
                            .background(Capsule().fill(Color.orange.opacity(0.15)))
                    }
                }
                if isUninstalling {
                    Text("uninstaller_uninstalling".localized)
                        .font(.caption)
                        .foregroundColor(.accentColor)
                } else if isUnscannable {
                    Text("uninstaller.analyzing".localized)
                        .font(.caption)
                        .foregroundColor(.secondary.opacity(0.5))
                } else {
                    Text(ByteCountFormatter.localizedString(fromByteCount: showRelatedFiles ? app.totalSize : app.size, countStyle: .file))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .opacity(isUnscannable ? 0.5 : 1.0)
    }
}

struct DetailBadge: View {
    let title: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(.secondary)
            Text(value)
                .font(.subheadline)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(8)
    }
}

struct RelatedFileRow: View {
    let file: UninstallerService.RelatedFile
    let appName: String
    let settings: AppSettings
    let formatter: ByteCountFormatter
    var versionBadge: String? = nil
    let onToggle: () -> Void

    @State private var isExpanded = false
    @State private var aiExplanation = ""
    @State private var verdict: AIExplanationResult.Verdict? = nil
    @State private var isGenerating = false
    @State private var errorMessage: String? = nil

    var riskColor: Color {
        switch file.deletionRisk {
        case .shared: return .orange
        case .safe: return .green
        case .normal:
            let path = file.url.path
            if path.contains("Preferences") { return .orange }
            if path.contains("Application Support") { return .blue }
            if path.contains("Caches") || path.contains("Logs") { return .green }
            return .secondary
        }
    }

        private var displayPath: String {
        NormalizedPath.displayString(file.url)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Toggle("", isOn: Binding(get: { file.isSelected }, set: { _ in onToggle() }))
                    .toggleStyle(.checkbox)
                    .help(file.deletionRisk == .shared
                          ? SharedBadgeView.sharedComponentHelp(for: file.url)
                          : "")

                Image(systemName: file.deletionRisk == .shared ? "link.circle.fill" : "folder.fill")
                    .foregroundColor(riskColor.opacity(0.8))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(file.url.lastPathComponent)
                            .font(.subheadline)
                            .lineLimit(1)
                        if let versionBadge = versionBadge {
                            Text(versionBadge)
                                .font(.caption2)
                                .fontWeight(.semibold)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .foregroundStyle(Color.purple)
                                .background(Capsule().fill(Color.purple.opacity(0.12)))
                        }
                        if file.isBrowserData {
                            Text("uninstaller_browser_data_badge".localized)
                                .font(.caption2)
                                .fontWeight(.semibold)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .foregroundStyle(Color.orange)
                                .background(Capsule().fill(Color.orange.opacity(0.14)))
                        }
                        if file.deletionRisk == .shared {
                            SharedBadgeView(url: file.url, riskColor: riskColor)
                        }
                    }
                    Text(displayPath)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                AIExplainButton(isExpanded: isExpanded, isEnabledSetting: settings.enableAI) {
                    withAnimation(.spring()) {
                        isExpanded.toggle()
                    }
                    if isExpanded && aiExplanation.isEmpty && !isGenerating {
                        generateAIExplanation()
                    }
                }

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([file.url])
                } label: {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("uninstaller_reveal_in_finder".localized)

                Text(ByteCountFormatter.localizedString(fromByteCount: file.size, countStyle: .file))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            if isExpanded && settings.enableAI && AIExplanationService.shared.availabilityState(for: settings.language.locale).isAvailable {
                VStack(alignment: .leading, spacing: 4) {
                    Divider().padding(.vertical, 4)
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "sparkles")
                            .foregroundColor(.purple)
                            .font(.caption)
                        
                        if let verdict {
                            AIVerdictBadge(verdict: verdict)
                        }
                        
                        if isGenerating {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("uninstaller_ai_explaining".localized)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        } else if let error = errorMessage {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                        } else {
                            Text(aiExplanation)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.leading, 32)
                .padding(.bottom, 4)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private func generateAIExplanation() {
        isGenerating = true
        errorMessage = nil
        
        let lang = settings.language
        let evidenceStrings = file.evidence.map { evidence -> String in
            let explanation = EvidenceExplanations.explanation(for: evidence, args: appName)
            return "\(explanation.title): \(explanation.description)"
        }
        Task {
            do {
                let stream = try await AIExplanationService.shared.explainRelationStream(
                    appName: appName,
                    filePath: file.url.path,
                    evidence: evidenceStrings,
                    deletionRisk: file.deletionRisk.rawValue,
                    language: lang
                )
                
                await MainActor.run {
                    self.aiExplanation = ""
                }
                
                for try await chunk in stream {
                    await MainActor.run {
                        self.aiExplanation += chunk
                    }
                }
                
                await MainActor.run {
                    let (extractedVerdict, clean) = AIExplanationResult.extractVerdict(from: self.aiExplanation)
                    self.verdict = extractedVerdict
                    self.aiExplanation = clean
                    self.isGenerating = false
                }
            } catch let error as AIError where error == .contextSizeExceeded {
                await MainActor.run {
                    self.aiExplanation = evidenceStrings.first ?? file.url.lastPathComponent
                    self.isGenerating = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isGenerating = false
                }
            }
        }
    }

}

struct SharedBadgeView: View {
    let url: URL
    let riskColor: Color
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "link")
                .font(.system(size: 8, weight: .semibold))
            Text("uninstaller.shared_component".localized)
                .font(.caption2)
                .fontWeight(.semibold)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .foregroundStyle(riskColor)
        .background(Capsule().fill(riskColor.opacity(isHovered ? 0.25 : 0.12)))
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
        .help(Self.sharedComponentHelp(for: url))
        .popover(isPresented: $isHovered, arrowEdge: .top) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(riskColor)
                    .font(.body)
                Text(Self.sharedComponentHelp(for: url))
                    .font(.caption)
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: 280)
        }
    }

    static func sharedComponentHelp(for url: URL) -> String {
        let path = url.path.lowercased()
        if path.contains("microsoft") || path.contains("office") || path.contains("ubf8t346g9") {
            return "uninstaller.shared_help.microsoft".localized
        } else if path.contains("google") || path.contains("keystone") {
            return "uninstaller.shared_help.google".localized
        } else if path.contains("adobe") {
            return "uninstaller.shared_help.adobe".localized
        } else if path.contains("jetbrains") {
            return "uninstaller.shared_help.jetbrains".localized
        } else if path.contains("android") || path.contains("gradle") {
            return "uninstaller.shared_help.android".localized
        } else if path.contains("developer") || path.contains("coresimulator") {
            return "uninstaller.shared_help.apple_developer".localized
        } else if path.contains(".config/") || path.contains(".cache/") || path.contains(".local/share/") {
            return "uninstaller.shared_help.cli_config".localized
        } else {
            return "uninstaller.shared_component.help".localized
        }
    }
}

struct AppDetailHeaderView<BadgeContent: View>: View {
    let app: UninstallerService.AppInfo
    let settings: AppSettings
    var onOpenPrivacy: ((String?) -> Void)? = nil
    @ViewBuilder let badges: BadgeContent
    
    @State private var isExpanded = false
    @State private var aiExplanation = ""
    @State private var isGenerating = false
    @State private var errorMessage: String? = nil
    @State private var tccSummary: TCCAppPermissionSummary? = nil
    @State private var showAllTCCPermissions = false
    @State private var isExplainHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 14) {
                CachedFileIconView(path: app.url.path, size: 56, cornerRadius: 12) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.secondary.opacity(0.2))
                        .overlay(Image(systemName: "app").foregroundColor(.secondary))
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(app.name)
                            .font(.system(size: 20, weight: .bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                            .fixedSize(horizontal: false, vertical: true)
                        
                        if app.isIntelOnly {
                            Text("Intel (Rosetta 2)")
                                .font(.caption2)
                                .fontWeight(.semibold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .foregroundStyle(Color.orange)
                                .background(Capsule().fill(Color.orange.opacity(0.15)))
                        }
                        
                        if settings.enableAI && AIExplanationService.shared.availabilityState(for: settings.language.locale).isAvailable {
                            Button {
                                withAnimation(.spring()) {
                                    isExpanded.toggle()
                                }
                                if isExpanded && aiExplanation.isEmpty && !isGenerating {
                                    generateAIExplanation()
                                }
                            } label: {
                                Label("uninstaller_explain".localized, systemImage: "sparkles")
                                    .font(.caption)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .foregroundStyle(isExplainHovered ? Color.accentColor : Color.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(
                                        Capsule()
                                            .fill(Color.accentColor.opacity(isExplainHovered ? 0.12 : 0))
                                    )
                                    .scaleEffect(isExplainHovered && !reduceMotion ? 1.04 : 1)
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 8)
                            .onHover { hovering in
                                isExplainHovered = hovering
                            }
                            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: isExplainHovered)
                            .help("uninstaller_explain_with_ai".localized)
                        }
                    }
                    
                    Text(app.bundleID ?? "uninstaller_unknown_bundle".localized)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                
                Spacer(minLength: 12)
                
                badges
                    .layoutPriority(1)
            }

            if let bundleID = app.bundleID, !bundleID.isEmpty, let onOpenPrivacy, let tccSummary {
                tccPermissionSection(bundleID: bundleID, summary: tccSummary, onOpenPrivacy: onOpenPrivacy)
            }
            
            if isExpanded && settings.enableAI && AIExplanationService.shared.availabilityState(for: settings.language.locale).isAvailable {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "sparkles")
                            .foregroundColor(.purple)
                            .font(.subheadline)
                            .padding(.top, 2)
                        
                        if isGenerating {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("uninstaller_ai_explaining".localized)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        } else if let error = errorMessage {
                            Text(error)
                                .font(.subheadline)
                                .foregroundColor(.red)
                        } else {
                            Text(aiExplanation)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.all, 12)
                .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
                .cornerRadius(12)
                .padding(.top, 8)
            }
        }
        .task(id: app.bundleID) {
            tccSummary = nil
            showAllTCCPermissions = false
            guard let bundleID = app.bundleID, !bundleID.isEmpty, onOpenPrivacy != nil else { return }
            tccSummary = await TCCService().permissionSummary(forBundleID: bundleID)
        }
    }

    @ViewBuilder
    private func tccPermissionSection(
        bundleID: String,
        summary: TCCAppPermissionSummary,
        onOpenPrivacy: @escaping (String?) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if summary.requiresFDA && summary.entries.isEmpty {
                    Text("privacy_uninstaller_tcc_no_fda".localized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if summary.entries.isEmpty {
                    Text("privacy_uninstaller_tcc_none".localized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(tccSummaryTitle(summary))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button("uninstaller_manage_privacy".localized) {
                    onOpenPrivacy(bundleID)
                }
                .buttonStyle(.link)
                .font(.caption)

                Spacer()
            }

            if !summary.entries.isEmpty {
                let maxInitial = 5
                let visibleEntries = showAllTCCPermissions ? summary.entries : Array(summary.entries.prefix(maxInitial))
                let hiddenCount = max(0, summary.entries.count - maxInitial)

                TCCChipFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(visibleEntries) { entry in
                        tccPermissionChip(entry)
                    }

                    if hiddenCount > 0 {
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showAllTCCPermissions.toggle()
                            }
                        } label: {
                            Text(showAllTCCPermissions
                                ? "privacy_uninstaller_show_less".localized
                                : String(format: "privacy_uninstaller_show_more".localized, Int64(hiddenCount)))
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.secondary.opacity(0.12)))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func tccSummaryTitle(_ summary: TCCAppPermissionSummary) -> String {
        let base = String(format: "privacy_uninstaller_tcc_count".localized, Int64(summary.count))
        var parts: [String] = []
        if summary.allowedCount > 0 {
            parts.append(String(format: "privacy_uninstaller_tcc_allowed_count".localized, Int64(summary.allowedCount)))
        }
        if summary.deniedCount > 0 {
            parts.append(String(format: "privacy_uninstaller_tcc_denied_count".localized, Int64(summary.deniedCount)))
        }
        guard !parts.isEmpty else { return base }
        return "\(base) (\(parts.joined(separator: ", ")))"
    }

    private func tccPermissionChip(_ entry: TCCPermissionEntry) -> some View {
        let (statusIcon, tint): (String, Color) = switch entry.authStatus {
        case .allowed: ("checkmark.circle.fill", .green)
        case .denied: ("xmark.circle.fill", .red)
        case .limited: ("exclamationmark.circle.fill", .orange)
        case .unknown: ("questionmark.circle.fill", .secondary)
        }

        let helpParts: [String] = [
            "\(entry.service.localizedTitle): \(entry.authStatus.localizedTitle)",
            entry.scope.localizedTitle,
            entry.lastModified.map { String(format: "privacy_tcc_last_modified".localized, $0.formatted(date: .abbreviated, time: .shortened)) }
        ].compactMap { $0 }

        return HStack(spacing: 5) {
            Image(systemName: statusIcon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
            Image(systemName: entry.service.iconName)
                .font(.system(size: 10))
            Text(entry.service.localizedTitle)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
            if entry.scope == .system {
                Image(systemName: "lock.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(entry.authStatus == .denied ? Color.secondary : Color.primary)
        .background(Capsule().fill(tint.opacity(0.12)))
        .overlay(Capsule().strokeBorder(tint.opacity(0.25), lineWidth: 0.75))
        .help(helpParts.joined(separator: " • "))
    }
    
    private func generateAIExplanation() {
        isGenerating = true
        errorMessage = nil
        
        let lang = settings.language
        let sizeString = ByteCountFormatter.localizedString(fromByteCount: app.size, countStyle: .file)
        
        Task {
            do {
                let stream = try await AIExplanationService.shared.explainAppStream(
                    appName: app.name,
                    bundleID: app.bundleID ?? "Unknown",
                    sizeFormatted: sizeString,
                    language: lang
                )
                
                await MainActor.run {
                    self.aiExplanation = ""
                }
                for try await chunk in stream {
                    await MainActor.run {
                        self.aiExplanation += chunk
                    }
                }
                
                await MainActor.run {
                    self.isGenerating = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isGenerating = false
                }
            }
        }
    }
}

// MARK: - Registry metadata (lazy-loaded, off critical render path)

private struct AppMetadataSection: View {
    let bundleID: String?
    @State private var metadata: UIMetadata?

    var body: some View {
        Group {
            if let metadata {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        DifficultyBadge(difficulty: metadata.difficulty)
                        if let suite = metadata.parentSuite {
                            DetailBadge(
                                title: "uninstaller.metadata.parent_suite".localized,
                                value: suite
                            )
                        }
                    }

                    if !metadata.knownIssues.isEmpty {
                        Label("uninstaller.metadata.known_issues".localized, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)

                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(metadata.knownIssues.enumerated()), id: \.offset) { _, issue in
                                Text(issue)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(cornerRadius: 10)
            }
        }
        .task(id: bundleID) {
            metadata = nil
            guard let bundleID, !bundleID.isEmpty else { return }
            metadata = await UIMetadataProvider.shared.metadata(forBundleID: bundleID)
        }
    }
}

private struct DifficultyBadge: View {
    let difficulty: UninstallDifficulty

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: iconName)
            Text(difficulty.localizationKey.localized)
        }
        .font(.caption)
        .fontWeight(.semibold)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(foregroundColor)
        .background(
            Capsule().fill(foregroundColor.opacity(0.12))
        )
        .overlay(
            Capsule().strokeBorder(foregroundColor.opacity(0.25), lineWidth: 1)
        )
        .help("uninstaller.metadata.difficulty".localized)
    }

    private var iconName: String {
        switch difficulty {
        case .critical: return "exclamationmark.octagon.fill"
        case .high: return "exclamationmark.triangle.fill"
        case .medium: return "info.circle.fill"
        case .low: return "checkmark.circle.fill"
        }
    }

    private var foregroundColor: Color {
        switch difficulty {
        case .critical: return .red
        case .high: return .orange
        case .medium: return .yellow
        case .low: return .secondary
        }
    }
}

private struct TCCChipFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? currentX, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
