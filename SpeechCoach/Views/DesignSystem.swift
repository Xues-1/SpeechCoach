import SwiftUI

/// Shared design tokens and iOS 26 Liquid Glass helpers for SpeechCoach.
enum DS {

    // MARK: - Colors
    enum Colors {
        /// Primary Electric Indigo / Cobalt accent.
        static let accent = Color(red: 0.30, green: 0.38, blue: 0.96)
        /// Secondary Cobalt highlight for gradients and active rings.
        static let cobalt = Color(red: 0.18, green: 0.52, blue: 0.98)

        /// Live pace optimal state (135–150 WPM).
        static let optimalGreen = Color(red: 0.16, green: 0.78, blue: 0.48)
        /// Live pace caution state (>165 WPM or mild warning).
        static let warningAmber = Color(red: 0.96, green: 0.65, blue: 0.14)
        /// Alert / priority fix highlight.
        static let alertRed = Color(red: 0.94, green: 0.29, blue: 0.31)
        /// Mastery Gold (>=90 score).
        static let masteryGold = Color(red: 0.95, green: 0.76, blue: 0.22)

        /// Adaptive screen background.
        static let surfaceBackground = Color(uiColor: .systemGroupedBackground)
        /// Elevated card surface for fallback/non-glass containers.
        static let surfaceElevated = Color(uiColor: .secondarySystemGroupedBackground)
        /// Dark distraction-free studio background.
        static let studioSurface = Color(red: 0.06, green: 0.07, blue: 0.10)
        /// Subtle hairline border for fallback materials.
        static let subtleBorder = Color.primary.opacity(0.10)
    }

    // MARK: - Typography
    enum Typography {
        static let largeTitle: Font = .largeTitle.weight(.bold)
        static let title2: Font = .title2.weight(.semibold)
        static let headline: Font = .headline
        static let body: Font = .body
        static let subheadline: Font = .subheadline
        static let caption: Font = .caption

        /// Monospaced numeric display for live WPM and timers.
        static let hudMetric: Font = .system(.title3, design: .rounded, weight: .bold).monospacedDigit()
        static let hudTimer: Font = .system(.subheadline, design: .monospaced, weight: .semibold).monospacedDigit()
    }

    // MARK: - Spacing & Metrics
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Metrics {
        /// Apple HIG minimum 44pt touch target.
        static let minTouchTarget: CGFloat = 44
        static let cardCornerRadius: CGFloat = 22
        static let pillCornerRadius: CGFloat = 16
    }

    // MARK: - Motion
    enum Motion {
        static let snappy: Animation = .snappy(duration: 0.32, extraBounce: 0.08)
        static let smooth: Animation = .smooth(duration: 0.42)
        static let bouncy: Animation = .bouncy(duration: 0.48, extraBounce: 0.18)
    }
}

// MARK: - Liquid Glass Helpers

/// Wraps `GlassEffectContainer` on iOS 26+ with a transparent fallback on older systems.
struct GlassContainer<Content: View>: View {
    private let spacing: CGFloat?
    private let content: Content

    init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

private struct GlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let interactive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if interactive {
                content
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: cornerRadius))
            } else {
                content
                    .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            content
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(DS.Colors.subtleBorder, lineWidth: 1)
                )
        }
    }
}

private struct GlassCapsuleModifier: ViewModifier {
    let interactive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if interactive {
                content
                    .glassEffect(.regular.interactive(), in: .capsule)
            } else {
                content
                    .glassEffect(.regular, in: .capsule)
            }
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(DS.Colors.subtleBorder, lineWidth: 1)
                )
        }
    }
}

extension View {
    /// Applies iOS 26 Liquid Glass rounded-rect styling with an `.ultraThinMaterial` fallback.
    func glassSurface(cornerRadius: CGFloat = DS.Metrics.cardCornerRadius, interactive: Bool = false) -> some View {
        modifier(GlassSurfaceModifier(cornerRadius: cornerRadius, interactive: interactive))
    }

    /// Applies iOS 26 Liquid Glass capsule styling with an `.ultraThinMaterial` fallback.
    func glassCapsule(interactive: Bool = false) -> some View {
        modifier(GlassCapsuleModifier(interactive: interactive))
    }
}
