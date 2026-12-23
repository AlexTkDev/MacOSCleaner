import AppKit
import SwiftUI
import QuickLook

public struct DiskAnalyzerView: View {
    let settings: AppSettings
    @Bindable var viewModel: DiskAnalyzerViewModel
    @Bindable var permissionsManager: PermissionsManager
    @State private var showCoveragePopover = false

    public init(
        settings: AppSettings,
        viewModel: DiskAnalyzerViewModel = DiskAnalyzerViewModel(),
        permissionsManager: PermissionsManager = PermissionsManager()
    ) {
        self.settings = settings
        self.viewModel = viewModel
        self.permissionsManager = permissionsManager
    }

    public var body: some View {
        Group {
            if viewModel.isIdle {
                DiskAnalyzerIdleView(
                    viewModel: viewModel,
                    permissionsManager: permissionsManager
                )
            } else {
                resultsWorkspace
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.deletionFeedback?.id)
        .quickLookPreview($viewModel.quickLookURL)
        .onAppear {
            permissionsManager.refresh()
            if settings.enableAI {
                AIExplanationService.shared.prewarm()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissionsManager.refresh()
        }
    }

    private var resultsWorkspace: some View {
        VStack(spacing: 0) {
            headerControlsView

            FDAAccessBanner(permissionsManager: permissionsManager)

            Divider()

            GlassEffectContainer {
                HStack {
                    categoryFilterView
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }

            if let feedback = viewModel.deletionFeedback {
                Divider()
                deletionFeedbackBanner(feedback)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if let locationError = viewModel.locationErrorMessage {
                Divider()
                Text(locationError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 6)
            }

            if viewModel.showsScanCoverageNotice {
                Divider()
                scanCoverageBanner
            } else if viewModel.skippedExclusionCount > 0, !viewModel.isScanning {
                Divider()
                Text(String(format: "disk_analyzer_skipped_exclusions".localized, Int64(viewModel.skippedExclusionCount)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 6)
            }

            Divider()

            VStack(spacing: 12) {
                if !viewModel.isScanning && viewModel.currentItem != nil {
                    breadcrumbsView
                }

                if viewModel.isScanning {
                    scanningView
                } else if viewModel.displayedItems.isEmpty {
                    emptyView
                } else {
                    itemsListView
                }
            }
            .padding(16)
        }
    }
    
    private var headerControlsView: some View {
        GlassEffectContainer {
            WorkspaceHeaderBar {
                Button {
                    viewModel.resetToIdle()
                } label: {
                    Image(systemName: "chevron.backward")
                }
                .secondaryGlassButtonStyle()
                .help("disk_analyzer_new_analysis".localized)

                Menu {
                    Button(action: { viewModel.startScanIfAvailable(for: DiskAnalyzerViewModel.homeDirectoryURL) }) {
                        Label("duplicate_folder_home".localized, systemImage: "house")
                    }
                    Button(action: { viewModel.startScanIfAvailable(for: DiskAnalyzerViewModel.downloadsDirectoryURL) }) {
                        Label("duplicate_folder_downloads".localized, systemImage: "arrow.down.circle")
                    }
                    Button(action: {
                        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                            ?? DiskAnalyzerViewModel.homeDirectoryURL.appendingPathComponent("Documents")
                        viewModel.startScanIfAvailable(for: documents)
                    }) {
                        Label("duplicate_folder_documents".localized, systemImage: "doc")
                    }
                    Divider()
                    Button(action: { viewModel.selectFolderAndScan(startingAt: viewModel.rootURL) }) {
                        Label("duplicate_folder_custom".localized, systemImage: "folder.badge.plus")
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder")
                        Text(viewModel.rootURL?.lastPathComponent ?? DiskAnalyzerViewModel.homeDirectoryURL.lastPathComponent)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 200, alignment: .leading)
                    }
                }
                .secondaryGlassButtonStyle()

                Spacer(minLength: 8)

                CompactSearchField(
                    placeholder: "disk_analyzer_search_placeholder".localized,
                    text: $viewModel.searchQuery,
                    width: 220
                )

                ScanStatusPill(lastUpdatedAt: viewModel.lastUpdatedAt)

                if viewModel.isScanning {
                    Button {
                        viewModel.cancelScan()
                    } label: {
                        Text("cancel".localized)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .secondaryGlassButtonStyle()
                } else {
                    Button {
                        if let root = viewModel.rootURL {
                            viewModel.startScanIfAvailable(for: root)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise")
                            Text("disk_analyzer_scan".localized)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .prominentGlassButtonStyle(tint: .accentColor)
                    .disabled(viewModel.rootURL == nil || viewModel.isScanning)
                }
            }
        }
    }
    
    private var scanCoverageBanner: some View {
        Button {
            showCoveragePopover = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "eye.slash")
                    .foregroundStyle(.secondary)
                Text(coverageSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showCoveragePopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                if viewModel.skippedExclusionCount > 0 {
                    Text(String(format: "disk_analyzer_skipped_exclusions".localized, Int64(viewModel.skippedExclusionCount)))
                }
                if viewModel.hiddenUnscannedBytes > 0 {
                    Text(String(format: "disk_analyzer_hidden_space".localized, viewModel.hiddenUnscannedBytes.formattedByteCount()))
                }
                if !viewModel.inaccessibleURLs.isEmpty {
                    Text("disk_analyzer_inaccessible_folders".localized)
                        .font(.headline)
                    ForEach(viewModel.inaccessibleURLs, id: \.path) { url in
                        Text(url.path)
                            .font(.caption)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(12)
            .frame(minWidth: 280, maxWidth: 420, alignment: .leading)
        }
    }

    private var coverageSummary: String {
        var parts: [String] = []
        if !viewModel.inaccessibleURLs.isEmpty {
            parts.append(String(format: "disk_analyzer_inaccessible_count".localized, Int64(viewModel.inaccessibleURLs.count)))
        }
        if viewModel.skippedExclusionCount > 0 {
            parts.append(String(format: "disk_analyzer_skipped_exclusions".localized, Int64(viewModel.skippedExclusionCount)))
        }
        if viewModel.hiddenUnscannedBytes > 0 {
            parts.append(String(format: "disk_analyzer_hidden_space".localized, viewModel.hiddenUnscannedBytes.formattedByteCount()))
        }
        return parts.joined(separator: " · ")
    }

    private func deletionFeedbackBanner(_ feedback: DiskDeletionFeedback) -> some View {
        HStack(spacing: 8) {
            Image(systemName: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(feedback.isError ? .red : .green)
            Text(feedback.localizedMessage)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                viewModel.dismissDeletionFeedback()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("close".localized)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background((feedback.isError ? Color.red : Color.green).opacity(0.09))
    }

    private var categoryFilterView: some View {
        GlassPillPicker(
            items: FileCategory.allCases,
            selection: $viewModel.selectedCategory,
            label: { $0.localizedName }
        )
    }
    
    private var breadcrumbsView: some View {
        HStack(spacing: 8) {
            Button(action: {
                withAnimation(.easeInOut(duration: 0.15)) {
                    viewModel.navigateUp()
                }
            }) {
                Image(systemName: "chevron.backward")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.canNavigateUp)
            .opacity(viewModel.canNavigateUp ? 1.0 : 0.3)
            .help("disk_analyzer_back".localized)
            
            Divider()
                .frame(height: 16)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(viewModel.pathTrail.enumerated()), id: \.element.id) { index, item in
                        let isLast = index == viewModel.pathTrail.count - 1
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                viewModel.navigateTo(item: item)
                            }
                        }) {
                            HStack(spacing: 4) {
                                if index == 0 {
                                    Image(systemName: "house.fill")
                                        .font(.caption)
                                }
                                Text(item.name.isEmpty ? "/" : item.name)
                                    .font(.callout.weight(isLast ? .semibold : .regular))
                                    .foregroundColor(isLast ? .primary : .secondary)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(isLast ? Color.primary.opacity(0.08) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        .buttonStyle(.plain)
                        
                        if !isLast {
                            Image(systemName: "chevron.forward")
                                .font(.caption2)
                                .foregroundColor(.secondary.opacity(0.6))
                        }
                    }
                }
            }
            
            Spacer()
            
            if let current = viewModel.currentItem {
                HStack(spacing: 8) {
                    let count = viewModel.selectedCategory == .all ? current.fileCount : viewModel.displayedItems.count
                    Text(String(format: "disk_analyzer_items_count".localized, count))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    let totalSize = viewModel.selectedCategory == .all ? current.size : viewModel.displayedItems.reduce(0) { $0 + $1.size }
                    Text(totalSize.formattedByteCount())
                        .font(.caption.monospaced().weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(Color.accentColor.opacity(0.14))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.accentColor.opacity(0.25), lineWidth: 1)
                        )
                        .foregroundColor(.accentColor)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .glassEffect(Glass.regular, in: RoundedRectangle(cornerRadius: 10))
    }
    
    private var scanningView: some View {
        VStack(spacing: 20) {
            Spacer()
            LiquidGlassLoaderView(size: 56)
            
            Text("disk_analyzer_scanning".localized)
                .font(.headline)
            
            if !viewModel.currentScanningName.isEmpty {
                Text(viewModel.currentScanningName)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 40)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var emptyView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "folder.badge.questionmark")
            if viewModel.displayedItems.isEmpty {
                if viewModel.selectedCategory != .all {
                    Text(String(format: "disk_analyzer_category_empty".localized, viewModel.selectedCategory.localizedName))
                        .font(.headline)
                        .foregroundColor(.secondary)
                } else {
                    Text("disk_analyzer_empty".localized)
                        .font(.headline)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var itemsListView: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(viewModel.displayedItems) { item in
                    let isSelected = viewModel.selectedItem?.id == item.id
                    DiskItemRow(
                        item: item,
                        isSelected: isSelected,
                        settings: settings,
                        onDrillDown: {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                viewModel.drillDown(into: item)
                            }
                        },
                        onQuickLook: {
                            viewModel.toggleQuickLook(for: item)
                        },
                        onShowInFinder: {
                            viewModel.showInFinder(item: item)
                        },
                        onDelete: {
                            viewModel.moveToTrash(item: item, bypassTrash: settings.bypassTrashOnUninstall)
                        }
                    )
                    .onTapGesture(count: 2) {
                        if item.isDirectory && !item.isPackage {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                viewModel.drillDown(into: item)
                            }
                        } else {
                            viewModel.toggleQuickLook(for: item)
                        }
                    }
                    .onTapGesture {
                        viewModel.selectedItem = item
                    }
                    .contextMenu {
                        if !item.isDirectory || item.isPackage {
                            Button(action: { viewModel.toggleQuickLook(for: item) }) {
                                Label("disk_analyzer_quick_look".localized, systemImage: "eye")
                            }
                        }
                        if item.isDirectory && !item.isPackage {
                            Button(action: { viewModel.drillDown(into: item) }) {
                                Label("disk_analyzer_open_folder".localized, systemImage: "folder")
                            }
                        }
                        Button(action: { viewModel.showInFinder(item: item) }) {
                            Label("disk_analyzer_show_in_finder".localized, systemImage: "magnifyingglass")
                        }
                        Divider()
                        Button(role: .destructive, action: { viewModel.moveToTrash(item: item, bypassTrash: settings.bypassTrashOnUninstall) }) {
                            Label("disk_analyzer_move_to_trash".localized, systemImage: "trash")
                        }
                    }
                }
            }
            .padding(4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard(cornerRadius: 10)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct DiskItemRow: View {
    let item: DiskItem
    let isSelected: Bool
    let settings: AppSettings
    let onDrillDown: () -> Void
    let onQuickLook: () -> Void
    let onShowInFinder: () -> Void
    let onDelete: () -> Void
    
    @State private var isHovered = false
    @State private var showingDeleteConfirmation = false
    @State private var isExpanded = false
    @State private var aiExplanation = ""
    @State private var verdict: AIExplanationResult.Verdict? = nil
    @State private var isGenerating = false
    @State private var errorMessage: String? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: iconName)
                    .font(.title3)
                    .foregroundColor(iconColor)
                    .frame(width: 24, height: 24)
                
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.name)
                            .font(.body.weight(item.isDirectory && !item.isPackage ? .medium : .regular))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        
                        if item.isDirectory && !item.isPackage {
                            Image(systemName: "chevron.forward")
                                .font(.caption2)
                                .foregroundColor(.secondary.opacity(0.7))
                        }
                    }
                    
                    if item.isDirectory && !item.isPackage {
                        Text(String(format: "disk_analyzer_items_count".localized, item.fileCount))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    } else {
                        Text(item.url.path)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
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
                
                Text(item.size.formattedByteCount())
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.secondary)
                    .padding(.trailing, 4)
                
                HStack(spacing: 6) {
                    if !item.isDirectory || item.isPackage {
                        Button(action: onQuickLook) {
                            Image(systemName: "eye")
                        }
                        .buttonStyle(.plain)
                        .help("disk_analyzer_quick_look".localized)
                    }

                    if item.isDirectory && !item.isPackage {
                        Button(action: onDrillDown) {
                            Image(systemName: "folder")
                        }
                        .buttonStyle(.plain)
                        .help("disk_analyzer_open_folder".localized)
                    }

                    Button(action: onShowInFinder) {
                        Image(systemName: "magnifyingglass")
                    }
                    .buttonStyle(.plain)
                    .help("disk_analyzer_show_in_finder".localized)

                    Button(action: {
                        showingDeleteConfirmation = true
                    }) {
                        Image(systemName: "trash")
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                    .help("disk_analyzer_move_to_trash".localized)
                }
                .opacity(isHovered || isSelected ? 1.0 : 0.45)
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 10)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.accentColor.opacity(0.18) : (isHovered ? Color.primary.opacity(0.05) : Color.clear))
            )
            .onHover { hover in
                withAnimation(.easeInOut(duration: 0.1)) {
                    isHovered = hover
                }
            }
            .confirmationDialog(
                "disk_analyzer_delete_confirm".localized,
                isPresented: $showingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("delete_action".localized, role: .destructive) {
                    onDelete()
                }
                Button("cancel".localized, role: .cancel) {}
            }
            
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
                .padding(.leading, 36)
                .padding(.bottom, 4)
            }
        }
    }
    
    private func generateAIExplanation() {
        isGenerating = true
        errorMessage = nil
        
        let lang = settings.language
        Task {
            do {
                let stream = try await AIExplanationService.shared.explainDiskFileStream(
                    fileName: item.name,
                    filePath: item.url.path,
                    sizeFormatted: item.size.formattedByteCount(),
                    fileType: item.fileType.localizedName,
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
                    self.aiExplanation = item.fileType.localizedName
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
    
    private var iconName: String {
        if item.isDirectory && !item.isPackage {
            return "folder.fill"
        }
        switch item.fileType {
        case .video: return "play.rectangle.fill"
        case .audio: return "music.note"
        case .photo: return "photo.fill"
        case .apps: return "app.badge.fill"
        case .docs: return "doc.text.fill"
        case .archives: return "doc.zipper"
        default: return "doc.fill"
        }
    }
    
    private var iconColor: Color {
        if item.isDirectory && !item.isPackage {
            return .blue
        }
        switch item.fileType {
        case .video: return .purple
        case .audio: return .pink
        case .photo: return .cyan
        case .apps: return .orange
        case .docs: return .green
        case .archives: return .yellow
        default: return .secondary
        }
    }
}

