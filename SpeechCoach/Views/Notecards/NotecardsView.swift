import SwiftData
import SwiftUI

/// Swipeable spotlight cue-card stage with on-device AI outline generation and live rehearsal.
struct NotecardsView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \NotecardDeck.createdAt, order: .reverse) private var decks: [NotecardDeck]
    @Query private var profiles: [UserProfile]

    @State private var selectedDeckID: UUID?
    @State private var currentCardIndex: Int = 0
    @State private var spotlightLineIndex: Int = 0

    @State private var showGeneratorSheet = false
    @State private var prefilledTopic: String = ""
    @State private var editingDeck: NotecardDeck?

    // Rehearsal audio state
    @State private var audioPipeline = AudioPipelineActor()
    @State private var metricsTask: Task<Void, Never>?
    @State private var isRecording = false
    @State private var isStopping = false
    @State private var liveMetrics: LiveAudioMetrics = .initial
    @State private var permissionErrorMessage: String?
    @State private var latestSummary: RehearsalSummary?

    private let coachRouter = CoachRouterService()

    private var currentProfile: UserProfile? {
        profiles.first
    }

    private var activeDeck: NotecardDeck? {
        if let selectedDeckID, let match = decks.first(where: { $0.id == selectedDeckID }) {
            return match
        }
        return decks.first
    }

    private var quickTopics: [String] {
        [
            "2-Min Elevator Pitch",
            "STAR Interview Answer",
            "Quarterly Team Update",
            "Product Launch Demo"
        ]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: DS.Spacing.md) {
                if decks.isEmpty {
                    emptyStateView
                } else {
                    deckSelectorStrip

                    if let deck = activeDeck {
                        if deck.cards.isEmpty {
                            emptyDeckCardsView(for: deck)
                        } else {
                            spotlightStage(for: deck)
                        }

                        rehearsalBar(for: deck)
                    }
                }
            }
            .padding(.horizontal, DS.Spacing.md)
            .padding(.bottom, DS.Spacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AtmosphericBackground())
            .navigationTitle("Notecards")
            .navigationBarTitleDisplayMode(.inline)
            .hapticSelection(trigger: currentCardIndex)
            .hapticSelection(trigger: spotlightLineIndex)
            .hapticImpact(trigger: isRecording)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        prefilledTopic = ""
                        showGeneratorSheet = true
                    } label: {
                        Image(systemName: "sparkles")
                            .frame(minWidth: DS.Metrics.minTouchTarget, minHeight: DS.Metrics.minTouchTarget)
                    }
                    .accessibilityLabel("Generate AI Outline")

                    Button {
                        let newDeck = NotecardDeck(
                            title: "Untitled Deck",
                            cards: ["Open with your main takeaway.", "Support with one concrete example.", "Close with a clear next step."]
                        )
                        modelContext.insert(newDeck)
                        selectedDeckID = newDeck.id
                        currentCardIndex = 0
                        spotlightLineIndex = 0
                        editingDeck = newDeck
                    } label: {
                        Image(systemName: "plus")
                            .frame(minWidth: DS.Metrics.minTouchTarget, minHeight: DS.Metrics.minTouchTarget)
                    }
                    .accessibilityLabel("New Deck")
                }
            }
            .onChange(of: decks.count) { _, _ in
                if let active = activeDeck {
                    selectedDeckID = active.id
                    currentCardIndex = min(currentCardIndex, max(0, active.cards.count - 1))
                } else {
                    selectedDeckID = nil
                    currentCardIndex = 0
                }
            }
            .onChange(of: currentCardIndex) { _, _ in
                spotlightLineIndex = 0
            }
            .onDisappear {
                stopRehearsalIfNeeded()
            }
            .sheet(isPresented: $showGeneratorSheet) {
                NotecardOutlineGeneratorSheet(
                    initialTopic: prefilledTopic,
                    preferredBackend: currentProfile?.preferredCoachBackend ?? .appleIntelligence,
                    coachRouter: coachRouter
                ) { title, topic, cards in
                    let deck = NotecardDeck(
                        title: title,
                        topicPrompt: topic.isEmpty ? nil : topic,
                        cards: cards
                    )
                    modelContext.insert(deck)
                    selectedDeckID = deck.id
                    currentCardIndex = 0
                    spotlightLineIndex = 0
                }
            }
            .sheet(item: $editingDeck) { deck in
                NotecardDeckEditorSheet(deck: deck)
            }
            .sheet(item: $latestSummary) { summary in
                RehearsalSummarySheet(summary: summary) {
                    latestSummary = nil
                    if let deck = activeDeck {
                        Task { await startRehearsal(for: deck) }
                    }
                }
                .presentationDetents([.medium])
            }
            .alert("Microphone Access Needed", isPresented: Binding(
                get: { permissionErrorMessage != nil },
                set: { if !$0 { permissionErrorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { permissionErrorMessage = nil }
            } message: {
                Text(permissionErrorMessage ?? "")
            }
        }
    }

    // MARK: - Empty State

    private var emptyStateView: some View {
        ScrollView {
            GlassContainer(spacing: DS.Spacing.md) {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Label("Cue Cards & Rehearsal", systemImage: "rectangle.stack.fill")
                            .font(DS.Typography.headline)
                            .foregroundStyle(DS.Colors.accent)

                        Text("Turn any upcoming talk, interview, or pitch into swipeable spotlight cue cards—then rehearse aloud with live pace and filler feedback.")
                            .font(DS.Typography.body)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DS.Spacing.lg)
                    .glassSurface()

                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("Quick-Start AI Outlines")
                            .font(DS.Typography.headline)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: DS.Spacing.sm)], spacing: DS.Spacing.sm) {
                            ForEach(quickTopics, id: \.self) { topic in
                                Button {
                                    prefilledTopic = topic
                                    showGeneratorSheet = true
                                } label: {
                                    HStack(spacing: DS.Spacing.xs) {
                                        Image(systemName: "sparkles")
                                            .font(.caption)
                                            .foregroundStyle(DS.Colors.accent)
                                        Text(topic)
                                            .font(DS.Typography.subheadline.weight(.medium))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: DS.Metrics.minTouchTarget)
                                    .padding(.horizontal, DS.Spacing.sm)
                                    .glassSurface(cornerRadius: DS.Metrics.pillCornerRadius, interactive: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Button {
                        prefilledTopic = ""
                        showGeneratorSheet = true
                    } label: {
                        Label("Generate Custom Outline", systemImage: "sparkles")
                            .font(DS.Typography.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .primaryCapsuleFill()
                    }
                    .buttonStyle(TactilePressButtonStyle())
                }
                .padding(.top, DS.Spacing.md)
            }
        }
    }

    // MARK: - Deck Selector

    private var deckSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.sm) {
                ForEach(decks) { deck in
                    let isSelected = deck.id == activeDeck?.id
                    Button {
                        withAnimation(DS.Motion.snappy) {
                            selectedDeckID = deck.id
                            currentCardIndex = 0
                            spotlightLineIndex = 0
                        }
                    } label: {
                        HStack(spacing: DS.Spacing.xs) {
                            Text(deck.title)
                                .font(DS.Typography.subheadline.weight(isSelected ? .semibold : .regular))
                                .singleLinePill()
                            Text("\(deck.cards.count)")
                                .font(DS.Typography.caption.monospacedDigit())
                                .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
                                .singleLinePill()
                        }
                        .padding(.horizontal, DS.Spacing.md)
                        .frame(minHeight: DS.Metrics.minTouchTarget)
                        .foregroundStyle(isSelected ? .white : .primary)
                        .background(
                            isSelected ? AnyShapeStyle(DS.Colors.accentGradient) : AnyShapeStyle(Color.clear),
                            in: Capsule()
                        )
                        .glassCapsule(interactive: true)
                    }
                    .buttonStyle(TactilePressButtonStyle())
                }
            }
            .padding(.vertical, DS.Spacing.xs)
        }
    }

    private func emptyDeckCardsView(for deck: NotecardDeck) -> some View {
        VStack(spacing: DS.Spacing.md) {
            Text("This deck has no cue cards yet.")
                .font(DS.Typography.body)
                .foregroundStyle(.secondary)

            Button {
                editingDeck = deck
            } label: {
                Label("Add Cue Cards", systemImage: "square.and.pencil")
                    .font(DS.Typography.headline)
                    .padding(.horizontal, DS.Spacing.lg)
                    .frame(minHeight: DS.Metrics.minTouchTarget)
                    .glassCapsule(interactive: true)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassSurface()
    }

    // MARK: - Spotlight Cue Card Stage

    private func spotlightStage(for deck: NotecardDeck) -> some View {
        VStack(spacing: 0) {
            // Card Stage Header
            HStack {
                Button {
                    editingDeck = deck
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
                }
                .accessibilityLabel("Edit Deck")

                Spacer()

                Text("\(min(currentCardIndex + 1, max(1, deck.cards.count))) of \(deck.cards.count)")
                    .font(DS.Typography.hudTimer)
                    .foregroundStyle(.white.opacity(0.9))

                Spacer()

                Menu {
                    Button {
                        editingDeck = deck
                    } label: {
                        Label("Edit Cards", systemImage: "pencil")
                    }

                    Button(role: .destructive) {
                        deleteDeck(deck)
                    } label: {
                        Label("Delete Deck", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: DS.Metrics.minTouchTarget, height: DS.Metrics.minTouchTarget)
                }
                .accessibilityLabel("Deck Options")
            }
            .padding(.horizontal, DS.Spacing.sm)
            .padding(.top, DS.Spacing.xs)

            // Swipeable Cue Cards
            TabView(selection: $currentCardIndex) {
                ForEach(Array(deck.cards.enumerated()), id: \.offset) { index, cardText in
                    SpotlightCueCard(
                        text: cardText,
                        spotlightIndex: index == currentCardIndex ? spotlightLineIndex : 0,
                        onAdvanceLine: { lineCount in
                            guard lineCount > 1 else { return }
                            withAnimation(DS.Motion.snappy) {
                                spotlightLineIndex = (spotlightLineIndex + 1) % lineCount
                            }
                        }
                    )
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            if deck.cards.count > 1 {
                HStack(spacing: 6) {
                    ForEach(0..<deck.cards.count, id: \.self) { idx in
                        Capsule()
                            .fill(idx == currentCardIndex ? DS.Colors.cobalt : Color.white.opacity(0.22))
                            .frame(width: idx == currentCardIndex ? 16 : 6, height: 6)
                            .animation(DS.Motion.snappy, value: currentCardIndex)
                    }
                }
                .padding(.bottom, DS.Spacing.xs)
            }

            // Multi-strand Sine Waveform Footer
            SineWaveformFooter(
                level: isRecording ? liveMetrics.normalizedLevel : 0.08,
                isActive: isRecording
            )
            .frame(height: 38)
            .padding(.horizontal, DS.Spacing.md)
            .padding(.bottom, DS.Spacing.sm)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [
                    DS.Colors.canvasMid,
                    DS.Colors.accent.opacity(0.22),
                    DS.Colors.studioSurface
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: DS.Metrics.cardCornerRadius, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Metrics.cardCornerRadius, style: .continuous)
                .strokeBorder(DS.Colors.specularBorder, lineWidth: 1)
        )
    }

    // MARK: - Integrated Rehearsal Bar

    private func rehearsalBar(for deck: NotecardDeck) -> some View {
        GlassContainer(spacing: DS.Spacing.sm) {
            HStack(spacing: DS.Spacing.sm) {
                // Live WPM Pill
                HStack(spacing: DS.Spacing.xs) {
                    Circle()
                        .fill(paceColor)
                        .frame(width: 8, height: 8)
                    Text(isRecording ? "\(Int(liveMetrics.rollingWPM.rounded())) WPM" : "135–150")
                        .font(DS.Typography.hudTimer)
                        .singleLinePill()
                }
                .padding(.horizontal, DS.Spacing.sm)
                .frame(minHeight: DS.Metrics.minTouchTarget)
                .glassCapsule()

                // Elapsed Timer & Fillers
                VStack(alignment: .leading, spacing: 2) {
                    Text(formatDuration(liveMetrics.elapsedSeconds))
                        .font(DS.Typography.hudTimer)
                    Text("\(liveMetrics.fillerCount) fillers")
                        .font(DS.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, DS.Spacing.xs)

                Spacer()

                // Record / Stop Capsule
                Button {
                    if isRecording {
                        Task { await finishRehearsal(for: deck) }
                    } else {
                        Task { await startRehearsal(for: deck) }
                    }
                } label: {
                    HStack(spacing: DS.Spacing.xs) {
                        Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                        Text(isRecording ? "Stop" : "Rehearse")
                            .font(DS.Typography.headline)
                    }
                    .foregroundStyle(.white)
                    .singleLinePill()
                    .padding(.horizontal, DS.Spacing.lg)
                    .frame(minHeight: DS.Metrics.minTouchTarget)
                    .primaryCapsuleFill(
                        isRecording ? DS.Colors.alertGradient : DS.Colors.accentGradient,
                        glow: isRecording ? DS.Colors.alertRed : DS.Colors.accent
                    )
                }
                .buttonStyle(TactilePressButtonStyle())
                .disabled(isStopping)
            }
            .padding(DS.Spacing.sm)
            .glassSurface()
        }
    }

    private var paceColor: Color {
        guard isRecording else { return .secondary }
        let wpm = liveMetrics.rollingWPM
        if wpm >= 135 && wpm <= 150 { return DS.Colors.optimalGreen }
        if wpm > 165 { return DS.Colors.warningAmber }
        return DS.Colors.cobalt
    }

    // MARK: - Rehearsal Lifecycle

    private func startRehearsal(for deck: NotecardDeck) async {
        guard !isRecording && !isStopping else { return }

        let status = await AudioPipelineActor.requestPermissions()
        guard status.isFullyAuthorized else {
            permissionErrorMessage = "Enable Microphone and Speech Recognition access in Settings to rehearse your cue cards."
            return
        }

        let config = AudioSessionConfiguration(
            activeMetrics: [.pace, .eloquence, .intonation],
            customFillerWords: currentProfile?.customFillerWords ?? [],
            recordAudio: true
        )

        do {
            let stream = try await audioPipeline.startSession(configuration: config)
            liveMetrics = .initial
            isRecording = true

            metricsTask?.cancel()
            metricsTask = Task { @MainActor in
                for await update in stream {
                    liveMetrics = update
                }
            }
        } catch {
            permissionErrorMessage = error.localizedDescription
        }
    }

    private func finishRehearsal(for deck: NotecardDeck) async {
        guard isRecording && !isStopping else { return }
        isStopping = true
        metricsTask?.cancel()
        metricsTask = nil

        let result = await audioPipeline.stopSession()
        isRecording = false
        isStopping = false

        let session = PracticeSession(
            from: result,
            lessonID: "notecard:\(deck.id.uuidString)",
            isBaseline: false,
            coachBackendUsed: .localOnly
        )
        modelContext.insert(session)

        if let profile = currentProfile {
            updateProfileProgress(profile: profile, score: result.compositeScore)
        }

        latestSummary = RehearsalSummary(
            deckTitle: deck.title,
            compositeScore: result.compositeScore,
            wpm: Int(result.wpm.rounded()),
            fillerCount: result.fillerCount,
            durationSeconds: result.durationSeconds
        )
    }

    private func stopRehearsalIfNeeded() {
        metricsTask?.cancel()
        metricsTask = nil
        if isRecording {
            isRecording = false
            Task {
                _ = await audioPipeline.stopSession()
            }
        }
    }

    private func updateProfileProgress(profile: UserProfile, score: Int) {
        profile.totalXP += max(15, score / 2)
        let calendar = Calendar.current
        let now = Date()

        if let lastDate = profile.lastPracticeDate {
            if calendar.isDateInToday(lastDate) {
                // Streak already counted today
            } else if calendar.isDateInYesterday(lastDate) {
                profile.currentStreak += 1
            } else {
                profile.currentStreak = 1
            }
        } else {
            profile.currentStreak = 1
        }
        profile.lastPracticeDate = now
    }

    private func deleteDeck(_ deck: NotecardDeck) {
        if selectedDeckID == deck.id {
            selectedDeckID = nil
        }
        modelContext.delete(deck)
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

// MARK: - Spotlight Cue Card

private struct SpotlightCueCard: View {
    let text: String
    let spotlightIndex: Int
    let onAdvanceLine: (Int) -> Void

    private var lines: [String] {
        let split = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if split.count > 1 { return split }

        // If single paragraph, split on sentence boundaries for spotlight reading
        let sentences = text
            .split(whereSeparator: { $0 == "." || $0 == "!" || $0 == "?" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { "\($0)." }

        return sentences.isEmpty ? [text] : sentences
    }

    var body: some View {
        let activeLines = lines
        let clampedIndex = min(spotlightIndex, max(0, activeLines.count - 1))

        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Spacer(minLength: DS.Spacing.sm)

            ForEach(Array(activeLines.enumerated()), id: \.offset) { idx, line in
                let isSpotlight = idx == clampedIndex
                HStack(spacing: DS.Spacing.sm) {
                    if isSpotlight {
                        Image(systemName: "arrowtriangle.right.fill")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.9))
                    }

                    Text(line)
                        .font(isSpotlight ? .title3.weight(.semibold) : .body.weight(.medium))
                        .foregroundStyle(isSpotlight ? .white : .white.opacity(idx < clampedIndex ? 0.35 : 0.55))
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if isSpotlight {
                        Image(systemName: "arrowtriangle.left.fill")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
                .padding(.vertical, isSpotlight ? DS.Spacing.md : DS.Spacing.xs)
                .padding(.horizontal, DS.Spacing.md)
                .background(
                    isSpotlight ? Color.white.opacity(0.14) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            }

            Spacer(minLength: DS.Spacing.sm)

            if activeLines.count > 1 {
                Text("Tap card to advance spotlight • Swipe for next card")
                    .font(DS.Typography.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(.horizontal, DS.Spacing.sm)
        .contentShape(Rectangle())
        .onTapGesture {
            onAdvanceLine(activeLines.count)
        }
    }
}

// MARK: - Multi-Strand Sine Waveform Footer

private struct SineWaveformFooter: View {
    let level: Float
    let isActive: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            Canvas { canvas, size in
                let phase = context.date.timeIntervalSinceReferenceDate * (isActive ? 4.2 : 1.4)
                let amplitude = max(3.0, CGFloat(level) * (size.height * 0.42))
                let midY = size.height / 2

                for strand in 0..<3 {
                    var path = Path()
                    let freq = 2.0 + Double(strand) * 0.65
                    let strandPhase = phase + Double(strand) * 1.1
                    let strandAmp = amplitude * (1.0 - CGFloat(strand) * 0.24)

                    for x in stride(from: 0.0, through: Double(size.width), by: 3.0) {
                        let normX = x / max(1.0, Double(size.width))
                        let envelope = sin(normX * .pi)
                        let y = midY + CGFloat(sin(normX * .pi * freq + strandPhase)) * strandAmp * CGFloat(envelope)
                        if x == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }

                    canvas.stroke(
                        path,
                        with: .color(.white.opacity(strand == 0 ? 0.85 : 0.35)),
                        lineWidth: strand == 0 ? 1.8 : 1.0
                    )
                }
            }
        }
    }
}

// MARK: - AI Outline Generator Sheet

private struct NotecardOutlineGeneratorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let initialTopic: String
    let preferredBackend: CoachBackend
    let coachRouter: CoachRouterService
    let onSave: (String, String, [String]) -> Void

    @State private var title: String = ""
    @State private var topic: String = ""
    @State private var generatedCards: [String] = []
    @State private var isGenerating = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Talk or Prompt") {
                    TextField("Deck Title (optional)", text: $title)
                    TextField("What are you speaking about?", text: $topic, axis: .vertical)
                        .lineLimit(2...4)

                    Button {
                        Task { await generateOutline() }
                    } label: {
                        HStack {
                            if isGenerating {
                                ProgressView()
                                    .padding(.trailing, DS.Spacing.xs)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(isGenerating ? "Generating Cue Cards..." : "Generate Cue Cards")
                        }
                        .frame(maxWidth: .infinity, minHeight: DS.Metrics.minTouchTarget)
                    }
                    .disabled(topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isGenerating)
                }

                if !generatedCards.isEmpty {
                    Section("Generated Cards (\(generatedCards.count))") {
                        ForEach(generatedCards.indices, id: \.self) { index in
                            TextField("Card \(index + 1)", text: $generatedCards[index], axis: .vertical)
                                .lineLimit(2...4)
                        }
                        .onDelete { offsets in
                            generatedCards.remove(atOffsets: offsets)
                        }

                        Button {
                            generatedCards.append("Key point \(generatedCards.count + 1)")
                        } label: {
                            Label("Add Card", systemImage: "plus.circle")
                        }
                    }
                }
            }
            .navigationTitle("AI Outline Builder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cleanTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
                        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalTitle = cleanTitle.isEmpty ? (cleanTopic.isEmpty ? "New Cue Deck" : String(cleanTopic.prefix(32))) : cleanTitle
                        let cleanCards = generatedCards
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        onSave(finalTitle, cleanTopic, cleanCards)
                        dismiss()
                    }
                    .disabled(generatedCards.isEmpty)
                }
            }
            .onAppear {
                if !initialTopic.isEmpty && topic.isEmpty {
                    topic = initialTopic
                    title = initialTopic
                }
            }
        }
    }

    private func generateOutline() async {
        let cleanTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTopic.isEmpty else { return }
        isGenerating = true
        let cards = await coachRouter.generateNotecardOutline(topic: cleanTopic, preferred: preferredBackend)
        generatedCards = cards
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            title = String(cleanTopic.prefix(32))
        }
        isGenerating = false
    }
}

// MARK: - Deck Editor Sheet

private struct NotecardDeckEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var deck: NotecardDeck

    var body: some View {
        NavigationStack {
            Form {
                Section("Deck Details") {
                    TextField("Title", text: $deck.title)
                }

                Section("Cue Cards (\(deck.cards.count))") {
                    ForEach(deck.cards.indices, id: \.self) { index in
                        TextField("Card \(index + 1)", text: $deck.cards[index], axis: .vertical)
                            .lineLimit(2...5)
                    }
                    .onDelete { offsets in
                        deck.cards.remove(atOffsets: offsets)
                    }
                    .onMove { source, destination in
                        deck.cards.move(fromOffsets: source, toOffset: destination)
                    }

                    Button {
                        deck.cards.append("New cue point")
                    } label: {
                        Label("Add Card", systemImage: "plus.circle")
                    }
                }
            }
            .navigationTitle("Edit Deck")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        deck.cards = deck.cards
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Post-Rehearsal Summary Sheet

private struct RehearsalSummary: Identifiable {
    let id = UUID()
    let deckTitle: String
    let compositeScore: Int
    let wpm: Int
    let fillerCount: Int
    let durationSeconds: TimeInterval
}

private struct RehearsalSummarySheet: View {
    @Environment(\.dismiss) private var dismiss
    let summary: RehearsalSummary
    let onRehearseAgain: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: DS.Spacing.lg) {
                VStack(spacing: DS.Spacing.xs) {
                    Text("\(summary.compositeScore)")
                        .font(DS.Typography.heroScore)
                        .foregroundStyle(summary.compositeScore >= 90 ? DS.Colors.masteryGold : DS.Colors.accent)
                    Text("Rehearsal Score • \(summary.deckTitle)")
                        .font(DS.Typography.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: DS.Spacing.md) {
                    summaryMetric(title: "Pace", value: "\(summary.wpm) WPM")
                    summaryMetric(title: "Fillers", value: "\(summary.fillerCount)")
                    summaryMetric(title: "Duration", value: "\(Int(summary.durationSeconds.rounded()))s")
                }

                HStack(spacing: DS.Spacing.md) {
                    Button("Done") {
                        dismiss()
                    }
                    .frame(maxWidth: .infinity, minHeight: DS.Metrics.minTouchTarget)
                    .glassCapsule(interactive: true)

                    Button {
                        onRehearseAgain()
                    } label: {
                        Label("Rehearse Again", systemImage: "arrow.clockwise")
                            .font(DS.Typography.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: DS.Metrics.minTouchTarget)
                            .primaryCapsuleFill()
                    }
                    .buttonStyle(TactilePressButtonStyle())
                }
            }
            .padding(DS.Spacing.lg)
            .background(AtmosphericBackground())
            .preferredColorScheme(.dark)
            .navigationTitle("Rehearsal Complete")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func summaryMetric(title: String, value: String) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            Text(value)
                .font(DS.Typography.hudMetric)
            Text(title)
                .font(DS.Typography.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DS.Spacing.md)
        .glassSurface(cornerRadius: DS.Metrics.pillCornerRadius)
    }
}
