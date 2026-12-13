import Foundation

// MARK: - Core Metric & Telemetry Enums

/// The 9 speaking dimensions evaluated by SpeechCoach.
enum MetricType: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case pace
    case pausing
    case eloquence
    case intonation
    case wordChoice
    case articulation
    case sentimentTone
    case talkTime
    case inclusiveLanguage

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pace: return "Pace"
        case .pausing: return "Pausing"
        case .eloquence: return "Eloquence"
        case .intonation: return "Intonation"
        case .wordChoice: return "Word Choice"
        case .articulation: return "Articulation"
        case .sentimentTone: return "Sentiment & Tone"
        case .talkTime: return "Talk Time"
        case .inclusiveLanguage: return "Inclusive Language"
        }
    }

    var targetDescription: String {
        switch self {
        case .pace: return "135–150 WPM without spikes >165 WPM"
        case .pausing: return "1 power pause (300–1200ms) every 2–7 words"
        case .eloquence: return "< 1.5 filler words per minute"
        case .intonation: return "≥ 2.5 semitones pitch spread + downward endings"
        case .wordChoice: return "0 hedging qualifiers per 100 words"
        case .articulation: return "Mean word confidence ≥ 85%"
        case .sentimentTone: return "≥ 80% alignment with target register"
        case .talkTime: return "45%–55% balanced speaking share"
        case .inclusiveLanguage: return "0 exclusionary or dated terms"
        }
    }
}

/// Live speaking pace classification for the Practice Studio HUD.
enum PaceState: String, Codable, Sendable, Hashable {
    case calibrating
    case silent
    case slow
    case optimal
    case fast
    case spike
}

/// Flags attached to individual words for Tap-to-Hear Scorecard highlighting.
enum WordFlag: String, Codable, Sendable, Hashable {
    case filler
    case hedging
    case inclusiveFlag
    case speedSpike
    case lowArticulation
    case uptalk
}

/// Classification of detected silence intervals.
enum PauseKind: String, Codable, Sendable, Hashable {
    case powerPause
    case hesitationFreeze
    case normal
}

// MARK: - Transcript & Acoustic Event Models

/// A single recognized word with timing, confidence, and coaching flags.
struct TimedWord: Codable, Sendable, Hashable, Identifiable {
    let id: UUID
    let text: String
    let normalizedText: String
    let timestamp: TimeInterval
    let duration: TimeInterval
    let confidence: Float
    var flags: [WordFlag]

    init(
        id: UUID = UUID(),
        text: String,
        normalizedText: String? = nil,
        timestamp: TimeInterval,
        duration: TimeInterval,
        confidence: Float,
        flags: [WordFlag] = []
    ) {
        self.id = id
        self.text = text
        self.normalizedText = normalizedText ?? Self.normalize(text)
        self.timestamp = timestamp
        self.duration = duration
        self.confidence = confidence
        self.flags = flags
    }

    static func normalize(_ raw: String) -> String {
        let trimmed = raw
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.trimmingCharacters(in: .punctuationCharacters)
    }
}

/// A detected silence interval during a speaking session.
struct PauseEvent: Codable, Sendable, Hashable {
    let startTime: TimeInterval
    let duration: TimeInterval
    let kind: PauseKind
}

/// A detected filler word or multi-word disfluency.
struct FillerMatch: Codable, Sendable, Hashable {
    let phrase: String
    let wordIndices: [Int]
    let timestamp: TimeInterval
    let isCustom: Bool
}

/// A detected hedging or weak qualifier phrase.
struct WordChoiceMatch: Codable, Sendable, Hashable {
    let phrase: String
    let wordIndices: [Int]
    let timestamp: TimeInterval
}

/// A detected non-inclusive or dated phrase with a neutral alternative.
struct InclusiveLanguageMatch: Codable, Sendable, Hashable {
    let phrase: String
    let suggestedAlternative: String
    let wordIndices: [Int]
    let timestamp: TimeInterval
}

/// Aggregated pitch statistics computed from voiced frames.
struct PitchSummary: Codable, Sendable, Hashable {
    let meanF0Hz: Double
    let medianF0Hz: Double
    let semitoneStdDev: Double
    let uptalkCount: Int
    let downwardEndingRatio: Double
    let voicedFrameCount: Int

    static let empty = PitchSummary(
        meanF0Hz: 0,
        medianF0Hz: 0,
        semitoneStdDev: 0,
        uptalkCount: 0,
        downwardEndingRatio: 1.0,
        voicedFrameCount: 0
    )
}

// MARK: - Live Studio Telemetry

/// Lightweight 10–15 Hz telemetry snapshot published from `AudioPipelineActor` to `@MainActor`.
struct LiveAudioMetrics: Sendable, Equatable {
    let elapsedSeconds: TimeInterval
    let activeSpeakingSeconds: TimeInterval
    let rmsDB: Float
    let normalizedLevel: Float
    let waveformSamples: [Float]
    let currentPitchHz: Double?
    let rollingWPM: Double
    let overallWPM: Double
    let paceState: PaceState
    let fillerCount: Int
    let powerPauseCount: Int
    let hesitationFreezeCount: Int
    let isCalibrating: Bool
    let silenceThresholdDB: Float
    let liveTranscript: String
    let isInterrupted: Bool

    static let initial = LiveAudioMetrics(
        elapsedSeconds: 0,
        activeSpeakingSeconds: 0,
        rmsDB: -60,
        normalizedLevel: 0,
        waveformSamples: Array(repeating: 0, count: 24),
        currentPitchHz: nil,
        rollingWPM: 0,
        overallWPM: 0,
        paceState: .calibrating,
        fillerCount: 0,
        powerPauseCount: 0,
        hesitationFreezeCount: 0,
        isCalibrating: true,
        silenceThresholdDB: -45,
        liveTranscript: "",
        isInterrupted: false
    )
}

// MARK: - Final Scorecard Output

/// Individual dimension score for `ScorecardView` and `LessonNode` progression.
struct DimensionScore: Codable, Sendable, Hashable, Identifiable {
    let metric: MetricType
    let score: Int
    let displayValue: String
    let statusLabel: String
    let needsAttention: Bool
    let detailSummary: String

    var id: MetricType { metric }
}

/// Complete deterministic analysis returned when `AudioPipelineActor.stopSession()` finishes.
struct SessionAnalysisResult: Codable, Sendable, Hashable {
    let sessionID: UUID
    let audioFilename: String?
    let durationSeconds: TimeInterval
    let activeSpeakingSeconds: TimeInterval
    let transcript: String
    let timedWords: [TimedWord]
    let timedWordsJSON: String
    let wpm: Double
    let peakRollingWPM: Double
    let fillerCount: Int
    let fillersPerMinute: Double
    let fillerBreakdown: [String: Int]
    let fillerMatches: [FillerMatch]
    let pauseScore: Int
    let powerPauseCount: Int
    let hesitationFreezeCount: Int
    let pauseEvents: [PauseEvent]
    let pitchSummary: PitchSummary
    let intonationSemitones: Double
    let articulationConfidence: Double
    let lowConfidenceClusters: [Int]
    let hedgingCount: Int
    let wordChoiceMatches: [WordChoiceMatch]
    let inclusiveFlagCount: Int
    let inclusiveMatches: [InclusiveLanguageMatch]
    let talkTimeRatio: Double?
    let toneAlignmentScore: Int?
    let dimensionScores: [DimensionScore]
    let compositeScore: Int
    let topPriorityFix: String?
}

// MARK: - 9-Dimension Scoring Engine

/// Pure deterministic scorer implementing the formulas and benchmarks in `SPECS.md`.
struct SpeechScoringEngine: Sendable {
    static let coreAcousticMetrics: [MetricType] = [
        .pace, .pausing, .eloquence, .intonation, .wordChoice, .articulation, .inclusiveLanguage
    ]

    static func evaluate(
        sessionID: UUID,
        audioFilename: String?,
        durationSeconds: TimeInterval,
        activeSpeakingSeconds: TimeInterval,
        timedWords: [TimedWord],
        pauseEvents: [PauseEvent],
        pitchSummary: PitchSummary,
        fillerMatches: [FillerMatch],
        wordChoiceMatches: [WordChoiceMatch],
        inclusiveMatches: [InclusiveLanguageMatch],
        peakRollingWPM: Double,
        activeMetrics: [MetricType],
        talkTimeRatio: Double? = nil,
        toneAlignmentScore: Int? = nil
    ) -> SessionAnalysisResult {
        let effectiveSpeakingSeconds = max(activeSpeakingSeconds, timedWords.isEmpty ? 0 : 1.0)
        let wordCount = timedWords.count
        let overallWPM: Double = effectiveSpeakingSeconds > 0
            ? (Double(wordCount) / effectiveSpeakingSeconds) * 60.0
            : 0.0

        let powerPauseCount = pauseEvents.filter { $0.kind == .powerPause }.count
        let hesitationFreezeCount = pauseEvents.filter { $0.kind == .hesitationFreeze }.count

        let fillerCount = fillerMatches.count
        let fillersPerMinute = effectiveSpeakingSeconds > 0
            ? (Double(fillerCount) / effectiveSpeakingSeconds) * 60.0
            : 0.0

        var fillerBreakdown: [String: Int] = [:]
        for match in fillerMatches {
            fillerBreakdown[match.phrase, default: 0] += 1
        }

        let scoredWords = timedWords.filter { $0.confidence > 0 }
        let meanConfidence: Double?
        if scoredWords.isEmpty {
            meanConfidence = nil
        } else {
            let sum = scoredWords.reduce(0.0) { $0 + Double($1.confidence) }
            meanConfidence = sum / Double(scoredWords.count)
        }
        let lowConfidenceClusters = scoredWords.enumerated().compactMap { index, word in
            word.confidence < 0.65 ? index : nil
        }

        var seenMetrics = Set<MetricType>()
        let rawMetrics = activeMetrics.isEmpty ? coreAcousticMetrics : activeMetrics
        let metricsToEvaluate = rawMetrics.filter { seenMetrics.insert($0).inserted }
        var allScores: [MetricType: DimensionScore] = [:]

        allScores[.pace] = scorePace(overallWPM: overallWPM, peakRollingWPM: peakRollingWPM, wordCount: wordCount)
        let pauseResult = scorePausing(
            powerPauseCount: powerPauseCount,
            hesitationFreezeCount: hesitationFreezeCount,
            wordCount: wordCount,
            speakingSeconds: effectiveSpeakingSeconds
        )
        allScores[.pausing] = pauseResult
        allScores[.eloquence] = scoreEloquence(fillerCount: fillerCount, fillersPerMinute: fillersPerMinute)
        allScores[.intonation] = scoreIntonation(pitchSummary: pitchSummary)
        allScores[.wordChoice] = scoreWordChoice(hedgingCount: wordChoiceMatches.count, wordCount: wordCount)
        allScores[.articulation] = scoreArticulation(
            meanConfidence: meanConfidence,
            lowClusterCount: lowConfidenceClusters.count,
            wordCount: wordCount
        )
        allScores[.sentimentTone] = scoreSentimentTone(toneAlignmentScore: toneAlignmentScore)
        allScores[.talkTime] = scoreTalkTime(talkTimeRatio: talkTimeRatio)
        allScores[.inclusiveLanguage] = scoreInclusiveLanguage(flagCount: inclusiveMatches.count)

        // Progressive Metric Unlocking: only surface and average active dimensions.
        let filteredScores = metricsToEvaluate.compactMap { allScores[$0] }
        let compositeScore: Int
        if filteredScores.isEmpty {
            compositeScore = 0
        } else {
            let total = filteredScores.reduce(0) { $0 + $1.score }
            compositeScore = Int((Double(total) / Double(filteredScores.count)).rounded())
        }

        let topPriorityFix = filteredScores
            .filter { $0.needsAttention }
            .min { $0.score < $1.score }?
            .detailSummary

        let transcript = timedWords.map(\.text).joined(separator: " ")
        let timedWordsJSON = encodeTimedWords(timedWords)

        return SessionAnalysisResult(
            sessionID: sessionID,
            audioFilename: audioFilename,
            durationSeconds: durationSeconds,
            activeSpeakingSeconds: activeSpeakingSeconds,
            transcript: transcript,
            timedWords: timedWords,
            timedWordsJSON: timedWordsJSON,
            wpm: overallWPM,
            peakRollingWPM: peakRollingWPM,
            fillerCount: fillerCount,
            fillersPerMinute: fillersPerMinute,
            fillerBreakdown: fillerBreakdown,
            fillerMatches: fillerMatches,
            pauseScore: pauseResult.score,
            powerPauseCount: powerPauseCount,
            hesitationFreezeCount: hesitationFreezeCount,
            pauseEvents: pauseEvents,
            pitchSummary: pitchSummary,
            intonationSemitones: pitchSummary.semitoneStdDev,
            articulationConfidence: meanConfidence ?? 0.0,
            lowConfidenceClusters: lowConfidenceClusters,
            hedgingCount: wordChoiceMatches.count,
            wordChoiceMatches: wordChoiceMatches,
            inclusiveFlagCount: inclusiveMatches.count,
            inclusiveMatches: inclusiveMatches,
            talkTimeRatio: talkTimeRatio,
            toneAlignmentScore: toneAlignmentScore,
            dimensionScores: filteredScores,
            compositeScore: compositeScore,
            topPriorityFix: topPriorityFix
        )
    }

    // MARK: - Individual Dimension Scorers

    private static func scorePace(overallWPM: Double, peakRollingWPM: Double, wordCount: Int) -> DimensionScore {
        guard wordCount > 0 else {
            return DimensionScore(
                metric: .pace,
                score: 0,
                displayValue: "0 WPM",
                statusLabel: "No speech detected",
                needsAttention: true,
                detailSummary: "Speak for a few seconds so Pace can measure your words per minute."
            )
        }

        var score: Double = 100.0
        if overallWPM < 135.0 {
            score -= (135.0 - overallWPM) * 1.1
        } else if overallWPM > 150.0 {
            score -= (overallWPM - 150.0) * 1.25
        }

        if peakRollingWPM > 165.0 {
            score -= min(20.0, (peakRollingWPM - 165.0) * 0.6)
        }

        let clamped = clampScore(score)
        let roundedWPM = Int(overallWPM.rounded())
        let status: String
        let detail: String

        if overallWPM < 120 {
            status = "Too slow"
            detail = "Your pace averaged \(roundedWPM) WPM. Aim for 135–150 WPM to keep energy steady."
        } else if overallWPM > 160 || peakRollingWPM > 175 {
            status = "Rushing"
            detail = "Your pace averaged \(roundedWPM) WPM (peak \(Int(peakRollingWPM.rounded())) WPM). Slow down slightly between key points."
        } else if overallWPM >= 135 && overallWPM <= 150 && peakRollingWPM <= 165 {
            status = "Optimal"
            detail = "Steady \(roundedWPM) WPM right in the 135–150 WPM target zone."
        } else {
            status = "Good"
            detail = "Pace averaged \(roundedWPM) WPM; keep spikes under 165 WPM."
        }

        return DimensionScore(
            metric: .pace,
            score: clamped,
            displayValue: "\(roundedWPM) WPM",
            statusLabel: status,
            needsAttention: clamped < 80,
            detailSummary: detail
        )
    }

    private static func scorePausing(
        powerPauseCount: Int,
        hesitationFreezeCount: Int,
        wordCount: Int,
        speakingSeconds: TimeInterval
    ) -> DimensionScore {
        guard wordCount > 0 else {
            return DimensionScore(
                metric: .pausing,
                score: 0,
                displayValue: "0 pauses",
                statusLabel: "No speech",
                needsAttention: true,
                detailSummary: "Add deliberate 300–1200ms pauses after key phrases."
            )
        }

        // Target ~1 power pause per 4–6 seconds of active speech (or 1 per ~10 words minimum).
        let expectedPowerPauses = max(1.0, speakingSeconds / 5.0)
        let ratio = min(1.2, Double(powerPauseCount) / expectedPowerPauses)
        var score = 60.0 + (min(1.0, ratio) * 40.0)
        score -= Double(hesitationFreezeCount) * 12.0

        let clamped = clampScore(score)
        let status = hesitationFreezeCount > 0
            ? "\(hesitationFreezeCount) freeze\(hesitationFreezeCount == 1 ? "" : "s")"
            : (powerPauseCount > 0 ? "\(powerPauseCount) power pause\(powerPauseCount == 1 ? "" : "s")" : "No pauses")

        let detail: String
        if hesitationFreezeCount > 0 {
            detail = "Detected \(hesitationFreezeCount) hesitation freeze(s) >2s. Replace long stalls with crisp 0.5s breaths."
        } else if powerPauseCount == 0 {
            detail = "No 300–1200ms power pauses detected. Pause briefly after key claims for emphasis."
        } else {
            detail = "Used \(powerPauseCount) strategic power pause(s) without long hesitation freezes."
        }

        return DimensionScore(
            metric: .pausing,
            score: clamped,
            displayValue: "\(powerPauseCount) power",
            statusLabel: status,
            needsAttention: clamped < 80,
            detailSummary: detail
        )
    }

    private static func scoreEloquence(fillerCount: Int, fillersPerMinute: Double) -> DimensionScore {
        let score: Double
        if fillersPerMinute <= 1.5 {
            score = 100.0 - (fillersPerMinute * 6.0)
        } else {
            score = 91.0 - ((fillersPerMinute - 1.5) * 12.0)
        }

        let clamped = clampScore(score)
        let formattedRate = String(format: "%.1f/min", fillersPerMinute)
        let status = fillerCount == 0 ? "Clean" : (fillersPerMinute < 1.5 ? "On target" : "Needs cleanup")
        let detail = fillerCount == 0
            ? "Zero filler words detected."
            : "Detected \(fillerCount) filler(s) (\(formattedRate)). Replace them with a silent 0.4s pause."

        return DimensionScore(
            metric: .eloquence,
            score: clamped,
            displayValue: formattedRate,
            statusLabel: status,
            needsAttention: clamped < 85,
            detailSummary: detail
        )
    }

    private static func scoreIntonation(pitchSummary: PitchSummary) -> DimensionScore {
        guard pitchSummary.voicedFrameCount >= 5 else {
            return DimensionScore(
                metric: .intonation,
                score: 70,
                displayValue: "0.0 st",
                statusLabel: "Limited audio",
                needsAttention: false,
                detailSummary: "Speak slightly louder or longer for full vocal pitch range analysis."
            )
        }

        let st = pitchSummary.semitoneStdDev
        var score: Double
        if st >= 2.5 {
            score = 90.0 + min(10.0, (st - 2.5) * 4.0)
        } else {
            score = 45.0 + (st / 2.5) * 45.0
        }

        // Penalize repeated uptalk on statement endings.
        score -= Double(pitchSummary.uptalkCount) * 6.0
        if pitchSummary.downwardEndingRatio >= 0.7 {
            score += 4.0
        }

        let clamped = clampScore(score)
        let formatted = String(format: "%.1f st", st)
        let status = st < 2.0 ? "Monotone" : (pitchSummary.uptalkCount > 1 ? "Uptalk" : "Expressive")
        let detail: String
        if st < 2.5 {
            detail = "Pitch variation was \(formatted) (target ≥ 2.5 semitones). Lean into key words for contrast."
        } else if pitchSummary.uptalkCount > 0 {
            detail = "Good pitch range (\(formatted)), with \(pitchSummary.uptalkCount) upward statement ending(s). Drop pitch at periods."
        } else {
            detail = "Expressive \(formatted) vocal range with assertive downward endings."
        }

        return DimensionScore(
            metric: .intonation,
            score: clamped,
            displayValue: formatted,
            statusLabel: status,
            needsAttention: clamped < 80,
            detailSummary: detail
        )
    }

    private static func scoreWordChoice(hedgingCount: Int, wordCount: Int) -> DimensionScore {
        guard wordCount > 0 else {
            return DimensionScore(
                metric: .wordChoice,
                score: 100,
                displayValue: "0 hedges",
                statusLabel: "Clean",
                needsAttention: false,
                detailSummary: "No hedging qualifiers detected."
            )
        }

        let hedgesPer100 = (Double(hedgingCount) / Double(wordCount)) * 100.0
        let score = clampScore(100.0 - (hedgesPer100 * 12.0) - Double(hedgingCount) * 4.0)
        let status = hedgingCount == 0 ? "Authoritative" : "\(hedgingCount) hedge\(hedgingCount == 1 ? "" : "s")"
        let detail = hedgingCount == 0
            ? "Zero hedging qualifiers detected—direct, confident phrasing."
            : "Detected \(hedgingCount) hedging qualifier(s) (e.g., \"kind of\", \"maybe\", \"just\"). State claims directly."

        return DimensionScore(
            metric: .wordChoice,
            score: score,
            displayValue: "\(hedgingCount) hedges",
            statusLabel: status,
            needsAttention: score < 85,
            detailSummary: detail
        )
    }

    private static func scoreArticulation(
        meanConfidence: Double?,
        lowClusterCount: Int,
        wordCount: Int
    ) -> DimensionScore {
        guard wordCount > 0 else {
            return DimensionScore(
                metric: .articulation,
                score: 0,
                displayValue: "0%",
                statusLabel: "No speech",
                needsAttention: true,
                detailSummary: "Speak clearly toward the microphone to measure consonant clarity."
            )
        }

        guard let meanConfidence else {
            return DimensionScore(
                metric: .articulation,
                score: 80,
                displayValue: "Partial",
                statusLabel: "Partial audio",
                needsAttention: false,
                detailSummary: "Speech ended before final confidence scores arrived. Hold 0.5s after finishing for full clarity metrics."
            )
        }

        var score = meanConfidence * 100.0
        if meanConfidence >= 0.85 {
            score = max(score, 88.0)
        }
        score -= Double(lowClusterCount) * 2.5

        let clamped = clampScore(score)
        let percent = Int((meanConfidence * 100.0).rounded())
        let status = meanConfidence >= 0.85 ? "Crisp" : "Muffled"
        let detail = lowClusterCount == 0
            ? "Mean speech clarity \(percent)% (target ≥ 85%)."
            : "Mean clarity \(percent)% with \(lowClusterCount) low-confidence word(s) (<65%). Enunciate final consonants."

        return DimensionScore(
            metric: .articulation,
            score: clamped,
            displayValue: "\(percent)%",
            statusLabel: status,
            needsAttention: clamped < 80,
            detailSummary: detail
        )
    }

    private static func scoreSentimentTone(toneAlignmentScore: Int?) -> DimensionScore {
        let score = clampScore(Double(toneAlignmentScore ?? 80))
        let status = toneAlignmentScore == nil ? "Pending AI" : (score >= 80 ? "Aligned" : "Off-tone")
        let detail = toneAlignmentScore == nil
            ? "AI Coach tone alignment will refine this score after review."
            : "Tone aligned \(score)% with your target delivery register."

        return DimensionScore(
            metric: .sentimentTone,
            score: score,
            displayValue: "\(score)%",
            statusLabel: status,
            needsAttention: toneAlignmentScore != nil && score < 80,
            detailSummary: detail
        )
    }

    private static func scoreTalkTime(talkTimeRatio: Double?) -> DimensionScore {
        guard let ratio = talkTimeRatio else {
            return DimensionScore(
                metric: .talkTime,
                score: 80,
                displayValue: "Solo",
                statusLabel: "Solo drill",
                needsAttention: false,
                detailSummary: "Talk-time balance is scored during two-way Convo Roleplay drills."
            )
        }

        let percent = Int((ratio * 100.0).rounded())
        let deviation: Double
        if ratio < 0.45 {
            deviation = (0.45 - ratio) * 100.0
        } else if ratio > 0.55 {
            deviation = (ratio - 0.55) * 100.0
        } else {
            deviation = 0
        }
        let score = clampScore(100.0 - deviation * 2.2)
        let status = (0.45...0.55).contains(ratio) ? "Balanced" : (ratio < 0.45 ? "Too brief" : "Over-talking")
        let detail = "Your speaking share was \(percent)% (target 45%–55% in balanced conversations)."

        return DimensionScore(
            metric: .talkTime,
            score: score,
            displayValue: "\(percent)%",
            statusLabel: status,
            needsAttention: score < 80,
            detailSummary: detail
        )
    }

    private static func scoreInclusiveLanguage(flagCount: Int) -> DimensionScore {
        let score = clampScore(100.0 - Double(flagCount) * 20.0)
        let status = flagCount == 0 ? "Inclusive" : "\(flagCount) flagged"
        let detail = flagCount == 0
            ? "Zero exclusionary or dated terms detected."
            : "Found \(flagCount) term(s) with modern neutral alternatives."

        return DimensionScore(
            metric: .inclusiveLanguage,
            score: score,
            displayValue: "\(flagCount) flags",
            statusLabel: status,
            needsAttention: flagCount > 0,
            detailSummary: detail
        )
    }

    // MARK: - Helpers

    private static func clampScore(_ value: Double) -> Int {
        Int(min(100.0, max(0.0, value.rounded())))
    }

    private static func encodeTimedWords(_ words: [TimedWord]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(words),
              let json = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return json
    }
}
