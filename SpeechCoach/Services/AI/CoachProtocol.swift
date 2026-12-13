import Foundation

// MARK: - AI Coaching Request & Response Types

struct RhetoricAuditRequest: Sendable {
    let drillTitle: String
    let drillCue: String
    let coachTone: CoachTone
    let goalTrack: GoalTrack
    let analysis: SessionAnalysisResult
}

struct RhetoricAuditResult: Sendable {
    let verifiedFillerIndices: [Int]
    let hedgingPhrases: [String]
    let toneAlignmentScore: Int
    let topPriorityFix: String
    let rhetoricFeedback: String
    let modelRevision: String
    let backendUsed: CoachBackend
}

enum ConvoRole: String, Codable, Sendable {
    case user
    case assistant
}

struct ConvoMessage: Identifiable, Codable, Sendable, Hashable {
    let id: UUID
    let role: ConvoRole
    let text: String
    let timestamp: Date

    init(id: UUID = UUID(), role: ConvoRole, text: String, timestamp: Date = Date()) {
        self.id = id
        self.role = role
        self.text = text
        self.timestamp = timestamp
    }
}

struct ConvoTurnRequest: Sendable {
    let personaName: String
    let systemPrompt: String
    let history: [ConvoMessage]
    let latestUserTranscript: String
}

struct GeneratedDrillSpec: Sendable {
    let title: String
    let cueText: String
    let promptText: String
}

// MARK: - Unified Coach Protocol

protocol CoachEngineProtocol: Sendable {
    var backend: CoachBackend { get }

    func isAvailable() async -> Bool
    func prewarm() async
    func auditSession(_ request: RhetoricAuditRequest) async throws -> RhetoricAuditResult
    func generateConvoReply(_ request: ConvoTurnRequest) async throws -> String
    func generateAdaptiveDrill(weakestMetric: MetricType, track: GoalTrack) async throws -> GeneratedDrillSpec
    func generateNotecardOutline(topic: String) async throws -> [String]
}
