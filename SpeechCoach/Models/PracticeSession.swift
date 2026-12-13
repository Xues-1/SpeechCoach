import Foundation
import SwiftData

/// Persisted acoustic, transcript, and AI coaching record for a completed practice drill or baseline.
@Model
final class PracticeSession {
    var id: UUID
    var lessonID: String?
    var isBaseline: Bool
    var timestamp: Date
    var durationSeconds: Double
    var activeSpeakingSeconds: Double
    var audioFilename: String?
    var transcript: String
    var timedWordsJSON: String
    var wpm: Double
    var peakRollingWPM: Double
    var fillerCount: Int
    var pauseScore: Int
    var powerPauseCount: Int
    var hesitationFreezeCount: Int
    var intonationSemitones: Double
    var articulationConfidence: Double
    var hedgingCount: Int
    var talkTimeRatio: Double?
    var toneAlignmentScore: Int?
    var inclusiveFlagCount: Int
    var compositeScore: Int
    var topPriorityFix: String?
    var aiFeedbackSummary: String
    var modelRevisionText: String
    var coachBackendUsed: CoachBackend

    init(
        id: UUID = UUID(),
        lessonID: String? = nil,
        isBaseline: Bool = false,
        timestamp: Date = Date(),
        durationSeconds: Double,
        activeSpeakingSeconds: Double,
        audioFilename: String? = nil,
        transcript: String,
        timedWordsJSON: String = "[]",
        wpm: Double,
        peakRollingWPM: Double,
        fillerCount: Int,
        pauseScore: Int,
        powerPauseCount: Int,
        hesitationFreezeCount: Int,
        intonationSemitones: Double,
        articulationConfidence: Double,
        hedgingCount: Int,
        talkTimeRatio: Double? = nil,
        toneAlignmentScore: Int? = nil,
        inclusiveFlagCount: Int = 0,
        compositeScore: Int,
        topPriorityFix: String? = nil,
        aiFeedbackSummary: String = "",
        modelRevisionText: String = "",
        coachBackendUsed: CoachBackend = .localOnly
    ) {
        self.id = id
        self.lessonID = lessonID
        self.isBaseline = isBaseline
        self.timestamp = timestamp
        self.durationSeconds = durationSeconds
        self.activeSpeakingSeconds = activeSpeakingSeconds
        self.audioFilename = audioFilename
        self.transcript = transcript
        self.timedWordsJSON = timedWordsJSON
        self.wpm = wpm
        self.peakRollingWPM = peakRollingWPM
        self.fillerCount = fillerCount
        self.pauseScore = pauseScore
        self.powerPauseCount = powerPauseCount
        self.hesitationFreezeCount = hesitationFreezeCount
        self.intonationSemitones = intonationSemitones
        self.articulationConfidence = articulationConfidence
        self.hedgingCount = hedgingCount
        self.talkTimeRatio = talkTimeRatio
        self.toneAlignmentScore = toneAlignmentScore
        self.inclusiveFlagCount = inclusiveFlagCount
        self.compositeScore = compositeScore
        self.topPriorityFix = topPriorityFix
        self.aiFeedbackSummary = aiFeedbackSummary
        self.modelRevisionText = modelRevisionText
        self.coachBackendUsed = coachBackendUsed
    }

    /// Direct bridge from Phase 2's `AudioPipelineActor.stopSession()` output.
    convenience init(
        from result: SessionAnalysisResult,
        lessonID: String? = nil,
        isBaseline: Bool = false,
        coachBackendUsed: CoachBackend = .localOnly,
        aiFeedbackSummary: String = "",
        modelRevisionText: String = ""
    ) {
        self.init(
            id: result.sessionID,
            lessonID: lessonID,
            isBaseline: isBaseline,
            timestamp: Date(),
            durationSeconds: result.durationSeconds,
            activeSpeakingSeconds: result.activeSpeakingSeconds,
            audioFilename: result.audioFilename,
            transcript: result.transcript,
            timedWordsJSON: result.timedWordsJSON,
            wpm: result.wpm,
            peakRollingWPM: result.peakRollingWPM,
            fillerCount: result.fillerCount,
            pauseScore: result.pauseScore,
            powerPauseCount: result.powerPauseCount,
            hesitationFreezeCount: result.hesitationFreezeCount,
            intonationSemitones: result.intonationSemitones,
            articulationConfidence: result.articulationConfidence,
            hedgingCount: result.hedgingCount,
            talkTimeRatio: result.talkTimeRatio,
            toneAlignmentScore: result.toneAlignmentScore,
            inclusiveFlagCount: result.inclusiveFlagCount,
            compositeScore: result.compositeScore,
            topPriorityFix: result.topPriorityFix,
            aiFeedbackSummary: aiFeedbackSummary,
            modelRevisionText: modelRevisionText,
            coachBackendUsed: coachBackendUsed
        )
    }
}
