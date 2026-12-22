import SwiftUI

public struct ProcessesView: View {
    let settings: AppSettings
    @Bindable var viewModel: ProcessesViewModel
    @State private var isEditMode = false
    @State private var expandedGroupIDs: Set<String> = []

    public init(settings: AppSettings, viewModel: ProcessesViewModel = ProcessesViewModel()) {
        self.settings = settings
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            processesHeaderBar

            Divider()

            if isEditMode {
                selectionToolbar
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if let message = viewModel.aiReclaimMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(message)
                        .font(.caption)
                    Spacer()
                    Button(action: { viewModel.aiReclaimMessage = nil }) {
                        Image(systemName: "xmark")
                            .font(.caption2)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
                .background(Color.green.opacity(0.08))
            }

            if viewModel.isLoading && viewModel.processes.isEmpty {
                AnimatedScanView(
                    title: "processes_scanning".localized,
                    subtitle: "",
                    currentStep: 0,
                    totalSteps: 1
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = viewModel.lastError, viewModel.processes.isEmpty {
                errorView(error)
            } else if viewModel.showAIOrphansOnly {
                aiOrphansList
            } else if viewModel.filteredProcesses.isEmpty && !viewModel.searchText.isEmpty {
                emptySearchView
            } else if viewModel.processes.isEmpty {
                emptyView
            } else {
                if viewModel.viewMode == .grouped {
                    groupedProcessList
                } else {
                    flatProcessList
                }
            }
        }
        .sheet(isPresented: $viewModel.showBlacklistAlert) {
            blacklistSheet
        }
        .sheet(isPresented: $viewModel.showWhitelistAlert) {
            whitelistSheet
        }
        .onAppear {
            viewModel.sortOption = settings.processSortOption
            viewModel.refreshInterval = settings.processRefreshInterval
            viewModel.aiIdleThresholdHours = settings.aiProcessIdleThreshold.rawValue
            if settings.enableAI {
                AIExplanationService.shared.prewarm()
            }
            Task { await viewModel.scanIfNeeded() }
            if settings.processRefreshInterval != .manual {
                viewModel.startAutoRefresh(interval: settings.processRefreshInterval)
            }
        }
        .onDisappear {
            viewModel.stopAutoRefresh()
        }
        .onChange(of: settings.processRefreshInterval) { _, newValue in
            viewModel.startAutoRefresh(interval: newValue)
        }
        .onChange(of: settings.processSortOption) { _, newValue in
            viewModel.sortOption = newValue
        }
        .onChange(of: settings.aiProcessIdleThreshold) { _, newValue in
            viewModel.aiIdleThresholdHours = newValue.rawValue
            Task { await viewModel.scan() }
        }
    }

    private var processesHeaderBar: some View {
        GlassEffectContainer {
            WorkspaceHeaderBar {
                if !viewModel.memoryHogs.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "memorychip")
                        Text(viewModel.totalMemoryFormatted)
                            .monospacedDigit()
                    }
                    .font(.caption)
                    .fontWeight(.medium)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .foregroundStyle(Color.red)
                    .background(Capsule().fill(Color.red.opacity(0.1)))
                    .overlay(Capsule().strokeBorder(Color.red.opacity(0.3), lineWidth: 1))
                }

                if !viewModel.aiActionableNodes.isEmpty {
                    Button(action: { viewModel.showAIOrphansOnly.toggle() }) {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                            Text(String(
                                format: "processes_ai_orphans_pill_format".localized,
                                viewModel.aiActionableNodes.count,
                                viewModel.aiActionableFootprintFormatted
                            ))
                            .monospacedDigit()
                        }
                        .font(.caption)
                        .fontWeight(.medium)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .foregroundStyle(viewModel.showAIOrphansOnly ? Color.white : Color.orange)
                        .background(Capsule().fill(viewModel.showAIOrphansOnly ? Color.orange : Color.orange.opacity(0.12)))
                        .overlay(Capsule().strokeBorder(Color.orange.opacity(0.35), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                CompactSearchField(
                    placeholder: "processes_search".localized,
                    text: $viewModel.searchText,
                    width: 210
                )

                Menu {
                    Picker("view_mode".localized, selection: $viewModel.viewMode) {
                        ForEach(ProcessesViewModel.ViewMode.allCases) { mode in
                            Text(mode.localizedName).tag(mode)
                        }
                    }
                    Divider()
                    Picker("sort_by".localized, selection: $viewModel.sortOption) {
                        ForEach(ProcessSortOption.allCases) { option in
                            Text(option.localizedName).tag(option)
                        }
                    }
                    Divider()
                    Button(action: {
                        isEditMode.toggle()
                        if !isEditMode {
                            viewModel.deselectAll()
                        }
                    }) {
                        Label(
                            isEditMode ? "cancel_selection".localized : "select_multiple".localized,
                            systemImage: isEditMode ? "xmark.circle" : "checkmark.circle"
                        )
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button(action: { viewModel.showBlacklistAlert = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark.circle")
                        if !viewModel.blacklist.isEmpty {
                            Text("\(viewModel.blacklist.count)")
                                .font(.system(size: 10, weight: .bold))
                        }
                    }
                }
                .glassButtonStyle()
                .help("processes_tooltip_blacklist".localized)

                Button(action: { viewModel.showWhitelistAlert = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "lock.circle")
                        if !viewModel.whitelist.isEmpty {
                            Text("\(viewModel.whitelist.count)")
                                .font(.system(size: 10, weight: .bold))
                        }
                    }
                }
                .glassButtonStyle()
                .help("processes_tooltip_whitelist".localized)

                ScanStatusPill(lastUpdatedAt: viewModel.lastUpdatedAt)

                Button(action: { Task { await viewModel.scan() } }) {
                    Image(systemName: "arrow.clockwise")
                }
                .glassButtonStyle()
                .help("processes_tooltip_refresh".localized)
            }
        }
    }

    private var selectionToolbar: some View {
        GlassEffectContainer {
            HStack(spacing: 12) {
                Button(action: viewModel.selectAll) {
                    Label("select_all".localized, systemImage: "checkmark.circle")
                }
                .glassButtonStyle()

                Button(action: viewModel.deselectAll) {
                    Label("deselect_all".localized, systemImage: "circle")
                }
                .glassButtonStyle()

                Spacer()

                Text(String(format: "processes_selected_count".localized, viewModel.selection.count))
                    .font(.caption)
                    .foregroundColor(.secondary)

                Button(action: { Task { await viewModel.terminateSelected() } }) {
                    Label("terminate_selected".localized, systemImage: "xmark.circle")
                }
                .glassButtonStyle()
                .disabled(viewModel.selection.isEmpty)

                Button(role: .destructive, action: { Task { await viewModel.forceKillSelected() } }) {
                    Label("force_kill_selected".localized, systemImage: "exclamationmark.triangle")
                }
                .destructiveGlassButtonStyle()
                .disabled(viewModel.selection.isEmpty)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private var groupedProcessList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(viewModel.displayedGroups) { group in
                    processGroupRow(group)
                        .onAppear {
                            viewModel.loadMoreGroupsIfNeeded(currentGroup: group)
                        }
                    Divider()
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .glassCard()
            .padding()
        }
    }

    private var flatProcessList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(viewModel.displayedProcesses) { process in
                    processRow(process)
                        .onAppear {
                            viewModel.loadMoreProcessesIfNeeded(currentProcess: process)
                        }
                    Divider()
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .glassCard()
            .padding()
        }
    }

    private func processGroupRow(_ group: ProcessGroup) -> some View {
        let isExpandedBinding = Binding(
            get: { expandedGroupIDs.contains(group.id) || group.isExpanded },
            set: { newValue in
                if newValue {
                    expandedGroupIDs.insert(group.id)
                } else {
                    expandedGroupIDs.remove(group.id)
                }
            }
        )
        return DisclosureGroup(isExpanded: isExpandedBinding) {
            ForEach(group.processes) { process in
                processRow(process)
                    .padding(.leading, 20)
            }
        } label: {
            HStack(spacing: 12) {
                HStack(spacing: 12) {
                    if let icon = group.processes.first(where: { $0.bundleID != nil }) {
                        AppIconView(path: icon.path)
                    } else {
                        Image(systemName: "app.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.secondary)
                            .frame(width: 24)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(group.displayName)
                            .font(.system(.body, design: .monospaced))
                            .fontWeight(.medium)

                        HStack(spacing: 8) {
                            Text(String(format: "processes_process_count".localized, group.processCount))
                                .font(.caption)
                                .foregroundColor(.secondary)

                            HStack(spacing: 2) {
                                Image(systemName: "cpu")
                                    .font(.system(size: 10))
                                Text(group.totalCPUFormatted)
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                            }
                            .foregroundColor(group.totalCPU > 50 ? .red : .secondary)

                            HStack(spacing: 2) {
                                Image(systemName: "memorychip")
                                    .font(.system(size: 10))
                                Text(group.totalMemoryFormatted)
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                            }
                            .foregroundColor(group.totalMemory > 1_000_000_000 ? .red : .secondary)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if isExpandedBinding.wrappedValue {
                        expandedGroupIDs.remove(group.id)
                    } else {
                        expandedGroupIDs.insert(group.id)
                    }
                }

                Spacer()

                ProcessSplitButton(
                    title: "processes_terminate_all".localized,
                    onTerminate: { Task { await viewModel.terminateGroup(group) } },
                    onForceKill: { Task { await viewModel.forceKillGroup(group) } }
                )
            }
            .padding(.vertical, 8)
        }
    }

    private func processRow(_ process: RunningProcess) -> some View {
        ProcessRow(
            process: process,
            permission: viewModel.checkPermission(process),
            isSelected: viewModel.selection.contains(process.pid),
            settings: settings,
            onTerminate: {
                GlassOverlayManager.shared.showAlert(
                    title: "processes_confirm_terminate".localized,
                    message: String(format: "processes_confirm_terminate_message".localized, process.name, process.pid),
                    type: .warning,
                    primaryButtonTitle: "processes_terminate".localized,
                    primaryAction: {
                        Task { await viewModel.terminate(process) }
                    }
                )
            },
            onForceKill: {
                GlassOverlayManager.shared.showAlert(
                    title: "processes_confirm_force".localized,
                    message: String(format: "processes_confirm_force_message".localized, process.name, process.pid),
                    type: .critical,
                    primaryButtonTitle: "processes_force_kill".localized,
                    primaryAction: {
                        Task { await viewModel.forceKill(process) }
                    }
                )
            },
            onToggleSelection: { viewModel.toggleSelection(process) }
        )
    }

    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "cpu")
                .font(.system(size: 64, weight: .thin))
                .foregroundColor(.secondary.opacity(0.5))
            VStack(spacing: 8) {
                Text("processes_no_processes".localized)
                    .font(.headline)
                Text("processes_no_processes_sub".localized)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptySearchView: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 64, weight: .thin))
                .foregroundColor(.secondary.opacity(0.5))
            Text("processes_no_results".localized)
                .font(.headline)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorView(_ error: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 64, weight: .thin))
                .foregroundColor(.orange)
            VStack(spacing: 8) {
                Text("processes_scan_failed".localized)
                    .font(.headline)
                Text(error)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            Button("try_again".localized) {
                Task { await viewModel.scan() }
            }
            .prominentGlassButtonStyle(tint: .accentColor)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var blacklistSheet: some View {
        VStack(spacing: 16) {
            Text("processes_blacklist_title".localized)
                .font(.headline)

            Text("processes_tooltip_blacklist".localized)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                TextField("processes_blacklist_placeholder".localized, text: $viewModel.newBlacklistEntry)
                    .textFieldStyle(.roundedBorder)
                Button("add".localized) {
                    Task { await viewModel.addToBlacklist() }
                }
                .prominentGlassButtonStyle(tint: .accentColor)
                .disabled(viewModel.newBlacklistEntry.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            List {
                ForEach(viewModel.blacklist, id: \.self) { name in
                    HStack {
                        Text(name)
                            .font(.system(.body, design: .monospaced))
                        Spacer()
                        Button(action: { Task { await viewModel.removeFromBlacklist(name) } }) {
                            Image(systemName: "minus.circle")
                                .foregroundColor(.red)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button("done".localized) {
                viewModel.showBlacklistAlert = false
            }
            .prominentGlassButtonStyle(tint: .accentColor)
        }
        .padding()
        .frame(width: 420, height: 380)
    }

    private var whitelistSheet: some View {
        VStack(spacing: 16) {
            Text("processes_whitelist_title".localized)
                .font(.headline)

            Text("processes_tooltip_whitelist".localized)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                TextField("processes_whitelist_placeholder".localized, text: $viewModel.newWhitelistEntry)
                    .textFieldStyle(.roundedBorder)
                Button("add".localized) {
                    Task { await viewModel.addToWhitelist() }
                }
                .prominentGlassButtonStyle(tint: .accentColor)
                .disabled(viewModel.newWhitelistEntry.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            List {
                ForEach(viewModel.whitelist, id: \.self) { name in
                    HStack {
                        Text(name)
                            .font(.system(.body, design: .monospaced))
                        Spacer()
                        Button(action: { Task { await viewModel.removeFromWhitelist(name) } }) {
                            Image(systemName: "minus.circle")
                                .foregroundColor(.red)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button("done".localized) {
                viewModel.showWhitelistAlert = false
            }
            .prominentGlassButtonStyle(tint: .accentColor)
        }
        .padding()
        .frame(width: 420, height: 380)
    }
    private var aiOrphansList: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: { viewModel.showAIOrphansOnly = false }) {
                    Label("processes_ai_back_to_all".localized, systemImage: "chevron.backward")
                }
                .glassButtonStyle()

                Spacer()

                if !viewModel.aiOrphanNodes.isEmpty {
                    Button(role: .destructive, action: { Task { await viewModel.cleanAIOrphans() } }) {
                        Label(
                            String(format: "processes_ai_clean_orphans_format".localized, viewModel.aiOrphanNodes.count),
                            systemImage: "trash"
                        )
                    }
                    .destructiveGlassButtonStyle()
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(viewModel.aiActionableNodes) { node in
                        AIProcessNodeCard(
                            node: node,
                            onGracefulQuit: { Task { await viewModel.terminateAINode(node, allowForceKill: false) } },
                            onForceKill: { Task { await viewModel.terminateAINode(node, allowForceKill: true) } }
                        )
                    }
                }
                .padding()
            }
        }
    }
}

private struct AIProcessNodeCard: View {
    let node: AIProcessNode
    let onGracefulQuit: () -> Void
    let onForceKill: () -> Void

    @State private var isExpanded = false

    private var badgeTitle: String {
        switch node.health {
        case .orphanedMCP: return "processes_ai_badge_orphaned_mcp".localized
        case .orphanedWorker: return "processes_ai_badge_orphaned_worker".localized
        case .staleAgent: return "processes_ai_badge_idle_agent".localized
        case .active: return "processes_ai_badge_active".localized
        }
    }

    private var badgeColor: Color {
        node.health.isOrphan ? .green : .orange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(node.displayName)
                            .font(.system(.body, design: .monospaced))
                            .fontWeight(.semibold)
                        Text(badgeTitle)
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .foregroundStyle(badgeColor)
                            .background(Capsule().fill(badgeColor.opacity(0.14)))
                    }
                    HStack(spacing: 8) {
                        Text(String(format: "process_pid_format".localized, Int64(node.pid)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let cwd = node.projectWorkingDir, !cwd.isEmpty {
                            Text(NormalizedPath.displayString(URL(fileURLWithPath: cwd)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        if node.hasBrokenStdioPipe {
                            Text("EOF")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(node.subtreeFootprintFormatted)
                        .font(.system(.caption, design: .monospaced))
                        .fontWeight(.semibold)
                    HStack(spacing: 6) {
                        Button("processes_ai_graceful_quit".localized, action: onGracefulQuit)
                            .glassButtonStyle()
                        Button("processes_terminate".localized, action: onForceKill)
                            .destructiveGlassButtonStyle()
                    }
                }
            }

            if !node.children.isEmpty {
                DisclosureGroup(
                    String(format: "processes_ai_children_format".localized, node.children.count),
                    isExpanded: $isExpanded
                ) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(node.children) { child in
                            HStack {
                                Text("↳ \(child.displayName) (\(String(format: "process_pid_format".localized, Int64(child.pid))))")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(child.subtreeFootprintFormatted)
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
                .font(.caption)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

private struct AppIconView: View {
    let path: String?

    var body: some View {
        CachedFileIconView(path: path, size: 20) {
            Image(systemName: "app.fill")
                .font(.system(size: 18))
                .foregroundColor(.secondary)
        }
    }
}

#Preview {
    ProcessesView(settings: AppSettings())
}
