# CURRICULUM.md — Pedagogy, Competitor Synthesis, Roleplay Personas & 16-Node Seed Curriculum

## 1. Core Habit Philosophy ("Gym for Your Voice")

Commercial speech apps lose users after week two because they frame speaking practice as a 20-minute pre-presentation cram session. SpeechCoach reframes vocal mastery as a **2-minute daily physical and cognitive habit** that builds muscle memory before real-world pressure arrives.

### The 5-Step Micro-Lesson Loop (Speeko-Parity + Upgrade)
1. **30–60s Expert Cue:** Concise audio/text explanation of *why* a vocal or rhetorical habit works (drawing on Roger Love's vocal methodology: diaphragmatic breath support, chest/middle resonance, and controlled pitch range).
2. **1–2 Minute Guided Vocal Drill:** Immediate active speaking—never passive reading alone.
3. **Instant Delivery & Content Scorecard:** Objective acoustic metrics + on-device Apple Intelligence (or optional Gemini) rhetoric critique delivered within seconds.
4. **Tap-to-Hear Self-Audit:** Tap any highlighted filler, speed spike, or uptalk word in your transcript to hear that exact 3-second clip of your own voice (hearing yourself is 3x more effective for habit rewiring than reading a number alone).
5. **1-Tap Redo Loop:** Immediate retry while your vocal cords and awareness are warm, locking in the correction on the spot.

### Onboarding Funnel (Habit Anchoring)
1. **Context Selection:** *Work*, *School*, or *Personal Growth*.
2. **Goal Track Selection:** *Confidence & Self-Assurance*, *Public Speaking & Presentations*, or *Impromptu & Interviews*.
3. **Baseline Calibration:** Self-rated confidence slider (*"Shrinking Violet"* to *"Regular Chatterbox"*) + selectable **AI Coach Tone** (*Supportive*, *Balanced*, or *Challenging*).
4. **Schedule Anchoring:** Prompts for an exact 2-minute daily free window so time-sensitive streak reminders never interrupt class or meetings, echoing the personalized plan back to lock in Day 1.

## 2. Empirical Grounding & 5 Competitor Flaws Solved

Academic evaluations of AI speech coaches (including studies on Speeko and context-aware coaching systems) show that private, judgment-free practice with objective acoustic feedback reduces **public speaking anxiety by 15% to 34%** and improves measurable delivery.

| # | Competitor Flaw | SpeechCoach Architectural Fix |
|---|---|---|
| 1 | **Metric Overload on Beginners:** Showing 6–9 moving scores simultaneously causes cognitive freeze. | **Duolingo-Style Progressive Metric Unlocking:** Unit 1 grades *only* Pace & Pausing; Unit 2 unlocks Eloquence; Unit 3 unlocks Intonation & Articulation; Unit 4 unlocks Authority, Talk Time, Tone & Inclusive Language. |
| 2 | **Context-Blind Filler False Positives:** Rule-based counters penalize grammatical *"like"*, *"well"*, and *"so"*. | **Two-Stage Hybrid Detection:** On-device `SFSpeechRecognizer` + regex flags timestamped candidates; Apple `FoundationModels` (or `NLTagger` / Gemini) evaluates sentence syntax before deducting points. |
| 3 | **Stiff, Acoustic-Only Feedback:** Apps report WPM but ignore whether the answer had a hook, structure, or clarity. | **On-Device Rhetoric & Model Revision Coach:** Grades argument structure (PREP/STAR) and rewrites the user's *exact* idea into tighter, higher-impact phrasing—with zero API key required. |
| 4 | **Blank-Page Panic for Anxious Beginners:** Forcing spontaneous speaking on Day 1 triggers freezing. | **Low-Pressure Warm-Up & Scripted Tier:** Early nodes start with physical tension release and annotated scripted reading so beginners focus 100% on vocal mechanics first. |
| 5 | **Missing Visual / Camera Presence:** Audio-only drills ignore lens contact for virtual talks and interviews. | **Optional Front-Camera Gaze Check:** Opt-in `AVCaptureSession` + `Vision` lens-contact indicator in Practice Studio without blocking audio-only 2-minute drills. |

## 3. Six Practice & Exercise Formats

1. **Physical & Vocal Warm-Ups (`warmUp`):** 60-second tension-release routines (*"Unroll"* neck/shoulder drop, 4-4-6 diaphragmatic breathing) plus Roger Love vocal sirens and consonant drills (*"Mum-Mum-Mum"*, *"Goo-Go"*).
2. **Guided Scripted Reading (`scriptedRead`):** Curated passages and Great Orators cadence excerpts annotated with `[PAUSE]` markers, bolded emphasis words, and downward-inflection arrows (`↘`).
3. **Impromptu Prompt Generator (`impromptu`):** Zero-prep 60–90s prompts enforcing **PREP** (*Point -> Reason -> Example -> Point*) or **STAR** (*Situation -> Task -> Action -> Result*).
4. **Convos — Interactive AI Roleplays (`convoRoleplay`):** Multi-turn voice simulations with configurable AI personas tracking live Talk Time, Word Choice, and agility.
5. **Digital Notecards (`notecards`):** Swipeable, glanceable bullet-point cue cards (`TabView` page style) for rehearsing real talks without reading a wall of text.
6. **Freeform Practice Studio (`studio`):** Open-ended recording sandbox with customizable target duration, custom filler watchlist, and live HUD metrics.

## 4. Goal Track Curriculum & Composite Scoring Weights

| Selectable Track | Primary Focus & Progression | Composite Score Weighting | Signature Boss Node |
|---|---|---|---|
| **Confidence & Self-Assurance** | Physical warm-ups -> Scripted expressive reading -> Zero hedging -> Assertive disagreement | Word Choice (Zero Hedging): **30%**; Intonation (Downward endings): **25%**; Pausing (Calm silence): **25%**; Pace & Eloquence: **20%** | 2-minute Convos salary/project negotiation holding $\ge 50\%$ Talk Time with zero hedging |
| **Public Speaking & Presentations** | 145 WPM pacing -> Power pauses -> Great Orators cadence -> Digital Notecards | Pausing & Pacing: **30%**; Intonation & Articulation: **30%**; Eloquence (Fillers): **20%**; Rhetoric / Hook Clarity: **20%** | 3-minute Digital Notecards keynote talk + 2 rapid AI audience Q&A questions |
| **Impromptu & Interviews** | Silent nose-breath pause replacement -> 60s PREP drills -> STAR behavioral stories | Eloquence (Zero "ums"): **30%**; Structure & Conciseness: **30%**; Pace (No rushing): **20%**; Word Choice & Talk Time: **20%** | 3-turn Convos mock interview with follow-up curveball questions |

## 5. Convos Roleplay Persona System Prompts

Store these exact system instructions in `ConvosRoleplayView.swift` so both Apple `FoundationModels` and optional Gemini deliver sharp, realistic back-and-forth exchanges (kept concise under 2 sentences per AI turn to protect Talk Time balance):

- **Hiring Manager (Interview Prep):** *"You are a sharp, fair hiring manager running a behavioral interview. Ask one focused question at a time, listen to the candidate's answer, and follow up with one probing curveball asking for a specific metric or obstacle. Keep every reply under 2 sentences."*
- **Skeptical Stakeholder (Executive Presence):** *"You are a busy, skeptical team lead reviewing a proposal. Push back politely on timeline, cost, or trade-offs to test whether the speaker holds their ground without hedging. Keep every reply under 2 sentences."*
- **Audience Q&A (Public Speaking):** *"You are an engaged audience member after a keynote presentation. Ask crisp, challenging questions that force the speaker to give a clear 30-second takeaway. Keep every reply under 2 sentences."*
- **Networking Peer (Everyday Confidence):** *"You are a friendly conference peer meeting the user for the first time. Ask natural conversational questions about what they are building and why it excites them. Keep every reply under 2 sentences."*

## 6. Expanded 16-Node `SeedCurriculum.json` (Units 1–4)

Bundle this JSON as `SpeechCoach/Resources/SeedCurriculum.json` so `CurriculumSeeder.swift` populates SwiftData on first launch with zero network dependency.

```json
[
  {
    "id": "u1_n1_vocal_unroll",
    "unitNumber": 1,
    "orderIndex": 1,
    "title": "Vocal Unroll & Resonance Warm-Up",
    "subtitle": "Wake up breath support and chest resonance",
    "cueText": "Drop your shoulders, inhale low into your ribs for 4 seconds, and hum an 'mmm' siren from low to high to wake up chest resonance.",
    "promptText": "Repeat 5 resonant 'Mum-Mum-Mum' scales followed by: 'My voice is clear, grounded, and unhurried.'",
    "targetDurationSeconds": 60,
    "drillType": "warmUp",
    "activeMetrics": ["pace", "pausing"],
    "isUnlocked": true
  },
  {
    "id": "u1_n2_145_wpm_pocket",
    "unitNumber": 1,
    "orderIndex": 2,
    "title": "The 145 WPM Pocket",
    "subtitle": "Lock into conversational authority pace",
    "cueText": "Nervous speakers sprint past 180 WPM. Read this passage smoothly while keeping the live speed pill in the green 135-150 WPM zone.",
    "promptText": "Great ideas fail every day not because the logic is flawed, but because the speaker races to the finish line before the audience can absorb a single point.",
    "targetDurationSeconds": 60,
    "drillType": "scriptedRead",
    "activeMetrics": ["pace", "pausing"],
    "isUnlocked": false
  },
  {
    "id": "u1_n3_silence_as_authority",
    "unitNumber": 1,
    "orderIndex": 3,
    "title": "Silence as Authority",
    "subtitle": "Replace rushed transitions with power pauses",
    "cueText": "Pause for a full second at every [PAUSE] marker. Let your last phrase echo instead of rushing into the next sentence.",
    "promptText": "Most people treat silence like an emergency. [PAUSE] They rush to fill every gap with noise. [PAUSE] When you hold a calm pause, [PAUSE] people lean in.",
    "targetDurationSeconds": 75,
    "drillType": "scriptedRead",
    "activeMetrics": ["pace", "pausing"],
    "isUnlocked": false
  },
  {
    "id": "u1_n4_great_orators_cadence",
    "unitNumber": 1,
    "orderIndex": 4,
    "title": "Great Orators: Rule of Three",
    "subtitle": "Use rhythm and pauses to build momentum",
    "cueText": "Iconic speakers group ideas in threes and pause right before the final beat so it lands with weight.",
    "promptText": "Preparation builds skill. [PAUSE] Repetition builds calm. [PAUSE] Presence builds trust. [PAUSE] Every room listens when you own your pace.",
    "targetDurationSeconds": 60,
    "drillType": "scriptedRead",
    "activeMetrics": ["pace", "pausing"],
    "isUnlocked": false
  },
  {
    "id": "u2_n1_silent_breath_replacement",
    "unitNumber": 2,
    "orderIndex": 1,
    "title": "Silent Breath Replacement",
    "subtitle": "Swap 'um' and 'like' for a quiet nose breath",
    "cueText": "Whenever your brain searches for the next word, close your mouth and take a silent half-second nose breath instead of saying 'um' or 'like'.",
    "promptText": "Explain how your favorite app or tool saves you time every week.",
    "targetDurationSeconds": 60,
    "drillType": "impromptu",
    "activeMetrics": ["pace", "pausing", "eloquence"],
    "isUnlocked": false
  },
  {
    "id": "u2_n2_prep_60_second_pitch",
    "unitNumber": 2,
    "orderIndex": 2,
    "title": "The 60-Second PREP Answer",
    "subtitle": "Structure spontaneous answers cleanly",
    "cueText": "Follow PREP: state your Point, give one Reason, share one quick Example, and restate your Point cleanly.",
    "promptText": "Should high schools teach practical financial and communication skills as required classes? Take a clear side.",
    "targetDurationSeconds": 60,
    "drillType": "impromptu",
    "activeMetrics": ["pace", "pausing", "eloquence"],
    "isUnlocked": false
  },
  {
    "id": "u2_n3_custom_crutch_hunter",
    "unitNumber": 2,
    "orderIndex": 3,
    "title": "Custom Crutch Hunter",
    "subtitle": "Eliminate your personal verbal crutches",
    "cueText": "Your custom filler words are tracked live. Speak for 90 seconds on today's prompt with zero disfluencies.",
    "promptText": "Describe a skill you are currently building and why it matters to your future.",
    "targetDurationSeconds": 90,
    "drillType": "impromptu",
    "activeMetrics": ["pace", "pausing", "eloquence"],
    "isUnlocked": false
  },
  {
    "id": "u2_n4_clean_star_story",
    "unitNumber": 2,
    "orderIndex": 4,
    "title": "Filler-Free STAR Story",
    "subtitle": "Deliver a crisp behavioral interview story",
    "cueText": "Hit Situation, Task, Action, and Result in 90 seconds. Pause silently between each section instead of bridging with 'so basically'.",
    "promptText": "Tell me about a time you had to learn something unfamiliar quickly to finish a project.",
    "targetDurationSeconds": 90,
    "drillType": "impromptu",
    "activeMetrics": ["pace", "pausing", "eloquence"],
    "isUnlocked": false
  },
  {
    "id": "u3_n1_crisp_consonants",
    "unitNumber": 3,
    "orderIndex": 1,
    "title": "Articulation & Crisp Endings",
    "subtitle": "Stop mumbling final consonants at speed",
    "cueText": "Finish the 't', 'd', and 'k' sounds at the end of every word. Aim for 0.85+ speech recognition clarity.",
    "promptText": "Clear articulation turns quiet confidence into unmistakable impact. [PAUSE] Crisp consonants carry across crowded rooms without ever needing to shout.",
    "targetDurationSeconds": 60,
    "drillType": "scriptedRead",
    "activeMetrics": ["pace", "pausing", "eloquence", "intonation", "articulation"],
    "isUnlocked": false
  },
  {
    "id": "u3_n2_ending_downward",
    "unitNumber": 3,
    "orderIndex": 2,
    "title": "Ending Statements Downward",
    "subtitle": "Eliminate uptalk on declarative facts",
    "cueText": "Avoid 'uptalk'—raising your pitch at the end of statements makes facts sound like questions. Land every period on a firm lower note (↘).",
    "promptText": "We tested three architectures. ↘ The local pipeline cut latency in half. ↘ That is the path we are shipping on Friday. ↘",
    "targetDurationSeconds": 60,
    "drillType": "scriptedRead",
    "activeMetrics": ["pace", "pausing", "eloquence", "intonation", "articulation"],
    "isUnlocked": false
  },
  {
    "id": "u3_n3_storyteller_contrast",
    "unitNumber": 3,
    "orderIndex": 3,
    "title": "Storyteller Contrast",
    "subtitle": "Build 2.5+ semitones of vocal variety",
    "cueText": "Use pitch highs for energy and slower, lower tones for key takeaways. Target at least 2.5 semitones of pitch range.",
    "promptText": "Tell a short story about a time something broke right before a deadline and how you solved it.",
    "targetDurationSeconds": 90,
    "drillType": "impromptu",
    "activeMetrics": ["pace", "pausing", "eloquence", "intonation", "articulation"],
    "isUnlocked": false
  },
  {
    "id": "u3_n4_hook_first_opening",
    "unitNumber": 3,
    "orderIndex": 4,
    "title": "The Hook-First Opening",
    "subtitle": "Grab attention in the first 10 seconds",
    "cueText": "Never open with 'Hi, today I am going to talk about...' Start with a surprising fact, a bold claim, or a vivid one-sentence scene.",
    "promptText": "Deliver a 60-second opening for a talk about a technology or trend you think most people misunderstand.",
    "targetDurationSeconds": 60,
    "drillType": "impromptu",
    "activeMetrics": ["pace", "pausing", "eloquence", "intonation", "articulation"],
    "isUnlocked": false
  },
  {
    "id": "u4_n1_zero_hedging",
    "unitNumber": 4,
    "orderIndex": 1,
    "title": "Zero Hedging",
    "subtitle": "State recommendations with direct authority",
    "cueText": "Cut 'I just think', 'kind of', and 'maybe'. State your point directly and back it up with one concrete reason.",
    "promptText": "Pitch why someone should try your favorite hobby, book, or project in 60 seconds.",
    "targetDurationSeconds": 60,
    "drillType": "impromptu",
    "activeMetrics": ["pace", "pausing", "eloquence", "intonation", "articulation", "wordChoice", "sentimentTone", "inclusiveLanguage"],
    "isUnlocked": false
  },
  {
    "id": "u4_n2_assertive_pushback",
    "unitNumber": 4,
    "orderIndex": 2,
    "title": "Calm Disagreement Under Pressure",
    "subtitle": "Push back warmly without shrinking",
    "cueText": "Acknowledge the other view in one short phrase, pause, then state your counter-recommendation with downward inflection and zero hedging.",
    "promptText": "A teammate wants to ship a feature tonight without testing it. Explain clearly why waiting 24 hours protects the launch.",
    "targetDurationSeconds": 75,
    "drillType": "impromptu",
    "activeMetrics": ["pace", "pausing", "eloquence", "intonation", "articulation", "wordChoice", "sentimentTone", "inclusiveLanguage"],
    "isUnlocked": false
  },
  {
    "id": "u4_n3_notecards_keynote",
    "unitNumber": 4,
    "orderIndex": 3,
    "title": "Digital Notecards Rehearsal",
    "subtitle": "Speak fluently from bullet cues, not scripts",
    "cueText": "Glance at your 3 bullet cues, look up, and speak conversationally for 2 minutes without reading verbatim.",
    "promptText": "Card 1: The problem everyone ignores. | Card 2: The simple shift that fixes it. | Card 3: One concrete action listeners can take today.",
    "targetDurationSeconds": 120,
    "drillType": "notecards",
    "activeMetrics": ["pace", "pausing", "eloquence", "intonation", "articulation", "wordChoice", "sentimentTone", "inclusiveLanguage"],
    "isUnlocked": false
  },
  {
    "id": "u4_n4_boss_convos_roleplay",
    "unitNumber": 4,
    "orderIndex": 4,
    "title": "Boss Node: Convos AI Roleplay",
    "subtitle": "Two-way voice simulation under pressure",
    "cueText": "Hold a balanced 45-55% Talk Time (or 65-75% in interview mode) with crisp answers, calm pauses, and zero hedging.",
    "promptText": "Interactive 3-turn back-and-forth walkthrough of a project you are proud of, including two follow-up curveball questions.",
    "targetDurationSeconds": 120,
    "drillType": "convoRoleplay",
    "activeMetrics": ["pace", "pausing", "eloquence", "intonation", "articulation", "wordChoice", "sentimentTone", "talkTime", "inclusiveLanguage"],
    "isUnlocked": false
  }
]
```
