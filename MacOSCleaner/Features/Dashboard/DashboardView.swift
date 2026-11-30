import SwiftUI
import Charts

struct DashboardView: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var viewModel: DashboardViewModel

    init(viewModel: DashboardViewModel) {
        self.viewModel = viewModel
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
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 20) {
                        diskUsageCard
                        rightColumn
                    }
                    
                    recentOperationsSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
    
    private var diskUsageCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            DiskRingsChartView(
                items: viewModel.diskCategories,
                totalUsed: viewModel.usedDiskSpace,
                totalDisk: viewModel.totalDiskSpace,
                isScanning: viewModel.isCategoriesLoading,
                completedCategories: viewModel.completedCategoriesCount,
                totalCategories: viewModel.totalScanCategoriesCount
            )
            .frame(maxHeight: .infinity)
        }
        .padding()
        .frame(maxHeight: .infinity)
        .glassCard()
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
        VStack(alignment: .leading, spacing: 14) {
            Label("dashboard_recent_operations".localized, systemImage: "clock")
                .font(.headline)
            
            if viewModel.recentRecords.isEmpty {
                Text("history_empty_state".localized)
                    .foregroundColor(.secondary)
                    .font(.system(size: 13))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 36)
                    .glassCard(cornerRadius: 12)
            } else {
                HStack(spacing: 12) {
                    ForEach(viewModel.recentRecords) { record in
                        CleanupCardView(record: record)
                    }
                }
                
                Button {
                    openWindow(id: "cleanup-history")
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 12))
                        Text("dashboard_view_all_history".localized)
                            .font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(.accentColor)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
            }
        }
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
