import AVFoundation
import SwiftData
import SwiftUI

/// The 4 Convos roleplay personas defined in `CURRICULUM.md`.
enum ConvoPersona: String, CaseIterable, Identifiable, Sendable {
    case hiringManager
    case skepticalStakeholder
    case audienceQA
    case networkingPeer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hiringManager: return "Hiring Manager"
        case .skepticalStakeholder: return "Skeptical Stakeholder"
        case .audienceQA: return "Audience Q&A"
        case .networkingPeer: return "Networking Peer"
        }
    }

    var subtitle: String {
        switch self {
        case .hiringManager: return "Interview Prep"
        case .skepticalStakeholder: return "Executive Presence"
        case .audienceQA: return "Public Speaking"
        case .networkingPeer: return "Everyday Confidence"
        }
    }

    var systemImage: String {
        switch self {
        case .hiringManager: return "person.badge.clock.fill"
        case .skepticalStakeholder: return "briefcase.fill"
        case .audienceQA: return "person.3.fill"
        case .networkingPeer: return "bubble.left.and.bubble.right.fill"
        }
    }

    var targetTalkTimeLabel: String {
        switch self {
        case .hiringManager: return "65%–75% speaker share"
        case .skepticalStakeholder, .audienceQA, .networkingPeer: return "45%–55% balanced share"
        }
    }

    var openingLine: String {
        switch self {
        case .hiringManager:
            return "Tell me about a high-stakes project where things didn't go as planned. What did you own, and what changed?"
        case .skepticalStakeholder:
            return "I've reviewed your proposal, but the timeline feels tight for Q2. Why should we commit budget now?"
        case .audienceQA:
            return "Thanks for the talk. If our leadership team acts on just one idea tomorrow, what is it and why?"
        case .networkingPeer:
            return "Great to meet you! What are you building right now, and what part of it excites you most?"
        }
    }

    var systemPrompt: String {
        switch self {
        case .hiringManager:
            return "You are a sharp, fair hiring manager running a behavioral interview. Ask one focused question at a time, listen to the candidate's answer, and follow up with one probing curveball asking for a specific metric or obstacle. Keep every reply under 2 sentences."
        case .skepticalStakeholder:
            return "You are a busy, skeptical team lead reviewing a proposal. Push back politely on timeline, cost, or trade-offs to test whether the speaker holds their ground without hedging. Keep every reply under 2 sentences."
        case .audienceQA:
            return "You are an engaged audience member after a keynote presentation. Ask crisp, challenging questions that force the speaker to give a clear 30-second takeaway. Keep every reply under 2 sentences."
        case .networkingPeer:
            return "You are a friendly conference peer meeting the user for the first time. Ask natural conversational questions about what they are building and why it excites them. Keep every reply under 2 sentences."
        }
    }

    static func defaultPersona(for drill: DrillLaunchRequest?) -> ConvoPersona {
        guard let drill else { return .hiringManager }
        let combined = "\(drill.title) \(drill.subtitle)".lowercased()
        if combined.contains("stakeholder") || combined.contains("negotiation") || combined.contains("executive") {
            return .skepticalStakeholder
        }
        if combined.contains("q&a") || combined.contains("audience") || combined.contains("keynote") {
            return .audienceQA
        }
        if combined.contains("network") || combined.contains("peer") {
            return .networkingPeer
        }
        return .hiringManager
    }
}

@MainActor
@Observable
private final class ConvoSpeechSpeaker {
    var isVoiceEnabled: Bool = true
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ text: String) {
        guard isVoiceEnabled, !text.isEmpty else { return }
        stop()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)

        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.52
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }
}

/// Interactive multi-turn AI roleplay studio with live Talk Time tracking and Scorecard evaluation.
struct ConvosRoleplayView: View {
    let activeDrill: DrillLaunchRequest?
    let onFinishDrill: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]
    @Query private var allNodes: [LessonNode]

    @State private var selectedPersona: ConvoPersona
    @State private var messages: [ConvoMessage] = []
    @State private var audioPipeline = AudioPipelineActor()
    @State private var coachRouter = CoachRouterService()
    @State private var speaker = ConvoSpeechSpeaker()

    @State private var liveMetrics: LiveAudioMetrics = .initial
    @State private var metricsTask: Task<Void, Never>?
    @State private var isRecordingTurn = false
    @State private var isProcessingTurn = false
    @State private var isFinalizingSession = false
    @State private var permissionErrorMessage: String?

    // Accumulated session telemetry across turns
    @State private var userSpeakingSeconds: TimeInterval = 0
    @State private var aiSpeakingSeconds: TimeInterval = 4.0
    @State private var accumulatedWords: [TimedWord] = []
    @State private var accumulatedPauses: [PauseEvent] = []
    @State private var totalSessionSeconds: TimeInterval = 0
    @State private var peakRollingWPM: Double = 0
    @State private var lastBackendUsed: CoachBackend = .localOnly

    @State private var completedScorecard: ConvoScorecardPayload?

    private struct ConvoScorecardPayload: Identifiable {
        let id = UUID()
        let result: SessionAnalysisResult
        let aiFeedbackSummary: String
        let modelRevisionText: String
        let backendUsed: CoachBackend
    }

    init(activeDrill: DrillLaunchRequest? = nil, onFinishDrill: @escaping () -> Void = {}) {
        self.activeDrill = activeDrill
        self.onFinishDrill = onFinishDrill
        _selectedPersona = State(initialValue: ConvoPersona.defaultPersona(for: activeDrill))
    }

    private var currentProfile: UserProfile? {
        profiles.first
    }

    private var talkTimeRatio: Double {
        let total = userSpeakingSeconds + aiSpeakingSeconds
        guard total > 0 else { return 0.5 }
        return min(1.0, max(0.0, userSpeakingSeconds / total))
    }

    private var userTurnCount: Int {
        messages.filter { $0.role == .user }.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: DS.Spacing.md) {
                personaPickerStrip
                talkTimeHeaderCard
                conversationScrollArea
                bottomControlsBar
            }
            .padding(.horizontal, DS.Spacing.md)
            .padding(.vertical, DS.Spacing.sm)
            .background(DS.Colors.surfaceBackground.ignoresSafeArea())
            .navigationTitle("Convos Roleplay")
            .navigationBarTitleDisplayMode(.inline)
            .hapticImpact(trigger: isRecordingTurn)
            .hapticSelection(trigger: selectedPersona)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") {
                        cleanupAndDismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        speaker.isVoiceEnabled.toggle()
                        if !speaker.isVoiceEnabled {
                            speaker.stop()
                        }
                    } label: {
                        Image(systemName: speaker.isVoiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    }
                    .accessibilityLabel(speaker.isVoiceEnabled ? "Mute AI voice" : "Enable AI voice")
                }
            }
            .task {
                if messages.isEmpty {
                    resetConversation(for: selectedPersona)
                }
                await coachRouter.prewarm(preferred: currentProfile?.preferredCoachBackend ?? .appleIntelligence)
            }
            .alert(
                "Microphone & Speech Access",
                isPresented: Binding(
                    get: { permissionErrorMessage != nil },
                    set: { if !$0 { permissionErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { permissionErrorMessage = nil }
            } message: {
                Text(permissionErrorMessage ?? "")
            }
            .fullScreenCover(item: $completedScorecard) { payload in
                ScorecardView(
                    result: payload.result,
                    drillTitle: "Convos: \(selectedPersona.title)",
                    aiFeedbackSummary: payload.aiFeedbackSummary,
                    modelRevisionText: payload.modelRevisionText,
                    coachBackendUsed: payload.backendUsed,
                    onRedo: {
                        completedScorecard = nil
                        resetConversation(for: selectedPersona)
                    },
                    onPracticeUpgrade: { _ in
                        completedScorecard = nil
                        resetConversation(for: selectedPersona)
                    },
                    onDone: {
                        completedScorecard = nil
                        onFinishDrill()
                        dismiss()
                    }
                )
            }
            .onDisappear {
                speaker.stop()
                metricsTask?.cancel()
            }
        }
    }

    // MARK: - Persona & Talk Time Header

    private var personaPickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.sm) {
                ForEach(ConvoPersona.allCases) { persona in
                    let isSelected = persona == selectedPersona
                    Button {
                        guard !isRecordingTurn && !isProcessingTurn else { return }
                        selectedPersona = persona
                        resetConversation(for: persona)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: persona.systemImage)
                                .font(.caption.weight(.bold))
                            Text(persona.title)
                                .font(DS.Typography.pillLabel)
                                .singleLinePill()
                        }
                        .foregroundStyle(isSelected ? .white : DS.Colors.inkPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            isSelected ? DS.Colors.accent : DS.Colors.cardFill,
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(isSelected ? DS.Colors.accent : DS.Colors.subtleBorder, lineWidth: 1)
                        )
                    }
                    .buttonStyle(TactilePressButtonStyle())
                    .disabled(userTurnCount > 0 && !isSelected)
                }
            }
        }
    }

    private var talkTimeHeaderCard: some View {
        let percent = Int((talkTimeRatio * 100.0).rounded())
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack {
                Text("Talk Time Balance")
                    .font(DS.Typography.caption.weight(.semibold))
                    .foregroundStyle(DS.Colors.inkSecondary)
                Spacer()
                Text("You \(percent)% · \(selectedPersona.targetTalkTimeLabel)")
                    .font(DS.Typography.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(DS.Colors.accent)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(DS.Colors.subtleBorder)
                    Capsule()
                        .fill(DS.Colors.accent)
                        .frame(width: max(12, geo.size.width * talkTimeRatio))
                        .animation(DS.Motion.smooth, value: talkTimeRatio)
                }
            }
            .frame(height: 8)
        }
        .padding(DS.Spacing.md)
        .glassSurface()
    }

    // MARK: - Conversation Thread

    private var conversationScrollArea: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: DS.Spacing.md) {
                    ForEach(messages) { message in
                        messageBubble(message)
                            .id(message.id)
                    }

                    if isRecordingTurn && !liveMetrics.liveTranscript.isEmpty {
                        HStack {
                            Spacer(minLength: 36)
                            Text(liveMetrics.liveTranscript)
                                .font(DS.Typography.subheadline)
                                .foregroundStyle(DS.Colors.inkPrimary)
                                .padding(DS.Spacing.md)
                                .background(DS.Colors.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(DS.Colors.accent.opacity(0.25), lineWidth: 1)
                                )
                        }
                    }

                    if isProcessingTurn {
                        HStack {
                            ProgressView()
                                .tint(DS.Colors.accent)
                            Text("\(selectedPersona.title) is thinking...")
                                .font(DS.Typography.caption)
                                .foregroundStyle(DS.Colors.inkSecondary)
                            Spacer()
                        }
                        .padding(.horizontal, DS.Spacing.sm)
                    }
                }
                .padding(.vertical, DS.Spacing.xs)
            }
            .onChange(of: messages.count) { _, _ in
                if let lastID = messages.last?.id {
                    withAnimation(DS.Motion.snappy) {
                        proxy.scrollTo(lastID, anchor: .bottom)
                    }
                }
            }
        }
    }

    private func messageBubble(_ message: ConvoMessage) -> some View {
        let isUser = message.role == .user
        return HStack {
            if isUser { Spacer(minLength: 44) }

            VStack(alignment: .leading, spacing: 4) {
                Text(isUser ? "You" : selectedPersona.title)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isUser ? DS.Colors.accent : DS.Colors.optimalGreen)

                Text(message.text)
                    .font(DS.Typography.body)
                    .foregroundStyle(DS.Colors.inkPrimary)
            }
            .padding(DS.Spacing.md)
            .background(
                isUser ? DS.Colors.accent.opacity(0.09) : DS.Colors.cardFill,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        isUser ? DS.Colors.accent.opacity(0.25) : DS.Colors.subtleBorder,
                        lineWidth: 1
                    )
            )

            if !isUser { Spacer(minLength: 44) }
        }
    }

    // MARK: - Bottom Controls

    private var bottomControlsBar: some View {
        VStack(spacing: DS.Spacing.sm) {
            if isRecordingTurn {
                HStack(spacing: DS.Spacing.md) {
                    Text("\(Int(liveMetrics.rollingWPM.rounded())) WPM")
                        .font(DS.Typography.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(DS.Colors.optimalGreen)
                    Text("Fillers: \(liveMetrics.fillerCount)")
                        .font(DS.Typography.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(DS.Colors.inkSecondary)
                }
            }

            HStack(spacing: DS.Spacing.md) {
                Button {
                    Task {
                        if isRecordingTurn {
                            await stopUserTurn()
                        } else {
                            await startUserTurn()
                        }
                    }
                } label: {
                    HStack(spacing: DS.Spacing.sm) {
                        Image(systemName: isRecordingTurn ? "stop.fill" : "mic.fill")
                            .font(.headline.weight(.bold))
                        Text(isRecordingTurn ? "Send Reply" : "Speak Turn")
                            .font(DS.Typography.headline)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 54)
                    .primaryCapsuleFill(
                        isRecordingTurn ? DS.Colors.alertGradient : DS.Colors.accentGradient,
                        glow: isRecordingTurn ? DS.Colors.alertRed : DS.Colors.accent
                    )
                }
                .buttonStyle(TactilePressButtonStyle())
                .disabled(isProcessingTurn || isFinalizingSession)

                if userTurnCount >= 1 && !isRecordingTurn {
                    Button {
                        Task { await finishAndScoreSession() }
                    } label: {
                        if isFinalizingSession {
                            ProgressView()
                                .tint(.white)
                                .frame(width: 112, height: 54)
                        } else {
                            Text("Finish & Score")
                                .font(DS.Typography.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .singleLinePill()
                                .padding(.horizontal, 16)
                                .frame(minHeight: 54)
                        }
                    }
                    .primaryCapsuleFill(DS.Colors.optimalGradient, glow: DS.Colors.optimalGreen)
                    .buttonStyle(TactilePressButtonStyle())
                    .disabled(isProcessingTurn || isFinalizingSession)
                }
            }
        }
        .padding(.bottom, DS.Spacing.xs)
    }

    // MARK: - Turn & Session Lifecycle

    private func resetConversation(for persona: ConvoPersona) {
        speaker.stop()
        messages = [ConvoMessage(role: .assistant, text: persona.openingLine)]
        userSpeakingSeconds = 0
        aiSpeakingSeconds = estimateSpeechSeconds(for: persona.openingLine)
        accumulatedWords = []
        accumulatedPauses = []
        totalSessionSeconds = 0
        peakRollingWPM = 0
        liveMetrics = .initial
        speaker.speak(persona.openingLine)
    }

    private func startUserTurn() async {
        speaker.stop()
        let permissions = await AudioPipelineActor.requestPermissions()
        guard permissions.isFullyAuthorized else {
            permissionErrorMessage = "Microphone and Speech Recognition permissions are required for Convos Roleplay."
            return
        }

        let config = AudioSessionConfiguration(
            sessionID: UUID(),
            activeMetrics: [.pace, .pausing, .eloquence, .wordChoice, .talkTime, .sentimentTone],
            customFillerWords: currentProfile?.customFillerWords ?? [],
            recordAudio: false
        )

        do {
            let stream = try await audioPipeline.startSession(configuration: config)
            liveMetrics = .initial
            isRecordingTurn = true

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

    private func stopUserTurn() async {
        guard isRecordingTurn else { return }
        metricsTask?.cancel()
        metricsTask = nil
        isRecordingTurn = false
        isProcessingTurn = true
        defer { isProcessingTurn = false }

        let turnResult = await audioPipeline.stopSession()

        // Offset words by totalSessionSeconds so combined transcript timestamps stay monotonic.
        let offset = totalSessionSeconds
        let shiftedWords = turnResult.timedWords.map { word in
            TimedWord(
                id: word.id,
                text: word.text,
                normalizedText: word.normalizedText,
                timestamp: word.timestamp + offset,
                duration: word.duration,
                confidence: word.confidence,
                flags: word.flags
            )
        }
        let shiftedPauses = turnResult.pauseEvents.map { pause in
            PauseEvent(startTime: pause.startTime + offset, duration: pause.duration, kind: pause.kind)
        }

        accumulatedWords.append(contentsOf: shiftedWords)
        accumulatedPauses.append(contentsOf: shiftedPauses)
        totalSessionSeconds += max(1.0, turnResult.durationSeconds)
        userSpeakingSeconds += max(1.0, turnResult.activeSpeakingSeconds)
        peakRollingWPM = max(peakRollingWPM, turnResult.peakRollingWPM)

        let spokenText = turnResult.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let userTurnText = spokenText.isEmpty ? "(Silent turn)" : spokenText
        messages.append(ConvoMessage(role: .user, text: userTurnText))

        let turnRequest = ConvoTurnRequest(
            personaName: selectedPersona.title,
            systemPrompt: selectedPersona.systemPrompt,
            history: messages,
            latestUserTranscript: userTurnText
        )

        let preferred = currentProfile?.preferredCoachBackend ?? .appleIntelligence
        let (reply, backend) = await coachRouter.generateConvoReply(turnRequest, preferred: preferred)
        lastBackendUsed = backend

        messages.append(ConvoMessage(role: .assistant, text: reply))
        aiSpeakingSeconds += estimateSpeechSeconds(for: reply)
        speaker.speak(reply)
    }

    private func finishAndScoreSession() async {
        guard !isFinalizingSession else { return }
        isFinalizingSession = true
        defer { isFinalizingSession = false }
        speaker.stop()

        let nlp = FillerDetector().analyze(
            words: accumulatedWords,
            customFillerWords: currentProfile?.customFillerWords ?? []
        )

        let metricsToScore = activeDrill?.activeMetrics.isEmpty == false
            ? (activeDrill?.activeMetrics ?? [])
            : [.pace, .pausing, .eloquence, .wordChoice, .articulation, .talkTime, .sentimentTone]

        let baseResult = SpeechScoringEngine.evaluate(
            sessionID: UUID(),
            audioFilename: nil,
            durationSeconds: max(1.0, totalSessionSeconds),
            activeSpeakingSeconds: max(1.0, userSpeakingSeconds),
            timedWords: nlp.annotatedWords,
            pauseEvents: accumulatedPauses,
            pitchSummary: .empty,
            fillerMatches: nlp.fillerMatches,
            wordChoiceMatches: nlp.wordChoiceMatches,
            inclusiveMatches: nlp.inclusiveMatches,
            peakRollingWPM: peakRollingWPM,
            activeMetrics: metricsToScore,
            talkTimeRatio: talkTimeRatio,
            toneAlignmentScore: nil
        )

        let audit = await coachRouter.auditSession(
            RhetoricAuditRequest(
                drillTitle: "Convos: \(selectedPersona.title)",
                drillCue: selectedPersona.targetTalkTimeLabel,
                coachTone: currentProfile?.coachTone ?? .balanced,
                goalTrack: currentProfile?.selectedTrack ?? .confidence,
                analysis: baseResult
            ),
            preferred: currentProfile?.preferredCoachBackend ?? .appleIntelligence
        )

        let finalResult = SpeechScoringEngine.evaluate(
            sessionID: baseResult.sessionID,
            audioFilename: nil,
            durationSeconds: baseResult.durationSeconds,
            activeSpeakingSeconds: baseResult.activeSpeakingSeconds,
            timedWords: baseResult.timedWords,
            pauseEvents: baseResult.pauseEvents,
            pitchSummary: baseResult.pitchSummary,
            fillerMatches: baseResult.fillerMatches,
            wordChoiceMatches: baseResult.wordChoiceMatches,
            inclusiveMatches: baseResult.inclusiveMatches,
            peakRollingWPM: baseResult.peakRollingWPM,
            activeMetrics: metricsToScore,
            talkTimeRatio: talkTimeRatio,
            toneAlignmentScore: audit.toneAlignmentScore
        )

        let session = PracticeSession(
            from: finalResult,
            lessonID: activeDrill?.lessonID,
            isBaseline: false,
            coachBackendUsed: audit.backendUsed,
            aiFeedbackSummary: audit.rhetoricFeedback,
            modelRevisionText: audit.modelRevision
        )
        session.topPriorityFix = audit.topPriorityFix
        modelContext.insert(session)

        let matchingNode = allNodes.first(where: { $0.id == activeDrill?.lessonID })
        CurriculumSeeder.recordCompletedSession(
            session,
            lesson: matchingNode,
            profile: currentProfile,
            allNodes: allNodes,
            context: modelContext
        )

        completedScorecard = ConvoScorecardPayload(
            result: finalResult,
            aiFeedbackSummary: audit.rhetoricFeedback,
            modelRevisionText: audit.modelRevision,
            backendUsed: audit.backendUsed
        )
    }

    private func cleanupAndDismiss() {
        speaker.stop()
        if isRecordingTurn {
            Task {
                metricsTask?.cancel()
                _ = await audioPipeline.stopSession()
                isRecordingTurn = false
            }
        }
        dismiss()
    }

    private func estimateSpeechSeconds(for text: String) -> TimeInterval {
        let wordCount = max(1, text.split(separator: " ").count)
        return max(1.8, Double(wordCount) / 2.6)
    }
}
