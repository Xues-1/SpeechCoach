# AGENTS.md — Google Antigravity Autonomous Execution Protocol

## 1. Environment & Tooling Constraints

- **Host OS:** Windows 11 laptop running **Google Antigravity** connected to GitHub via the **GitHub MCP Server** (plus local Windows PowerShell for encoding local files or running `gh` CLI fallbacks).
- **Strict Platform Rule:** Do **not** attempt to run `xcodebuild`, `xcrun`, `simctl`, `MobileBuildMCP`, or `ios-simulator-mcp` locally. All compilation, archiving, and `.ipa` signing happen remotely on GitHub Actions (`macos-latest`).
- **Target Hardware & OS:** iPhone 15 Pro (A17 Pro), **iOS 26.0+**, Swift 6 (`SWIFT_VERSION: "6.0"` in `project.yml`, targeting the latest Swift 6.x toolchain on `macos-latest`).
- **Signing Identity & Bundle ID (Verified):**
  - **Bundle Identifier:** `app.radish7547.citrine9441` (explicit App ID from `0c1cbb72_dist.mobileprovision`—**do not** change to `com.personal.speechcoach` or any other bundle ID).
  - **Team Identifier:** `QS6V848373`
  - **Export Method:** `ad-hoc`

## 2. Security & Secret Hygiene (Non-Negotiable)

- **Never** commit, stage, or copy `.p12`, `.mobileprovision`, `.cer`, `.key`, `.ipa`, or `ui_reference/` files into Git.
- **Never** echo raw Base64 certificate strings or `P12_PASSWORD` into commit messages, logs, or Markdown files. Encode in memory via PowerShell and upload directly to GitHub Actions Secrets.
- Verify `.gitignore` blocks `*.p12`, `*.mobileprovision`, `*.ipa`, `*.xcarchive`, `*.xcodeproj`, `build/`, and `ui_reference/` before any commit.
- Never hardcode Gemini API keys in source code or `Info.plist`. All API keys must be entered by the user in Settings and stored exclusively in the iOS Keychain (`KeychainHelper.swift`).

## 3. Gemini 4 / AI Pro Quota-Smart Strategy

Optimized for the **Google AI Pro** 5-hour and weekly quotas using the **Gemini 4** lineup (**Neon**, **Hydrogen**, **Carbon**):

- **Primary Setup:** Run **Neon Orchestrator (Medium)** with **Hydrogen (Medium/High)** workers—or **Pure Neon (Medium)** solo if you notice orchestrator cache drops on sequential phases.
- **Model Boundaries on AI Pro:**
  - **Core Swift 6, Audio DSP, Architecture & Debugging (Phases 1, 2, 4, 5):** **Neon (Medium)** (or Neon Orchestrator Medium + Hydrogen High).
  - **Boilerplate, SwiftData Models & Independent UI Screens (Phases 3, 6):** **Hydrogen (Medium/High)** or **Neon (Low/Medium)**.
  - **Avoid on AI Pro:** Skip **Carbon** and **`xhigh`** effort (they drain 5-hour/weekly quotas rapidly with marginal gains on a ~20-file iOS app).
- **`/swarm` Rule:** Skip `/swarm` on sequential phases (0, 1, 2, 4, 5) because Windows cannot run local `xcodebuild` tests inside parallel git worktrees. Only use `/swarm` (strictly with **Neon Low/Medium** or **Hydrogen Medium** workers) if batch-building independent SwiftUI screens in Phase 3 or 6.
- **Fresh Chat Per Phase:** Start a fresh Antigravity conversation for each phase using the user's installed handoff skill so context stays lean and avoids silent compactions. In each new phase chat, read only the active phase's section in `SPECS.md` / `CURRICULUM.md`.

## 4. Active Design Skills & Local `ui_reference/` Rules

Apply all rules from `.agents/skills/` to every SwiftUI screen and create a shared `SpeechCoach/Views/DesignSystem.swift` token file before building Phase 3 screens so every tab shares one cohesive aesthetic:

- **`apple-hig`:** Dynamic Type support, 44pt minimum touch targets, safe area respect, and iPhone 15 Pro Dynamic Island clearance.
- **`liquid-glass`:** Use iOS 26 `.glassEffect()` and `GlassEffectContainer` for floating controls, tab bars, and HUD pills, always guarded with `#available(iOS 26, *)` and a clean `.ultraThinMaterial` fallback.
- **`apple-design` & `animation-vocabulary`:** Use physically grounded spring curves (`snappy`, `smooth`, `bouncy`) for skill node unlock bursts, pitch waveform rings, and radial scorecard reveals.
- **`review-animations`:** Audit transition smoothness and ensure live recording HUD updates do not cause layout jitter.
- **Recommended Complementary GitHub Skills:** Pair with `dpearson2699/swift-ios-skills` and `Dimillian/Skills` (`swiftui-liquid-glass`).

### Phase-Scoped Visual Reference Map (`ui_reference/` — Local Only, Never Commit)
To conserve AI Pro vision tokens, **never load all 8 images at once**. Inspect only the 1–2 layout reference images for the active phase and reimagine their UX hierarchy in original iOS 26 Liquid Glass SwiftUI (do not copy branding or illustrations):

| Phase | Screen(s) | Local Reference Image(s) to Inspect | Layout Pattern to Adapt |
|---|---|---|---|
| **Phase 3** | `SkillPathView` | `ui_reference/04-appstore-home-exercises.png` | 3-circle "Today's Warm-Up" horizontal strip pinned above the winding skill path |
| **Phase 4** | `PracticeStudioView` | `ui_reference/65-wade-recording-prompt-dark.png`, `ui_reference/11-web-website-wpm-145.png`, `ui_reference/12-web-website-wpm-164-slow-down.png`, `ui_reference/08-appstore-notecard-reading.png` | Distraction-free dark studio card, thin multi-strand sine waveform, green/amber live WPM pill states, spotlight current-line reading band |
| **Phase 4** | `ScorecardView` | `ui_reference/02-appstore-feedback-summary.png`, `ui_reference/03-appstore-eloquence-filler-detail.png` | Color-coded circular metric icons, plain-English labels, subtle red `!` warning flags, expandable detail chevrons, filler breakdown bars, and Top Priority Fix |
| **Phase 6** | `NotecardsView` & `ProgressDashboardView` | `ui_reference/08-appstore-notecard-reading.png`, `ui_reference/06-appstore-pace-progress-graph.png` | Teleprompter spotlight band for swipeable cue cards and Fast-vs-Target pace trend graph |

## 5. Self-Healing Fast Compile Loop (GitHub MCP)

1. **Read Minimal Context:** Read only the active phase's section in `SPECS.md`, `CURRICULUM.md`, or `CI_CD_AND_SIGNING.md`, plus only the phase-scoped `ui_reference/` image(s) above.
2. **Implement Phase Atomically:** Create or update only the files scoped to the active phase.
3. **Push to `main` via GitHub MCP:** Commit with a clear phase prefix (e.g., `phase-2: add AudioPipelineActor and vDSP pitch analyzer`) and push to `main`.
4. **Monitor `compile.yml` (~60–90s):** Watch the triggered `Fast Compile Check` workflow run via GitHub MCP.
5. **Self-Heal on Failure:** Fetch **only** the failing compiler error lines from the GitHub Actions log (never pull the full raw log into context), patch the root cause, re-push, and verify `compile.yml` turns green.
6. **Build Signed `.ipa` at Milestones:** Trigger `.github/workflows/build-ipa.yml` after **Phase 4** (real-device mic/UI check) and **Phase 6** (release build).

## 6. Phased Execution Checklist

- [ ] **Phase 0 + 1 — Repo, Secrets & Fast CI:** Create private `SpeechCoach` repo, upload `P12_BASE64`, `PROVISIONING_PROFILE_BASE64`, and `P12_PASSWORD` secrets, push `.gitignore` (blocking `ui_reference/` and certs), `project.yml`, `compile.yml`, `build-ipa.yml`, `DesignSystem.swift`, `SpeechCoachApp.swift`, and `RootTabView.swift`. Verify green `compile.yml`.
- [ ] **Phase 2 — Audio & Acoustic DSP Engine:** Build `AudioPipelineActor.swift`, `AudioPlaybackService.swift`, `PitchAnalyzer.swift`, `FillerDetector.swift`, and `ScoringModels.swift`. Verify green `compile.yml`.
- [ ] **Phase 3 — SwiftData & 16-Node Skill Tree:** Build `UserProfile`, `LessonNode`, `PracticeSession`, `SeedCurriculum.json`, `CurriculumSeeder`, `OnboardingFlowView` (including 60s Day 1 Baseline), `SkillPathView` (with 3-circle Warm-Up strip + Adaptive Daily Focus), and `LessonDetailSheet`. Verify green `compile.yml`.
- [ ] **Phase 4 — Live Studio HUD, Tap-to-Hear Scorecard & Milestone `.ipa`:** Build `PracticeStudioView`, `WaveformRingView`, `ScorecardView` (expandable rows, Tap-to-Hear transcript, Practice This Upgrade shadowing), and optional `GazeMonitorService`. Verify green `compile.yml` and trigger `build-ipa.yml` for iPhone 15 Pro testing.
- [ ] **Phase 5 — 3-Tier AI Coach (`FoundationModels` Default + Optional Gemini) & Convos:** Build `CoachRouterService`, `AppleFoundationCoach`, `GeminiCoachService`, `LocalNLPCoach`, `KeychainHelper`, `ConvosRoleplayView`, and `SettingsView`. Verify green `compile.yml`.
- [ ] **Phase 6 — Digital Notecards, Charts & Release `.ipa`:** Build `NotecardDeck`, `NotecardsView`, and `ProgressDashboardView` (Day 1 vs. Today comparison + Swift Charts). Verify green `compile.yml`, then trigger `build-ipa.yml` for iPhone 15 Pro installation.

## 7. Ready-to-Paste Starter Prompt (Phase 0 + Phase 1)

> Use **Neon Orchestrator (Medium)** with **Hydrogen (Medium/High)** (or **Pure Neon Medium**; skip `/swarm`, Carbon, and `xhigh`). Read `AGENTS.md`, `CI_CD_AND_SIGNING.md`, and `MASTER_PLAN.md` (do **not** load `ui_reference/` images during Phase 0/1), then execute **Phase 0** and **Phase 1** via **GitHub MCP** and local Windows PowerShell:
>
> 1. **Create Private Repo:** Check via GitHub MCP if a private `SpeechCoach` repo exists; if not, create it on `main`.
> 2. **Upload Signing Secrets (Never Commit Certs):** Locate `0c1cbb72_dist.p12` and `0c1cbb72_dist.mobileprovision` on this Windows machine (ask me only for their folder path if needed, plus the `.p12` password). Base64-encode both in memory via PowerShell without copying them into the workspace or printing raw values, and set `P12_BASE64`, `PROVISIONING_PROFILE_BASE64`, and `P12_PASSWORD` via GitHub MCP (falling back to `gh secret set` via PowerShell if needed).
> 3. **Commit & Push Phase 1:** Add `.gitignore` (blocking `*.p12`, `*.mobileprovision`, `*.ipa`, `*.xcarchive`, `*.xcodeproj`, `build/`, and `ui_reference/`), all five planning `.md` files, `project.yml` (`app.radish7547.citrine9441` / Team `QS6V848373`), `.github/workflows/compile.yml`, `.github/workflows/build-ipa.yml`, a shared `SpeechCoach/Views/DesignSystem.swift`, and minimal Liquid Glass `SpeechCoach/App/SpeechCoachApp.swift` + `SpeechCoach/Views/RootTabView.swift` (4 tabs: Path, Studio, Notecards, Progress) following `.agents/skills/`. Push to `main`.
> 4. **Verify Green Build:** Monitor `compile.yml` via GitHub MCP, fetch only failing compiler lines if it errors, fix them, and re-push until `compile.yml` is green, then report back ready for handoff to Phase 2.
