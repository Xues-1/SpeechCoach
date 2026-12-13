import SwiftUI

/// Sheet presenting a drill's 30–60s Expert Cue, unlocked metrics, prompt preview, and Studio launch CTA.
struct LessonDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    let drill: DrillLaunchRequest
    let onStartDrill: (DrillLaunchRequest) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    headerCard
                    expertCueCard
                    gradedMetricsSection
                    promptPreviewCard
                }
                .padding(DS.Spacing.md)
            }
            .background(AtmosphericBackground())
            .preferredColorScheme(.dark)
            .navigationTitle(drill.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                launchBar
            }
        }
    }

    // MARK: - Sections

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(spacing: DS.Spacing.sm) {
                Label(drill.drillType.displayName, systemImage: drill.drillType.systemImage)
                    .font(DS.Typography.pillLabel)
                    .foregroundStyle(DS.Colors.cobalt)
                    .singleLinePill()
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, 6)
                    .glassCapsule()

                if let unit = drill.unitNumber {
                    Text("Unit \(unit)")
                        .font(DS.Typography.pillLabel)
                        .foregroundStyle(.secondary)
                        .singleLinePill()
                        .padding(.horizontal, DS.Spacing.sm)
                        .padding(.vertical, 6)
                        .glassCapsule()
                }

                Spacer(minLength: 4)

                Label(formattedDuration, systemImage: "timer")
                    .font(DS.Typography.hudTimer)
                    .foregroundStyle(.secondary)
                    .singleLinePill()
            }

            Text(drill.subtitle)
                .font(DS.Typography.body)
                .foregroundStyle(.secondary)

            HStack(spacing: DS.Spacing.md) {
                Label("Pass: \(drill.passingScore)+", systemImage: "checkmark.circle")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.optimalGreen)

                Label("Mastery Gold: 90+", systemImage: "star.fill")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.masteryGold)

                Spacer()

                if let best = drill.bestScore {
                    Text("Best: \(best)")
                        .font(DS.Typography.hudTimer)
                        .foregroundStyle(best >= 90 ? DS.Colors.masteryGold : (best >= drill.passingScore ? DS.Colors.optimalGreen : .primary))
                }
            }
            .padding(.top, DS.Spacing.xs)
        }
        .padding(DS.Spacing.md)
        .glassSurface()
    }

    private var expertCueCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Label("Expert Cue", systemImage: "lightbulb.max.fill")
                .font(DS.Typography.headline)
                .foregroundStyle(DS.Colors.warningAmber)

            Text(drill.cueText)
                .font(DS.Typography.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.md)
        .glassSurface(tint: DS.Colors.warningAmber)
    }

    private var gradedMetricsSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Graded Dimensions")
                .font(DS.Typography.headline)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: DS.Spacing.sm)], alignment: .leading, spacing: DS.Spacing.sm) {
                ForEach(drill.activeMetrics) { metric in
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(DS.Colors.accent)
                        Text(metric.displayName)
                            .font(DS.Typography.caption.weight(.medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassSurface(cornerRadius: DS.Metrics.pillCornerRadius)
                }
            }
        }
    }

    private var promptPreviewCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Label("Speaking Prompt", systemImage: "text.bubble.fill")
                .font(DS.Typography.headline)
                .foregroundStyle(DS.Colors.cobalt)

            formattedPromptText
                .font(DS.Typography.body)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.md)
        .glassSurface(tint: DS.Colors.warningAmber)
    }

    private var formattedPromptText: Text {
        let parts = drill.promptText.components(separatedBy: "[PAUSE]")
        var combined = Text("")
        for (index, segment) in parts.enumerated() {
            combined = combined + Text(segment)
            if index < parts.count - 1 {
                combined = combined + Text(" [PAUSE] ")
                    .font(.caption.weight(.bold))
                    .foregroundColor(DS.Colors.cobalt)
            }
        }
        return combined
    }

    private var launchBar: some View {
        VStack(spacing: DS.Spacing.xs) {
            if drill.isLocked {
                Text("Score \(drill.passingScore)+ on the previous lesson to unlock.")
                    .font(DS.Typography.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                dismiss()
                onStartDrill(drill)
            } label: {
                Label(drill.isLocked ? "Locked" : "Start Drill in Studio", systemImage: drill.isLocked ? "lock.fill" : "mic.fill")
                    .font(DS.Typography.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .modifier(LaunchButtonFillModifier(isLocked: drill.isLocked))
            }
            .buttonStyle(TactilePressButtonStyle())
            .disabled(drill.isLocked)
        }
        .padding(.horizontal, DS.Spacing.md)
        .padding(.vertical, DS.Spacing.sm)
        .background(DS.Colors.canvasBase.opacity(0.88))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(DS.Colors.subtleBorder)
                .frame(height: 0.5)
        }
    }

    private var formattedDuration: String {
        if drill.targetDurationSeconds >= 60 && drill.targetDurationSeconds % 60 == 0 {
            let mins = drill.targetDurationSeconds / 60
            return mins == 1 ? "60s" : "\(mins) min"
        }
        return "\(drill.targetDurationSeconds)s"
    }
}

private struct LaunchButtonFillModifier: ViewModifier {
    let isLocked: Bool

    func body(content: Content) -> some View {
        if isLocked {
            content.background(Color.white.opacity(0.12), in: Capsule())
        } else {
            content.primaryCapsuleFill()
        }
    }
}
