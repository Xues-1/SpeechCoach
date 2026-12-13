import Foundation
import SwiftData

/// Persistent learner profile, habit anchor, streak state, and coaching preferences.
@Model
final class UserProfile {
    var id: UUID
    var context: PracticeContext
    var selectedTrack: GoalTrack
    var baselineConfidence: Int
    var baselineSessionID: UUID?
    var coachTone: CoachTone
    var preferredCoachBackend: CoachBackend
    var preferredReminderHour: Int
    var preferredReminderMinute: Int
    var currentStreak: Int
    var lastPracticeDate: Date?
    var totalXP: Int
    var customFillerWords: [String]
    var hasCompletedOnboarding: Bool

    init(
        id: UUID = UUID(),
        context: PracticeContext = .work,
        selectedTrack: GoalTrack = .confidence,
        baselineConfidence: Int = 3,
        baselineSessionID: UUID? = nil,
        coachTone: CoachTone = .balanced,
        preferredCoachBackend: CoachBackend = .appleIntelligence,
        preferredReminderHour: Int = 8,
        preferredReminderMinute: Int = 30,
        currentStreak: Int = 0,
        lastPracticeDate: Date? = nil,
        totalXP: Int = 0,
        customFillerWords: [String] = [],
        hasCompletedOnboarding: Bool = false
    ) {
        self.id = id
        self.context = context
        self.selectedTrack = selectedTrack
        self.baselineConfidence = min(5, max(1, baselineConfidence))
        self.baselineSessionID = baselineSessionID
        self.coachTone = coachTone
        self.preferredCoachBackend = preferredCoachBackend
        self.preferredReminderHour = preferredReminderHour
        self.preferredReminderMinute = preferredReminderMinute
        self.currentStreak = currentStreak
        self.lastPracticeDate = lastPracticeDate
        self.totalXP = totalXP
        self.customFillerWords = customFillerWords
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }
}
