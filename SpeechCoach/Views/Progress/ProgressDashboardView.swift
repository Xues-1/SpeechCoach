import Charts
import SwiftData
import SwiftUI

/// Progress analytics, Day 1 vs. Today audio comparison, Swift Charts trends, and Settings entry.
struct ProgressDashboardView: View {
    let onOpenSettings: () -> Void

    @Query(sort: \PracticeSession.timestamp, order: .reverse) private var sessions: [PracticeSession]
    @Query private var profiles: [UserProfile]

    @State private var selectedChart: TrendChartMode = .pace
    @State private var playbackService = AudioPlaybackService()
    @State private var playingSessionID: UUID?
    @State private var playbackErrorMessage: String?

    private var currentProfile: UserProfile? {
        profiles.first
    }

    private var chronologicalSessions: [PracticeSession] {
        Array(sessions.reversed())
    }

    private var baselineSession: PracticeSession? {
        if let baselineID = currentProfile?.baselineSessionID,
           let match = sessions.first(where: { $0.id == baselineID }) {
            return match
        }
        return sessions.last(where: { $0.isBaseline }) ?? sessions.last
    }

    private var latestSession: PracticeSession? {
        guard let baseline = baselineSession else { return nil }
        return sessions.first(where: { $0.id != baseline.id })
    }

    private var averageScore: Int {
        guard !sessions.isEmpty else { return 0 }
        let total = sessions.reduce(0) { $0 + $1.compositeScore }
        return total / sessions.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassContainer(spacing: DS.Spacing.md) {
                    VStack(spacing: DS.Spacing.md) {
                        heroStatsGrid
                        dayOneVsTodayCard
                        trendsChartCard
                        recentSessionsCard
                    }
                    .padding(DS.Spacing.md)
                }
            }
            .background(AtmosphericBackground())
            .navigationTitle("Progress")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onOpenSettings()
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .frame(minWidth: DS.Metrics.minTouchTarget, minHeight: DS.Metrics.minTouchTarget)
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .onChange(of: playbackService.isPlaying) { _, isPlaying in
                if !isPlaying {
                    playingSessionID = nil
                }
            }
            .onDisappear {
                playbackService.stop()
                playingSessionID = nil
            }
            .alert("Playback Unavailable", isPresented: Binding(
                get: { playbackErrorMessage != nil },
                set: { if !$0 { playbackErrorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { playbackErrorMessage = nil }
            } message: {
                Text(playbackErrorMessage ?? "")
            }
        }
    }

    // MARK: - Hero Stats

    private var heroStatsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: DS.Spacing.sm), GridItem(.flexible(), spacing: DS.Spacing.sm)], spacing: DS.Spacing.sm) {
            statTile(
                title: "Streak",
                value: "\(currentProfile?.currentStreak ?? 0)d",
                icon: "flame.fill",
                tint: DS.Colors.warningAmber
            )
            statTile(
                title: "Total XP",
                value: "\(currentProfile?.totalXP ?? 0)",
                icon: "bolt.fill",
                tint: DS.Colors.accent
            )
            statTile(
                title: "Sessions",
                value: "\(sessions.count)",
                icon: "waveform",
                tint: DS.Colors.cobalt
            )
            statTile(
                title: "Avg Score",
                value: sessions.isEmpty ? "—" : "\(averageScore)",
                icon: "star.fill",
                tint: DS.Colors.masteryGold
            )
        }
    }

    private func statTile(title: String, value: String, icon: String, tint: Color) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(
                    RadialGradient(
                        colors: [tint.opacity(0.28), tint.opacity(0.10)],
                        center: .center,
                        startRadius: 2,
                        endRadius: 22
                    ),
                    in: Circle()
                )
                .overlay(Circle().strokeBorder(tint.opacity(0.35), lineWidth: 1))

            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(DS.Typography.hudMetric)
                    .singleLinePill()
                Text(title)
                    .font(DS.Typography.caption)
                    .foregroundStyle(.secondary)
                    .singleLinePill()
            }
            Spacer()
        }
        .padding(DS.Spacing.md)
        .glassSurface(cornerRadius: DS.Metrics.pillCornerRadius)
    }

    // MARK: - Day 1 vs. Today

    private var dayOneVsTodayCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack {
                Label("Day 1 vs. Today", systemImage: "arrow.left.arrow.right")
                    .font(DS.Typography.headline)
                Spacer()
                if let baseline = baselineSession, let latest = latestSession {
                    let scoreDelta = latest.compositeScore - baseline.compositeScore
                    Text(scoreDelta >= 0 ? "+\(scoreDelta) pts" : "\(scoreDelta) pts")
                        .font(DS.Typography.pillLabel)
                        .foregroundStyle(scoreDelta >= 0 ? DS.Colors.optimalGreen : DS.Colors.warningAmber)
                        .singleLinePill()
                        .padding(.horizontal, DS.Spacing.sm)
                        .padding(.vertical, DS.Spacing.xs)
                        .background(
                            (scoreDelta >= 0 ? DS.Colors.optimalGreen : DS.Colors.warningAmber).opacity(0.16),
                            in: Capsule()
                        )
                }
            }

            if let baseline = baselineSession, let latest = latestSession {
                HStack(spacing: DS.Spacing.sm) {
                    audioComparisonButton(label: "Day 1 Audio", session: baseline)
                    audioComparisonButton(label: "Today Audio", session: latest)
                }

                Divider()

                comparisonRow(
                    label: "Pace",
                    dayOne: "\(Int(baseline.wpm.rounded()))",
                    today: "\(Int(latest.wpm.rounded())) WPM",
                    deltaText: deltaString(latest.wpm - baseline.wpm, unit: "", precision: 0),
                    isPositive: abs(latest.wpm - 142.5) <= abs(baseline.wpm - 142.5)
                )

                let baseFillers = fillersPerMinute(for: baseline)
                let todayFillers = fillersPerMinute(for: latest)
                comparisonRow(
                    label: "Fillers/m",
                    dayOne: String(format: "%.1f", baseFillers),
                    today: String(format: "%.1f", todayFillers),
                    deltaText: deltaString(todayFillers - baseFillers, unit: "", precision: 1),
                    isPositive: todayFillers <= baseFillers
                )

                comparisonRow(
                    label: "Pitch",
                    dayOne: String(format: "%.1f", baseline.intonationSemitones),
                    today: String(format: "%.1f st", latest.intonationSemitones),
                    deltaText: deltaString(latest.intonationSemitones - baseline.intonationSemitones, unit: "", precision: 1),
                    isPositive: latest.intonationSemitones >= baseline.intonationSemitones
                )

                comparisonRow(
                    label: "Score",
                    dayOne: "\(baseline.compositeScore)",
                    today: "\(latest.compositeScore)",
                    deltaText: deltaString(Double(latest.compositeScore - baseline.compositeScore), unit: "", precision: 0),
                    isPositive: latest.compositeScore >= baseline.compositeScore
                )
            } else {
                Text("Complete your Day 1 baseline and one more drill or rehearsal to unlock side-by-side audio and metric comparisons.")
                    .font(DS.Typography.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.lg)
        .glassSurface()
    }

    private func audioComparisonButton(label: String, session: PracticeSession) -> some View {
        let hasAudio = recordingExists(for: session.id)
        let isThisPlaying = playingSessionID == session.id && playbackService.isPlaying

        return Button {
            togglePlayback(for: session)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isThisPlaying ? "pause.fill" : "play.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(DS.Colors.accent)
                Text(label.replacingOccurrences(of: " Audio", with: ""))
                    .font(DS.Typography.subheadline.weight(.semibold))
                    .foregroundStyle(DS.Colors.inkPrimary)
                    .singleLinePill()
            }
            .padding(.horizontal, DS.Spacing.md)
            .frame(maxWidth: .infinity, minHeight: DS.Metrics.minTouchTarget)
            .glassSurface(
                cornerRadius: DS.Metrics.pillCornerRadius,
                interactive: hasAudio,
                tint: isThisPlaying ? DS.Colors.accent : nil
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.Metrics.pillCornerRadius, style: .continuous)
                    .strokeBorder(isThisPlaying ? DS.Colors.accent : .clear, lineWidth: 1.5)
            )
            .opacity(hasAudio ? 1.0 : 0.45)
        }
        .buttonStyle(TactilePressButtonStyle())
        .disabled(!hasAudio)
    }

    private func comparisonRow(
        label: String,
        dayOne: String,
        today: String,
        deltaText: String,
        isPositive: Bool
    ) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Text(label)
                .font(DS.Typography.subheadline)
                .foregroundStyle(DS.Colors.inkSecondary)
                .lineLimit(1)
                .frame(width: 72, alignment: .leading)

            Text(dayOne)
                .font(DS.Typography.subheadline.monospacedDigit())
                .foregroundStyle(DS.Colors.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Image(systemName: "arrow.right")
                .font(.caption2)
                .foregroundStyle(.tertiary)

            Text(today)
                .font(DS.Typography.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(DS.Colors.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Spacer(minLength: 4)

            Text(deltaText)
                .font(DS.Typography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(isPositive ? DS.Colors.optimalGreen : DS.Colors.warningAmber)
                .singleLinePill()
        }
    }

    // MARK: - Swift Charts Trends

    private var trendsChartCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Trends")
                .font(DS.Typography.headline)

            Picker("Trend Metric", selection: $selectedChart) {
                ForEach(TrendChartMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if sessions.isEmpty {
                Text("Record your first session to see pace, filler, intonation, and activity charts.")
                    .font(DS.Typography.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, DS.Spacing.lg)
            } else {
                switch selectedChart {
                case .pace:
                    paceChart
                case .fillers:
                    fillersChart
                case .intonation:
                    intonationChart
                case .activity:
                    activityChart
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.lg)
        .glassSurface()
    }

    private var paceChart: some View {
        let points = Array(chronologicalSessions.enumerated())
        let maxWPM = max(185.0, (chronologicalSessions.map(\.wpm).max() ?? 160.0) + 20.0)
        let maxIndex = max(1, points.count)

        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Chart {
                // TARGET zone (135–150 WPM)
                RectangleMark(
                    xStart: .value("Start", 1),
                    xEnd: .value("End", maxIndex),
                    yStart: .value("Target Low", 135),
                    yEnd: .value("Target High", 150)
                )
                .foregroundStyle(DS.Colors.optimalGreen.opacity(0.14))
                .annotation(position: .overlay, alignment: .center) {
                    Text("TARGET")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(DS.Colors.optimalGreen.opacity(0.8))
                }

                // FAST zone (>165 WPM)
                RectangleMark(
                    xStart: .value("Start", 1),
                    xEnd: .value("End", maxIndex),
                    yStart: .value("Fast Low", 165),
                    yEnd: .value("Fast High", maxWPM)
                )
                .foregroundStyle(DS.Colors.warningAmber.opacity(0.12))
                .annotation(position: .overlay, alignment: .center) {
                    Text("FAST")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(DS.Colors.warningAmber.opacity(0.85))
                }

                ForEach(points, id: \.element.id) { index, session in
                    LineMark(
                        x: .value("Session", index + 1),
                        y: .value("WPM", session.wpm)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(DS.Colors.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))

                    PointMark(
                        x: .value("Session", index + 1),
                        y: .value("WPM", session.wpm)
                    )
                    .foregroundStyle(session.wpm >= 135 && session.wpm <= 150 ? DS.Colors.optimalGreen : (session.wpm > 165 ? DS.Colors.warningAmber : DS.Colors.accent))
                }
            }
            .chartYScale(domain: 0...maxWPM)
            .chartXAxisLabel("Session")
            .chartYAxisLabel("WPM")
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 4]))
                        .foregroundStyle(DS.Colors.subtleBorder)
                    AxisValueLabel()
                }
            }
            .chartPlotStyle { plotArea in
                plotArea
                    .background(DS.Colors.surfaceBackground.opacity(0.6))
                    .cornerRadius(12)
            }
            .frame(height: 210)

            Text("Target pace: 135–150 WPM • Fast warning: >165 WPM")
                .font(DS.Typography.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var fillersChart: some View {
        let points = Array(chronologicalSessions.enumerated())

        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Chart {
                ForEach(points, id: \.element.id) { index, session in
                    let rate = fillersPerMinute(for: session)
                    BarMark(
                        x: .value("Session", index + 1),
                        y: .value("Fillers/min", rate)
                    )
                    .foregroundStyle(rate <= 1.5 ? DS.Colors.optimalGreen : DS.Colors.warningAmber)
                    .cornerRadius(6)
                }

                RuleMark(y: .value("Target", 1.5))
                    .foregroundStyle(DS.Colors.optimalGreen)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .annotation(position: .top, alignment: .trailing) {
                        Text("Target < 1.5/min")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(DS.Colors.optimalGreen)
                    }
            }
            .chartXAxisLabel("Session")
            .chartYAxisLabel("Fillers / min")
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 4]))
                        .foregroundStyle(DS.Colors.subtleBorder)
                    AxisValueLabel()
                }
            }
            .chartPlotStyle { plotArea in
                plotArea
                    .background(DS.Colors.surfaceBackground.opacity(0.6))
                    .cornerRadius(12)
            }
            .frame(height: 210)
        }
    }

    private var intonationChart: some View {
        let points = Array(chronologicalSessions.enumerated())
        let maxPitch = max(6.0, (chronologicalSessions.map(\.intonationSemitones).max() ?? 4.5) + 1.0)
        let maxIndex = max(1, points.count)

        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Chart {
                RectangleMark(
                    xStart: .value("Start", 1),
                    xEnd: .value("End", maxIndex),
                    yStart: .value("Band Low", 2.0),
                    yEnd: .value("Band High", 4.5)
                )
                .foregroundStyle(DS.Colors.cobalt.opacity(0.12))

                ForEach(points, id: \.element.id) { index, session in
                    AreaMark(
                        x: .value("Session", index + 1),
                        y: .value("Semitones", session.intonationSemitones)
                    )
                    .foregroundStyle(DS.Colors.cobalt.opacity(0.18))

                    LineMark(
                        x: .value("Session", index + 1),
                        y: .value("Semitones", session.intonationSemitones)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(DS.Colors.cobalt)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                }
            }
            .chartYScale(domain: 0...maxPitch)
            .chartXAxisLabel("Session")
            .chartYAxisLabel("Pitch σ (st)")
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 4]))
                        .foregroundStyle(DS.Colors.subtleBorder)
                    AxisValueLabel()
                }
            }
            .chartPlotStyle { plotArea in
                plotArea
                    .background(DS.Colors.surfaceBackground.opacity(0.6))
                    .cornerRadius(12)
            }
            .frame(height: 210)

            Text("Expressive vocal variety band: 2.0–4.5 semitones")
                .font(DS.Typography.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var activityChart: some View {
        let dailyBuckets = last14DaysActivity()

        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Chart(dailyBuckets) { bucket in
                BarMark(
                    x: .value("Day", bucket.date, unit: .day),
                    y: .value("Minutes", bucket.minutes)
                )
                .foregroundStyle(bucket.minutes > 0 ? DS.Colors.accent : Color.secondary.opacity(0.2))
                .cornerRadius(4)
            }
            .chartYAxisLabel("Minutes Spoken")
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 4]))
                        .foregroundStyle(DS.Colors.subtleBorder)
                    AxisValueLabel()
                }
            }
            .chartPlotStyle { plotArea in
                plotArea
                    .background(DS.Colors.surfaceBackground.opacity(0.6))
                    .cornerRadius(12)
            }
            .frame(height: 210)

            Text("Last 14 days of active speaking practice")
                .font(DS.Typography.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Recent Sessions

    private var recentSessionsCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Recent Sessions")
                .font(DS.Typography.headline)

            if sessions.isEmpty {
                Text("No sessions recorded yet.")
                    .font(DS.Typography.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(sessions.prefix(5))) { session in
                    HStack(spacing: DS.Spacing.md) {
                        let badgeTint = session.compositeScore >= 90 ? DS.Colors.masteryGold : (session.compositeScore >= 75 ? DS.Colors.optimalGreen : DS.Colors.accent)
                        Text("\(session.compositeScore)")
                            .font(DS.Typography.hudMetric)
                            .foregroundStyle(badgeTint)
                            .frame(width: 44, height: 44)
                            .background(badgeTint.opacity(0.14), in: Circle())
                            .overlay(Circle().strokeBorder(badgeTint.opacity(0.45), lineWidth: 1.5))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(sessionTitle(for: session))
                                .font(DS.Typography.subheadline.weight(.semibold))
                                .foregroundStyle(DS.Colors.inkPrimary)
                                .lineLimit(1)
                                .layoutPriority(1)
                            Text(session.timestamp.formatted(.relative(presentation: .named)))
                                .font(DS.Typography.caption)
                                .foregroundStyle(DS.Colors.inkSecondary)
                        }

                        Spacer(minLength: 8)

                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(Int(session.wpm.rounded())) WPM")
                                .font(DS.Typography.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(DS.Colors.inkPrimary)
                                .singleLinePill()
                            Text("\(session.fillerCount) fillers")
                                .font(DS.Typography.caption.monospacedDigit())
                                .foregroundStyle(DS.Colors.inkSecondary)
                                .singleLinePill()
                        }
                    }
                    .padding(.vertical, DS.Spacing.xs)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.lg)
        .glassSurface()
    }

    // MARK: - Helpers

    private func fillersPerMinute(for session: PracticeSession) -> Double {
        let activeMinutes = max(0.25, session.activeSpeakingSeconds / 60.0)
        return Double(session.fillerCount) / activeMinutes
    }

    private func deltaString(_ delta: Double, unit: String, precision: Int) -> String {
        let prefix = delta >= 0 ? "+" : ""
        let formatted = String(format: "%.\(precision)f", delta)
        return unit.isEmpty ? "\(prefix)\(formatted)" : "\(prefix)\(formatted) \(unit)"
    }

    private func recordingExists(for sessionID: UUID) -> Bool {
        guard let url = try? AudioPlaybackService.recordingURL(for: sessionID) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    private func togglePlayback(for session: PracticeSession) {
        if playingSessionID == session.id && playbackService.isPlaying {
            playbackService.pause()
            playingSessionID = nil
            return
        }

        do {
            try playbackService.load(sessionID: session.id)
            playbackService.play()
            playingSessionID = session.id
        } catch {
            playbackErrorMessage = error.localizedDescription
            playingSessionID = nil
        }
    }

    private func sessionTitle(for session: PracticeSession) -> String {
        if session.isBaseline { return "Day 1 Baseline" }
        if let lessonID = session.lessonID {
            if lessonID.hasPrefix("notecard:") { return "Notecard Rehearsal" }
            if lessonID.hasPrefix("convo") { return "Convos Roleplay" }
            return lessonID.replacingOccurrences(of: "-", with: " ").capitalized
        }
        return "Freestyle Practice"
    }

    private func last14DaysActivity() -> [DailyActivityBucket] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<14).reversed().map { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let totalSeconds = sessions
                .filter { calendar.isDate($0.timestamp, inSameDayAs: day) }
                .reduce(0.0) { $0 + $1.activeSpeakingSeconds }
            return DailyActivityBucket(date: day, minutes: totalSeconds / 60.0)
        }
    }
}

private enum TrendChartMode: String, CaseIterable, Identifiable {
    case pace
    case fillers
    case intonation
    case activity

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pace: "Pace"
        case .fillers: "Fillers"
        case .intonation: "Pitch"
        case .activity: "14d"
        }
    }
}

private struct DailyActivityBucket: Identifiable {
    let date: Date
    let minutes: Double
    var id: Date { date }
}
