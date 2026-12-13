import SwiftUI

/// Shared design tokens, atmospheric obsidian surfaces, haptics, and iOS 26 Liquid Glass helpers for SpeechCoach.
enum DS {

    // MARK: - Colors
    enum Colors {
        /// Deep obsidian base canvas (`#070911`).
        static let canvasBase = Color(red: 0.027, green: 0.035, blue: 0.067)
        /// Midnight indigo upper canvas (`#0C1120`).
        static let canvasMid = Color(red: 0.047, green: 0.067, blue: 0.125)
        /// Cinema-calm studio obsidian (`#05070D`).
        static let studioSurface = Color(red: 0.020, green: 0.027, blue: 0.051)

        /// Primary adaptive screen background (obsidian canvas).
        static let surfaceBackground = canvasBase
        /// Elevated card surface for fallback/non-glass containers.
        static let surfaceElevated = Color(red: 0.075, green: 0.095, blue: 0.155)
        /// Translucent dark-indigo glass fill.
        static let cardFill = Color.white.opacity(0.055)
        /// Higher-contrast translucent card fill.
        static let cardElevatedFill = Color.white.opacity(0.09)
        /// Subtle hairline border for fallback materials.
        static let subtleBorder = Color.white.opacity(0.11)

        /// Primary Electric Indigo (`#5468FF`).
        static let accent = Color(red: 0.33, green: 0.41, blue: 1.0)
        /// Secondary Luminous Cobalt (`#3399FF`).
        static let cobalt = Color(red: 0.20, green: 0.60, blue: 1.0)

        /// Live pace optimal state (`#22D186`).
        static let optimalGreen = Color(red: 0.13, green: 0.82, blue: 0.53)
        /// Live pace caution state (`#F7A623`).
        static let warningAmber = Color(red: 0.97, green: 0.65, blue: 0.14)
        /// Alert / priority fix highlight (`#F25259`).
        static let alertRed = Color(red: 0.95, green: 0.32, blue: 0.35)
        /// Mastery Gold (`#F5C43D`).
        static let masteryGold = Color(red: 0.96, green: 0.77, blue: 0.24)

        static let accentGradient = LinearGradient(
            colors: [accent, cobalt],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        static let goldGradient = LinearGradient(
            colors: [
                Color(red: 1.0, green: 0.86, blue: 0.40),
                Color(red: 0.88, green: 0.62, blue: 0.14)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        static let alertGradient = LinearGradient(
            colors: [
                alertRed,
                Color(red: 0.84, green: 0.20, blue: 0.28)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        static let optimalGradient = LinearGradient(
            colors: [
                optimalGreen,
                Color(red: 0.08, green: 0.68, blue: 0.45)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        static let specularBorder = LinearGradient(
            colors: [Color.white.opacity(0.16), Color.white.opacity(0.04)],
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

// MARK: - Atmospheric Backdrop

/// Deep obsidian-to-midnight canvas with a subtle top-centered ambient radial glow.
struct AtmosphericBackground: View {
    var tint: Color = DS.Colors.accent
    var intensity: Double = 0.20

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [DS.Colors.canvasMid, DS.Colors.canvasBase],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [tint.opacity(intensity), Color.clear],
                center: UnitPoint(x: 0.5, y: 0.06),
                startRadius: 12,
                endRadius: 360
            )
            .animation(DS.Motion.smooth, value: tint)
        }
        .ignoresSafeArea()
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
    let tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26, *) {
            if interactive {
                content
                    .background(surfaceFill, in: shape)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: cornerRadius))
                    .overlay(shape.strokeBorder(DS.Colors.specularBorder, lineWidth: 1))
            } else {
                content
                    .background(surfaceFill, in: shape)
                    .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
                    .overlay(shape.strokeBorder(DS.Colors.specularBorder, lineWidth: 1))
            }
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .background(surfaceFill, in: shape)
                .overlay(shape.strokeBorder(DS.Colors.specularBorder, lineWidth: 1))
        }
    }

    private var surfaceFill: AnyShapeStyle {
        if let tint {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [tint.opacity(0.14), DS.Colors.cardFill],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        }
        return AnyShapeStyle(DS.Colors.cardFill)
    }
}

private struct GlassCapsuleModifier: ViewModifier {
    let interactive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if interactive {
                content
                    .background(DS.Colors.cardFill, in: Capsule())
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .overlay(Capsule().strokeBorder(DS.Colors.specularBorder, lineWidth: 1))
            } else {
                content
                    .background(DS.Colors.cardFill, in: Capsule())
                    .glassEffect(.regular, in: .capsule)
                    .overlay(Capsule().strokeBorder(DS.Colors.specularBorder, lineWidth: 1))
            }
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .background(DS.Colors.cardFill, in: Capsule())
                .overlay(Capsule().strokeBorder(DS.Colors.specularBorder, lineWidth: 1))
        }
    }
}

// MARK: - Tactile Button & Pill Helpers

/// Compresses slightly on press with a snappy spring curve for tactile responsiveness.
struct TactilePressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(DS.Motion.snappy, value: configuration.isPressed)
    }
}

private struct PrimaryCapsuleFillModifier: ViewModifier {
    let gradient: LinearGradient
    let glowColor: Color

    func body(content: Content) -> some View {
        content
            .background(gradient, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: glowColor.opacity(0.32), radius: 10, y: 4)
    }
}

extension View {
    /// Applies iOS 26 Liquid Glass rounded-rect styling with specular hairline border and dark translucent fill.
    func glassSurface(
        cornerRadius: CGFloat = DS.Metrics.cardCornerRadius,
        interactive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        modifier(GlassSurfaceModifier(cornerRadius: cornerRadius, interactive: interactive, tint: tint))
    }

    /// Applies iOS 26 Liquid Glass capsule styling with specular hairline border.
    func glassCapsule(interactive: Bool = false) -> some View {
        modifier(GlassCapsuleModifier(interactive: interactive))
    }

    /// Prevents awkward line wrapping inside compact HUD/stat pills.
    func singleLinePill() -> some View {
        lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    /// Applies gradient-lit primary CTA capsule styling with specular rim and subtle glow.
    func primaryCapsuleFill(
        _ gradient: LinearGradient = DS.Colors.accentGradient,
        glow: Color = DS.Colors.accent
    ) -> some View {
        modifier(PrimaryCapsuleFillModifier(gradient: gradient, glowColor: glow))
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
