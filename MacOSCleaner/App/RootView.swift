// Copyright (C) 2026 AlexTkDev
// SPDX-License-Identifier: LicenseRef-MacOSCleaner-GPLv3-Commons-NC
// Licensed under GNU GPLv3 with Commons Clause v1.0 & Non-Commercial Condition (see LICENSE).

import SwiftUI


struct RootView: View {
    @State private var selectedItem: NavigationItem = .dashboard
    @State private var privacyFilterBundleID: String? = nil
    @State private var workspaceStore: WorkspaceStore
    @State private var isResourceModeBannerVisible: Bool = false
    @State private var didTriggerAutoScanOnStartup: Bool = false
    let cleanupViewModel: CleanupViewModel
    let journal: TransactionJournal
    let appSettings: AppSettings
    @Bindable var permissionsManager: PermissionsManager
    @Bindable var updatePrompt: UpdatePromptController
    @Binding var availableUpdate: AvailableUpdate?

    init(
        cleanupViewModel: CleanupViewModel,
        journal: TransactionJournal,
        appSettings: AppSettings,
        permissionsManager: PermissionsManager,
        updatePrompt: UpdatePromptController,
        availableUpdate: Binding<AvailableUpdate?>
    ) {
        self.cleanupViewModel = cleanupViewModel
        self.journal = journal
        self.appSettings = appSettings
        self.permissionsManager = permissionsManager
        self.updatePrompt = updatePrompt
        self._availableUpdate = availableUpdate
        self._workspaceStore = State(initialValue: WorkspaceStore(journal: journal))
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "version_unknown".localized
    }

    var body: some View {
        ZStack {
            windowBackground

            HStack(spacing: 0) {
                NavigationRailView(selectedItem: $selectedItem)
                    .id(appSettings.language)

                railDivider

                VStack(spacing: 0) {
                    windowTitleBar

                    if isResourceModeBannerVisible {
                        ResourceModeBannerView(
                            hardware: appSettings.hardwareProfile,
                            onOpenSettings: {
                                isResourceModeBannerVisible = false
                                appSettings.hasShownResourceModeBanner = true
                                appSettings.pendingSettingsNavigation = .cleanupScanPerformance
                                selectedItem = .settings
                            },
                            onDismiss: {
                                isResourceModeBannerVisible = false
                                appSettings.hasShownResourceModeBanner = true
                            }
                        )
                        .id(appSettings.language)
                    }

                    contentView(for: selectedItem)
                        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                        // Recreate screen content so every `.localized` string matches the selected language.
                        .id(appSettings.language)
                }
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            }
            .ignoresSafeArea(.container, edges: .top)
            .overlayPreferenceValue(NavRailHoverPreferenceKey.self) { target in
                GeometryReader { proxy in
                    if let target {
                        let rect = proxy[target.anchor]
                        NavRailTooltipLabel(title: target.item.localizedTitle)
                            .frame(height: 0)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 56)
                            .offset(y: rect.midY)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .scale(scale: 0.92, anchor: .leading).combined(with: .opacity)
                            )
                            .animation(.easeInOut(duration: 0.12), value: target.item)
                    }
                }
                .allowsHitTesting(false)
                .zIndex(999)
            }

            GlassOverlayView(manager: GlassOverlayManager.shared)
        }
        .frame(minWidth: 1024, minHeight: 680)
        .applyAppLanguage(appSettings.language)
        .sheet(isPresented: $permissionsManager.showGuidance) {
            PermissionsView(permissionsManager: permissionsManager)
        }
        .sheet(isPresented: $updatePrompt.showSheet) {
            if let update = availableUpdate {
                UpdateAvailableView(
                    update: update,
                    currentVersion: currentVersion,
                    onDismissLater: { updatePrompt.dismissTemporarily() },
                    onDismissForVersion: { updatePrompt.dismissForVersion(update.version) }
                )
            }
        }
        .onAppear {
            appSettings.applyTheme()
        }
        .task {
            Task.detached(priority: .userInitiated) {
                await UserShellEnvironment.shared.prewarm()
            }
            permissionsManager.refresh()
            permissionsManager.showGuidanceIfNeeded()
            presentUpdateIfReady()
            evaluateResourceModeBanner(previousItem: nil, currentItem: selectedItem)
            if workspaceStore.dashboardViewModel.lastUpdatedAt != nil {
                triggerAutoScanIfNeeded()
            }
        }
        .onChange(of: selectedItem) { previous, current in
            evaluateResourceModeBanner(previousItem: previous, currentItem: current)
        }
        .onChange(of: availableUpdate) { _, _ in
            presentUpdateIfReady()
            evaluateResourceModeBanner(previousItem: nil, currentItem: selectedItem)
        }
        .onChange(of: permissionsManager.showGuidance) { _, showing in
            if !showing {
                presentUpdateIfReady()
            }
            evaluateResourceModeBanner(previousItem: nil, currentItem: selectedItem)
        }
        .onChange(of: updatePrompt.showSheet) { _, _ in
            evaluateResourceModeBanner(previousItem: nil, currentItem: selectedItem)
        }
        .onChange(of: appSettings.scanResourceModeAutoAssigned) { _, _ in
            evaluateResourceModeBanner(previousItem: nil, currentItem: selectedItem)
        }
        .onChange(of: workspaceStore.dashboardViewModel.lastUpdatedAt) { _, updatedAt in
            if updatedAt != nil {
                triggerAutoScanIfNeeded()
            }
        }
        .onChange(of: appSettings.language) { _, _ in
            workspaceStore.privacyViewModel.handleLanguageChange()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissionsManager.refresh()
        }
    }

    private func triggerAutoScanIfNeeded() {
        guard !didTriggerAutoScanOnStartup,
              appSettings.autoScanOnStartup,
              cleanupViewModel.state == .idle else { return }
        didTriggerAutoScanOnStartup = true
        cleanupViewModel.startScan()
    }

    private func evaluateResourceModeBanner(previousItem: NavigationItem?, currentItem: NavigationItem) {
        if isResourceModeBannerVisible {
            if let previousItem, previousItem != currentItem {
                isResourceModeBannerVisible = false
                appSettings.hasShownResourceModeBanner = true
                return
            }
            if appSettings.hasShownResourceModeBanner || !appSettings.scanResourceModeAutoAssigned || appSettings.scanResourceMode != .economy {
                isResourceModeBannerVisible = false
            }
            return
        }

        if ResourceModeBannerPolicy.shouldShow(
            selectedItem: currentItem,
            mode: appSettings.scanResourceMode,
            isAutoAssigned: appSettings.scanResourceModeAutoAssigned,
            hasShownBanner: appSettings.hasShownResourceModeBanner,
            isFDASheetPresented: permissionsManager.showGuidance,
            isUpdateSheetPresented: updatePrompt.showSheet
        ) {
            isResourceModeBannerVisible = true
        }
    }

    private func presentUpdateIfReady() {
        updatePrompt.presentIfNeeded(
            update: availableUpdate,
            fdaShowing: permissionsManager.showGuidance
        )
    }

    // MARK: - Background & Rail Divider

    @ViewBuilder
    private var windowBackground: some View {
        if reduceTransparency {
            Color(NSColor.windowBackgroundColor)
                .ignoresSafeArea()
        } else {
            ZStack {
                VisualEffectView(material: .underWindowBackground, blendingMode: .behindWindow)
                    .ignoresSafeArea()

                Color(NSColor.windowBackgroundColor)
                    .opacity(colorScheme == .dark ? 0.85 : 0.90)
                    .ignoresSafeArea()

                if colorScheme == .dark {
                    Color.black.opacity(0.20)
                        .ignoresSafeArea()
                }

                GeometryReader { proxy in
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.08 : 0.05))
                            .blur(radius: 140)
                            .frame(width: proxy.size.width * 0.75, height: proxy.size.height * 0.75)
                            .position(x: proxy.size.width * 0.18, y: proxy.size.height * 0.12)

                        Circle()
                            .fill(Color.purple.opacity(colorScheme == .dark ? 0.06 : 0.03))
                            .blur(radius: 160)
                            .frame(width: proxy.size.width * 0.65, height: proxy.size.height * 0.65)
                            .position(x: proxy.size.width * 0.85, y: proxy.size.height * 0.85)
                    }
                }
                .ignoresSafeArea()
            }
        }
    }

    private var windowTitleBar: some View {
        HStack(spacing: 8) {
            Text(selectedItem.localizedTitle)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer()
            if selectedItem == .dashboard {
                DashboardTitleBarControls(viewModel: workspaceStore.dashboardViewModel)
            }
        }
        .padding(.leading, layoutDirection == .leftToRight ? 42 : 20)
        .padding(.trailing, layoutDirection == .leftToRight ? 20 : 42)
        .frame(height: 36)
        .background(WindowDragArea())
    }

    private var railDivider: some View {
        let baseColor = colorScheme == .dark ? Color.white : Color.primary
        return LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .clear, location: 0.055),
                .init(color: baseColor.opacity(0.08), location: 0.085),
                .init(color: baseColor.opacity(0.08), location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(width: 1)
        .ignoresSafeArea(.container, edges: .top)
    }


    @ViewBuilder
    private func contentView(for item: NavigationItem) -> some View {
        switch item {
        case .dashboard:
            DashboardView(
                viewModel: workspaceStore.dashboardViewModel,
                navigateToCleanup: { selectedItem = .cleanup },
                isCleanupRunning: cleanupViewModel.state == .executing
            )
        case .cleanup:
            CleanupView(
                viewModel: cleanupViewModel,
                permissionsManager: permissionsManager,
                onOpenTrashSettings: {
                    appSettings.pendingSettingsNavigation = .cleanupTrash
                    selectedItem = .settings
                }
            )
        case .diskSpace:
            DiskAnalyzerView(
                settings: appSettings,
                viewModel: workspaceStore.diskAnalyzerViewModel,
                permissionsManager: permissionsManager
            )
        case .duplicates:
            DuplicatesView(
                settings: appSettings,
                viewModel: workspaceStore.duplicatesViewModel,
                permissionsManager: permissionsManager
            )
        case .processes:
            ProcessesView(settings: appSettings, viewModel: workspaceStore.processesViewModel)
        case .startupServices:
            StartupServicesView(settings: appSettings, viewModel: workspaceStore.startupServicesViewModel)
        case .privacy:
            PrivacyView(
                permissionsManager: permissionsManager,
                initialBundleIDFilter: $privacyFilterBundleID,
                viewModel: workspaceStore.privacyViewModel
            )
        case .uninstaller:
            UninstallerView(
                settings: appSettings,
                viewModel: workspaceStore.uninstallerViewModel,
                navigateToCleanup: { selectedItem = .cleanup },
                navigateToPrivacy: { bundleID in
                    privacyFilterBundleID = bundleID
                    selectedItem = .privacy
                },
                scanLimited: !permissionsManager.hasFullDiskAccess,
                permissionsManager: permissionsManager,
                navigateToScanModeSettings: {
                    appSettings.pendingSettingsNavigation = .uninstallerScanMode
                    selectedItem = .settings
                }
            )
        case .settings:
            SettingsView(
                settings: appSettings,
                permissionsManager: permissionsManager,
                onForget: {
                    Task {
                        await appSettings.resetAllAppData(journal: journal)
                    }
                },
                availableUpdate: $availableUpdate
            )
        }
    }
}



#Preview {
    let journal = TransactionJournal()
    let settings = AppSettings()
    let commandRunner = CommandRunner()
    RootView(
        cleanupViewModel: CleanupViewModel(
            engine: CleanupEngine(commandRunner: commandRunner),
            journal: journal,
            settings: settings
        ),
        journal: journal,
        appSettings: settings,
        permissionsManager: PermissionsManager(),
        updatePrompt: UpdatePromptController(),
        availableUpdate: .constant(nil)
    )
}
