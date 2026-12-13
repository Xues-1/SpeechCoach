import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

enum AppleCoachError: Error, LocalizedError, Sendable {
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let reason):
            return reason
        }
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
private struct RhetoricAuditOutput {
    @Guide(description: "Indices of candidate fillers that are true verbal disfluencies, excluding valid grammar.")
    var verifiedFillerIndices: [Int]

    @Guide(description: "Exact hedging or self-minimizing phrases found in the transcript.")
    var hedgingPhrases: [String]

    @Guide(description: "Tone alignment score from 0 to 100 against the drill goal.", .range(0...100))
    var toneAlignmentScore: Int

    @Guide(description: "The single highest-leverage vocal or structural fix for the user's immediate retry.")
    var topPriorityFix: String

    @Guide(description: "Concise 2-3 sentence coaching critique matching the requested coach tone.")
    var rhetoricFeedback: String

    @Guide(description: "A tighter, higher-impact rewrite of the speaker's exact idea.")
    var modelRevision: String
}

@available(iOS 26.0, *)
@Generable
private struct AdaptiveDrillOutput {
    @Guide(description: "Short 3-5 word title for the targeted 60-second drill.")
    var title: String

    @Guide(description: "One-sentence vocal or structural coaching cue.")
    var cueText: String

    @Guide(description: "A 60-90 second speaking prompt for the user to deliver.")
    var promptText: String
}

@available(iOS 26.0, *)
@Generable
private struct NotecardOutlineOutput {
    @Guide(description: "3 to 5 concise, glanceable speaker cue cards with bullet points.")
    var cards: [String]
}
#endif

/// Tier 1 default on-device AI coach powered by iOS 26 `FoundationModels`.
/// Isolated as an `actor` so `LanguageModelSession` never crosses concurrency boundaries.
actor AppleFoundationCoach: CoachEngineProtocol {
    nonisolated let backend: CoachBackend = .appleIntelligence

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private var prewarmedAuditSession: LanguageModelSession?
    #endif

    func isAvailable() async -> Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                return true
            }
        }
        #endif
        return false
    }

    func availabilityDescription() -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return "Available (On-Device)"
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible:
                    return "Unavailable (Device not eligible)"
                case .appleIntelligenceNotEnabled:
                    return "Disabled in iOS Settings"
                case .modelNotReady:
                    return "Downloading on-device model..."
                @unknown default:
                    return "Unavailable"
                }
            }
        }
        #endif
        return "Requires iOS 26 Apple Intelligence"
    }

    func prewarm() async {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { return }
            let session = LanguageModelSession(
                instructions: "You are an executive speech coach giving concise, actionable vocal and rhetorical feedback."
            )
            session.prewarm()
            prewarmedAuditSession = session
        }
        #endif
    }

    func auditSession(_ request: RhetoricAuditRequest) async throws -> RhetoricAuditResult {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else {
                throw AppleCoachError.unavailable(availabilityDescription())
            }

            let session = prewarmedAuditSession ?? LanguageModelSession(
                instructions: "You are an executive speech coach giving concise, actionable vocal and rhetorical feedback."
            )
            prewarmedAuditSession = nil

            let candidateWords = request.analysis.timedWords.enumerated().compactMap { idx, word -> String? in
                guard word.flags.contains(.filler) || word.flags.contains(.hedging) else { return nil }
                return "\(idx):\"\(word.text)\""
            }.joined(separator: ", ")

            let prompt = """
            Drill: \(request.drillTitle)
            Goal Cue: \(request.drillCue)
            Coach Tone: \(request.coachTone.displayName) (\(request.coachTone.description))
            Goal Track: \(request.goalTrack.displayName)
            Metrics: WPM \(Int(request.analysis.wpm.rounded())), Fillers \(request.analysis.fillerCount), Power Pauses \(request.analysis.powerPauseCount), Pitch Spread \(String(format: "%.1f", request.analysis.intonationSemitones)) st, Hedges \(request.analysis.hedgingCount).
            Candidate Flagged Words: [\(candidateWords)]
            Transcript: "\(request.analysis.transcript)"

            Audit the delivery, return verified filler indices, exact hedging phrases, a 0-100 tone alignment score, one top priority fix, a 2-3 sentence critique matching \(request.coachTone.displayName) tone, and a tighter rewrite of the speaker's exact idea.
            """

            let response = try await session.respond(to: prompt, generating: RhetoricAuditOutput.self)
            let output = response.content

            return RhetoricAuditResult(
                verifiedFillerIndices: output.verifiedFillerIndices,
                hedgingPhrases: output.hedgingPhrases,
                toneAlignmentScore: min(100, max(0, output.toneAlignmentScore)),
                topPriorityFix: output.topPriorityFix,
                rhetoricFeedback: output.rhetoricFeedback,
                modelRevision: output.modelRevision,
                backendUsed: .appleIntelligence
            )
        }
        #endif
        throw AppleCoachError.unavailable("Apple Intelligence requires iOS 26 FoundationModels.")
    }

    func generateConvoReply(_ request: ConvoTurnRequest) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else {
                throw AppleCoachError.unavailable(availabilityDescription())
            }

            let session = LanguageModelSession(instructions: request.systemPrompt)
            let recentHistory = request.history.suffix(6).map { msg in
                "\(msg.role == .user ? "Speaker" : request.personaName): \(msg.text)"
            }.joined(separator: "\n")

            let prompt = """
            Conversation so far:
            \(recentHistory)
            Speaker just said: "\(request.latestUserTranscript)"

            Respond in character under 2 concise sentences.
            """

            let response = try await session.respond(to: prompt)
            return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        #endif
        throw AppleCoachError.unavailable("Apple Intelligence requires iOS 26 FoundationModels.")
    }

    func generateAdaptiveDrill(weakestMetric: MetricType, track: GoalTrack) async throws -> GeneratedDrillSpec {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else {
                throw AppleCoachError.unavailable(availabilityDescription())
            }

            let session = LanguageModelSession(
                instructions: "You design focused 60-second speaking drills for professionals."
            )
            let prompt = """
            Weakest Dimension: \(weakestMetric.displayName) (Target: \(weakestMetric.targetDescription))
            Goal Track: \(track.displayName)
            Generate a fresh, practical 60-second drill targeting \(weakestMetric.displayName).
            """

            let response = try await session.respond(to: prompt, generating: AdaptiveDrillOutput.self)
            let output = response.content
            return GeneratedDrillSpec(
                title: output.title,
                cueText: output.cueText,
                promptText: output.promptText
            )
        }
        #endif
        throw AppleCoachError.unavailable("Apple Intelligence requires iOS 26 FoundationModels.")
    }

    func generateNotecardOutline(topic: String) async throws -> [String] {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else {
                throw AppleCoachError.unavailable(availabilityDescription())
            }

            let session = LanguageModelSession(
                instructions: "You turn presentation topics into 3 to 5 glanceable speaker cue cards."
            )
            let prompt = """
            Topic: \(topic)
            Create 3 to 5 short speaker cue cards (each 2-3 crisp bullet points, no full paragraphs) for live rehearsal.
            """

            let response = try await session.respond(to: prompt, generating: NotecardOutlineOutput.self)
            return response.content.cards.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
        #endif
        throw AppleCoachError.unavailable("Apple Intelligence requires iOS 26 FoundationModels.")
    }
}
