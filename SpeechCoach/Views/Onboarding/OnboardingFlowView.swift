import SwiftData
import SwiftUI

// MARK: - Baseline Recorder ViewModel

@MainActor
@Observable
final class BaselineRecorderModel {
    enum Phase: Equatable {
        case ready
        case recording
        case processing
        case completed
    }

    var phase: Phase = .ready
    var metrics: LiveAudioMetrics = .initial
    var result: SessionAnalysisResult?
    var errorMessage: String?

    let targetDuration: TimeInterval = 60

    private let pipeline = AudioPipelineActor()
    private var streamTask: Task<Void, Never>?

    var remainingSeconds: Int {
        max(0, Int(ceil(targetDuration - metrics.elapsedSeconds)))
    }

    var progress: Double {
        min(1, max(0, metrics.elapsedSeconds / targetDuration))
    }

    func startRecording(customFillerWords: [String]) async {
        guard phase == .ready else { return }
        errorMessage = nil

        let permissions = await AudioPipelineActor.requestPermissions()
        guard permissions.isFullyAuthorized else {
            errorMessage = "Microphone and Speech Recognition permissions are needed to record your 60-second baseline. You can enable them in Settings or skip for now."
            return
        }

        do {
            let config = AudioSessionConfiguration(
                activeMetrics: SpeechScoringEngine.coreAcousticMetrics,
                customFillerWords: customFillerWords,
                recordAudio: true
            )
            let stream = try await pipeline.startSession(configuration: config)
            phase = .recording

            streamTask?.cancel()
            streamTask = Task { [weak self] in
                guard let self else { return }
                for await update in stream {
                    if Task.isCancelled { break }
                    self.metrics = update
                    if update.elapsedSeconds >= self.targetDuration, self.phase == .recording {
                        await self.stopRecording()
                        break
                    }
                }
            }
        } catch {
            phase = .ready
            errorMessage = error.localizedDescription
        }
    }

    func stopRecording() async {
        guard phase == .recording else { return }
        phase = .processing
        streamTask?.cancel()
        streamTask = nil

        let analysis = await pipeline.stopSession()
        result = analysis
        phase = .completed
    }

    func cancelIfNeeded() {
        streamTask?.cancel()
        streamTask = nil
        if phase == .recording {
            Task {
                _ = await pipeline.stopSession()
            }
        }
    }
}

// MARK: - Onboarding Flow View

struct OnboardingFlowView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var profile: UserProfile
    let onComplete: () -> Void

    @State private var currentStep = 0
    @State private var reminderDate: Date = {
        var comps = DateComponents()
        comps.hour = 8
        comps.minute = 30
        return Calendar.current.date(from: comps) ?? Date()
    }()
    @State private var recorder = BaselineRecorderModel()
    @State private var savedBaseline = false

    private let totalSteps = 5

    var body: some View {
        NavigationStack {
            VStack(spacing: DS.Spacing.md) {
                stepProgressHeader
                    .padding(.horizontal, DS.Spacing.md)
                    .padding(.top, DS.Spacing.sm)

                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                        stepContent
                    }
                    .padding(DS.Spacing.md)
                }
                .scrollIndicators(.hidden)

                footerControls
                    .padding(.horizontal, DS.Spacing.md)
                    .padding(.bottom, DS.Spacing.md)
            }
            .background(AtmosphericBackground())
            .preferredColorScheme(.dark)
            .navigationBarTitleDisplayMode(.inline)
            .hapticSelection(trigger: profile.context)
            .hapticSelection(trigger: profile.selectedTrack)
            .hapticSelection(trigger: profile.coachTone)
            .hapticImpact(trigger: recorder.phase == .recording)
            .hapticSuccess(trigger: recorder.phase == .completed)
            .onAppear {
                var comps = DateComponents()
                comps.hour = profile.preferredReminderHour
                comps.minute = profile.preferredReminderMinute
                if let date = Calendar.current.date(from: comps) {
                    reminderDate = date
                }
            }
            .onDisappear {
                recorder.cancelIfNeeded()
            }
        }
    }

    // MARK: - Header

    private var stepProgressHeader: some View {
        HStack(spacing: DS.Spacing.md) {
            if currentStep > 0 && recorder.phase == .ready {
                Button {
                    withAnimation(DS.Motion.snappy) {
                        currentStep = max(0, currentStep - 1)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.headline)
                        .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
                        .glassCapsule(interactive: true)
                }
                .accessibilityLabel("Previous step")
            } else {
                Color.clear
                    .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
            }

            HStack(spacing: DS.Spacing.xs) {
                ForEach(0..<totalSteps, id: \.self) { index in
                    Capsule()
                        .fill(index <= currentStep ? AnyShapeStyle(DS.Colors.accentGradient) : AnyShapeStyle(DS.Colors.subtleBorder))
                        .frame(height: 6)
                        .shadow(color: index <= currentStep ? DS.Colors.accent.opacity(0.45) : .clear, radius: 4, y: 1)
                        .animation(DS.Motion.snappy, value: currentStep)
                }
            }

            Text("\(currentStep + 1)/\(totalSteps)")
                .font(DS.Typography.hudTimer)
                .foregroundStyle(.secondary)
                .singleLinePill()
                .frame(minWidth: DS.Metrics.minTouchTarget, alignment: .trailing)
        }
    }

    // MARK: - Step Switcher

    @ViewBuilder
    private var stepContent: some View {
        switch currentStep {
        case 0:
            contextStep
        case 1:
            goalTrackStep
        case 2:
            calibrationStep
        case 3:
            scheduleAnchorStep
        default:
            baselineStep
        }
    }

    // MARK: Step 1 — Context

    private var contextStep: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Where do you want your voice to land?")
                .font(DS.Typography.largeTitle)
            Text("SpeechCoach adapts prompts and coaching examples to your daily environment.")
                .font(DS.Typography.body)
                .foregroundStyle(.secondary)

            GlassContainer(spacing: DS.Spacing.sm) {
                VStack(spacing: DS.Spacing.sm) {
                    ForEach(PracticeContext.allCases) { item in
                        Button {
                            withAnimation(DS.Motion.snappy) {
                                profile.context = item
                            }
                        } label: {
                            HStack(spacing: DS.Spacing.md) {
                                Image(systemName: item.systemImage)
                                    .font(.title2)
                                    .foregroundStyle(profile.context == item ? DS.Colors.accent : .secondary)
                                    .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
                                    .glassCapsule()

                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(item.displayName)
                                        .font(DS.Typography.headline)
                                        .foregroundStyle(.primary)
                                    Text(item.subtitle)
                                        .font(DS.Typography.subheadline)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.leading)
                                }

                                Spacer()

                                if profile.context == item {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(DS.Colors.accent)
                                }
                            }
                            .padding(DS.Spacing.md)
                            .frame(minHeight: DS.Metrics.minTouchTarget)
                            .glassSurface(interactive: true, tint: profile.context == item ? DS.Colors.accent : nil)
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.Metrics.cardCornerRadius, style: .continuous)
                                    .strokeBorder(
                                        profile.context == item ? AnyShapeStyle(DS.Colors.accentGradient) : AnyShapeStyle(Color.clear),
                                        lineWidth: 1.75
                                    )
                            )
                        }
                        .buttonStyle(TactilePressButtonStyle())
                    }
                }
            }
        }
    }

    // MARK: Step 2 — Goal Track

    private var goalTrackStep: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Choose your primary track")
                .font(DS.Typography.largeTitle)
            Text("All 16 progressive nodes stay available; your track shapes scoring focus and your Boss Node.")
                .font(DS.Typography.body)
                .foregroundStyle(.secondary)

            GlassContainer(spacing: DS.Spacing.sm) {
                VStack(spacing: DS.Spacing.sm) {
                    ForEach(GoalTrack.allCases) { track in
                        Button {
                            withAnimation(DS.Motion.snappy) {
                                profile.selectedTrack = track
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                HStack {
                                    Image(systemName: track.systemImage)
                                        .foregroundStyle(DS.Colors.accent)
                                    Text(track.displayName)
                                        .font(DS.Typography.headline)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if profile.selectedTrack == track {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(DS.Colors.accent)
                                    }
                                }

                                Text(track.focusSummary)
                                    .font(DS.Typography.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(DS.Spacing.md)
                            .frame(minHeight: DS.Metrics.minTouchTarget, alignment: .leading)
                            .glassSurface(interactive: true, tint: profile.selectedTrack == track ? DS.Colors.accent : nil)
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.Metrics.cardCornerRadius, style: .continuous)
                                    .strokeBorder(
                                        profile.selectedTrack == track ? AnyShapeStyle(DS.Colors.accentGradient) : AnyShapeStyle(Color.clear),
                                        lineWidth: 1.75
                                    )
                            )
                        }
                        .buttonStyle(TactilePressButtonStyle())
                    }
                }
            }
        }
    }

    // MARK: Step 3 — Confidence & Coach Tone

    private var calibrationStep: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            Text("Calibrate your AI Coach")
                .font(DS.Typography.largeTitle)

            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack {
                    Text("Starting Confidence")
                        .font(DS.Typography.headline)
                    Spacer()
                    Text(confidenceLabel(profile.baselineConfidence))
                        .font(DS.Typography.subheadline.weight(.semibold))
                        .foregroundStyle(DS.Colors.accent)
                }

                Slider(
                    value: Binding(
                        get: { Double(profile.baselineConfidence) },
                        set: { profile.baselineConfidence = Int($0.rounded()) }
                    ),
                    in: 1...5,
                    step: 1
                )
                .tint(DS.Colors.accent)

                HStack {
                    Text("Shrinking Violet")
                    Spacer()
                    Text("Regular Chatterbox")
                }
                .font(DS.Typography.caption)
                .foregroundStyle(.secondary)
            }
            .padding(DS.Spacing.md)
            .glassSurface()

            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Coach Tone")
                    .font(DS.Typography.headline)

                ForEach(CoachTone.allCases) { tone in
                    Button {
                        withAnimation(DS.Motion.snappy) {
                            profile.coachTone = tone
                        }
                    } label: {
                        HStack(spacing: DS.Spacing.md) {
                            Image(systemName: tone.systemImage)
                                .foregroundStyle(profile.coachTone == tone ? DS.Colors.accent : .secondary)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tone.displayName)
                                    .font(DS.Typography.headline)
                                    .foregroundStyle(.primary)
                                Text(tone.description)
                                    .font(DS.Typography.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            if profile.coachTone == tone {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(DS.Colors.accent)
                            }
                        }
                        .padding(DS.Spacing.md)
                        .frame(minHeight: DS.Metrics.minTouchTarget)
                        .glassSurface(interactive: true, tint: profile.coachTone == tone ? DS.Colors.accent : nil)
                        .overlay(
                            RoundedRectangle(cornerRadius: DS.Metrics.cardCornerRadius, style: .continuous)
                                .strokeBorder(
                                    profile.coachTone == tone ? AnyShapeStyle(DS.Colors.accentGradient) : AnyShapeStyle(Color.clear),
                                    lineWidth: 1.75
                                )
                        )
                    }
                    .buttonStyle(TactilePressButtonStyle())
                }
            }
        }
    }

    // MARK: Step 4 — Schedule Anchor

    private var scheduleAnchorStep: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            Text("Anchor your 2-minute habit")
                .font(DS.Typography.largeTitle)
            Text("Pick a daily free window so practice fits naturally between classes or meetings.")
                .font(DS.Typography.body)
                .foregroundStyle(.secondary)

            VStack(spacing: DS.Spacing.md) {
                DatePicker(
                    "Daily 2-Minute Window",
                    selection: $reminderDate,
                    displayedComponents: .hourAndMinute
                )
                .datePickerStyle(.wheel)
                .labelsHidden()
                .onChange(of: reminderDate) { _, newValue in
                    let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                    profile.preferredReminderHour = comps.hour ?? 8
                    profile.preferredReminderMinute = comps.minute ?? 30
                }
            }
            .frame(maxWidth: .infinity)
            .padding(DS.Spacing.md)
            .glassSurface()

            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Label("Your Day 1 Plan", systemImage: "calendar.badge.clock")
                    .font(DS.Typography.headline)
                    .foregroundStyle(DS.Colors.accent)
                Text("Every day at \(formattedReminderTime), spend 2 minutes on \(profile.selectedTrack.displayName) with a \(profile.coachTone.displayName.lowercased()) coach.")
                    .font(DS.Typography.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Spacing.md)
            .glassSurface()
        }
    }

    // MARK: Step 5 — 60s Day 1 Baseline

    private var baselineStep: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("60-Second Day 1 Baseline")
                .font(DS.Typography.largeTitle)
            Text("Speak naturally for up to 60 seconds so we can benchmark your starting pace, fillers, and vocal range for Day 1 vs. Today comparisons.")
                .font(DS.Typography.subheadline)
                .foregroundStyle(.secondary)

            if recorder.phase == .completed, let result = recorder.result {
                baselineCompletedCard(result: result)
            } else {
                baselineStudioCard
            }

            if let errorMessage = recorder.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.warningAmber)
                    .padding(DS.Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassSurface()
            }
        }
    }

    private var baselineStudioCard: some View {
        VStack(spacing: DS.Spacing.lg) {
            HStack {
                pacePill
                Spacer()
                Text(String(format: "0:%02d", recorder.remainingSeconds))
                    .font(DS.Typography.hudTimer)
                    .foregroundStyle(.white)
                    .singleLinePill()
                    .padding(.horizontal, DS.Spacing.md)
                    .padding(.vertical, DS.Spacing.xs)
                    .glassCapsule()
            }

            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("BASELINE PROMPT")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(DS.Colors.cobalt)
                Text("Tell us about something you are working on or excited to learn this month, and why it matters to you.")
                    .font(DS.Typography.headline)
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [DS.Colors.accent.opacity(recorder.phase == .recording ? 0.30 : 0.14), Color.clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 68
                        )
                    )
                    .frame(width: 132, height: 132)

                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 6)
                    .frame(width: 96, height: 96)

                Circle()
                    .trim(from: 0, to: recorder.progress)
                    .stroke(DS.Colors.accentGradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 96, height: 96)
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.15), value: recorder.progress)

                Circle()
                    .fill(DS.Colors.accent.opacity(0.28 + Double(recorder.metrics.normalizedLevel) * 0.45))
                    .frame(width: 70 + CGFloat(recorder.metrics.normalizedLevel) * 14, height: 70 + CGFloat(recorder.metrics.normalizedLevel) * 14)
                    .animation(.easeOut(duration: 0.1), value: recorder.metrics.normalizedLevel)

                Image(systemName: recorder.phase == .recording ? "stop.fill" : "mic.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
            }
            .padding(.vertical, DS.Spacing.xs)

            if recorder.phase == .processing {
                ProgressView("Analyzing your Day 1 baseline...")
                    .tint(.white)
                    .foregroundStyle(.white)
            } else {
                Button {
                    Task {
                        if recorder.phase == .recording {
                            await recorder.stopRecording()
                            persistBaselineIfNeeded()
                        } else {
                            await recorder.startRecording(customFillerWords: profile.customFillerWords)
                        }
                    }
                } label: {
                    Text(recorder.phase == .recording ? "Finish Baseline Now" : "Start 60s Baseline")
                        .font(DS.Typography.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .primaryCapsuleFill(
                            recorder.phase == .recording ? DS.Colors.alertGradient : DS.Colors.accentGradient,
                            glow: recorder.phase == .recording ? DS.Colors.alertRed : DS.Colors.accent
                        )
                }
                .buttonStyle(TactilePressButtonStyle())
            }
        }
        .padding(DS.Spacing.lg)
        .background(DS.Colors.studioSurface, in: RoundedRectangle(cornerRadius: DS.Metrics.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Metrics.cardCornerRadius, style: .continuous)
                .strokeBorder(DS.Colors.specularBorder, lineWidth: 1)
        )
        .onChange(of: recorder.phase) { _, newPhase in
            if newPhase == .completed {
                persistBaselineIfNeeded()
            }
        }
    }

    private func baselineCompletedCard(result: SessionAnalysisResult) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack {
                Label("Day 1 Diagnostic Saved", systemImage: "checkmark.seal.fill")
                    .font(DS.Typography.headline)
                    .foregroundStyle(DS.Colors.optimalGreen)
                Spacer()
                Text("\(result.compositeScore)")
                    .font(DS.Typography.heroScore)
                    .foregroundStyle(DS.Colors.accent)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: DS.Spacing.sm) {
                metricStat("Pace", "\(Int(result.wpm.rounded())) WPM")
                metricStat("Fillers", "\(result.fillerCount) total")
                metricStat("Pitch Spread", String(format: "%.1f st", result.intonationSemitones))
                metricStat("Hedging", "\(result.hedgingCount) found")
            }

            if let fix = result.topPriorityFix {
                Text("Starting Focus: \(fix)")
                    .font(DS.Typography.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(DS.Spacing.lg)
        .glassSurface()
    }

    private func metricStat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(DS.Typography.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(DS.Typography.hudMetric)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.sm)
        .glassSurface(cornerRadius: DS.Metrics.pillCornerRadius)
    }

    private var pacePill: some View {
        let wpm = Int(recorder.metrics.rollingWPM.rounded())
        let color: Color = {
            switch recorder.metrics.paceState {
            case .optimal: return DS.Colors.optimalGreen
            case .fast, .spike: return DS.Colors.warningAmber
            default: return Color.white.opacity(0.6)
            }
        }()

        return HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(recorder.metrics.isCalibrating ? "Calibrating..." : "\(wpm) WPM")
                .font(DS.Typography.hudTimer)
                .foregroundStyle(.white)
                .singleLinePill()
        }
        .padding(.horizontal, DS.Spacing.sm)
        .padding(.vertical, 6)
        .glassCapsule()
    }

    // MARK: - Footer

    private var footerControls: some View {
        VStack(spacing: DS.Spacing.sm) {
            if currentStep < totalSteps - 1 {
                Button {
                    withAnimation(DS.Motion.snappy) {
                        currentStep += 1
                    }
                } label: {
                    Text("Continue")
                        .font(DS.Typography.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .primaryCapsuleFill()
                }
                .buttonStyle(TactilePressButtonStyle())
            } else if recorder.phase == .completed {
                Button {
                    profile.hasCompletedOnboarding = true
                    try? modelContext.save()
                    onComplete()
                } label: {
                    Text("Enter My Skill Path")
                        .font(DS.Typography.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .primaryCapsuleFill(DS.Colors.optimalGradient, glow: DS.Colors.optimalGreen)
                }
                .buttonStyle(TactilePressButtonStyle())
            } else if recorder.phase == .ready {
                Button {
                    profile.hasCompletedOnboarding = true
                    try? modelContext.save()
                    onComplete()
                } label: {
                    Text("Skip Baseline for Now")
                        .font(DS.Typography.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: DS.Metrics.minTouchTarget)
                        .glassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Helpers

    private func persistBaselineIfNeeded() {
        guard !savedBaseline, let result = recorder.result else { return }
        savedBaseline = true
        let session = PracticeSession(
            from: result,
            lessonID: nil,
            isBaseline: true,
            coachBackendUsed: .localOnly
        )
        modelContext.insert(session)
        profile.baselineSessionID = session.id
        profile.totalXP += 50
        profile.currentStreak = max(1, profile.currentStreak)
        profile.lastPracticeDate = Date()
        try? modelContext.save()
    }

    private func confidenceLabel(_ level: Int) -> String {
        switch level {
        case 1: return "Shrinking Violet (1/5)"
        case 2: return "Warming Up (2/5)"
        case 3: return "Steady Speaker (3/5)"
        case 4: return "Confident Voice (4/5)"
        default: return "Regular Chatterbox (5/5)"
        }
    }

    private var formattedReminderTime: String {
        var comps = DateComponents()
        comps.hour = profile.preferredReminderHour
        comps.minute = profile.preferredReminderMinute
        let date = Calendar.current.date(from: comps) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }
}
