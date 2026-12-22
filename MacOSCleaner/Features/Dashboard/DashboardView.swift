import SwiftUI
import Charts
import AppKit

struct DashboardView: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var viewModel: DashboardViewModel
    var navigateToCleanup: () -> Void = {}
    var isCleanupRunning: Bool = false

    init(
        viewModel: DashboardViewModel,
        navigateToCleanup: @escaping () -> Void = {},
        isCleanupRunning: Bool = false
    ) {
        self.viewModel = viewModel
        self.navigateToCleanup = navigateToCleanup
        self.isCleanupRunning = isCleanupRunning
    }

    init(journal: TransactionJournal) {
        self.viewModel = DashboardViewModel(journal: journal)
    }

    var body: some View {
        VStack(spacing: 0) {
            GlassEffectContainer {
                HStack(spacing: 8) {
                    Spacer()
                    ScanStatusPill(lastUpdatedAt: viewModel.lastUpdatedAt)
                    Button {
                        Task { await viewModel.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .glassButtonStyle()
                    .disabled(viewModel.isCategoriesLoading)
                    .help("uninstaller_reload".localized)
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 6)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 20) {
                        diskUsageCard
                        rightColumn
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    
                    recentOperationsSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
                .padding(.top, 8)
            }
        }
        .task {
            await viewModel.refreshIfNeeded()
        }
    }
    
    // Right column: Stats + System Info stacked (Compact width to give diskUsageCard maximum space)
    private var rightColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            statsCard
            systemInfoCard
        }
        .frame(width: 260)
        .frame(maxHeight: .infinity, alignment: .top)
    }
    
    private var systemInfoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("dashboard_system_info".localized, systemImage: "info.circle")
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 10) {
                SystemInfoItem(title: "dashboard_model".localized, value: viewModel.systemInfo.model, icon: "laptopcomputer")
                SystemInfoItem(title: "dashboard_os_version".localized, value: viewModel.systemInfo.osVersion, icon: "info.circle")
                SystemInfoItem(title: "dashboard_processor".localized, value: viewModel.systemInfo.processor, icon: "cpu")
                SystemInfoItem(title: "dashboard_memory".localized, value: viewModel.systemInfo.memory, icon: "memorychip")
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .glassCard()
    }
    
    private var diskUsageCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            DiskRingsChartView(
                items: viewModel.diskCategories,
                totalUsed: viewModel.usedDiskSpace,
                totalDisk: viewModel.totalDiskSpace,
                availableDisk: viewModel.availableDiskSpace,
                freeDiskBytes: viewModel.freeDiskSpace,
                purgeableDisk: viewModel.purgeableDiskSpace,
                volumeSubtitle: viewModel.volumeSubtitle,
                isScanning: viewModel.isCategoriesLoading,
                completedCategories: viewModel.completedCategoriesCount,
                totalCategories: viewModel.totalScanCategoriesCount,
                isCleanupRunning: isCleanupRunning,
                onManageStorage: openSystemStorageSettings,
                onCleanPurgeable: navigateToCleanup
            )
            .frame(maxHeight: .infinity)
        }
        .padding(16)
        .padding(.bottom, 10)
        .frame(maxHeight: .infinity)
        .glassCard()
    }

    private func openSystemStorageSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.settings.Storage") else { return }
        NSWorkspace.shared.open(url)
    }
    
    private var statsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("dashboard_statistics".localized, systemImage: "chart.bar")
                .font(.headline)
            
            VStack(spacing: 12) {
                StatRow(title: "dashboard_total_freed".localized, value: viewModel.totalFreedBytes.formattedByteCount(), icon: "trash")
                StatRow(title: "dashboard_cleanups".localized, value: "\(viewModel.cleanupCount)", icon: "arrow.counterclockwise")
                StatRow(title: "dashboard_status".localized, value: "dashboard_healthy".localized, icon: "checkmark.circle", color: .green)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
    
    private var recentOperationsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label("dashboard_recent_operations".localized, systemImage: "clock")
                    .font(.headline)

                if viewModel.cleanupCount > 0 {
                    Text("\(viewModel.cleanupCount)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }

                Spacer()

                if !viewModel.recentRecords.isEmpty {
                    Button {
                        openWindow(id: "cleanup-history")
                    } label: {
                        Label("dashboard_view_all_history".localized, systemImage: "clock.arrow.circlepath")
                    }
                    .rowButtonStyle()
                    .controlSize(.small)
                }
            }

            if viewModel.recentRecords.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.title2)
                        .foregroundStyle(.secondary.opacity(0.6))
                    Text("history_empty_state".localized)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                    Text("dashboard_history_empty_hint".localized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                let maxFreed = viewModel.recentRecords.map(\.freedBytes).max() ?? 0
                HStack(alignment: .top, spacing: 10) {
                    ForEach(viewModel.recentRecords) { record in
                        CleanupCardView(
                            record: record,
                            maxFreedBytes: maxFreed,
                            deletionModeKey: deletionModeKey(for: record),
                            onTap: { openWindow(id: "cleanup-history") }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func deletionModeKey(for record: CleanupRecord) -> String? {
        guard let tx = viewModel.recentTransactions.first(where: { $0.id == record.id }) else {
            return nil
        }
        let modes = Set(tx.operations.compactMap(\.deletionMode))
        guard !modes.isEmpty else { return nil }
        if modes.count > 1 { return "history_mode_mixed" }
        return modes.first == OperationRecord.DeletionMode.permanent.rawValue
            ? "history_mode_permanent"
            : "history_mode_trash"
    }
}

struct StatRow: View {
    let title: String
    let value: String
    let icon: String
    var color: Color = .accentColor
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(color.opacity(0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(color.opacity(0.25), lineWidth: 1)
                )
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(value)
                    .font(.headline)
                    .foregroundColor(.primary)
            }
            Spacer()
        }
    }
}

struct SystemInfoItem: View {
    let title: String
    let value: String
    let icon: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 30, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.25), lineWidth: 1)
                )
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(value)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(.primary)
            }
        }
    }
}

#Preview {
    DashboardView(journal: TransactionJournal())
}
