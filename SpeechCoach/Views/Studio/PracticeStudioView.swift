import SwiftData
import SwiftUI

private struct CompletedScorecardPayload: Identifiable {
    let id = UUID()
    let result: SessionAnalysisResult
    let drillTitle: String
    let aiFeedbackSummary: String
    let modelRevisionText: String
    let backendUsed: CoachBackend
}

/// Distraction-free dark iOS 26 Liquid Glass recording studio with 12 Hz HUD,
/// spotlight reading band, optional front-camera gaze indicator, and Tap-to-Hear Scorecard.
struct PracticeStudioView: View {
    @Binding var activeDrill: DrillLaunchRequest?

    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]
    @Query private var allNodes: [LessonNode]

    @State private var audioPipeline = AudioPipelineActor()
    @State private var gazeMonitor = GazeMonitorService()
    @State private var coachRouter = CoachRouterService()

    @State private var liveMetrics: LiveAudioMetrics = .initial
    @State private var isRecording = false
    @State private var isStopping = false
    @State private var metricsTask: Task<Void, Never>?

    @State private var freeformDurationSeconds: Int = 60
    @State private var shadowUpgradeText: String?
    @State private var currentLineIndex: Int = 0

    @State private var permissionErrorMessage: String?
    @State private var completedScorecard: CompletedScorecardPayload?
    @State private var showConvosRoleplay = false

    private var currentProfile: UserProfile? {
        profiles.first
    }

    private var targetDurationSeconds: Int {
        if shadowUpgradeText != nil {
            return 60
        }
        return activeDrill?.targetDurationSeconds ?? freeformDurationSeconds
    }

    private var studioTitle: String {
        if shadowUpgradeText != nil {
            return "Shadowing Upgrade"
        }
        return activeDrill?.title ?? "Freeform Studio"
    }

    private var activePromptText: String {
        if let shadow = shadowUpgradeText {
            return shadow
        }
        if let drill = activeDrill {
            return drill.promptText
        }
        return "Speak naturally on any topic for \(formattedClock(TimeInterval(freeformDurationSeconds))). Keep your pace in the 135–150 WPM pocket and trade fillers for calm 0.5s pauses."
    }

    private var isSpotlightMode: Bool {
        if shadowUpgradeText != nil {
            return true
        }
        return activeDrill?.drillType == .scriptedRead || activeDrill?.drillType == .warmUp
    }

    private var promptLines: [String] {
        Self.splitIntoReadingLines(activePromptText)
    }

    private var activeMetricsForSession: [MetricType] {
        if let drill = activeDrill, !drill.activeMetrics.isEmpty {
            return drill.activeMetrics
        }
        return [.pace, .pausing, .eloquence, .intonation, .articulation, .wordChoice]
    }

    private var paceAmbientTint: Color {
        guard isRecording else { return DS.Colors.accent }
        switch liveMetrics.paceState {
        case .optimal:
            return DS.Colors.optimalGreen
        case .fast, .spike:
            return DS.Colors.warningAmber
        case .slow, .calibrating, .silent:
            return DS.Colors.cobalt
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AtmosphericBackground(
                    tint: paceAmbientTint,
                    intensity: isRecording ? 0.24 : 0.14
                )

                ScrollView(showsIndicators: false) {
                    GlassContainer(spacing: DS.Spacing.md) {
                        VStack(spacing: DS.Spacing.lg) {
                            topHUDBar

                            if liveMetrics.isInterrupted {
                                interruptionBanner
                            }

                            promptSection

                            WaveformRingView(metrics: liveMetrics, isRecording: isRecording)

                            if isRecording && !liveMetrics.liveTranscript.isEmpty {
                                liveTranscriptStrip
                            }

                            controlsSection
                        }
                        .padding(.horizontal, DS.Spacing.md)
                        .padding(.vertical, DS.Spacing.sm)
                    }
                }
            }
            .preferredColorScheme(.dark)
            .navigationTitle(studioTitle)
            .navigationBarTitleDisplayMode(.inline)
            .hapticImpact(trigger: isRecording)
            .hapticSelection(trigger: currentLineIndex)
            .toolbar {
                if !isRecording {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            showConvosRoleplay = true
                        } label: {
                            Label("Convos", systemImage: "bubble.left.and.bubble.right.fill")
                                .font(DS.Typography.subheadline.weight(.medium))
                        }
                    }
                }
                if !isRecording && (activeDrill != nil || shadowUpgradeText != nil) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Freeform") {
                            withAnimation(DS.Motion.snappy) {
                                shadowUpgradeText = nil
                                activeDrill = nil
                                currentLineIndex = 0
                                liveMetrics = .initial
                            }
                        }
                        .font(DS.Typography.subheadline.weight(.medium))
                    }
                }
            }
            .alert(
                "Microphone & Speech Access",
                isPresented: Binding(
                    get: { permissionErrorMessage != nil },
                    set: { if !$0 { permissionErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {
                    permissionErrorMessage = nil
                }
            } message: {
                Text(permissionErrorMessage ?? "")
            }
            .fullScreenCover(item: $completedScorecard) { payload in
                ScorecardView(
                    result: payload.result,
                    drillTitle: payload.drillTitle,
                    aiFeedbackSummary: payload.aiFeedbackSummary,
                    modelRevisionText: payload.modelRevisionText,
                    coachBackendUsed: payload.backendUsed,
                    onRedo: {
                        completedScorecard = nil
                        liveMetrics = .initial
                        currentLineIndex = 0
                    },
                    onPracticeUpgrade: { upgradeText in
                        completedScorecard = nil
                        shadowUpgradeText = upgradeText
                        currentLineIndex = 0
                        liveMetrics = .initial
                    },
                    onDone: {
                        completedScorecard = nil
                        liveMetrics = .initial
                    }
                )
            }
            .fullScreenCover(isPresented: $showConvosRoleplay) {
                ConvosRoleplayView(activeDrill: activeDrill) {
                    activeDrill = nil
                }
            }
            .task {
                await coachRouter.prewarm(preferred: currentProfile?.preferredCoachBackend ?? .appleIntelligence)
                if activeDrill?.drillType == .convoRoleplay {
                    showConvosRoleplay = true
                }
            }
            .onChange(of: activeDrill?.id) { _, _ in
                currentLineIndex = 0
                if !isRecording {
                    liveMetrics = .initial
                }
                if activeDrill?.drillType == .convoRoleplay {
                    showConvosRoleplay = true
                }
                Task {
                    await coachRouter.prewarm(preferred: currentProfile?.preferredCoachBackend ?? .appleIntelligence)
                }
            }
            .onDisappear {
                gazeMonitor.stop()
                if isRecording {
                    Task {
                        metricsTask?.cancel()
                        metricsTask = nil
                        _ = await audioPipeline.stopSession()
                        isRecording = false
                    }
                }
            }
        }
    }

    // MARK: - Top HUD Bar

    private var topHUDBar: some View {
        VStack(spacing: DS.Spacing.sm) {
            HStack(spacing: DS.Spacing.sm) {
                wpmPill
                pauseFillerPill
                Spacer(minLength: 0)
                timerPill
            }

            HStack {
                gazeTogglePill
                Spacer()
                if let drill = activeDrill, shadowUpgradeText == nil {
                    Label(drill.drillType.displayName, systemImage: drill.drillType.systemImage)
                        .font(DS.Typography.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .glassCapsule()
                } else if shadowUpgradeText != nil {
                    Label("Shadowing Mode", systemImage: "sparkles")
                        .font(DS.Typography.caption.weight(.semibold))
                        .foregroundStyle(DS.Colors.cobalt)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .glassCapsule()
                }
            }
        }
    }

    private var wpmPill: some View {
        let wpmValue = Int(liveMetrics.rollingWPM.rounded())
        let state = liveMetrics.paceState

        let (tint, label): (Color, String) = {
            switch state {
            case .optimal:
                return (DS.Colors.optimalGreen, "Optimal")
            case .fast, .spike:
                return (DS.Colors.warningAmber, "Slow down")
            case .slow:
                return (DS.Colors.cobalt, "Steady")
            case .calibrating:
                return (DS.Colors.accent, "Calibrating")
            case .silent:
                return (.secondary, "Paused")
            }
        }()

        return HStack(spacing: 5) {
            if state == .fast || state == .spike {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
            } else {
                Circle()
                    .fill(tint)
                    .frame(width: 7, height: 7)
            }

            Text(isRecording && wpmValue > 0 ? "\(wpmValue) WPM" : "-- WPM")
                .font(DS.Typography.hudMetric)
                .foregroundStyle(.white)
                .singleLinePill()

            Text(label)
                .font(DS.Typography.caption.weight(.semibold))
                .foregroundStyle(tint)
                .singleLinePill()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .glassCapsule()
    }

    private var pauseFillerPill: some View {
        let isSilent = liveMetrics.paceState == .silent
        return HStack(spacing: 8) {
            Circle()
                .fill(isSilent && isRecording ? DS.Colors.optimalGreen : Color.white.opacity(0.25))
                .frame(width: 8, height: 8)
                .scaleEffect(isSilent && isRecording ? 1.25 : 1.0)
                .animation(DS.Motion.snappy, value: isSilent)

            Text("\(liveMetrics.fillerCount) fillers")
                .font(DS.Typography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(liveMetrics.fillerCount > 0 ? DS.Colors.warningAmber : .white.opacity(0.85))
                .singleLinePill()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .glassCapsule()
    }

    private var timerPill: some View {
        let elapsed = formattedClock(liveMetrics.elapsedSeconds)
        let target = formattedClock(TimeInterval(targetDurationSeconds))
        return Text("\(elapsed) / \(target)")
            .font(DS.Typography.hudTimer)
            .foregroundStyle(.white.opacity(0.92))
            .singleLinePill()
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .glassCapsule()
    }

    private var gazeTogglePill: some View {
        let tint: Color = {
            switch gazeMonitor.status {
            case .aligned:
                return DS.Colors.optimalGreen
            case .drifting:
                return DS.Colors.warningAmber
            case .searching:
                return DS.Colors.cobalt
            case .permissionDenied, .unavailable:
                return DS.Colors.alertRed
            case .off:
                return .secondary
            }
        }()

        return Button {
            Task {
                await gazeMonitor.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: gazeMonitor.isEnabled ? "eye.fill" : "eye.slash")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(gazeMonitor.isEnabled ? tint : .white.opacity(0.75))

                if gazeMonitor.isEnabled {
                    Circle()
                        .fill(tint)
                        .frame(width: 7, height: 7)
                }

                Text(gazeMonitor.statusLabel)
                    .font(DS.Typography.caption.weight(.medium))
                    .foregroundStyle(gazeMonitor.isEnabled ? .white : .white.opacity(0.75))
                    .singleLinePill()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: DS.Metrics.minTouchTarget)
            .glassCapsule(interactive: true)
        }
        .buttonStyle(TactilePressButtonStyle())
    }

    // MARK: - Prompt & Spotlight Band

    private var promptSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            if activeDrill == nil && shadowUpgradeText == nil {
                freeformDurationPicker
            } else if let drill = activeDrill, shadowUpgradeText == nil {
                Text(drill.cueText)
                    .font(DS.Typography.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
            } else if shadowUpgradeText != nil {
                Text("Read your upgraded version aloud, keeping pauses clean and endings grounded.")
                    .font(DS.Typography.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
            }

            if isSpotlightMode && promptLines.count > 1 {
                spotlightBandCard
            } else {
                standardPromptCard
            }
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface()
    }

    private var freeformDurationPicker: some View {
        HStack(spacing: DS.Spacing.sm) {
            Text("Target:")
                .font(DS.Typography.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))

            ForEach([60, 120, 180], id: \.self) { seconds in
                let isSelected = freeformDurationSeconds == seconds
                Button {
                    freeformDurationSeconds = seconds
                } label: {
                    Text(seconds == 60 ? "60s" : "\(seconds / 60)m")
                        .font(DS.Typography.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : .white.opacity(0.75))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .frame(minHeight: 36)
                        .background(
                            isSelected ? DS.Colors.accent.opacity(0.85) : Color.white.opacity(0.08),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .disabled(isRecording)
            }
        }
    }

    private var standardPromptCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            formattedPromptText(activePromptText)
                .font(.title3.weight(.medium))
                .lineSpacing(6)
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var spotlightBandCard: some View {
        let safeIndex = min(max(0, currentLineIndex), max(0, promptLines.count - 1))

        return VStack(spacing: DS.Spacing.md) {
            HStack {
                Text("Line \(safeIndex + 1) of \(promptLines.count)")
                    .font(DS.Typography.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
                HStack(spacing: DS.Spacing.xs) {
                    Button {
                        withAnimation(DS.Motion.snappy) {
                            currentLineIndex = max(0, safeIndex - 1)
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
                            .glassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                    .disabled(safeIndex == 0)
                    .opacity(safeIndex == 0 ? 0.4 : 1)

                    Button {
                        withAnimation(DS.Motion.snappy) {
                            currentLineIndex = min(promptLines.count - 1, safeIndex + 1)
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
                            .glassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                    .disabled(safeIndex >= promptLines.count - 1)
                    .opacity(safeIndex >= promptLines.count - 1 ? 0.4 : 1)
                }
            }

            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                if safeIndex > 0 {
                    Text(promptLines[safeIndex - 1])
                        .font(DS.Typography.subheadline)
                        .foregroundStyle(.white.opacity(0.35))
                        .lineLimit(2)
                }

                HStack(spacing: DS.Spacing.sm) {
                    Image(systemName: "arrowtriangle.right.fill")
                        .font(.caption)
                        .foregroundStyle(DS.Colors.cobalt)

                    formattedPromptText(promptLines[safeIndex])
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: "arrowtriangle.left.fill")
                        .font(.caption)
                        .foregroundStyle(DS.Colors.cobalt)
                }
                .padding(.vertical, DS.Spacing.md)
                .padding(.horizontal, DS.Spacing.md)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(DS.Colors.accentGradient.opacity(0.24))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(DS.Colors.cobalt.opacity(0.50), lineWidth: 1)
                        )
                )

                if safeIndex + 1 < promptLines.count {
                    Text(promptLines[safeIndex + 1])
                        .font(DS.Typography.subheadline)
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(2)
                }
            }
        }
    }

    private func formattedPromptText(_ raw: String) -> Text {
        let tokens = raw.components(separatedBy: " ")
        var combined = Text("")
        for (index, token) in tokens.enumerated() {
            let prefix = index == 0 ? "" : " "
            if token == "[PAUSE]" {
                combined = combined + Text("\(prefix)⏸ PAUSE")
                    .font(DS.Typography.caption.weight(.bold))
                    .foregroundColor(DS.Colors.cobalt)
            } else if token.contains("↘") {
                combined = combined + Text("\(prefix)\(token)")
                    .foregroundColor(DS.Colors.optimalGreen)
            } else {
                combined = combined + Text("\(prefix)\(token)")
            }
        }
        return combined
    }

    private var interruptionBanner: some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(DS.Colors.warningAmber)
            Text("Audio session interrupted—waiting for microphone recovery.")
                .font(DS.Typography.caption.weight(.medium))
                .foregroundStyle(.white)
            Spacer()
        }
        .padding(DS.Spacing.sm)
        .glassSurface(cornerRadius: DS.Metrics.pillCornerRadius)
    }

    private var liveTranscriptStrip: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text("LIVE TRANSCRIPT")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white.opacity(0.55))
            Text(liveMetrics.liveTranscript)
                .font(DS.Typography.subheadline)
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DS.Spacing.md)
        .glassSurface(cornerRadius: DS.Metrics.pillCornerRadius)
    }

    // MARK: - Controls

    private var controlsSection: some View {
        VStack(spacing: DS.Spacing.md) {
            Button {
                Task {
                    if isRecording {
                        await stopRecordingAndScore()
                    } else {
                        await startRecording()
                    }
                }
            } label: {
                HStack(spacing: DS.Spacing.sm) {
                    if isStopping {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                            .font(.title3.weight(.bold))
                    }
                    Text(isStopping ? "Scoring..." : (isRecording ? "Stop & Score" : "Start Practice"))
                        .font(DS.Typography.headline)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 60)
                .primaryCapsuleFill(
                    isRecording ? DS.Colors.alertGradient : DS.Colors.accentGradient,
                    glow: isRecording ? DS.Colors.alertRed : DS.Colors.accent
                )
            }
            .buttonStyle(TactilePressButtonStyle())
            .disabled(isStopping)

            if !isRecording && (activeDrill != nil || shadowUpgradeText != nil) {
                Button {
                    withAnimation(DS.Motion.snappy) {
                        shadowUpgradeText = nil
                        activeDrill = nil
                        currentLineIndex = 0
                        liveMetrics = .initial
                    }
                } label: {
                    Text(shadowUpgradeText != nil ? "Exit Shadowing Mode" : "Clear Selected Drill")
                        .font(DS.Typography.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(minHeight: DS.Metrics.minTouchTarget)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, DS.Spacing.lg)
    }

    // MARK: - Recording Lifecycle

    private func startRecording() async {
        let permissions = await AudioPipelineActor.requestPermissions()
        guard permissions.isFullyAuthorized else {
            permissionErrorMessage = "SpeechCoach needs Microphone and Speech Recognition permissions in Settings to analyze your voice."
            return
        }

        let config = AudioSessionConfiguration(
            sessionID: UUID(),
            activeMetrics: activeMetricsForSession,
            customFillerWords: currentProfile?.customFillerWords ?? [],
            recordAudio: true
        )

        do {
            let stream = try await audioPipeline.startSession(configuration: config)
            liveMetrics = .initial
            isRecording = true

            metricsTask?.cancel()
            metricsTask = Task { @MainActor in
                for await snapshot in stream {
                    self.liveMetrics = snapshot
                }
            }
        } catch {
            permissionErrorMessage = error.localizedDescription
        }
    }

    private func stopRecordingAndScore() async {
        guard isRecording, !isStopping else { return }
        isStopping = true
        defer { isStopping = false }

        metricsTask?.cancel()
        metricsTask = nil

        let baseResult = await audioPipeline.stopSession()
        isRecording = false

        let preferredBackend = currentProfile?.preferredCoachBackend ?? .appleIntelligence
        let auditRequest = RhetoricAuditRequest(
            drillTitle: studioTitle,
            drillCue: activeDrill?.cueText ?? "Speak steadily at 135–150 WPM with calm pauses.",
            coachTone: currentProfile?.coachTone ?? .balanced,
            goalTrack: currentProfile?.selectedTrack ?? .confidence,
            analysis: baseResult
        )
        let audit = await coachRouter.auditSession(auditRequest, preferred: preferredBackend)

        let result: SessionAnalysisResult
        if activeMetricsForSession.contains(.sentimentTone) {
            result = SpeechScoringEngine.evaluate(
                sessionID: baseResult.sessionID,
                audioFilename: baseResult.audioFilename,
                durationSeconds: baseResult.durationSeconds,
                activeSpeakingSeconds: baseResult.activeSpeakingSeconds,
                timedWords: baseResult.timedWords,
                pauseEvents: baseResult.pauseEvents,
                pitchSummary: baseResult.pitchSummary,
                fillerMatches: baseResult.fillerMatches,
                wordChoiceMatches: baseResult.wordChoiceMatches,
                inclusiveMatches: baseResult.inclusiveMatches,
                peakRollingWPM: baseResult.peakRollingWPM,
                activeMetrics: activeMetricsForSession,
                talkTimeRatio: baseResult.talkTimeRatio,
                toneAlignmentScore: audit.toneAlignmentScore
            )
        } else {
            result = baseResult
        }

        let session = PracticeSession(
            from: result,
            lessonID: shadowUpgradeText == nil ? activeDrill?.lessonID : nil,
            isBaseline: false,
            coachBackendUsed: audit.backendUsed,
            aiFeedbackSummary: audit.rhetoricFeedback,
            modelRevisionText: audit.modelRevision
        )
        session.topPriorityFix = audit.topPriorityFix.isEmpty ? result.topPriorityFix : audit.topPriorityFix
        modelContext.insert(session)

        let matchingNode = shadowUpgradeText == nil
            ? allNodes.first(where: { $0.id == activeDrill?.lessonID })
            : nil

        CurriculumSeeder.recordCompletedSession(
            session,
            lesson: matchingNode,
            profile: currentProfile,
            allNodes: allNodes,
            context: modelContext
        )

        completedScorecard = CompletedScorecardPayload(
            result: result,
            drillTitle: studioTitle,
            aiFeedbackSummary: audit.rhetoricFeedback,
            modelRevisionText: audit.modelRevision,
            backendUsed: audit.backendUsed
        )
    }

    // MARK: - Helpers

    private func formattedClock(_ seconds: TimeInterval) -> String {
        let clamped = max(0, Int(seconds.rounded()))
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    private static func splitIntoReadingLines(_ text: String) -> [String] {
        let raw = text
            .replacingOccurrences(of: ". ", with: ".\n")
            .replacingOccurrences(of: "? ", with: "?\n")
            .replacingOccurrences(of: "! ", with: "!\n")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return raw.isEmpty ? [text] : raw
    }

    private static func buildLocalCoachingFeedback(from result: SessionAnalysisResult) -> (summary: String, revision: String) {
        let summary: String
        if let fix = result.topPriorityFix, !fix.isEmpty {
            summary = "Delivered \(Int(result.wpm.rounded())) WPM with \(result.fillerCount) fillers and \(result.powerPauseCount) power pauses. Focus next on: \(fix)"
        } else {
            summary = "Strong delivery at \(Int(result.wpm.rounded())) WPM with \(result.powerPauseCount) deliberate pauses and clean articulation."
        }

        let cleanedWords = result.timedWords
            .filter { !$0.flags.contains(.filler) && !$0.flags.contains(.hedging) }
            .map(\.text)

        let revision: String
        if cleanedWords.isEmpty {
            revision = "State your main point in one crisp sentence, pause for half a second, and land your conclusion with downward authority."
        } else {
            revision = cleanedWords.joined(separator: " ")
        }

        return (summary, revision)
    }
}
