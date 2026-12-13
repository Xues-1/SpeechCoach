import Foundation
import SwiftData

/// A single node in the 16-node progressive speech curriculum (Units 1–4).
@Model
final class LessonNode {
    @Attribute(.unique) var id: String
    var unitNumber: Int
    var orderIndex: Int
    var title: String
    var subtitle: String
    var cueText: String
    var promptText: String
    var targetDurationSeconds: Int
    var drillType: DrillType
    var activeMetrics: [MetricType]
    var passingScore: Int
    var isUnlocked: Bool
    var bestScore: Int?

    init(
        id: String,
        unitNumber: Int,
        orderIndex: Int,
        title: String,
        subtitle: String,
        cueText: String,
        promptText: String,
        targetDurationSeconds: Int,
        drillType: DrillType,
        activeMetrics: [MetricType],
        passingScore: Int = 75,
        isUnlocked: Bool = false,
        bestScore: Int? = nil
    ) {
        self.id = id
        self.unitNumber = unitNumber
        self.orderIndex = orderIndex
        self.title = title
        self.subtitle = subtitle
        self.cueText = cueText
        self.promptText = promptText
        self.targetDurationSeconds = targetDurationSeconds
        self.drillType = drillType
        self.activeMetrics = activeMetrics
        self.passingScore = passingScore
        self.isUnlocked = isUnlocked
        self.bestScore = bestScore
    }

    var isPassed: Bool {
        (bestScore ?? 0) >= passingScore
    }

    var isMastered: Bool {
        (bestScore ?? 0) >= 90
    }

    var unitTitle: String {
        switch unitNumber {
        case 1: return "Pace & Pausing"
        case 2: return "Eloquence & Structure"
        case 3: return "Intonation & Articulation"
        case 4: return "Authority & Mastery"
        default: return "Unit \(unitNumber)"
        }
    }

    var formattedDuration: String {
        if targetDurationSeconds >= 60 && targetDurationSeconds % 60 == 0 {
            let mins = targetDurationSeconds / 60
            return mins == 1 ? "60s" : "\(mins) min"
        }
        return "\(targetDurationSeconds)s"
    }
}
