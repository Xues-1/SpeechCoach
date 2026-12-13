import Foundation

/// Routes AI coaching requests across Tier 1 (`AppleFoundationCoach`), Tier 2 (`GeminiCoachService`),
/// and Tier 3 (`LocalNLPCoach`) without ever silently calling cloud APIs.
actor CoachRouterService {
    private let appleCoach = AppleFoundationCoach()
    private let geminiCoach = GeminiCoachService()
    private let localCoach = LocalNLPCoach()

    func appleIntelligenceStatus() async -> String {
        await appleCoach.availabilityDescription()
    }

    func testGeminiConnection() async -> Result<String, Error> {
        await geminiCoach.testConnection()
    }

    func prewarm(preferred: CoachBackend) async {
        switch preferred {
        case .appleIntelligence, .geminiCloud:
            await appleCoach.prewarm()
        case .localOnly:
            break
        }
    }

    func auditSession(_ request: RhetoricAuditRequest, preferred: CoachBackend) async -> RhetoricAuditResult {
        for engine in fallbackChain(for: preferred) {
            guard await engine.isAvailable() else { continue }
            if let result = try? await engine.auditSession(request) {
                return result
            }
        }
        return (try? await localCoach.auditSession(request)) ?? RhetoricAuditResult(
            verifiedFillerIndices: [],
            hedgingPhrases: [],
            toneAlignmentScore: 80,
            topPriorityFix: request.analysis.topPriorityFix ?? "Keep a steady 145 WPM pace with deliberate pauses.",
            rhetoricFeedback: "Completed \(request.drillTitle) at \(Int(request.analysis.wpm.rounded())) WPM.",
            modelRevision: request.analysis.transcript,
            backendUsed: .localOnly
        )
    }

    func generateConvoReply(
        _ request: ConvoTurnRequest,
        preferred: CoachBackend
    ) async -> (reply: String, backendUsed: CoachBackend) {
        for engine in fallbackChain(for: preferred) {
            guard await engine.isAvailable() else { continue }
            if let reply = try? await engine.generateConvoReply(request), !reply.isEmpty {
                return (reply, engine.backend)
            }
        }
        let fallback = (try? await localCoach.generateConvoReply(request))
            ?? "Tell me more about the specific outcome you want to achieve."
        return (fallback, .localOnly)
    }

    func generateAdaptiveDrill(
        weakestMetric: MetricType,
        track: GoalTrack,
        preferred: CoachBackend
    ) async -> GeneratedDrillSpec {
        for engine in fallbackChain(for: preferred) {
            guard await engine.isAvailable() else { continue }
            if let spec = try? await engine.generateAdaptiveDrill(weakestMetric: weakestMetric, track: track) {
                return spec
            }
        }
        return (try? await localCoach.generateAdaptiveDrill(weakestMetric: weakestMetric, track: track))
            ?? GeneratedDrillSpec(
                title: "Daily Focus Drill",
                cueText: weakestMetric.targetDescription,
                promptText: "Speak for 60 seconds with clear pacing and calm pauses."
            )
    }

    func generateNotecardOutline(topic: String, preferred: CoachBackend) async -> [String] {
        for engine in fallbackChain(for: preferred) {
            guard await engine.isAvailable() else { continue }
            if let cards = try? await engine.generateNotecardOutline(topic: topic), !cards.isEmpty {
                return cards
            }
        }
        return (try? await localCoach.generateNotecardOutline(topic: topic)) ?? []
    }

    private func fallbackChain(for preferred: CoachBackend) -> [any CoachEngineProtocol] {
        switch preferred {
        case .appleIntelligence:
            return [appleCoach, localCoach]
        case .geminiCloud:
            return [geminiCoach, appleCoach, localCoach]
        case .localOnly:
            return [localCoach]
        }
    }
}
