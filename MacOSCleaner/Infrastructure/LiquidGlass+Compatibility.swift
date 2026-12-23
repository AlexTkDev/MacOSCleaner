import SwiftUI

public struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    public init(material: NSVisualEffectView.Material, blendingMode: NSVisualEffectView.BlendingMode) {
        self.material = material
        self.blendingMode = blendingMode
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.wantsLayer = true
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

// MARK: - macOS 26+ Content Surfaces & Button Helpers

public extension View {
    /// Clean HIG-compliant content card surface (no glass on content layer).
    func glassCard(cornerRadius: CGFloat = 14, isDestructive: Bool = false) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, isDestructive: isDestructive))
    }

    func glassButtonStyle() -> some View {
        self.buttonStyle(.glass)
    }

    func prominentGlassButtonStyle(tint: Color = .accentColor) -> some View {
        self.buttonStyle(.glassProminent)
            .tint(tint)
    }

    func secondaryGlassButtonStyle() -> some View {
        self.buttonStyle(.glass)
    }

    func destructiveGlassButtonStyle() -> some View {
        self.buttonStyle(.glassProminent)
            .tint(.red)
    }

    /// Sizing and typography for primary/secondary hero CTA labels in idle workspace views.
    func heroActionButtonLabel() -> some View {
        self
            .font(.system(size: 14, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(minWidth: 172, minHeight: 28)
    }

    /// Prominent Liquid Glass CTA matching card geometry (`cornerRadius: 12`) and hero glow.
    func heroProminentButtonStyle(tint: Color = .accentColor) -> some View {
        modifier(HeroProminentButtonModifier(tint: tint))
    }

    /// Secondary Liquid Glass CTA matching hero button dimensions and corner geometry.
    func heroSecondaryButtonStyle() -> some View {
        self
            .buttonStyle(.glass)
            .buttonBorderShape(.roundedRectangle(radius: 12))
            .controlSize(.large)
    }

    /// Content-layer button style for rows and cards inside ScrollView/List.
    /// Avoids Liquid Glass on scrolling content (macOS 27 HIG) and prevents ScrollView clip overflow.
    @ViewBuilder
    func rowButtonStyle(prominent: Bool = false, tint: Color? = nil) -> some View {
        if prominent {
            self.buttonStyle(.borderedProminent)
                .tint(tint ?? .accentColor)
        } else if let tint {
            self.buttonStyle(.bordered)
                .tint(tint)
        } else {
            self.buttonStyle(.bordered)
        }
    }
}

private struct HeroProminentButtonModifier: ViewModifier {
    let tint: Color
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.roundedRectangle(radius: 12))
            .controlSize(.large)
            .tint(tint)
            // Matches hero icon / active rail glow; omitted when disabled so inactive buttons stay flat.
            .shadow(
                color: isEnabled ? tint.opacity(colorScheme == .dark ? 0.38 : 0.24) : .clear,
                radius: isEnabled ? 10 : 0,
                x: 0,
                y: isEnabled ? 4 : 0
            )
    }
}

private struct GlassCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isDestructive: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                if isDestructive {
                    shape.fill(Color.red.opacity(reduceTransparency ? 0.14 : 0.08))
                } else if reduceTransparency {
                    shape.fill(Color(NSColor.controlBackgroundColor))
                } else {
                    shape.fill(
                        colorScheme == .dark
                            ? Color(NSColor.controlBackgroundColor).opacity(0.65)
                            : Color(NSColor.controlBackgroundColor).opacity(0.85)
                    )
                }
            }
            .overlay {
                shape.strokeBorder(
                    isDestructive
                        ? Color.red.opacity(0.32)
                        : Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.08),
                    lineWidth: 1
                )
            }
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.18 : 0.05),
                radius: 8,
                x: 0,
                y: 2
            )
    }
}
