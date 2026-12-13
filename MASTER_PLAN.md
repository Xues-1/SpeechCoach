# MASTER_PLAN.md — SpeechCoach iOS Master Roadmap & Architecture Index

## 1. Project Overview

**SpeechCoach** is a native iOS speech coaching app built for **iPhone 15 Pro (iOS 26.0+)** that combines the daily 2-minute vocal training habit and tap-to-hear self-audit of **Speeko** with the progressive skill tree and gamified retention mechanics of **Duolingo**. Instead of requiring a paid subscription or a cloud API key just to get started, SpeechCoach uses **Apple's iOS 26 `FoundationModels` framework** (`SystemLanguageModel.default`) as its zero-setup on-device AI coach, with an optional **Gemini API** toggle in Settings for deeper cloud rhetoric coaching.

Development is executed autonomously from a **Windows 11** host using **Google Antigravity** and the **GitHub MCP Server**, compiling and signing installable `.ipa` artifacts in the cloud via **GitHub Actions (`macos-latest`)** using the user's verified Ad-Hoc distribution certificate (`0c1cbb72_dist.p12` and `0c1cbb72_dist.mobileprovision`).

## 2. Documentation Index

Place all five planning files at the root of the repository so Antigravity loads `AGENTS.md` automatically:

| File | Role | Primary Consumer |
|---|---|---|
| `AGENTS.md` | Autonomous execution protocol, model routing, `.agents/skills/` rules, GitHub MCP self-healing CI loop, and Phase 0+1 kickoff prompt | Google Antigravity |
| `MASTER_PLAN.md` | High-level roadmap, repository tree, 6-phase build schedule, verification gates, and risk mitigations | Developer + Antigravity |
| `SPECS.md` | Native iOS 26 / Swift 6 architecture, 3-Tier AI Coach (`FoundationModels` default + optional Gemini + `NaturalLanguage`), 9-dimension DSP formulas, adaptive noise floor, 55s speech chunking, tap-to-hear playback, and Liquid Glass UI specs | Antigravity (Implementation) |
| `CURRICULUM.md` | Speeko + Duolingo pedagogical model, 5 competitor flaw fixes, 6 practice formats, Goal Track weighting matrix, 4 Convos roleplay persona prompts, and expanded 16-node `SeedCurriculum.json` | Antigravity (Content & Logic) |
| `CI_CD_AND_SIGNING.md` | Verified certificate metadata (`QS6V848373` / `app.radish7547.citrine9441`), Windows PowerShell secret setup, `project.yml`, `compile.yml`, and `build-ipa.yml` | Developer + GitHub Actions |

## 3. Target Repository Layout

```text
SpeechCoach/
├── AGENTS.md
├── MASTER_PLAN.md
├── SPECS.md
├── CURRICULUM.md
├── CI_CD_AND_SIGNING.md
├── .gitignore
├── project.yml
├── .github/
│   └── workflows/
│       ├── compile.yml
│       └── build-ipa.yml
└── SpeechCoach/
    ├── App/
    │   └── SpeechCoachApp.swift
    ├── Models/
    │   ├── UserProfile.swift
    │   ├── LessonNode.swift
    │   ├── PracticeSession.swift
    │   ├── NotecardDeck.swift
    │   └── ScoringModels.swift
    ├── Services/
    │   ├── AudioPipelineActor.swift
    │   ├── AudioPlaybackService.swift
    │   ├── PitchAnalyzer.swift
    │   ├── FillerDetector.swift
    │   ├── CoachRouterService.swift
    │   ├── AppleFoundationCoach.swift
    │   ├── GeminiCoachService.swift
    │   ├── LocalNLPCoach.swift
    │   ├── KeychainHelper.swift
    │   ├── GazeMonitorService.swift
    │   └── CurriculumSeeder.swift
    ├── Views/
    │   ├── RootTabView.swift
    │   ├── Onboarding/
    │   │   └── OnboardingFlowView.swift
    │   ├── Path/
    │   │   ├── SkillPathView.swift
    │   │   └── LessonDetailSheet.swift
    │   ├── Studio/
    │   │   ├── PracticeStudioView.swift
    │   │   ├── WaveformRingView.swift
    │   │   ├── ScorecardView.swift
    │   │   └── ConvosRoleplayView.swift
    │   ├── Notecards/
    │   │   └── NotecardsView.swift
    │   └── Progress/
    │       ├── ProgressDashboardView.swift
    │       └── SettingsView.swift
    └── Resources/
        └── SeedCurriculum.json
```

## 4. Phased Engineering Roadmap

Each phase ends with a mandatory push to `main` via GitHub MCP and a green `.github/workflows/compile.yml` run before starting the next phase.

### Phase 0 + Phase 1: Repo, Secrets Bootstrap, XcodeGen & Fast CI Pipeline
- **Deliverables:** Private `SpeechCoach` repo, GitHub Actions secrets (`P12_BASE64`, `PROVISIONING_PROFILE_BASE64`, `P12_PASSWORD`), `.gitignore`, `project.yml` (`app.radish7547.citrine9441`), `.github/workflows/compile.yml`, `.github/workflows/build-ipa.yml`, minimal Liquid Glass `SpeechCoachApp.swift` + `RootTabView.swift`.
- **Exit Gate:** `compile.yml` succeeds on `macos-latest` with zero Swift 6 concurrency errors.

### Phase 2: Foolproof On-Device Audio & Acoustic DSP Engine
- **Deliverables:** `AudioPipelineActor.swift`, `AudioPlaybackService.swift`, `PitchAnalyzer.swift`, `FillerDetector.swift`, `ScoringModels.swift`.
- **Capabilities:** `AVAudioEngine` tap + `.m4a` recording, 1-second adaptive noise-floor calibration, seamless 55-second `SFSpeechRecognizer` chunking, 10-second rolling WPM, `vDSP` pitch autocorrelation ($F_0$ in semitones), RMS silence classification, and articulation confidence.
- **Exit Gate:** `compile.yml` green with strict Swift 6 concurrency.

### Phase 3: SwiftData Persistence, Onboarding & 16-Node Skill Path
- **Deliverables:** `UserProfile.swift`, `LessonNode.swift`, `PracticeSession.swift`, `CurriculumSeeder.swift`, `Resources/SeedCurriculum.json`, `OnboardingFlowView.swift`, `SkillPathView.swift`, `LessonDetailSheet.swift`.
- **Capabilities:** First-launch local seeding of all 16 nodes (Units 1–4), habit-anchoring onboarding, winding vertical node map, progressive metric unlocking, daily streak and XP tracking.
- **Exit Gate:** `compile.yml` green; all 16 nodes and progressive metric masks verified against `CURRICULUM.md`.

### Phase 4: Live Studio HUD, Tap-to-Hear Scorecard & First Real-Device Check
- **Deliverables:** `PracticeStudioView.swift`, `WaveformRingView.swift`, `ScorecardView.swift`, `GazeMonitorService.swift`.
- **Capabilities:** Live WPM pill, silence pulse dot, pitch-reactive waveform ring, scripted markers, animated radial scorecard ring, interactive **Tap-to-Hear Transcript** playback, and 1-Tap Redo loop.
- **Exit Gate:** `compile.yml` green + trigger milestone `build-ipa.yml` to test UI layout and real mic calibration on iPhone 15 Pro before Phase 5.

### Phase 5: 3-Tier AI Rhetoric Coach (`FoundationModels` Default + Optional Gemini) & Convos
- **Deliverables:** `CoachRouterService.swift`, `AppleFoundationCoach.swift`, `GeminiCoachService.swift`, `LocalNLPCoach.swift`, `KeychainHelper.swift`, `ConvosRoleplayView.swift`, `SettingsView.swift`.
- **Capabilities:** Zero-API-key default coaching via iOS 26 `FoundationModels` (`@Generable` structured outputs), optional Keychain-stored Gemini API key upgrade, `NaturalLanguage` fallback, and multi-turn voice `ConvoRoleplay` using the 4 personas in `CURRICULUM.md`.
- **Exit Gate:** `compile.yml` green; all three coach backends compile cleanly.

### Phase 6: Digital Notecards, Swift Charts & Release `.ipa`
- **Deliverables:** `NotecardDeck.swift`, `NotecardsView.swift`, `ProgressDashboardView.swift`.
- **Exit Gate:** `compile.yml` green, then trigger `build-ipa.yml` (tag `v1.0.0`), download `SpeechCoach-Signed-IPA`, and install on iPhone 15 Pro.

## 5. Key Technical Risks & Mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| **Explicit Bundle ID mismatch** | Archive/export fails immediately | Locked to `app.radish7547.citrine9441` in `project.yml` and read dynamically in `build-ipa.yml`. |
| **`SFSpeechRecognizer` 60-second limit** | Transcript cuts off mid-drill on 90s–180s talks | `AudioPipelineActor` rolls over to a fresh recognition task at 50–55s pause boundaries and stitches timestamps. |
| **Fixed silence threshold in noisy rooms** | False hesitation freezes or missed pauses | 1-second ambient noise-floor calibration sets `silenceThresholdDB = ambient + 6 dB` (clamped `-52...-35 dBFS`). |
| **Apple Intelligence disabled or unavailable** | AI feedback crashes or hangs | Check `SystemLanguageModel.default.availability` and automatically fall back to Gemini (if configured) or `LocalNLPCoach` (`NLTagger`). |
| **No local iOS Simulator on Windows** | Visual spacing or mic feel can't be previewed locally | Trigger a milestone `.ipa` after Phase 4, test on iPhone 15 Pro, and feed screenshots/logs back to Antigravity before Phase 5. |
| **Certificate expiration (`2027-08-16`)** | Signed `.ipa` stops launching after Aug 16, 2027 | Rotate GitHub Secrets before expiry and re-run `build-ipa.yml`. |
