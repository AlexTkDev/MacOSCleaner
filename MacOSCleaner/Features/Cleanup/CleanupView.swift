import AppKit
import SwiftUI
import Synchronization

public struct CleanupView: View {
    let viewModel: CleanupViewModel
    @Bindable var permissionsManager: PermissionsManager
    var onOpenTrashSettings: (() -> Void)?
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var colorScheme
    @State private var showLogs = false
    @State private var showCopiedHint = false
    @State private var copyHintTask: Task<Void, Never>?
    @State private var scrollTaskBox = ScrollTaskBox()

    private var shouldShowFooter: Bool {
        viewModel.state == .preview || (viewModel.settings.isDebugMode && !viewModel.scriptLogs.isEmpty)
    }

    private var scanLimited: Bool {
        !permissionsManager.hasFullDiskAccess
    }
    
    public init(
        viewModel: CleanupViewModel,
        permissionsManager: PermissionsManager = PermissionsManager(),
        onOpenTrashSettings: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.permissionsManager = permissionsManager
        self.onOpenTrashSettings = onOpenTrashSettings
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            if scanLimited && viewModel.state != .idle {
                incompleteScanBanner
            }
            if viewModel.settings.isDebugMode && showLogs && !viewModel.scriptLogs.isEmpty && viewModel.state != .failed {
                VSplitView {
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .frame(minHeight: 260)
                        .clipped()
                    
                    logPanel
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 120, idealHeight: 180, maxHeight: 320)
                        .clipped()
                }
            } else {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            
            if shouldShowFooter {
                Divider()

                GlassEffectContainer {
                    footer
                }
            }
        }
        .background {
            if viewModel.state == .scanning || viewModel.state == .executing {
                LinearGradient(
                    colors: [.accentColor.opacity(0.08), .accentColor.opacity(0.02), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .onAppear {
            permissionsManager.refresh()
            if viewModel.settings.enableAI {
                AIExplanationService.shared.prewarm()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissionsManager.refresh()
        }
    }
    
    @ViewBuilder
    private var incompleteScanBanner: some View {
        FullDiskAccessBanner(
            subtitle: "duplicate_fda_skipped_results".localized,
            compact: true
        ) {
            permissionsManager.openFullDiskAccessSettings()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle:
            CleanupIdleView(
                viewModel: viewModel,
                permissionsManager: permissionsManager,
                onOpenTrashSettings: onOpenTrashSettings
            )
        case .scanning:
            progressView(title: "cleanup_scanning".localized, subtitle: viewModel.stepTitle)
        case .preview:
            if viewModel.items.isEmpty {
                statusView(
                    icon: "checkmark.circle.fill",
                    iconColor: .green,
                    title: "cleanup_clean".localized,
                    subtitle: "cleanup_clean_sub".localized,
                    buttonTitle: "cleanup_rescan".localized,
                    action: { viewModel.startScan() }
                )
            } else {
                previewListView
            }
        case .executing:
            progressView(title: "cleanup_cleaning".localized, subtitle: viewModel.stepTitle)
        case .completed:
            completionReportView
        case .failed:
            failedView
        case .cancelled:
            statusView(
                icon: "xmark.circle.fill",
                iconColor: .secondary,
                title: "cancel".localized,
                subtitle: "cancel_description".localized,
                buttonTitle: "close".localized,
                action: { viewModel.reset() }
            )
        }
    }
    
    @ViewBuilder
    private var failedView: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 72, weight: .thin))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.red, .red.opacity(0.7)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: .red.opacity(0.3), radius: 10, x: 0, y: 5)
            
            VStack(spacing: 8) {
                Text("cleanup_failed".localized)
                    .font(.title)
                    .fontWeight(.bold)
                
                if let error = viewModel.lastError {
                    Text(error)
                        .font(.body)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                } else {
                    Text("cleanup_failed_default".localized)
                        .font(.body)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            
            if viewModel.settings.isDebugMode && !viewModel.scriptLogs.isEmpty {
                VStack(alignment: .leading) {
                    Text("cleanup_script_logs".localized)
                        .font(.headline)
                        .padding(.bottom, 4)
                    
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(viewModel.scriptLogs.suffix(50).enumerated()), id: \.offset) { _, log in
                                Text(log)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(height: 150)
                    .padding()
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(8)
                }
                .padding(.horizontal, 40)
            }
            
            Button(action: { viewModel.reset() }) {
                Text("try_again".localized)
                    .fontWeight(.semibold)
                    .frame(width: 150)
            }
            .prominentGlassButtonStyle(tint: .accentColor)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }
    
    @ViewBuilder
    private var completionReportView: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color.green.opacity(0.12))
                            .frame(width: 72, height: 72)

                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 36, weight: .light))
                            .foregroundStyle(.green)
                    }

                    VStack(spacing: 6) {
                        Text("cleanup_complete".localized)
                            .font(.system(.title2, design: .rounded, weight: .bold))

                        let subtitleKey = viewModel.usedPermanentDeletion
                            ? "cleanup_complete_perm_sub"
                            : "cleanup_complete_trash_sub"
                        Text(String(format: subtitleKey.localized, viewModel.totalFreedBytes.formattedByteCount()))
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)

                        if viewModel.usedPermanentDeletion, let apfsDelta = viewModel.apfsDeltaBytes {
                            let formattedDelta = apfsDelta > 0 ? "+\(apfsDelta.formattedByteCount())" : apfsDelta.formattedByteCount()
                            Text(String(format: "cleanup_complete_apfs_delta".localized, formattedDelta))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                }
                .padding(.top, 28)

                if !viewModel.cleanedItems.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("cleanup_summary".localized)
                            .font(.headline)

                        VStack(spacing: 0) {
                            ForEach(Array(viewModel.cleanedItems.enumerated()), id: \.element.id) { index, item in
                                HStack(spacing: 10) {
                                    Image(systemName: item.iconName)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20)

                                    Text(item.displayLabel)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                        .truncationMode(.middle)

                                    Spacer()

                                    Text(item.freedBytes.formattedByteCount())
                                        .font(.subheadline.monospacedDigit())
                                        .fontWeight(.medium)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)

                                if index < viewModel.cleanedItems.count - 1 {
                                    Divider()
                                        .padding(.leading, 44)
                                }
                            }
                        }
                        .glassCard(cornerRadius: 14)
                    }
                }

                if !viewModel.skippedItems.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("cleanup_skipped".localized)
                            .font(.headline)
                            .foregroundStyle(.orange)

                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(viewModel.skippedItems) { item in
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "exclamationmark.triangle.fill")
                                            .font(.caption)
                                            .foregroundStyle(.orange)
                                            .padding(.top, 2)

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.displayLabel)
                                                .font(.subheadline)
                                            Text(item.reason)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                }
                            }
                            .padding(12)
                        }
                        .frame(maxHeight: 140)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.orange.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.orange.opacity(0.25), lineWidth: 1)
                        )
                    }
                }

                if !viewModel.cleanedItems.isEmpty {
                    restartRecommendationCard
                }

                if viewModel.showStarHint {
                    starHintCard
                }

                HStack(spacing: 12) {
                    Button("dashboard_view_all_history".localized) {
                        openWindow(id: "cleanup-history")
                    }
                    .rowButtonStyle()

                    Button(action: { viewModel.reset() }) {
                        Text("done".localized)
                            .fontWeight(.semibold)
                            .frame(minWidth: 120)
                    }
                    .rowButtonStyle(prominent: true, tint: .accentColor)
                }
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
        .onAppear { viewModel.presentStarHintIfFirstCleanup() }
        .onChange(of: viewModel.state) { _, newState in
            if newState != .completed {
                viewModel.dismissStarHint()
            }
        }
    }

    @ViewBuilder
    private var starHintCard: some View {
        let accentColor: Color = colorScheme == .dark ? .yellow : .orange

        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "star.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(accentColor)
                .frame(width: 28, height: 28)

            Text("cleanup_star_hint_body".localized)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            Button {
                if let url = URL(string: "https://github.com/AlexTkDev/MacOSCleaner") {
                    NSWorkspace.shared.open(url)
                }
                viewModel.dismissStarHint()
            } label: {
                Text("about_star_github".localized)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .rowButtonStyle(tint: accentColor)

            Button {
                viewModel.dismissStarHint()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("close".localized)
            .help("close".localized)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(accentColor.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(accentColor.opacity(0.18), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var restartRecommendationCard: some View {
        let accentColor: Color = .accentColor

        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(accentColor)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text("cleanup_restart_recommended_title".localized)
                    .font(.subheadline.weight(.semibold))
                Text("cleanup_restart_recommended_body".localized)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button {
                SystemMaintenanceService.requestSystemRestart()
            } label: {
                Label("restart_mac_button".localized, systemImage: "power")
                    .font(.subheadline.weight(.medium))
            }
            .rowButtonStyle(tint: accentColor)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(accentColor.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(accentColor.opacity(0.18), lineWidth: 1)
        )
    }
    
    private func statusView(
        icon: String,
        iconColor: Color = .accentColor,
        title: String,
        subtitle: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 32) {
            ZStack {
                Circle()
                    .fill(iconColor.opacity(0.1))
                    .frame(width: 120, height: 120)
                
                Image(systemName: icon)
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(iconColor)
            }
            
            VStack(spacing: 12) {
                Text(title)
                    .font(.system(.title, design: .rounded, weight: .bold))
                
                Text(subtitle)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }
            
            Button(action: action) {
                Text(buttonTitle)
                    .fontWeight(.semibold)
                    .frame(width: 150)
            }
            .prominentGlassButtonStyle(tint: .accentColor)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }
    
    private func progressView(title: String, subtitle: String) -> some View {
        GeometryReader { proxy in
            let isCompact = proxy.size.height < 420
            let needsScroll = proxy.size.height < 300
            let scanView = AnimatedScanView(
                title: title,
                subtitle: subtitle,
                currentStep: viewModel.currentStep,
                totalSteps: viewModel.totalSteps,
                isCompact: isCompact,
                onCancel: { viewModel.cancel() }
            )
            .padding(.vertical, isCompact ? 10 : 16)
            .frame(maxWidth: .infinity)

            if needsScroll {
                ScrollView(.vertical, showsIndicators: false) {
                    scanView
                }
            } else {
                scanView
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var previewListView: some View {
        return VStack(spacing: 0) {
            WorkspaceHeaderBar {
                VStack(alignment: .leading, spacing: 4) {
                    Text("cleanup_scan_results".localized)
                        .font(.title2)
                        .fontWeight(.bold)
                    Text("cleanup_scan_results_sub".localized)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()

                Picker("cleanup_large_threshold_label".localized, selection: Bindable(viewModel.settings).largeFileSizeThreshold) {
                    ForEach(LargeFileSizeThreshold.allCases) { threshold in
                        Text(threshold.localizedName).tag(threshold)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 140)
                .onChange(of: viewModel.settings.largeFileSizeThreshold) { _, _ in
                    viewModel.startScan()
                }

                Button(action: { viewModel.startScan() }) {
                    Label("cleanup_rescan".localized, systemImage: "arrow.clockwise")
                        .fontWeight(.medium)
                }
                .glassButtonStyle()
                .controlSize(.regular)
            }

            Divider()

            List {
                Section(header:
                    HStack {
                        Text("cleanup_recommended".localized)
                        Spacer()
                        Button(viewModel.items.allSatisfy { $0.isSelected } ? "cleanup_deselect_all".localized : "cleanup_select_all".localized) {
                            let allSelected = viewModel.items.allSatisfy { $0.isSelected }
                            viewModel.updateAllSelection(isSelected: !allSelected)
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                ) {
                    ForEach(viewModel.items) { category in
                        categoryDisclosureGroup(for: category)
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    // MARK: - Category Row

    private func categoryRow(_ category: CleanupPreviewItem) -> some View {
        HStack(spacing: 8) {
            if category.isDeletable {
                Image(systemName: category.isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 14))
                    .foregroundColor(category.isSelected ? .accentColor : .secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        viewModel.toggleSelection(for: category.id)
                    }
            } else {
                Image(systemName: "info.circle")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary.opacity(0.5))
                    .frame(width: 20, height: 20)
            }

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(category.displayLabel)
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundColor(.primary)
                        if isDevCategory(category.category) {
                            devCacheBadge()
                        }
                    }
                    riskBadge(for: category.risk)
                }

                Spacer()

                Text(category.sizeBytes.formattedByteCount())
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                viewModel.toggleCategoryExpansion(category.id)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Category DisclosureGroup

    private func categoryDisclosureGroup(for category: CleanupPreviewItem) -> some View {
        let isExpanded = viewModel.isExpanded(category.id)
        return DisclosureGroup(isExpanded: Binding(
            get: { isExpanded },
            set: { _ in viewModel.toggleCategoryExpansion(category.id) }
        )) {
            ForEach(viewModel.visibleItems(for: category.id)) { item in
                CleanupFileRow(item: item, settings: viewModel.settings) {
                    viewModel.toggleSelection(for: item.id)
                }
                .padding(.leading, 8)
            }
            if viewModel.hasMoreItems(category.id) {
                Button {
                    viewModel.showAllItems(category.id)
                } label: {
                    Text(String(format: "cleanup_show_all_count".localized, viewModel.remainingCount(category.id)))
                        .font(.caption)
                        .foregroundColor(.accentColor)
                }
                .padding(.leading, 32)
                .padding(.vertical, 4)
            }
        } label: {
            categoryRow(category)
        }
        .listRowBackground(
            viewModel.selectedItemId == category.id
                ? Color.accentColor.opacity(0.1)
                : Color.clear
        )
    }

    // MARK: - Risk Badge
    private func riskBadge(for risk: OperationRisk) -> some View {
        Text(risk.localizedTitle.uppercased())
            .font(.system(size: 9, weight: .bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(riskColor(for: risk).opacity(0.15))
            .foregroundColor(riskColor(for: risk))
            .cornerRadius(4)
    }
    
    private func riskColor(for risk: OperationRisk) -> Color {
        switch risk {
        case .safe: return .green
        case .rebuildable: return .blue
        case .userData: return .red
        case .protected: return .secondary
        }
    }

    private func devCacheBadge() -> some View {
        Text("cleanup_dev_badge".localized)
            .font(.system(size: 9, weight: .bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.purple.opacity(0.15))
            .foregroundColor(.purple)
            .cornerRadius(4)
    }

    private func isDevCategory(_ category: String?) -> Bool {
        guard let category else { return false }
        return ["gradle_maven", "flutter_dart", "xcode", "android_caches",
                "android_sdk", "ide_caches", "language_caches",
                "swift_pm_cache", "carthage_cache"].contains(category)
    }
    
    @ViewBuilder
    private var logPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Resize handle & Header
            HStack {
                HStack(spacing: 4) {
                    Image(systemName: "terminal")
                    Text(String(format: "cleanup_debug_log".localized, viewModel.scriptLogs.count))
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
                
                Spacer()
                
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showLogs = false
                    }
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(NSColor.controlBackgroundColor))
            .overlay(
                Rectangle()
                    .frame(height: 1)
                    .foregroundColor(Color(NSColor.separatorColor)),
                alignment: .bottom
            )
            
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(viewModel.scriptLogs.enumerated()), id: \.offset) { idx, log in
                            Text(log)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(log.hasPrefix("[stderr]") ? .red :
                                                 log.hasPrefix("[debug]") ? .orange : .secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(idx)
                        }
                    }
                    .padding(8)
                }
                .background(Color.black.opacity(0.12))
                .onChange(of: viewModel.scriptLogs.count) { _, _ in
                    scrollTaskBox.task?.cancel()
                    scrollTaskBox.task = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(50))
                        guard !Task.isCancelled else { return }
                        if let last = viewModel.scriptLogs.indices.last {
                            withAnimation(.easeOut(duration: 0.15)) {
                                proxy.scrollTo(last, anchor: .bottom)
                            }
                        }
                    }
                }
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
    }
    
    private var footer: some View {
        HStack(spacing: 16) {
            if viewModel.state == .preview {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.accentColor)
                        .font(.system(size: 13, weight: .bold))
                    Text(String(format: "cleanup_selected".localized, viewModel.selectedSizeBytes.formattedByteCount(forceGB: true)))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundColor(.primary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(Color.accentColor.opacity(0.12))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(Color.accentColor.opacity(0.25), lineWidth: 1)
                )
            }
            
            if viewModel.settings.isDebugMode && !viewModel.scriptLogs.isEmpty {
                HStack(spacing: 16) {
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            showLogs.toggle()
                        }
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: showLogs ? "chevron.down.square" : "chevron.up.square")
                            Text(showLogs ? "cleanup_hide_logs".localized : "cleanup_show_logs".localized)
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)

                    Button(action: {
                        let text = viewModel.scriptLogs.joined(separator: "\n")
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                        
                        withAnimation {
                            showCopiedHint = true
                        }
                        copyHintTask?.cancel()
                        copyHintTask = Task {
                            try? await Task.sleep(for: .seconds(2))
                            guard !Task.isCancelled else { return }
                            withAnimation {
                                showCopiedHint = false
                            }
                        }
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: showCopiedHint ? "checkmark.circle.fill" : "doc.on.clipboard")
                            Text(showCopiedHint ? "cleanup_copy_logs".localized : "cleanup_copy".localized)
                        }
                        .font(.caption)
                        .foregroundColor(showCopiedHint ? .green : .secondary)
                    }
                    .buttonStyle(.plain)
                    .onDisappear {
                        copyHintTask?.cancel()
                        copyHintTask = nil
                    }
                }
            }
            
            Spacer()
            
            if viewModel.state == .preview {
                Button("reset".localized) {
                    viewModel.reset()
                }
                .glassButtonStyle()
                .keyboardShortcut(.cancelAction)
                
                Button(action: {
                    viewModel.executeCleanup()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                        Text("cleanup_now".localized)
                            .fontWeight(.bold)
                    }
                    .padding(.horizontal, 8)
                }
                .prominentGlassButtonStyle()
                .keyboardShortcut(.defaultAction)
                .disabled(!viewModel.hasSelectedItems)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }
}

struct CleanupFileRow: View {
    let item: CleanupPreviewItem
    let settings: AppSettings
    let onToggleSelection: () -> Void

    @State private var isExpanded = false
    @State private var aiExplanation = ""
    @State private var verdict: AIExplanationResult.Verdict? = nil
    @State private var isGenerating = false
    @State private var errorMessage: String? = nil
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if item.isDeletable {
                    Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 12))
                        .foregroundColor(item.isSelected ? .accentColor : .secondary)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            onToggleSelection()
                        }
                } else {
                    Image(systemName: "info.circle")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary.opacity(0.5))
                        .frame(width: 18, height: 18)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.path ?? item.displayLabel)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(item.risk == .userData ? .red : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .environment(\.layoutDirection, item.path == nil ? layoutDirection : .leftToRight)

                    if let date = item.modificationDate {
                        Text(date.formatted(.dateTime.day().month().year().locale(LanguageManager.shared.currentLocale)))
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }

                    if let description = item.description, !description.isEmpty {
                        Text(description)
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer()

                if let path = item.path {
                    Button {
                        let resolvedPath = (path as NSString).expandingTildeInPath
                        let url = URL(fileURLWithPath: resolvedPath)
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Image(systemName: "arrow.up.forward.app")
                            .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)
                    .help("uninstaller_show_in_finder".localized)
                }

                if let path = item.path {
                    AIExplainButton(isExpanded: isExpanded, isEnabledSetting: settings.enableAI) {
                        withAnimation(.spring()) {
                            isExpanded.toggle()
                        }
                        if isExpanded && aiExplanation.isEmpty && !isGenerating {
                            generateAIExplanation(path: path)
                        }
                    }
                }

                Text(item.isSizeUnknown ? "cleanup_size_unknown".localized : item.sizeBytes.formattedByteCount())
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 2)
            
            if isExpanded {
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
                                ProgressView().controlSize(.small).frame(width: 16, height: 16)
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
                .padding(.leading, 26)
                .padding(.bottom, 4)
            }
        }
    }

    private func generateAIExplanation(path: String) {
        isGenerating = true
        errorMessage = nil
        
        let lang = settings.language
        Task {
            do {
                let stream = try await AIExplanationService.shared.explainCleanupFileStream(
                    fileName: item.label,
                    filePath: path,
                    category: item.category ?? "Cache/Temporary Data",
                    sizeFormatted: item.sizeBytes.formattedByteCount(),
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
                    self.aiExplanation = item.category ?? item.label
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

private final class ScrollTaskBox {
    var task: Task<Void, Never>?
}
