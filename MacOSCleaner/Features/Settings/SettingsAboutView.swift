import SwiftUI

struct AppTransparencyFact: Identifiable {
    let id: String
    let icon: String
    let color: Color
    let titleKey: String
    let descKey: String

    static let guarantees: [AppTransparencyFact] = [
        AppTransparencyFact(id: "g1", icon: "lock.shield.fill", color: .green, titleKey: "settings_privacy_item_1_title", descKey: "settings_privacy_item_1_desc"),
        AppTransparencyFact(id: "g2", icon: "network", color: .blue, titleKey: "settings_privacy_item_2_title", descKey: "settings_privacy_item_2_desc"),
        AppTransparencyFact(id: "g3", icon: "trash.fill", color: .teal, titleKey: "settings_privacy_item_3_title", descKey: "settings_privacy_item_3_desc"),
        AppTransparencyFact(id: "g4", icon: "checkmark.seal.fill", color: .purple, titleKey: "settings_privacy_item_4_title", descKey: "settings_privacy_item_4_desc"),
        AppTransparencyFact(id: "g5", icon: "exclamationmark.shield.fill", color: .orange, titleKey: "settings_privacy_item_5_title", descKey: "settings_privacy_item_5_desc"),
        AppTransparencyFact(id: "g6", icon: "cpu.fill", color: .pink, titleKey: "settings_privacy_item_6_title", descKey: "settings_privacy_item_6_desc"),
        AppTransparencyFact(id: "g7", icon: "hand.raised.fill", color: .yellow, titleKey: "settings_privacy_item_7_title", descKey: "settings_privacy_item_7_desc"),
        AppTransparencyFact(id: "g8", icon: "xmark.app.fill", color: .indigo, titleKey: "settings_privacy_item_8_title", descKey: "settings_privacy_item_8_desc"),
        AppTransparencyFact(id: "g9", icon: "key.fill", color: .cyan, titleKey: "settings_privacy_item_9_title", descKey: "settings_privacy_item_9_desc"),
    ]

    static let limitations: [AppTransparencyFact] = [
        AppTransparencyFact(id: "l1", icon: "shield.slash", color: .secondary, titleKey: "about_limit_no_antivirus_title", descKey: "about_limit_no_antivirus_desc"),
        AppTransparencyFact(id: "l2", icon: "lock.doc", color: .orange, titleKey: "about_limit_tcc_title", descKey: "about_limit_tcc_desc"),
        AppTransparencyFact(id: "l3", icon: "network.badge.shield.half.filled", color: .blue, titleKey: "about_limit_network_title", descKey: "about_limit_network_desc"),
        AppTransparencyFact(id: "l4", icon: "puzzlepiece.extension", color: .purple, titleKey: "about_limit_extensions_title", descKey: "about_limit_extensions_desc"),
        AppTransparencyFact(id: "l5", icon: "bolt.slash", color: .secondary, titleKey: "about_limit_no_daemon_title", descKey: "about_limit_no_daemon_desc"),
    ]
}

private enum AboutTransparencyTab: CaseIterable, Hashable {
    case guarantees
    case limitations

    var iconName: String {
        switch self {
        case .guarantees: return "checkmark.shield.fill"
        case .limitations: return "info.circle.fill"
        }
    }

    var cleanTitle: String {
        switch self {
        case .guarantees:
            // Strip embedded shield emoji because the header and picker already display an SF Symbol.
            return "settings_privacy_safety_title".localized
                .replacingOccurrences(of: " 🛡️", with: "")
                .replacingOccurrences(of: "🛡️", with: "")
                .trimmingCharacters(in: .whitespaces)
        case .limitations:
            return "about_limitations_title".localized
        }
    }

    var subtitle: String {
        switch self {
        case .guarantees: return "settings_privacy_safety_sub".localized
        case .limitations: return "about_limitations_sub".localized
        }
    }

    var accentColor: Color {
        switch self {
        case .guarantees: return .green
        case .limitations: return .orange
        }
    }

    var facts: [AppTransparencyFact] {
        switch self {
        case .guarantees: return AppTransparencyFact.guarantees
        case .limitations: return AppTransparencyFact.limitations
        }
    }
}

private struct AboutResourceItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let iconColor: Color
    let url: String
}

struct SettingsAboutView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTransparencyTab: AboutTransparencyTab = .guarantees
    @State private var versionCopied = false
    @State private var copyResetTask: Task<Void, Never>?

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.2.0"
    }

    private var appBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    private var starAccentColor: Color {
        colorScheme == .dark ? .yellow : .orange
    }

    private var resourceItems: [AboutResourceItem] {
        [
            AboutResourceItem(
                id: "github",
                title: "settings_about_github".localized,
                subtitle: "github.com/AlexTkDev/MacOSCleaner",
                icon: "curlybraces.square.fill",
                iconColor: .blue,
                url: "https://github.com/AlexTkDev/MacOSCleaner"
            ),
            AboutResourceItem(
                id: "releases",
                title: "settings_about_github_releases".localized,
                subtitle: "github.com/AlexTkDev/MacOSCleaner/releases",
                icon: "arrow.down.app.fill",
                iconColor: .green,
                url: "https://github.com/AlexTkDev/MacOSCleaner/releases"
            ),
            AboutResourceItem(
                id: "wiki",
                title: "settings_about_wiki".localized,
                subtitle: "settings_about_wiki_sub".localized,
                icon: "text.book.closed.fill",
                iconColor: .purple,
                url: "https://github.com/AlexTkDev/MacOSCleaner/wiki"
            ),
            AboutResourceItem(
                id: "issues",
                title: "settings_about_report_issue".localized,
                subtitle: "settings_about_report_issue_sub".localized,
                icon: "ladybug.fill",
                iconColor: .orange,
                url: "https://github.com/AlexTkDev/MacOSCleaner/issues"
            ),
            AboutResourceItem(
                id: "website",
                title: "settings_about_website".localized,
                subtitle: "alextkdev.github.io/MacOSCleaner",
                icon: "globe",
                iconColor: .cyan,
                url: "https://alextkdev.github.io/MacOSCleaner/"
            ),
            AboutResourceItem(
                id: "orcid",
                title: "settings_about_orcid".localized,
                subtitle: "0009-0002-8907-5406",
                icon: "person.text.rectangle",
                iconColor: .teal,
                url: "https://orcid.org/0009-0002-8907-5406"
            ),
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                heroCard
                resourcesCard
                transparencyCard
                footerBar
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onDisappear {
            copyResetTask?.cancel()
        }
    }

    // MARK: - Hero Card

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                    .shadow(color: .accentColor.opacity(colorScheme == .dark ? 0.35 : 0.2), radius: 10, y: 4)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .center, spacing: 8) {
                        Text("MacOS Cleaner")
                            .font(.system(size: 22, weight: .bold, design: .rounded))

                        versionCopyButton
                    }

                    Text("settings_about_tagline".localized)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 5) {
                        Image(systemName: "person.crop.circle")
                        Text("about_developer".localized)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }

            SettingsDivider()

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    heroActions
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: 8) {
                    heroActions
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topLeading) {
            if !reduceTransparency {
                RadialGradient(
                    colors: [
                        Color.accentColor.opacity(colorScheme == .dark ? 0.20 : 0.11),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.12, y: 0.18),
                    startRadius: 8,
                    endRadius: 220
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .allowsHitTesting(false)
            }
        }
        .glassCard(cornerRadius: 16)
    }

    private var versionCopyButton: some View {
        Button {
            copyVersionInfo()
        } label: {
            StatusPill(
                versionCopied ? "settings_touchid_sudo_copied".localized : "v\(appVersion)",
                iconName: versionCopied ? "checkmark" : "doc.on.doc",
                style: versionCopied ? .success : .neutral,
                size: .small
            )
        }
        .buttonStyle(.plain)
        .help("v\(appVersion) (\(appBuild))")
        .accessibilityLabel(versionCopied ? "settings_touchid_sudo_copied".localized : "v\(appVersion)")
    }

    @ViewBuilder
    private var heroActions: some View {
        Button {
            openURL("https://github.com/AlexTkDev/MacOSCleaner")
        } label: {
            // Avoid adding a star SF Symbol because all 14 localizations already include a star emoji.
            Text("about_star_github".localized)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .rowButtonStyle(tint: starAccentColor)

        Button {
            NSWorkspace.shared.open(UpdateChecker.donateURL)
        } label: {
            Label("about_donate".localized, systemImage: "heart.fill")
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .rowButtonStyle(tint: .pink)
    }

    // MARK: - Resources Card

    private var resourcesCard: some View {
        GlassCard(
            header: {
                SettingsSectionHeader(
                    "settings_about_resources".localized,
                    subtitle: "settings_about_resources_sub".localized,
                    iconName: "square.grid.2x2.fill",
                    iconColor: .cyan
                )
            },
            content: {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 220), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(resourceItems) { item in
                        AboutResourceTile(item: item) {
                            openURL(item.url)
                        }
                    }
                }
            }
        )
    }

    // MARK: - Privacy, Safety & Limitations Card

    private var transparencyCard: some View {
        GlassCard(
            header: {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 12) {
                        transparencyHeader
                        Spacer(minLength: 8)
                        transparencyPicker
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        transparencyHeader
                        transparencyPicker
                    }
                }
            },
            content: {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 220), spacing: 10)],
                    alignment: .leading,
                    spacing: 10
                ) {
                    ForEach(selectedTransparencyTab.facts) { fact in
                        AboutTransparencyTile(fact: fact)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: selectedTransparencyTab)
            }
        )
    }

    private var transparencyHeader: some View {
        SettingsSectionHeader(
            selectedTransparencyTab.cleanTitle,
            subtitle: selectedTransparencyTab.subtitle,
            iconName: selectedTransparencyTab.iconName,
            iconColor: selectedTransparencyTab.accentColor
        )
    }

    private var transparencyPicker: some View {
        GlassPillPicker(
            items: AboutTransparencyTab.allCases,
            selection: $selectedTransparencyTab,
            icon: { $0.iconName },
            surface: .content,
            label: { $0.cleanTitle }
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 12) {
            Text("about_copyright".localized)
                .font(.caption)
                .foregroundStyle(.tertiary)

            Spacer()

            Button {
                openURL("https://www.linkedin.com/in/aleksandrtk/")
            } label: {
                HStack(spacing: 4) {
                    Text("about_linkedin".localized)
                    Image(systemName: "arrow.up.forward")
                        .font(.caption2)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("https://www.linkedin.com/in/aleksandrtk/")
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Actions

    private func openURL(_ rawURL: String) {
        if let url = URL(string: rawURL) {
            NSWorkspace.shared.open(url)
        }
    }

    private func copyVersionInfo() {
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let text = "MacOS Cleaner v\(appVersion) (\(appBuild)) — macOS \(osVersion)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)

        copyResetTask?.cancel()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) {
            versionCopied = true
        }
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) {
                versionCopied = false
            }
        }
    }
}

// MARK: - Supporting Tiles

private struct AboutResourceTile: View {
    let item: AboutResourceItem
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)

        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: item.icon)
                    .font(.body)
                    .foregroundStyle(item.iconColor)
                    .frame(width: 32, height: 32)
                    .background(item.iconColor.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "arrow.up.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isHovered ? .primary : .tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                shape.fill(Color.primary.opacity(tileFillOpacity))
            )
            .overlay(
                shape.strokeBorder(Color.primary.opacity(tileBorderOpacity), lineWidth: 1)
            )
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(item.url)
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isHovered)
    }

    private var tileFillOpacity: Double {
        if isHovered {
            return colorScheme == .dark ? 0.08 : 0.055
        }
        return colorScheme == .dark ? 0.035 : 0.025
    }

    private var tileBorderOpacity: Double {
        if isHovered {
            return colorScheme == .dark ? 0.16 : 0.13
        }
        return colorScheme == .dark ? 0.07 : 0.06
    }
}

private struct AboutTransparencyTile: View {
    let fact: AppTransparencyFact

    @Environment(\.colorScheme) private var colorScheme

    private var resolvedColor: Color {
        if fact.color == .yellow && colorScheme == .light {
            return .orange
        }
        return fact.color
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)

        HStack(alignment: .top, spacing: 10) {
            Image(systemName: fact.icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(resolvedColor)
                .frame(width: 28, height: 28)
                .background(resolvedColor.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(fact.titleKey.localized)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(fact.descKey.localized)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            shape.fill(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.025))
        )
        .overlay(
            shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.06), lineWidth: 1)
        )
    }
}

#Preview {
    SettingsAboutView()
        .frame(width: 560, height: 680)
}
