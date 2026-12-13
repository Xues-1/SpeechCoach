import Foundation

// MARK: - Curriculum & Onboarding Enums

/// User's primary speaking context selected during onboarding.
enum PracticeContext: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case work
    case school
    case personalGrowth

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .work: return "Work"
        case .school: return "School"
        case .personalGrowth: return "Personal Growth"
        }
    }

    var subtitle: String {
        switch self {
        case .work: return "Meetings, executive presence, and stakeholder pitches"
        case .school: return "Class presentations, seminar discussions, and debates"
        case .personalGrowth: return "Everyday confidence, storytelling, and social ease"
        }
    }

    var systemImage: String {
        switch self {
        case .work: return "briefcase.fill"
        case .school: return "graduationcap.fill"
        case .personalGrowth: return "sparkles"
        }
    }
}

/// Primary goal track shaping composite weights and focus.
enum GoalTrack: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case confidence
    case publicSpeaking
    case impromptu

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .confidence: return "Confidence & Self-Assurance"
        case .publicSpeaking: return "Public Speaking & Presentations"
        case .impromptu: return "Impromptu & Interviews"
        }
    }

    var shortTitle: String {
        switch self {
        case .confidence: return "Confidence"
        case .publicSpeaking: return "Public Speaking"
        case .impromptu: return "Impromptu"
        }
    }

    var focusSummary: String {
        switch self {
        case .confidence: return "Eliminate hedging, ground pitch endings, and hold calm silence."
        case .publicSpeaking: return "Lock into 145 WPM pacing, power pauses, and keynote cadence."
        case .impromptu: return "Replace fillers with silent breaths and structure PREP/STAR answers."
        }
    }

    var bossNodeSummary: String {
        switch self {
        case .confidence: return "2-minute Convos negotiation with >=50% Talk Time and zero hedging."
        case .publicSpeaking: return "3-minute Digital Notecards keynote + rapid audience Q&A."
        case .impromptu: return "3-turn Convos mock interview with follow-up curveball questions."
        }
    }

    var systemImage: String {
        switch self {
        case .confidence: return "shield.checkered"
        case .publicSpeaking: return "person.wave.2.fill"
        case .impromptu: return "bolt.fill"
        }
    }
}

/// AI coaching personality tone.
enum CoachTone: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case supportive
    case balanced
    case challenging

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .supportive: return "Supportive"
        case .balanced: return "Balanced"
        case .challenging: return "Challenging"
        }
    }

    var description: String {
        switch self {
        case .supportive: return "Encouraging reinforcement first, followed by one gentle fix."
        case .balanced: return "Direct, objective feedback pairing wins with clear next steps."
        case .challenging: return "High-bar executive critique focused on precision and authority."
        }
    }

    var systemImage: String {
        switch self {
        case .supportive: return "heart.fill"
        case .balanced: return "scale.3d"
        case .challenging: return "flame.fill"
        }
    }
}

/// Format of a practice exercise or curriculum node.
enum DrillType: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case warmUp
    case scriptedRead
    case impromptu
    case notecards
    case convoRoleplay
    case studio

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .warmUp: return "Warm-Up"
        case .scriptedRead: return "Scripted Read"
        case .impromptu: return "Impromptu"
        case .notecards: return "Notecards"
        case .convoRoleplay: return "Convos Roleplay"
        case .studio: return "Freeform Studio"
        }
    }

    var systemImage: String {
        switch self {
        case .warmUp: return "wind"
        case .scriptedRead: return "text.quote"
        case .impromptu: return "sparkles"
        case .notecards: return "rectangle.stack.fill"
        case .convoRoleplay: return "bubble.left.and.bubble.right.fill"
        case .studio: return "mic.fill"
        }
    }
}

/// Selected AI coaching backend tier.
enum CoachBackend: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case appleIntelligence
    case geminiCloud
    case localOnly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .appleIntelligence: return "Apple Intelligence (On-Device)"
        case .geminiCloud: return "Gemini 2.5 Flash (Optional Key)"
        case .localOnly: return "Local NLP + Acoustic DSP"
        }
    }
}

// MARK: - Studio Launch Request

/// Lightweight value payload passed from SkillPathView / LessonDetailSheet into Studio.
struct DrillLaunchRequest: Identifiable, Hashable, Sendable {
    let id: String
    let lessonID: String?
    let title: String
    let subtitle: String
    let cueText: String
    let promptText: String
    let targetDurationSeconds: Int
    let drillType: DrillType
    let activeMetrics: [MetricType]
    let passingScore: Int
    let isLocked: Bool
    let bestScore: Int?
    let unitNumber: Int?

    init(
        id: String,
        lessonID: String? = nil,
        title: String,
        subtitle: String,
        cueText: String,
        promptText: String,
        targetDurationSeconds: Int,
        drillType: DrillType,
        activeMetrics: [MetricType],
        passingScore: Int = 75,
        isLocked: Bool = false,
        bestScore: Int? = nil,
        unitNumber: Int? = nil
    ) {
        self.id = id
        self.lessonID = lessonID
        self.title = title
        self.subtitle = subtitle
        self.cueText = cueText
        self.promptText = promptText
        self.targetDurationSeconds = targetDurationSeconds
        self.drillType = drillType
        self.activeMetrics = activeMetrics
        self.passingScore = passingScore
        self.isLocked = isLocked
        self.bestScore = bestScore
        self.unitNumber = unitNumber
    }

    @MainActor
    init(lesson: LessonNode) {
        self.id = lesson.id
        self.lessonID = lesson.id
        self.title = lesson.title
        self.subtitle = lesson.subtitle
        self.cueText = lesson.cueText
        self.promptText = lesson.promptText
        self.targetDurationSeconds = lesson.targetDurationSeconds
        self.drillType = lesson.drillType
        self.activeMetrics = lesson.activeMetrics
        self.passingScore = lesson.passingScore
        self.isLocked = !lesson.isUnlocked
        self.bestScore = lesson.bestScore
        self.unitNumber = lesson.unitNumber
    }

    init(warmUp: WarmUpExercise) {
        self.id = warmUp.id
        self.lessonID = nil
        self.title = warmUp.title
        self.subtitle = warmUp.subtitle
        self.cueText = warmUp.cueText
        self.promptText = warmUp.promptText
        self.targetDurationSeconds = warmUp.targetDurationSeconds
        self.drillType = .warmUp
        self.activeMetrics = [.pace, .pausing]
        self.passingScore = 75
        self.isLocked = false
        self.bestScore = nil
        self.unitNumber = nil
    }

    init(adaptiveFocus: AdaptiveFocusDrill) {
        self.id = adaptiveFocus.id
        self.lessonID = nil
        self.title = adaptiveFocus.title
        self.subtitle = adaptiveFocus.subtitle
        self.cueText = adaptiveFocus.cueText
        self.promptText = adaptiveFocus.promptText
        self.targetDurationSeconds = adaptiveFocus.targetDurationSeconds
        self.drillType = adaptiveFocus.drillType
        var seen = Set<MetricType>()
        self.activeMetrics = [adaptiveFocus.weakestMetric, .pace, .pausing].filter { seen.insert($0).inserted }
        self.passingScore = 75
        self.isLocked = false
        self.bestScore = nil
        self.unitNumber = nil
    }
}
