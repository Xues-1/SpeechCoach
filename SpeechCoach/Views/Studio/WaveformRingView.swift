import SwiftUI

/// Pitch- and amplitude-reactive ring + multi-strand sine wave visualizer for `PracticeStudioView`.
struct WaveformRingView: View {
    let metrics: LiveAudioMetrics
    let isRecording: Bool

    private var activeTint: Color {
        switch metrics.paceState {
        case .optimal:
            return DS.Colors.optimalGreen
        case .fast, .spike:
            return DS.Colors.warningAmber
        case .slow:
            return DS.Colors.cobalt
        case .calibrating, .silent:
            return DS.Colors.accent
        }
    }

    private var pitchFactor: Double {
        guard let hz = metrics.currentPitchHz, hz > 60 else { return 0.35 }
        return min(1.0, max(0.15, (hz - 85.0) / 180.0))
    }

    private var centerLabel: String {
        if !isRecording {
            return "Tap Record"
        }
        if metrics.isCalibrating {
            return "Calibrating"
        }
        if let hz = metrics.currentPitchHz, hz > 50 {
            return "\(Int(hz.rounded())) Hz"
        }
        return "Listening"
    }

    private var centerSubLabel: String {
        if !isRecording {
            return "Ready"
        }
        if metrics.isCalibrating {
            return "Noise Floor"
        }
        switch metrics.paceState {
        case .optimal:
            return "In Pocket"
        case .fast, .spike:
            return "Slow Down"
        case .slow:
            return "Steady"
        case .silent:
            return "Pause"
        case .calibrating:
            return "Calibrating"
        }
    }

    var body: some View {
        TimelineView(.animation(paused: !isRecording)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let level = Double(metrics.normalizedLevel)

            ZStack {
                // Soft radial backdrop bloom behind the pitch ring
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [activeTint.opacity(isRecording ? 0.24 : 0.10), Color.clear],
                            center: .center,
                            startRadius: 12,
                            endRadius: 86
                        )
                    )
                    .frame(width: 172, height: 172)

                // Multi-strand sine ribbons across horizontal centerline
                Canvas { context, size in
                    drawSineRibbons(
                        in: &context,
                        size: size,
                        time: time,
                        level: level,
                        samples: metrics.waveformSamples
                    )
                    drawPitchRing(
                        in: &context,
                        size: size,
                        time: time,
                        level: level
                    )
                }

                // Fixed-geometry center readout so 12 Hz updates never cause layout jitter
                VStack(spacing: 2) {
                    Text(centerLabel)
                        .font(DS.Typography.hudMetric)
                        .foregroundStyle(.white)
                        .singleLinePill()
                        .contentTransition(.numericText())
                    Text(centerSubLabel)
                        .font(DS.Typography.caption.weight(.medium))
                        .foregroundStyle(activeTint.opacity(0.95))
                        .singleLinePill()
                }
                .frame(width: 118, height: 52)
            }
        }
        .frame(height: 168)
        .frame(maxWidth: .infinity)
        .animation(DS.Motion.snappy, value: metrics.paceState)
    }

    private func drawSineRibbons(
        in context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double,
        samples: [Float]
    ) {
        let midY = size.height / 2
        let width = size.width
        let baseAmplitude = isRecording ? (8.0 + level * 26.0) : 4.0

        let strands: [(frequency: Double, speed: Double, opacity: Double, lineWidth: CGFloat, phaseOffset: Double)] = [
            (1.6, 2.6, 0.85, 2.0, 0.0),
            (2.3, 1.9, 0.40, 1.3, 1.2),
            (3.1, -1.4, 0.24, 1.0, 2.4)
        ]

        for strand in strands {
            var path = Path()
            let steps = 72
            for step in 0...steps {
                let progress = Double(step) / Double(steps)
                let x = progress * width
                // Taper edges smoothly toward zero
                let envelope = sin(progress * .pi)
                let sampleBoost = sampledAmplitude(at: progress, from: samples)
                let wave = sin(progress * .pi * 2.0 * strand.frequency + time * strand.speed + strand.phaseOffset)
                let y = midY + wave * (baseAmplitude * (0.55 + sampleBoost * 0.75)) * envelope

                if step == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }

            // Soft glow pass
            context.stroke(
                path,
                with: .color(activeTint.opacity(strand.opacity * 0.28)),
                lineWidth: strand.lineWidth * 2.8
            )
            // Crisp core pass
            context.stroke(
                path,
                with: .color(activeTint.opacity(strand.opacity)),
                lineWidth: strand.lineWidth
            )
        }
    }

    private func drawPitchRing(
        in context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        level: Double
    ) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let baseRadius = min(size.width, size.height) * 0.34
        let dynamicRadius = baseRadius + (isRecording ? level * 14.0 + pitchFactor * 6.0 : 0)

        // Outer subtle glow ring
        let glowRect = CGRect(
            x: center.x - dynamicRadius - 6,
            y: center.y - dynamicRadius - 6,
            width: (dynamicRadius + 6) * 2,
            height: (dynamicRadius + 6) * 2
        )
        context.stroke(
            Path(ellipseIn: glowRect),
            with: .color(activeTint.opacity(isRecording ? 0.25 : 0.10)),
            lineWidth: 8
        )

        // Primary crisp pitch ring
        let ringRect = CGRect(
            x: center.x - dynamicRadius,
            y: center.y - dynamicRadius,
            width: dynamicRadius * 2,
            height: dynamicRadius * 2
        )
        context.stroke(
            Path(ellipseIn: ringRect),
            with: .color(activeTint.opacity(isRecording ? 0.90 : 0.45)),
            lineWidth: 2.5
        )

        // Subtle rotating pitch-spark arc when actively voicing
        if isRecording && level > 0.06 {
            let startAngle = Angle(radians: time * 1.8)
            let endAngle = Angle(radians: time * 1.8 + .pi * (0.45 + pitchFactor * 0.5))
            var arc = Path()
            arc.addArc(
                center: center,
                radius: dynamicRadius + 4,
                startAngle: startAngle,
                endAngle: endAngle,
                clockwise: false
            )
            context.stroke(arc, with: .color(.white.opacity(0.7)), lineWidth: 2)
        }
    }

    private func sampledAmplitude(at progress: Double, from samples: [Float]) -> Double {
        guard !samples.isEmpty else { return 0 }
        let idx = min(samples.count - 1, max(0, Int((progress * Double(samples.count - 1)).rounded())))
        return Double(min(1.0, max(0.0, samples[idx])))
    }
}
