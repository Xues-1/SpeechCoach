import Foundation
import SwiftData
import SwiftUI

// MARK: - Seed DTO

private struct SeedLessonDTO: Decodable, Sendable {
    let id: String
    let unitNumber: Int
    let orderIndex: Int
    let title: String
    let subtitle: String
    let cueText: String
    let promptText: String
    let targetDurationSeconds: Int
    let drillType: DrillType
    let activeMetrics: [MetricType]
    let passingScore: Int?
    let isUnlocked: Bool
}

// MARK: - Daily Physical & Vocal Warm-Ups

/// 60-second physical and vocal warm-ups pinned at the top of `SkillPathView`.
struct WarmUpExercise: Identifiable, Hashable, Sendable {
    let id: String
    let shortName: String
    let title: String
    let subtitle: String
    let cueText: String
    let promptText: String
    let targetDurationSeconds: Int
    let systemImage: String
    let tint: Color

    static let dailyStrip: [WarmUpExercise] = [
        WarmUpExercise(
            id: "warmup_unroll",
            shortName: "Unroll",
            title: "Shoulder & Neck Unroll",
            subtitle: "Release throat tension before speaking",
            cueText: "Drop your chin to your chest, slowly roll your shoulders back and down, and exhale a relaxed sigh before speaking.",
            promptText: "Take two slow unrolls, then speak aloud: 'My shoulders are relaxed, my throat is open, and my voice carries effortlessly.'",
            targetDurationSeconds: 60,
            systemImage: "figure.mind.and.body",
            tint: DS.Colors.accent
        ),
        WarmUpExercise(
            id: "warmup_puff",
            shortName: "Puff",
            title: "4-4-6 Diaphragm Puff",
            subtitle: "Build steady breath support",
            cueText: "Inhale into your ribs for 4 seconds, hold calmly for 4 seconds, and pulse steady 'pah-pah-pah' bursts on a 6-second exhale.",
            promptText: "Run three 4-4-6 breath cycles, then read smoothly: 'Steady breath powers steady pace. [PAUSE] I never need to rush.'",
            targetDurationSeconds: 60,
            systemImage: "wind",
            tint: DS.Colors.cobalt
        ),
        WarmUpExercise(
            id: "warmup_trills",
            shortName: "Trills",
            title: "Lip Trills & Mum Scales",
            subtitle: "Wake up chest and middle resonance",
            cueText: "Glide up and down a gentle lip trill or 'mmm' hum, then articulate crisp 'Mum-Mum-Mum' and 'Goo-Go' consonant warm-ups.",
            promptText: "Perform 5 gentle pitch glides from low to mid range, then speak: 'Crisp consonants and warm resonance make every word land.'",
            targetDurationSeconds: 60,
            systemImage: "waveform.path.ecg",
            tint: DS.Colors.warningAmber
        )
    ]
}

// MARK: - Adaptive Daily Focus

/// Targeted 2-minute drill selected from the user's weakest recent speaking dimension.
struct AdaptiveFocusDrill: Identifiable, Hashable, Sendable {
    let id: String
    let weakestMetric: MetricType
    let title: String
    let subtitle: String
    let cueText: String
    let promptText: String
    let targetDurationSeconds: Int
    let drillType: DrillType
    let rationale: String
}

enum AdaptiveFocusService {
    /// Analyzes the last 5 non-trivial sessions across unlocked metrics and picks a targeted drill.
    static func recommend(sessions: [PracticeSession], unlockedNodes: [LessonNode]) -> AdaptiveFocusDrill {
        let recent = sessions
            .sorted { $0.timestamp > $1.timestamp }
            .filter { $0.durationSeconds >= 5 }
            .prefix(5)

        let unlockedMetricSet = Set(unlockedNodes.flatMap(\.activeMetrics))
        let candidateMetrics: [MetricType] = [.pace, .pausing, .eloquence, .intonation, .articulation, .wordChoice]
            .filter { unlockedMetricSet.isEmpty || unlockedMetricSet.contains($0) }

        guard !recent.isEmpty else {
            return drill(for: .pace, rationale: "Calibrate your 135–150 WPM pocket on Day 1.")
        }

        var scored: [(MetricType, Double)] = []
        for metric in candidateMetrics {
            let values = recent.map { proxyScore(for: metric, in: $0) }
            let mean = values.reduce(0, +) / Double(max(1, values.count))
            scored.append((metric, mean))
        }

        let weakest = scored.min(by: { $0.1 < $1.1 })?.0 ?? .pace
        let average = Int((scored.min(by: { $0.1 < $1.1 })?.1 ?? 75).rounded())
        let rationale = "Recent 5-session average in \(weakest.displayName): \(average)/100."
        return drill(for: weakest, rationale: rationale)
    }

    private static func proxyScore(for metric: MetricType, in session: PracticeSession) -> Double {
        switch metric {
        case .pace:
            guard session.wpm > 0 else { return 60 }
            let distance = abs(session.wpm - 142.5)
            return max(25, 100 - distance * 1.4)
        case .pausing:
            return Double(session.pauseScore)
        case .eloquence:
            let mins = max(0.25, session.activeSpeakingSeconds / 60.0)
            let perMin = Double(session.fillerCount) / mins
            return max(20, 100 - perMin * 16.0)
        case .intonation:
            return min(100, max(30, (session.intonationSemitones / 3.0) * 100.0))
        case .articulation:
            return min(100, max(20, session.articulationConfidence * 100.0))
        case .wordChoice:
            return max(30, 100 - Double(session.hedgingCount) * 15.0)
        case .sentimentTone:
            return Double(session.toneAlignmentScore ?? 80)
        case .talkTime:
            guard let ratio = session.talkTimeRatio else { return 80 }
            return max(30, 100 - abs(ratio - 0.50) * 160.0)
        case .inclusiveLanguage:
            return max(30, 100 - Double(session.inclusiveFlagCount) * 25.0)
        }
    }

    private static func drill(for metric: MetricType, rationale: String) -> AdaptiveFocusDrill {
        switch metric {
        case .pace:
            return AdaptiveFocusDrill(
                id: "adaptive_pace",
                weakestMetric: .pace,
                title: "Lock the 145 WPM Pocket",
                subtitle: "2-minute pacing & breath reset",
                cueText: "Keep your live speed pill in the green 135–150 WPM zone. Finish each sentence cleanly before starting the next.",
                promptText: "Explain a complex idea you know well to a smart friend in 60 seconds, keeping every sentence unhurried. [PAUSE] Land each key point before moving on.",
                targetDurationSeconds: 60,
                drillType: .impromptu,
                rationale: rationale
            )
        case .pausing:
            return AdaptiveFocusDrill(
                id: "adaptive_pausing",
                weakestMetric: .pausing,
                title: "Power Pause Reset",
                subtitle: "Trade rushed transitions for calm silence",
                cueText: "Hold a silent 0.5–1.0s pause after every claim instead of bridging with 'and' or 'so'.",
                promptText: "Clarity is not about speaking faster. [PAUSE] It is about giving your listener room to think. [PAUSE] Summarize your top goal for this week with three deliberate pauses.",
                targetDurationSeconds: 75,
                drillType: .scriptedRead,
                rationale: rationale
            )
        case .eloquence:
            return AdaptiveFocusDrill(
                id: "adaptive_eloquence",
                weakestMetric: .eloquence,
                title: "Zero-Filler Sprint",
                subtitle: "Replace 'um' and 'like' with nose breaths",
                cueText: "Whenever your brain searches for the next phrase, close your lips for half a second instead of emitting a filler.",
                promptText: "Walk through three reasons why a book, project, or habit you love is worth trying—with zero verbal fillers.",
                targetDurationSeconds: 60,
                drillType: .impromptu,
                rationale: rationale
            )
        case .intonation:
            return AdaptiveFocusDrill(
                id: "adaptive_intonation",
                weakestMetric: .intonation,
                title: "Downward Authority & Contrast",
                subtitle: "Expand pitch range past 2.5 semitones",
                cueText: "Lift your pitch on curious questions and drop firmly downward (↘) on declarative conclusions.",
                promptText: "We have two options on the table. ↘ The fast shortcut creates fragile work. ↘ The disciplined path ships on time and holds up. ↘",
                targetDurationSeconds: 60,
                drillType: .scriptedRead,
                rationale: rationale
            )
        case .articulation:
            return AdaptiveFocusDrill(
                id: "adaptive_articulation",
                weakestMetric: .articulation,
                title: "Crisp Consonant Precision",
                subtitle: "Finish every final 't', 'd', and 'k'",
                cueText: "Slow down just 5% and pronounce the final consonant of every word cleanly.",
                promptText: "Direct, crisp diction respects your listener's attention. [PAUSE] Deliver a 60-second summary of what you are building next.",
                targetDurationSeconds: 60,
                drillType: .scriptedRead,
                rationale: rationale
            )
        default:
            return AdaptiveFocusDrill(
                id: "adaptive_wordchoice",
                weakestMetric: .wordChoice,
                title: "Direct Authority Rewrite",
                subtitle: "Cut 'just', 'kind of', and 'maybe'",
                cueText: "State your recommendation in the first sentence without qualifiers or self-minimizing openers.",
                promptText: "Make a clear 60-second recommendation for a tool, workflow, or decision your team or class should adopt.",
                targetDurationSeconds: 60,
                drillType: .impromptu,
                rationale: rationale
            )
        }
    }
}

// MARK: - Curriculum Seeder & Progression

@MainActor
enum CurriculumSeeder {
    /// Idempotently seeds all 16 `LessonNode`s from `SeedCurriculum.json` and ensures one `UserProfile` exists.
    static func seedIfNeeded(context: ModelContext) {
        do {
            let existingProfiles = try context.fetch(FetchDescriptor<UserProfile>())
            if existingProfiles.isEmpty {
                context.insert(UserProfile())
            }

            let existingNodes = try context.fetch(FetchDescriptor<LessonNode>())
            let existingIDs = Set(existingNodes.map(\.id))

            guard let url = Bundle.main.url(forResource: "SeedCurriculum", withExtension: "json") else {
                try context.save()
                return
            }

            let data = try Data(contentsOf: url)
            let dtos = try JSONDecoder().decode([SeedLessonDTO].self, from: data)

            for dto in dtos where !existingIDs.contains(dto.id) {
                let node = LessonNode(
                    id: dto.id,
                    unitNumber: dto.unitNumber,
                    orderIndex: dto.orderIndex,
                    title: dto.title,
                    subtitle: dto.subtitle,
                    cueText: dto.cueText,
                    promptText: dto.promptText,
                    targetDurationSeconds: dto.targetDurationSeconds,
                    drillType: dto.drillType,
                    activeMetrics: dto.activeMetrics,
                    passingScore: dto.passingScore ?? 75,
                    isUnlocked: dto.isUnlocked,
                    bestScore: nil
                )
                context.insert(node)
            }

            try context.save()
        } catch {
            // Non-fatal in UI shell; SwiftData remains usable with whatever nodes exist.
        }
    }

    /// Updates lesson mastery, unlocks the next sequential node on >= 75, and updates XP + daily streak.
    static func recordCompletedSession(
        _ session: PracticeSession,
        lesson: LessonNode?,
        profile: UserProfile?,
        allNodes: [LessonNode],
        context: ModelContext
    ) {
        if let lesson {
            let previousBest = lesson.bestScore ?? 0
            if session.compositeScore > previousBest {
                lesson.bestScore = session.compositeScore
            }

            if session.compositeScore >= lesson.passingScore {
                let sorted = allNodes.sorted {
                    if $0.unitNumber != $1.unitNumber {
                        return $0.unitNumber < $1.unitNumber
                    }
                    return $0.orderIndex < $1.orderIndex
                }
                if let currentIndex = sorted.firstIndex(where: { $0.id == lesson.id }),
                   currentIndex + 1 < sorted.count {
                    sorted[currentIndex + 1].isUnlocked = true
                }
            }
        }

        if let profile {
            let bonus = session.compositeScore >= 90 ? 25 : 0
            profile.totalXP += 50 + bonus
            updateStreak(for: profile, on: session.timestamp)
        }

        try? context.save()
    }

    private static func updateStreak(for profile: UserProfile, on date: Date) {
        let calendar = Calendar.current
        guard let lastDate = profile.lastPracticeDate else {
            profile.currentStreak = max(1, profile.currentStreak)
            profile.lastPracticeDate = date
            return
        }

        if calendar.isDate(date, inSameDayAs: lastDate) {
            profile.currentStreak = max(1, profile.currentStreak)
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: date),
                  calendar.isDate(lastDate, inSameDayAs: yesterday) {
            profile.currentStreak += 1
        } else {
            profile.currentStreak = 1
        }
        profile.lastPracticeDate = date
    }
}
