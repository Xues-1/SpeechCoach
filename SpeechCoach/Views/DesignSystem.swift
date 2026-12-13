import SwiftUI

/// Shared design tokens, Apple-native Light Mode surfaces, haptics, and iOS 26 helpers for SpeechCoach.
enum DS {

    // MARK: - Colors
    enum Colors {
        /// Warm Alabaster canvas (`#F6F6F4`).
        static let canvasBase = Color(red: 0.965, green: 0.965, blue: 0.957)
        /// Pure white elevated card surface (`#FFFFFF`).
        static let surfaceElevated = Color.white
        /// Primary screen background.
        static let surfaceBackground = canvasBase
        /// Studio canvas background (matches Warm Alabaster).
        static let studioSurface = canvasBase
        /// Clean white card fill.
        static let cardFill = Color.white
        /// Subtle cool-gray inner surface (`#F9FAFB`).
        static let cardElevatedFill = Color(red: 0.976, green: 0.980, blue: 0.984)
        /// Crisp 1pt hairline border (`#E5E7EB`).
        static let subtleBorder = Color(red: 0.898, green: 0.906, blue: 0.922)

        /// Charcoal Ink primary text (`#111827`).
        static let inkPrimary = Color(red: 0.067, green: 0.094, blue: 0.153)
        /// Slate secondary text (`#6B7280`).
        static let inkSecondary = Color(red: 0.420, green: 0.447, blue: 0.502)

        /// Primary Deep Ocean Teal (`#0D7C72`).
        static let accent = Color(red: 0.051, green: 0.486, blue: 0.447)
        /// Secondary Ocean Teal complement (`#0F766E`).
        static let cobalt = Color(red: 0.059, green: 0.463, blue: 0.431)

        /// Live pace optimal state (`#16A34A`).
        static let optimalGreen = Color(red: 0.086, green: 0.639, blue: 0.290)
        /// Live pace caution state (`#D97706`).
        static let warningAmber = Color(red: 0.851, green: 0.467, blue: 0.024)
        /// Alert / priority fix highlight (`#DC2626`).
        static let alertRed = Color(red: 0.863, green: 0.149, blue: 0.149)
        /// Mastery Gold (`#CA8A04`).
        static let masteryGold = Color(red: 0.792, green: 0.541, blue: 0.016)

        // Solid fills (no neon gradients) preserved under existing token names
        static let accentGradient = LinearGradient(
            colors: [accent, accent],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        static let goldGradient = LinearGradient(
            colors: [masteryGold, masteryGold],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        static let alertGradient = LinearGradient(
            colors: [alertRed, alertRed],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        static let optimalGradient = LinearGradient(
            colors: [optimalGreen, optimalGreen],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        static let specularBorder = LinearGradient(
            colors: [subtleBorder, subtleBorder],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // MARK: - Typography
    enum Typography {
        static let displayTitle: Font = .system(.largeTitle, design: .rounded, weight: .bold)
        static let heroScore: Font = .system(size: 48, weight: .bold, design: .rounded).monospacedDigit()
        static let largeTitle: Font = .system(.largeTitle, design: .rounded, weight: .bold)
        static let title2: Font = .system(.title2, design: .rounded, weight: .semibold)
        static let headline: Font = .headline
        static let body: Font = .body
        static let subheadline: Font = .subheadline
        static let caption: Font = .caption
        static let eyebrow: Font = .caption2.weight(.bold)
        static let pillLabel: Font = .caption.weight(.semibold)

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
        static let cardCornerRadius: CGFloat = 20
        static let pillCornerRadius: CGFloat = 14
    }

    // MARK: - Motion
    enum Motion {
        static let snappy: Animation = .snappy(duration: 0.30, extraBounce: 0.06)
        static let smooth: Animation = .smooth(duration: 0.38)
        static let bouncy: Animation = .bouncy(duration: 0.44, extraBounce: 0.14)
    }
}

// MARK: - Canvas Background

/// Clean Warm Alabaster `#F6F6F4` canvas background.
struct AtmosphericBackground: View {
    var tint: Color = DS.Colors.accent
    var intensity: Double = 0.0

    var body: some View {
        DS.Colors.surfaceBackground
            .ignoresSafeArea()
    }
}

// MARK: - Surface & Pill Helpers

/// Preserves container grouping without dark-glass artifacts.
struct GlassContainer<Content: View>: View {
    private let spacing: CGFloat?
    private let content: Content

    init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        content
    }
}

private struct GlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let interactive: Bool
    let tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(surfaceFill, in: shape)
            .overlay(
                shape.strokeBorder(
                    tint?.opacity(0.24) ?? DS.Colors.subtleBorder,
                    lineWidth: 1
                )
            )
            .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 2)
    }

    private var surfaceFill: Color {
        if let tint {
            return Color.white.opacity(0.96).blended(with: tint, amount: 0.04)
        }
        return DS.Colors.cardFill
    }
}

private struct GlassCapsuleModifier: ViewModifier {
    let interactive: Bool

    func body(content: Content) -> some View {
        content
            .background(DS.Colors.cardFill, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(DS.Colors.subtleBorder, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.03), radius: 3, x: 0, y: 1)
    }
}

private extension Color {
    func blended(with other: Color, amount: Double) -> Color {
        // Subtle light-tint wash over pure white
        return Color.white
    }
}

// MARK: - Tactile Button & Pill Helpers

/// Compresses slightly on press with a snappy spring curve for tactile responsiveness.
struct TactilePressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(DS.Motion.snappy, value: configuration.isPressed)
    }
}

private struct PrimaryCapsuleFillModifier: ViewModifier {
    let gradient: LinearGradient

    func body(content: Content) -> some View {
        content
            .background(gradient, in: Capsule())
    }
}

extension View {
    /// Clean pure white `#FFFFFF` card with 1pt `#E5E7EB` hairline border and subtle shadow.
    func glassSurface(
        cornerRadius: CGFloat = DS.Metrics.cardCornerRadius,
        interactive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        modifier(GlassSurfaceModifier(cornerRadius: cornerRadius, interactive: interactive, tint: tint))
    }

    /// Clean white capsule pill with 1pt `#E5E7EB` hairline border.
    func glassCapsule(interactive: Bool = false) -> some View {
        modifier(GlassCapsuleModifier(interactive: interactive))
    }

    /// Prevents awkward line wrapping inside compact HUD/stat pills.
    func singleLinePill() -> some View {
        lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    /// Applies solid high-contrast primary CTA capsule styling.
    func primaryCapsuleFill(
        _ gradient: LinearGradient = DS.Colors.accentGradient,
        glow: Color = DS.Colors.accent
    ) -> some View {
        modifier(PrimaryCapsuleFillModifier(gradient: gradient))
    }

    // MARK: - Haptic Helpers

    func hapticSelection<T: Equatable>(trigger: T) -> some View {
        sensoryFeedback(.selection, trigger: trigger)
    }

    func hapticImpact<T: Equatable>(trigger: T, weight: SensoryFeedback.Weight = .medium) -> some View {
        sensoryFeedback(.impact(weight: weight, intensity: 0.85), trigger: trigger)
    }

    func hapticSuccess<T: Equatable>(trigger: T) -> some View {
        sensoryFeedback(.success, trigger: trigger)
    }
}
