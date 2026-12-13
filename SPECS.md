# SPECS.md — Native iOS 26 Technical, Audio DSP & On-Device AI Specifications

## 1. Platform, Frameworks & Target Configuration

| Layer | Specification |
|---|---|
| **Target Device** | iPhone 15 Pro (A17 Pro, Apple Intelligence capable), portrait-first (`TARGETED_DEVICE_FAMILY: "1"`) |
| **Deployment Target** | iOS 26.0+ (`#available(iOS 26, *)` Liquid Glass & `FoundationModels` APIs with clean fallbacks) |
| **Bundle Identifier** | `app.radish7547.citrine9441` (explicit App ID matching `0c1cbb72_dist.mobileprovision`) |
| **Language & Concurrency** | Swift 6 (`SWIFT_VERSION: "6.0"`), strict concurrency checking, `@Observable`, `actor` isolation |
| **UI & Charts** | SwiftUI, `GlassEffectContainer`, `.glassEffect()`, Swift Charts |
| **Persistence & Audio Storage** | SwiftData (local on-device store) + local `.m4a` recordings in `Application Support/Recordings/` for timestamped playback & Day 1 vs. Today comparison |
| **Project Generation** | XcodeGen (`project.yml`) for deterministic `.xcodeproj` generation in CI |
| **Audio & On-Device ML** | `AVFoundation` (`AVAudioEngine`, `AVAudioFile`, `AVAudioPlayer`), `Speech` (`SFSpeechRecognizer`), `Accelerate` (`vDSP`), `NaturalLanguage` (`NLTagger`), `Vision` / `AVCaptureSession` (optional eye-contact check) |
| **3-Tier AI Coach Engine** | **Default (Zero Key):** Apple `FoundationModels` on-device LLM (`SystemLanguageModel.default`) · **Optional Upgrade:** Google Gemini REST API (`gemini-2.5-flash`, key in iOS Keychain) · **Fallback:** Local `NaturalLanguage` + Acoustic DSP |

## 2. 3-Tier AI Coach Architecture (Zero-API-Key Default)

A Gemini API key is **optional**, not required. Define a unified `CoachEngineProtocol` routed by `CoachRouterService.swift`:

1. **Tier 1 — Apple Intelligence On-Device (`AppleFoundationCoach.swift`, Default, $0, Offline):**
   - Uses iOS 26's native `FoundationModels` framework (`import FoundationModels`) running Apple's ~3B parameter on-device LLM on iPhone 15 Pro with **no API key, no billing, and no network**.
   - Always check `SystemLanguageModel.default.availability` (`.available` vs. `.unavailable(let reason)`) before creating a `LanguageModelSession`.
   - Call `session.prewarm()` when the user enters a drill so post-drill feedback returns almost instantly.
   - Use `@Generable` and `@Guide` macros for grammar-constrained, type-safe structured outputs (zero brittle JSON string parsing):
     ```swift
     import FoundationModels

     @Generable
     struct RhetoricAuditOutput {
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
     ```
   - Also supports two high-depth generators within the 4,096-token context window:
     - **Adaptive Daily Drill Generator:** Generates a fresh 60–90s targeted prompt + cue tailored to the user's weakest metric over the last 5 sessions.
     - **Notecard Outline Generator:** Turns a user's real upcoming presentation/interview topic into 3–5 glanceable bullet cue cards for rehearsal.
2. **Tier 2 — Optional Gemini Cloud Coach (`GeminiCoachService.swift`, Pro Upgrade):**
   - Enabled only if the user enters a Gemini API key in Settings (stored in iOS Keychain via `KeychainHelper.swift` under service `"app.radish7547.citrine9441.gemini"`).
   - Calls `POST https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent` with `generationConfig.responseMimeType = "application/json"` for deeper multi-turn Convos roleplays and nuanced rhetoric audits.
3. **Tier 3 — Always-On Local NLP Fallback (`LocalNLPCoach.swift`):**
   - Runs automatically if Apple Intelligence is disabled in iOS Settings and no Gemini key is set.
   - Uses Apple's `NaturalLanguage` (`NLTagger` with `.lexicalClass`) to disambiguate common false-positive fillers (e.g., `"like"` tagged as `.verb` or `.preposition` is kept; standalone interjections are flagged), flags hedging phrases locally, and produces rule-based priority fixes.

## 3. Depth & Real-Results Coaching Mechanics

To ensure SpeechCoach produces measurable speaking improvement rather than acting as a shallow checklist:

1. **60-Second Day 1 Diagnostic Baseline:** Onboarding concludes with a real 60-second baseline recording (`isBaseline = true`) measuring true starting WPM, fillers/min, pitch range ($\sigma_{st}$), and hedging count. The Progress Dashboard preserves this baseline permanently so the user can compare **Day 1 vs. Today** in both Swift Charts and side-by-side `.m4a` audio playback.
2. **Mastery Gates (No Empty "Click Next"):** Unlocking the next node requires a **$\ge 75$ composite score** on the current node's active metrics; scoring **$\ge 90$** awards Mastery Gold. Scoring `< 75` surfaces a single concrete `topPriorityFix` and prompts an immediate 1-Tap Redo.
3. **Adaptive "Weakest Skill" Daily Drill:** `SkillPathView` features a pinned **Today's 2-Minute Focus** card that analyzes the last 5 `PracticeSession` records, identifies the user's lowest-scoring unlocked dimension, and serves a targeted drill (generated locally via `FoundationModels` or drawn from a local fallback bank) so practice stays fresh forever after Unit 4.
4. **"Read Your Upgrade Aloud" Shadowing Loop:** On `ScorecardView`, after viewing the AI-generated **Model Revision** of their own answer, the user can tap **Practice This Upgrade** to immediately read their tightened version aloud once—locking in stronger phrasing and cadence via vocal muscle memory.

## 4. Complete 9-Dimension Scoring Engine

Progressive Metric Unlocking (see `CURRICULUM.md`) masks inactive dimensions in early units so beginners only see scores relevant to their current unit.

| # | Dimension | Pedagogical Purpose | Exact DSP / NLP Formula | Target Benchmark |
|---|---|---|---|---|
| 1 | **Pace** | Prevents nervous sprinting or sluggish dragging | `overallWPM = (totalWords / activeSpeakingSeconds) * 60` plus a **10-second rolling window** flagging localized spikes (`>165 WPM`) | **135–150 WPM** |
| 2 | **Pausing** | Replaces breathless walls of sound with calm emphasis | Adaptive RMS silence threshold (`ambientFloor + 6 dB`, clamped `-52...-35 dBFS`): `300ms–1200ms` at clause boundaries = **Strategic Power Pause** (+score); `>2000ms` mid-clause = **Hesitation Freeze** (-score) | **1 power pause every 2–7 words** or after key claims |
| 3 | **Eloquence (Fillers)** | Eliminates verbal crutches + user-defined custom fillers | `disfluenciesPerMinute = (verifiedFillers / activeSpeakingSeconds) * 60` across built-in fillers (*"um", "uh", "like", "you know", "basically"*) + `UserProfile.customFillerWords` | **< 1.5 fillers / min** (0 in mastery drills) |
| 4 | **Intonation** | Eliminates flat monotone delivery and upward "uptalk" | Fundamental frequency ($F_0$ in Hz) via `Accelerate` (`vDSP`) autocorrelation on voiced frames (75–400 Hz). Convert to semitones: `st = 12 * log2(f0 / f_ref)`. Compute $\sigma_{st}$ and final-syllable pitch slope on periods (downward = assertive). | **$\sigma_{st} \ge 2.5$ semitones** + downward statement endings |
| 5 | **Word Choice (Authority)** | Cuts hedging, weak qualifiers, and self-minimization | Local phrase matcher (*"I kind of think", "maybe", "just", "sort of"*) + AI Coach audit per 100 words | **0 hedging qualifiers** in persuasive/interview drills |
| 6 | **Articulation** | Ensures crisp consonants and clear word endings | Mean word-level `SFTranscriptionSegment.confidence` (`0.0–1.0`) from on-device `SFSpeechRecognizer`; flag clusters `< 0.65` | **Mean confidence $\ge 0.85$** |
| 7 | **Sentiment & Tone** | Aligns emotional warmth/energy with the prompt goal | AI Coach structured score (`0–100`) evaluating alignment with target register (warm/enthusiastic vs. calm/executive) | **$\ge 80\%$ goal alignment** |
| 8 | **Talk Time** | Balances speaking share in two-way roleplays | In `ConvoRoleplay`: `userTalkRatio = userSpeakingSeconds / (userSpeakingSeconds + aiSpeakingSeconds)` | **45%–55%** (or **65%–75%** in interviewee mode) |
| 9 | **Inclusive Language** | Flags biased, exclusionary, or dated phrasing | Curated local term dictionary + AI Coach context review proposing modern neutral alternatives | **0 flagged terms** |

## 5. Foolproof Audio Pipeline Guardrails (`AudioPipelineActor.swift`)

- **Strict Swift 6 Isolation:** Implemented as a Swift `actor` (`AudioPipelineActor`) publishing lightweight, `Sendable` `LiveAudioMetrics` structs to `@MainActor` ViewModels at 10–15 Hz via `AsyncStream`.
- **Audio Session & Interruptions:** Configure `AVAudioSession` with `.playAndRecord`, mode `.measurement`, and `[.defaultToSpeaker, .allowBluetoothHFP]`. Observe `AVAudioSession.interruptionNotification` (phone calls, Siri) to cleanly pause recording and save partial progress.
- **Adaptive Noise-Floor Calibration (First 1.0s):** Sample ambient RMS energy during the 1-second countdown and compute `silenceThresholdDB = min(-35.0, max(-52.0, ambientDB + 6.0))` so pause detection works reliably in both quiet bedrooms and noisy rooms.
- **Seamless 55-Second `SFSpeechRecognizer` Chunking:** Apple's `SFSpeechRecognizer` limits continuous recognition tasks to ~60 seconds. During drills longer than 50 seconds, `AudioPipelineActor` rolls over at the next natural pause to a fresh `SFSpeechAudioBufferRecognitionRequest` and offsets segment timestamps by `chunkStartOffset` so 2–3 minute drills never truncate.
- **Local Audio Recording & Jump-to-Moment Playback (`AudioPlaybackService.swift`):** Writes mic buffers to compressed `.m4a` files in `Application Support/Recordings/<sessionID>.m4a`. Tapping any highlighted filler, speed spike, or uptalk word in `ScorecardView` seeks `AVAudioPlayer` to `max(0, wordTimestamp - 0.5)` so the user hears that exact 3-second clip.

## 6. SwiftData Persistence Schema

```swift
enum GoalTrack: String, Codable, CaseIterable {
    case confidence, publicSpeaking, impromptu
}

enum CoachTone: String, Codable, CaseIterable {
    case supportive, balanced, challenging
}

enum DrillType: String, Codable, CaseIterable {
    case warmUp, scriptedRead, impromptu, notecards, convoRoleplay, studio
}

enum MetricType: String, Codable, CaseIterable {
    case pace, pausing, eloquence, intonation, wordChoice, articulation, sentimentTone, talkTime, inclusiveLanguage
}

enum CoachBackend: String, Codable, CaseIterable {
    case appleIntelligence, geminiCloud, localOnly
}
```

### Models

- **`UserProfile` (`@Model`):** `id`, `context`, `selectedTrack`, `baselineConfidence` (`1...5`), `baselineSessionID: UUID?`, `coachTone`, `preferredCoachBackend` (defaults to `.appleIntelligence`), `preferredReminderHour`, `preferredReminderMinute`, `currentStreak`, `lastPracticeDate`, `totalXP`, `customFillerWords: [String]`.
- **`LessonNode` (`@Model`):** `id` (stable slug), `unitNumber`, `orderIndex`, `title`, `subtitle`, `cueText`, `promptText`, `targetDurationSeconds`, `drillType`, `activeMetrics: [MetricType]`, `passingScore: Int` (default `75`), `isUnlocked`, `bestScore`.
- **`PracticeSession` (`@Model`):** `id`, `lessonID`, `isBaseline: Bool`, `timestamp`, `durationSeconds`, `activeSpeakingSeconds`, `audioFilename: String?`, `transcript`, `timedWordsJSON: String`, `wpm`, `peakRollingWPM`, `fillerCount`, `pauseScore`, `powerPauseCount`, `hesitationFreezeCount`, `intonationSemitones`, `articulationConfidence`, `hedgingCount`, `talkTimeRatio`, `toneAlignmentScore`, `inclusiveFlagCount`, `compositeScore`, `topPriorityFix: String?`, `aiFeedbackSummary`, `modelRevisionText`, `coachBackendUsed`.
- **`NotecardDeck` (`@Model`):** `id`, `title`, `topicPrompt: String?`, `createdAt`, `cards: [String]`.

## 7. Optional Front-Camera Eye-Contact Monitor (`GazeMonitorService.swift`)

- Opt-in toggle inside `PracticeStudioView` (off by default).
- Uses `AVCaptureSession` (front TrueDepth camera) + `VNDetectFaceLandmarksRequest` (`Vision`) throttled to 2–3 fps to check face yaw/pitch alignment with the lens, displaying a subtle green/amber lens-contact indicator without saving any video.

## 8. Liquid Glass UI/UX Screen Architecture

- **Root Navigation (`RootTabView`):** Floating `GlassEffectContainer` tab bar with four tabs: **Path**, **Studio**, **Notecards**, and **Progress**.
- **Skill Path (`SkillPathView`):** Pinned **Today's 2-Minute Focus** adaptive drill card at the top, daily streak + XP pill, and Duolingo-style winding vertical node map grouped by Unit 1–4 banners with Mastery Gold (`>=90`) and Passing (`>=75`) states.
- **Live Recording Studio (`PracticeStudioView`):** Top HUD with live WPM pill (green `135–150`, amber `>165`), silence/pause pulse dot, optional camera-gaze indicator, countdown/elapsed timer, annotated prompt card, pitch-reactive `WaveformRingView`, and 44pt+ Liquid Glass Record/Stop capsule.
- **Post-Drill Scorecard (`ScorecardView`):** Animated radial composite score ring, single **Top Priority Fix** callout, interactive **Tap-to-Hear Transcript**, AI Rhetoric Critique + **"Model Revision"** card with a **"Practice This Upgrade"** shadowing button, and a prominent **1-Tap Redo** button.
- **Digital Notecards (`NotecardsView`):** Swipeable `TabView(.page)` bullet-point cue cards, on-device AI outline generator for real upcoming talks/interviews, and an integrated rehearsal recording bar.
- **Progress Dashboard (`ProgressDashboardView`):** **Day 1 vs. Today** audio & metric comparison card, Swift Charts trend graphs (WPM stability, fillers/min, pitch range $\sigma_{st}$, streak), plus `SettingsView` (AI Coach backend toggle, optional Gemini API key in Keychain, custom filler words, coach tone, track switcher, and local recording cleanup).
