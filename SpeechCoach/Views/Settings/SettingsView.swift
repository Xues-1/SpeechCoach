import SwiftData
import SwiftUI

/// App settings for 3-tier AI Coach selection, optional Keychain Gemini key, custom fillers, and local audio cleanup.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]

    @State private var coachRouter = CoachRouterService()
    @State private var appleStatusText = "Checking..."

    @State private var geminiKeyInput = ""
    @State private var hasStoredGeminiKey = KeychainHelper.hasGeminiAPIKey
    @State private var geminiTestStatus: String?
    @State private var isTestingGemini = false

    @State private var newFillerWord = ""
    @State private var recordingsCount = 0
    @State private var recordingsSizeLabel = "0 MB"
    @State private var cleanupMessage: String?

    private var profile: UserProfile? {
        profiles.first
    }

    var body: some View {
        NavigationStack {
            Form {
                if let profile {
                    aiCoachSection(profile: profile)
                        .listRowBackground(DS.Colors.cardFill)
                    geminiKeychainSection
                        .listRowBackground(DS.Colors.cardFill)
                    coachingPreferencesSection(profile: profile)
                        .listRowBackground(DS.Colors.cardFill)
                    customFillersSection(profile: profile)
                        .listRowBackground(DS.Colors.cardFill)
                    storageSection(profile: profile)
                        .listRowBackground(DS.Colors.cardFill)
                } else {
                    ContentUnavailableView("No Profile Found", systemImage: "person.crop.circle.badge.exclamationmark")
                        .listRowBackground(DS.Colors.cardFill)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AtmosphericBackground())
            .preferredColorScheme(.dark)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        try? modelContext.save()
                        dismiss()
                    }
                    .font(DS.Typography.headline)
                }
            }
            .task {
                appleStatusText = await coachRouter.appleIntelligenceStatus()
                hasStoredGeminiKey = KeychainHelper.hasGeminiAPIKey
                refreshRecordingsStats()
            }
        }
    }

    // MARK: - AI Coach Tier

    private func aiCoachSection(profile: UserProfile) -> some View {
        Section {
            Picker("Preferred Coach", selection: Binding(
                get: { profile.preferredCoachBackend },
                set: {
                    profile.preferredCoachBackend = $0
                    try? modelContext.save()
                }
            )) {
                ForEach(CoachBackend.allCases) { backend in
                    Text(backend.displayName).tag(backend)
                }
            }

            HStack {
                Label("Apple Intelligence", systemImage: "apple.intelligence")
                Spacer()
                Text(appleStatusText)
                    .font(DS.Typography.pillLabel)
                    .foregroundStyle(appleStatusText.contains("Available") ? DS.Colors.optimalGreen : .secondary)
                    .singleLinePill()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        (appleStatusText.contains("Available") ? DS.Colors.optimalGreen : Color.white.opacity(0.12)).opacity(0.16),
                        in: Capsule()
                    )
            }
        } header: {
            Text("3-Tier AI Coach")
        } footer: {
            Text("Apple Intelligence runs 100% on-device with no API key. If unavailable, SpeechCoach falls back automatically to Local NLP + Acoustic DSP.")
        }
    }

    // MARK: - Optional Gemini Keychain Key

    private var geminiKeychainSection: some View {
        Section {
            HStack {
                Image(systemName: hasStoredGeminiKey ? "key.fill" : "key")
                    .foregroundStyle(hasStoredGeminiKey ? DS.Colors.optimalGreen : .secondary)
                Text(hasStoredGeminiKey ? "Gemini Key Saved in iOS Keychain" : "No Gemini Key Stored")
                    .font(DS.Typography.subheadline)
            }

            SecureField("Paste Gemini API Key (optional)", text: $geminiKeyInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            HStack(spacing: DS.Spacing.md) {
                Button("Save to Keychain") {
                    if KeychainHelper.saveGeminiAPIKey(geminiKeyInput) {
                        hasStoredGeminiKey = KeychainHelper.hasGeminiAPIKey
                        geminiKeyInput = ""
                        geminiTestStatus = "Saved securely in Keychain."
                    }
                }
                .disabled(geminiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if hasStoredGeminiKey {
                    Button {
                        Task { await testGeminiKey() }
                    } label: {
                        if isTestingGemini {
                            ProgressView()
                        } else {
                            Text("Test")
                        }
                    }
                    .disabled(isTestingGemini)

                    Button("Remove", role: .destructive) {
                        KeychainHelper.deleteGeminiAPIKey()
                        hasStoredGeminiKey = false
                        geminiTestStatus = "Removed from Keychain."
                    }
                }
            }

            if let geminiTestStatus {
                Text(geminiTestStatus)
                    .font(DS.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Optional Gemini 2.5 Flash Upgrade")
        } footer: {
            Text("Stored exclusively in the iOS Keychain. Never required unless you choose Gemini Cloud.")
        }
    }

    // MARK: - Coaching Preferences

    private func coachingPreferencesSection(profile: UserProfile) -> some View {
        Section("Coaching Preferences") {
            Picker("Coach Tone", selection: Binding(
                get: { profile.coachTone },
                set: {
                    profile.coachTone = $0
                    try? modelContext.save()
                }
            )) {
                ForEach(CoachTone.allCases) { tone in
                    Text(tone.displayName).tag(tone)
                }
            }

            Picker("Goal Track", selection: Binding(
                get: { profile.selectedTrack },
                set: {
                    profile.selectedTrack = $0
                    try? modelContext.save()
                }
            )) {
                ForEach(GoalTrack.allCases) { track in
                    Text(track.shortTitle).tag(track)
                }
            }

            Picker("Practice Context", selection: Binding(
                get: { profile.context },
                set: {
                    profile.context = $0
                    try? modelContext.save()
                }
            )) {
                ForEach(PracticeContext.allCases) { ctx in
                    Text(ctx.displayName).tag(ctx)
                }
            }
        }
    }

    // MARK: - Custom Filler Words

    private func customFillersSection(profile: UserProfile) -> some View {
        Section {
            HStack {
                TextField("Add custom filler (e.g., \"so\", \"literally\")", text: $newFillerWord)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Add") {
                    let cleaned = newFillerWord
                        .lowercased()
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleaned.isEmpty, !profile.customFillerWords.contains(cleaned) else { return }
                    profile.customFillerWords.append(cleaned)
                    newFillerWord = ""
                    try? modelContext.save()
                }
                .disabled(newFillerWord.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            ForEach(profile.customFillerWords, id: \.self) { word in
                Text(word)
            }
            .onDelete { offsets in
                profile.customFillerWords.remove(atOffsets: offsets)
                try? modelContext.save()
            }
        } header: {
            Text("Custom Filler Words")
        } footer: {
            Text("Swipe left to remove a custom filler word.")
        }
    }

    // MARK: - Local Audio Storage

    private func storageSection(profile: UserProfile) -> some View {
        Section {
            HStack {
                Text("Saved Recordings")
                Spacer()
                Text("\(recordingsCount) files (\(recordingsSizeLabel))")
                    .foregroundStyle(.secondary)
            }

            Button("Delete Non-Baseline Recordings", role: .destructive) {
                deleteNonBaselineRecordings(baselineID: profile.baselineSessionID)
            }
            .disabled(recordingsCount == 0)

            if let cleanupMessage {
                Text(cleanupMessage)
                    .font(DS.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Local Audio Storage")
        } footer: {
            Text("Your Day 1 Baseline recording is always preserved for Day 1 vs. Today comparison.")
        }
    }

    // MARK: - Helpers

    private func testGeminiKey() async {
        isTestingGemini = true
        defer { isTestingGemini = false }
        let result = await coachRouter.testGeminiConnection()
        switch result {
        case .success(let reply):
            geminiTestStatus = "Success: \(reply)"
        case .failure(let error):
            geminiTestStatus = error.localizedDescription
        }
    }

    private func refreshRecordingsStats() {
        guard let dir = try? AudioPlaybackService.recordingsDirectory(),
              let files = try? FileManager.default.contentsOfDirectory(
                  at: dir,
                  includingPropertiesForKeys: [.fileSizeKey],
                  options: .skipsHiddenFiles
              ) else {
            recordingsCount = 0
            recordingsSizeLabel = "0 MB"
            return
        }

        recordingsCount = files.count
        let totalBytes = files.reduce(Int64(0)) { sum, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sum + Int64(size)
        }
        let mb = Double(totalBytes) / (1024.0 * 1024.0)
        recordingsSizeLabel = String(format: "%.1f MB", mb)
    }

    private func deleteNonBaselineRecordings(baselineID: UUID?) {
        guard let dir = try? AudioPlaybackService.recordingsDirectory(),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return
        }

        let baselineFilename = baselineID.map { "\($0.uuidString).m4a" }
        var removed = 0
        for file in files {
            if file.lastPathComponent == baselineFilename {
                continue
            }
            if (try? FileManager.default.removeItem(at: file)) != nil {
                removed += 1
            }
        }

        cleanupMessage = "Removed \(removed) non-baseline recording(s)."
        refreshRecordingsStats()
    }
}
