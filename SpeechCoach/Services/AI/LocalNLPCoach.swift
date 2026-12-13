import Foundation
import NaturalLanguage

/// Tier 3 always-on offline coach using Apple's `NaturalLanguage` (`NLTagger`) and deterministic rhetoric rules.
struct LocalNLPCoach: CoachEngineProtocol {
    let backend: CoachBackend = .localOnly

    func isAvailable() async -> Bool {
        true
    }

    func prewarm() async {}

    func auditSession(_ request: RhetoricAuditRequest) async throws -> RhetoricAuditResult {
        let analysis = request.analysis
        let verifiedFillers = verifyFillersWithNLTagger(words: analysis.timedWords)
        let hedgingPhrases = Array(Set(analysis.wordChoiceMatches.map(\.phrase))).sorted()

        let wpm = Int(analysis.wpm.rounded())
        let toneScore = computeToneAlignmentScore(analysis: analysis)
        let priorityFix = analysis.topPriorityFix ?? fallbackPriorityFix(for: analysis)

        let feedback: String
        switch request.coachTone {
        case .supportive:
            feedback = "Nice work completing \(request.drillTitle) at \(wpm) WPM with \(analysis.powerPauseCount) power pauses. Your message landed clearly; tightening \(analysis.fillerCount) filler(s) and \(analysis.hedgingCount) hedge(s) will make your next take even stronger."
        case .balanced:
            feedback = "Delivered \(wpm) WPM with \(analysis.fillerCount) filler(s), \(analysis.powerPauseCount) power pauses, and \(String(format: "%.1f", analysis.intonationSemitones)) st pitch range. Next priority: \(priorityFix)"
        case .challenging:
            feedback = "Pace averaged \(wpm) WPM with \(analysis.fillerCount) disfluencies and \(analysis.hedgingCount) hedging qualifiers. Cut every qualifier and replace fillers with crisp 0.5s silence."
        }

        let cleanedTokens = analysis.timedWords
            .filter { !$0.flags.contains(.filler) && !$0.flags.contains(.hedging) }
            .map(\.text)

        let revision: String
        if cleanedTokens.isEmpty {
            revision = "Lead with your core claim in one crisp sentence, pause for half a second, and land your conclusion with downward authority."
        } else {
            revision = cleanedTokens.joined(separator: " ")
        }

        return RhetoricAuditResult(
            verifiedFillerIndices: verifiedFillers,
            hedgingPhrases: hedgingPhrases,
            toneAlignmentScore: toneScore,
            topPriorityFix: priorityFix,
            rhetoricFeedback: feedback,
            modelRevision: revision,
            backendUsed: .localOnly
        )
    }

    func generateConvoReply(_ request: ConvoTurnRequest) async throws -> String {
        let turnIndex = request.history.filter { $0.role == .assistant }.count
        let persona = request.personaName.lowercased()

        if persona.contains("hiring") {
            let prompts = [
                "Walk me through a concrete obstacle you hit in that situation. What measurable outcome did your action produce?",
                "What would you do differently if that deadline were cut in half? Give me the exact trade-off.",
                "How did you align stakeholders who disagreed with your approach?"
            ]
            return prompts[turnIndex % prompts.count]
        } else if persona.contains("stakeholder") {
            let prompts = [
                "That timeline sounds optimistic. Which deliverable slips if engineering capacity drops by 20%?",
                "Why should we fund this quarter instead of deferring to Q3? Give me the ROI in one sentence.",
                "What is the biggest operational risk you haven't priced in yet?"
            ]
            return prompts[turnIndex % prompts.count]
        } else if persona.contains("audience") {
            let prompts = [
                "If I remember only one takeaway from your talk tomorrow, what should it be?",
                "How does that apply to a small team without a dedicated budget?",
                "What surprised you most when you tested this in practice?"
            ]
            return prompts[turnIndex % prompts.count]
        } else {
            let prompts = [
                "That sounds exciting! What got you started on that project?",
                "What has been the most rewarding part of building it so far?",
                "Who is it helping the most right now?"
            ]
            return prompts[turnIndex % prompts.count]
        }
    }

    func generateAdaptiveDrill(weakestMetric: MetricType, track: GoalTrack) async throws -> GeneratedDrillSpec {
        GeneratedDrillSpec(
            title: "Targeted \(weakestMetric.displayName) Reset",
            cueText: "Focus on: \(weakestMetric.targetDescription)",
            promptText: "Deliver a 60-second update for \(track.shortTitle) while holding \(weakestMetric.displayName.lowercased()) steady."
        )
    }

    func generateNotecardOutline(topic: String) async throws -> [String] {
        let cleanTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = cleanTopic.isEmpty ? "Core Topic" : cleanTopic
        return [
            "Hook — \(label)\n• State why this matters now\n• One crisp takeaway",
            "Evidence & Story\n• One concrete metric or example\n• Pause 0.5s after key number",
            "Close & Next Step\n• Restate recommendation directly\n• Drop pitch on final word"
        ]
    }

    // MARK: - NLTagger Helpers

    private func verifyFillersWithNLTagger(words: [TimedWord]) -> [Int] {
        let transcript = words.map(\.text).joined(separator: " ")
        guard !transcript.isEmpty else { return [] }

        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = transcript

        var likeVerbsOrPreps = Set<Int>()
        var currentWordIdx = 0
        tagger.enumerateTags(in: transcript.startIndex..<transcript.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitWhitespace, .omitPunctuation]) { tag, range in
            let token = String(transcript[range]).lowercased()
            if token == "like", let tag, (tag == .verb || tag == .preposition) {
                likeVerbsOrPreps.insert(currentWordIdx)
            }
            currentWordIdx += 1
            return true
        }

        return words.enumerated().compactMap { index, word in
            guard word.flags.contains(.filler) else { return nil }
            if word.normalizedText == "like" && likeVerbsOrPreps.contains(index) {
                return nil
            }
            return index
        }
    }

    private func computeToneAlignmentScore(analysis: SessionAnalysisResult) -> Int {
        var score = 88.0
        score -= Double(analysis.hedgingCount) * 6.0
        score -= Double(analysis.fillerCount) * 2.5
        if analysis.intonationSemitones < 2.0 {
            score -= 8.0
        }
        return Int(min(100.0, max(45.0, score.rounded())))
    }

    private func fallbackPriorityFix(for analysis: SessionAnalysisResult) -> String {
        if analysis.fillerCount > 2 {
            return "Trade your top filler word for a calm 0.5-second silent pause."
        }
        if analysis.hedgingCount > 0 {
            return "Cut hedging qualifiers (like \"just\" or \"maybe\") and state your claim directly."
        }
        if analysis.wpm > 160 {
            return "Ease back toward 145 WPM and pause briefly at clause boundaries."
        }
        return "Maintain your 145 WPM pocket and land sentence endings with downward pitch."
    }
}
