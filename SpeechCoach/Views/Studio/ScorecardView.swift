import SwiftUI

/// Post-drill Tap-to-Hear Scorecard with animated composite ring, expandable dimension rows,
/// filler breakdown bars, and "Practice This Upgrade" shadowing launch.
struct ScorecardView: View {
    let result: SessionAnalysisResult
    let drillTitle: String
    let aiFeedbackSummary: String
    let modelRevisionText: String
    var coachBackendUsed: CoachBackend = .localOnly
    let onRedo: () -> Void
    let onPracticeUpgrade: (String) -> Void
    let onDone: () -> Void

    @State private var playbackService = AudioPlaybackService()
    @State private var expandedMetrics: Set<MetricType> = []
    @State private var activeWordID: UUID?
    @State private var animatedScoreProgress: Double = 0
    @State private var hasRevealedPassingScore = false

    private var scoreTint: Color {
        if result.compositeScore >= 90 {
            return DS.Colors.masteryGold
        } else if result.compositeScore >= 75 {
            return DS.Colors.optimalGreen
        }
        return DS.Colors.accent
    }

    private var xpEarned: Int {
        result.compositeScore >= 90 ? 75 : 50
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                GlassContainer(spacing: DS.Spacing.md) {
                    VStack(spacing: DS.Spacing.lg) {
                        scoreHeroCard
                        topPriorityFixCard
                        dimensionBreakdownSection
                        tapToHearTranscriptCard
                        modelRevisionCard
                        bottomActionBar
                    }
                    .padding(DS.Spacing.md)
                }
            }
            .background(AtmosphericBackground(tint: scoreTint, intensity: 0.22))
            .preferredColorScheme(.dark)
            .navigationTitle(drillTitle)
            .navigationBarTitleDisplayMode(.inline)
            .hapticSuccess(trigger: hasRevealedPassingScore)
            .hapticSelection(trigger: expandedMetrics)
            .hapticSelection(trigger: activeWordID)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        playbackService.stop()
                        onDone()
                    }
                    .font(DS.Typography.headline)
                }
            }
            .task {
                withAnimation(DS.Motion.bouncy) {
                    animatedScoreProgress = Double(min(100, max(0, result.compositeScore))) / 100.0
                }
                if result.compositeScore >= 75 {
                    hasRevealedPassingScore = true
                }
                if result.audioFilename != nil {
                    try? playbackService.load(sessionID: result.sessionID)
                }
            }
            .onDisappear {
                playbackService.stop()
            }
        }
    }

    // MARK: - Composite Score Hero

    private var scoreHeroCard: some View {
        VStack(spacing: DS.Spacing.md) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [scoreTint.opacity(0.22), Color.clear],
                            center: .center,
                            startRadius: 24,
                            endRadius: 96
                        )
                    )
                    .frame(width: 184, height: 184)

                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 14)

                Circle()
                    .trim(from: 0, to: animatedScoreProgress)
                    .stroke(
                        AngularGradient(
                            colors: [scoreTint.opacity(0.75), scoreTint, .white.opacity(0.85), scoreTint],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: scoreTint.opacity(0.42), radius: 10)

                VStack(spacing: 2) {
                    Text("\(result.compositeScore)")
                        .font(DS.Typography.heroScore)
                        .foregroundStyle(.primary)
                    Text(result.compositeScore >= 90 ? "Mastery" : (result.compositeScore >= 75 ? "Passing" : "Keep Going"))
                        .font(DS.Typography.caption.weight(.semibold))
                        .foregroundStyle(scoreTint)
                }
            }
            .frame(width: 152, height: 152)

            HStack(spacing: DS.Spacing.sm) {
                Label("+\(xpEarned) XP", systemImage: "star.fill")
                    .font(DS.Typography.pillLabel)
                    .foregroundStyle(DS.Colors.masteryGold)
                    .singleLinePill()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glassCapsule()

                Label("\(Int(result.wpm.rounded())) WPM", systemImage: "speedometer")
                    .font(DS.Typography.pillLabel)
                    .singleLinePill()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glassCapsule()

                Label(formattedTime(result.durationSeconds), systemImage: "clock")
                    .font(DS.Typography.pillLabel)
                    .singleLinePill()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glassCapsule()
            }
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: .infinity)
        .glassSurface()
    }

    // MARK: - Top Priority Fix

    private var topPriorityFixCard: some View {
        let hasFix = result.topPriorityFix != nil && !(result.topPriorityFix?.isEmpty ?? true)
        return HStack(alignment: .top, spacing: DS.Spacing.md) {
            Image(systemName: hasFix ? "scope" : "checkmark.seal.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(hasFix ? DS.Colors.alertRed : DS.Colors.optimalGreen)
                .frame(width: 36, height: 36)
                .background(
                    (hasFix ? DS.Colors.alertRed : DS.Colors.optimalGreen).opacity(0.14),
                    in: Circle()
                )

            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(hasFix ? "Top Priority Fix" : "Clean Delivery")
                    .font(DS.Typography.headline)
                Text(result.topPriorityFix ?? "All active dimensions cleared target thresholds. Push for Mastery Gold with another rep.")
                    .font(DS.Typography.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.md)
        .glassSurface(tint: hasFix ? DS.Colors.alertRed : DS.Colors.optimalGreen)
    }

    // MARK: - Expandable Metric Rows

    private var dimensionBreakdownSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Delivery Breakdown")
                .font(DS.Typography.headline)
                .padding(.horizontal, DS.Spacing.xs)

            VStack(spacing: DS.Spacing.sm) {
                ForEach(result.dimensionScores) { dimension in
                    dimensionRow(dimension)
                }
            }
        }
    }

    private func dimensionRow(_ dimension: DimensionScore) -> some View {
        let isExpanded = expandedMetrics.contains(dimension.metric)
        let iconTint = tint(for: dimension.metric)

        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Button {
                withAnimation(DS.Motion.snappy) {
                    if isExpanded {
                        expandedMetrics.remove(dimension.metric)
                    } else {
                        expandedMetrics.insert(dimension.metric)
                    }
                }
            } label: {
                HStack(spacing: DS.Spacing.md) {
                    Image(systemName: iconName(for: dimension.metric))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(iconTint, in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(dimension.metric.displayName)
                            .font(DS.Typography.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(dimension.displayValue)
                            .font(DS.Typography.headline)
                            .foregroundStyle(.primary)
                    }

                    Spacer()

                    if dimension.needsAttention {
                        Text("!")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(DS.Colors.alertRed, in: Circle())
                    }

                    Text(dimension.statusLabel)
                        .font(DS.Typography.pillLabel)
                        .foregroundStyle(dimension.needsAttention ? DS.Colors.warningAmber : DS.Colors.optimalGreen)
                        .singleLinePill()

                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .frame(minHeight: DS.Metrics.minTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()

                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text(dimension.detailSummary)
                        .font(DS.Typography.subheadline)
                        .foregroundStyle(.primary)

                    Text("Target: \(dimension.metric.targetDescription)")
                        .font(DS.Typography.caption)
                        .foregroundStyle(.secondary)

                    if dimension.metric == .eloquence && !result.fillerBreakdown.isEmpty {
                        fillerBarsView
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(DS.Spacing.md)
        .glassSurface(tint: hasFix ? DS.Colors.alertRed : DS.Colors.optimalGreen)
    }

    private var fillerBarsView: some View {
        let sorted = result.fillerBreakdown.sorted { $0.value > $1.value }
        let maxCount = max(1, sorted.first?.value ?? 1)

        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text("Detected Fillers")
                .font(DS.Typography.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.top, DS.Spacing.xs)

            ForEach(sorted, id: \.key) { phrase, count in
                GeometryReader { geo in
                    let fillRatio = CGFloat(count) / CGFloat(maxCount)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.08))

                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [DS.Colors.warningAmber, DS.Colors.warningAmber.opacity(0.65)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(28, geo.size.width * fillRatio))

                        HStack {
                            Text(phrase)
                                .font(DS.Typography.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(count)")
                                .font(DS.Typography.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.primary)
                        }
                        .padding(.horizontal, 12)
                    }
                }
                .frame(height: 28)
            }
        }
    }

    // MARK: - Tap-to-Hear Transcript & Audio Transport

    private var tapToHearTranscriptCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack {
                Label("Tap-to-Hear Transcript", systemImage: "waveform.and.magnifyingglass")
                    .font(DS.Typography.headline)
                Spacer()
                Text("Tap any word")
                    .font(DS.Typography.caption)
                    .foregroundStyle(.secondary)
            }

            if playbackService.duration > 0 {
                audioTransportBar
            }

            if result.timedWords.isEmpty {
                Text(result.transcript.isEmpty ? "No speech was transcribed in this take." : result.transcript)
                    .font(DS.Typography.body)
                    .foregroundStyle(.secondary)
            } else {
                WordFlowLayout(horizontalSpacing: 6, verticalSpacing: 8) {
                    ForEach(result.timedWords) { word in
                        wordChip(word)
                    }
                }
            }

            flagLegend
        }
        .padding(DS.Spacing.md)
        .glassSurface(tint: hasFix ? DS.Colors.alertRed : DS.Colors.optimalGreen)
    }

    private var audioTransportBar: some View {
        VStack(spacing: DS.Spacing.sm) {
            Slider(
                value: Binding(
                    get: { playbackService.currentTime },
                    set: { playbackService.seek(to: $0) }
                ),
                in: 0...max(0.1, playbackService.duration)
            )
            .tint(DS.Colors.accent)

            HStack {
                Text(formattedTime(playbackService.currentTime))
                    .font(DS.Typography.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Text("-\(formattedTime(max(0, playbackService.duration - playbackService.currentTime)))")
                    .font(DS.Typography.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: DS.Spacing.lg) {
                Button {
                    playbackService.seek(to: playbackService.currentTime - 5)
                } label: {
                    Image(systemName: "gobackward.5")
                        .font(.title3)
                        .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
                        .glassCapsule(interactive: true)
                }
                .buttonStyle(.plain)

                Button {
                    if playbackService.isPlaying {
                        playbackService.pause()
                    } else {
                        playbackService.play()
                    }
                } label: {
                    Image(systemName: playbackService.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 48)
                        .background(DS.Colors.accent, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    playbackService.seek(to: playbackService.currentTime + 5)
                } label: {
                    Image(systemName: "goforward.5")
                        .font(.title3)
                        .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
                        .glassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(DS.Spacing.sm)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func wordChip(_ word: TimedWord) -> some View {
        let isActive = activeWordID == word.id
        let chipTint = wordFlagColor(for: word.flags)

        return Button {
            activeWordID = word.id
            playbackService.playMoment(around: word.timestamp, clipDuration: 3.0)
        } label: {
            Text(word.text)
                .font(DS.Typography.subheadline.weight(word.flags.isEmpty ? .regular : .semibold))
                .foregroundStyle(isActive ? .white : (chipTint ?? .primary))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(minHeight: 34)
                .background(
                    isActive
                        ? AnyShapeStyle(DS.Colors.accentGradient)
                        : AnyShapeStyle(chipTint?.opacity(0.18) ?? Color.white.opacity(0.06)),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isActive ? Color.white.opacity(0.45) : (chipTint?.opacity(0.35) ?? Color.white.opacity(0.08)),
                            lineWidth: 0.75
                        )
                )
                .shadow(color: isActive ? DS.Colors.accent.opacity(0.45) : .clear, radius: 6)
        }
        .buttonStyle(TactilePressButtonStyle())
    }

    private var flagLegend: some View {
        HStack(spacing: DS.Spacing.md) {
            legendDot(color: DS.Colors.warningAmber, label: "Filler")
            legendDot(color: DS.Colors.cobalt, label: "Hedging / Spike")
            legendDot(color: DS.Colors.alertRed, label: "Clarity / Flag")
        }
        .font(DS.Typography.caption)
        .foregroundStyle(.secondary)
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
        }
    }

    // MARK: - Model Revision & Bottom Actions

    private var modelRevisionCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack {
                Label("Coach Summary & Upgrade Script", systemImage: "sparkles")
                    .font(DS.Typography.headline)
                    .foregroundStyle(DS.Colors.accent)
                Spacer()
                Text(coachBackendUsed.displayName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .glassCapsule()
            }

            Text(aiFeedbackSummary)
                .font(DS.Typography.subheadline)
                .foregroundStyle(.secondary)

            Text(modelRevisionText)
                .font(DS.Typography.body)
                .padding(DS.Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Button {
                playbackService.stop()
                onPracticeUpgrade(modelRevisionText)
            } label: {
                Label("Practice This Upgrade", systemImage: "repeat")
                    .font(DS.Typography.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                    .primaryCapsuleFill(
                        LinearGradient(colors: [DS.Colors.cobalt, DS.Colors.accent], startPoint: .leading, endPoint: .trailing),
                        glow: DS.Colors.cobalt
                    )
            }
            .buttonStyle(TactilePressButtonStyle())
        }
        .padding(DS.Spacing.md)
        .glassSurface(tint: hasFix ? DS.Colors.alertRed : DS.Colors.optimalGreen)
    }

    private var bottomActionBar: some View {
        HStack(spacing: DS.Spacing.md) {
            Button {
                playbackService.stop()
                onRedo()
            } label: {
                Label("1-Tap Redo", systemImage: "arrow.counterclockwise")
                    .font(DS.Typography.headline)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 52)
                    .glassCapsule(interactive: true)
            }
            .buttonStyle(TactilePressButtonStyle())

            Button {
                playbackService.stop()
                onDone()
            } label: {
                Text("Done")
                    .font(DS.Typography.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 52)
                    .primaryCapsuleFill()
            }
            .buttonStyle(TactilePressButtonStyle())
        }
        .padding(.bottom, DS.Spacing.lg)
    }

    // MARK: - Styling Helpers

    private func formattedTime(_ seconds: TimeInterval) -> String {
        let clamped = max(0, Int(seconds.rounded()))
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    private func tint(for metric: MetricType) -> Color {
        switch metric {
        case .pace: return DS.Colors.warningAmber
        case .eloquence: return DS.Colors.masteryGold
        case .pausing: return DS.Colors.accent
        case .intonation: return DS.Colors.optimalGreen
        case .articulation: return DS.Colors.cobalt
        case .wordChoice: return .purple
        case .sentimentTone: return .pink
        case .talkTime: return .teal
        case .inclusiveLanguage: return DS.Colors.alertRed
        }
    }

    private func iconName(for metric: MetricType) -> String {
        switch metric {
        case .pace: return "speedometer"
        case .eloquence: return "quote.bubble.fill"
        case .pausing: return "pause.fill"
        case .intonation: return "waveform.path.ecg"
        case .articulation: return "mouth.fill"
        case .wordChoice: return "text.badge.checkmark"
        case .sentimentTone: return "heart.text.square.fill"
        case .talkTime: return "person.2.wave.2.fill"
        case .inclusiveLanguage: return "hand.raised.fill"
        }
    }

    private func wordFlagColor(for flags: [WordFlag]) -> Color? {
        guard let first = flags.first else { return nil }
        switch first {
        case .filler:
            return DS.Colors.warningAmber
        case .hedging, .speedSpike, .uptalk:
            return DS.Colors.cobalt
        case .lowArticulation, .inclusiveFlag:
            return DS.Colors.alertRed
        }
    }
}

// MARK: - Wrapping Word Flow Layout

private struct WordFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 320
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }

        return CGSize(width: maxWidth, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }

            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
