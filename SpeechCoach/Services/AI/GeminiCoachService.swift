import Foundation

enum GeminiCoachError: Error, LocalizedError, Sendable {
    case missingAPIKey
    case invalidResponse
    case httpError(Int, String)
    case decodingFailed

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No Gemini API key saved in Keychain."
        case .invalidResponse:
            return "Gemini API returned an invalid response."
        case .httpError(let code, let message):
            return "Gemini API error (\(code)): \(message)"
        case .decodingFailed:
            return "Could not parse Gemini JSON coaching payload."
        }
    }
}

/// Tier 2 optional cloud AI coach powered by `gemini-2.5-flash` using the user's Keychain API key.
struct GeminiCoachService: CoachEngineProtocol {
    let backend: CoachBackend = .geminiCloud
    private let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent")!

    func isAvailable() async -> Bool {
        KeychainHelper.hasGeminiAPIKey
    }

    func prewarm() async {
        // Cloud REST endpoint requires no local model prewarm.
    }

    func testConnection() async -> Result<String, Error> {
        do {
            let text = try await sendRequest(
                systemInstruction: "Reply with a 3-word confirmation.",
                userText: "Confirm connection ready.",
                responseMimeType: nil
            )
            return .success(text.isEmpty ? "Connected to Gemini 2.5 Flash." : text)
        } catch {
            return .failure(error)
        }
    }

    func auditSession(_ request: RhetoricAuditRequest) async throws -> RhetoricAuditResult {
        let candidateWords = request.analysis.timedWords.enumerated().compactMap { idx, word -> String? in
            guard word.flags.contains(.filler) || word.flags.contains(.hedging) else { return nil }
            return "\(idx):\"\(word.text)\""
        }.joined(separator: ", ")

        let prompt = """
        Analyze this speech practice take and return ONLY valid JSON with keys:
        - "verifiedFillerIndices": array of integers
        - "hedgingPhrases": array of strings
        - "toneAlignmentScore": integer 0..100
        - "topPriorityFix": string (single highest-leverage fix)
        - "rhetoricFeedback": string (2-3 sentences in \(request.coachTone.displayName) tone)
        - "modelRevision": string (tighter, authoritative rewrite of the speaker's exact idea)

        Drill: \(request.drillTitle)
        Goal Cue: \(request.drillCue)
        Track: \(request.goalTrack.displayName)
        Metrics: WPM \(Int(request.analysis.wpm.rounded())), Fillers \(request.analysis.fillerCount), Power Pauses \(request.analysis.powerPauseCount), Pitch Spread \(String(format: "%.1f", request.analysis.intonationSemitones)) st, Hedges \(request.analysis.hedgingCount).
        Candidate Flagged Words: [\(candidateWords)]
        Transcript: "\(request.analysis.transcript)"
        """

        let rawJSON = try await sendRequest(
            systemInstruction: "You are an executive speech coach. Return strictly JSON matching the requested schema.",
            userText: prompt,
            responseMimeType: "application/json"
        )

        struct Payload: Decodable {
            let verifiedFillerIndices: [Int]
            let hedgingPhrases: [String]
            let toneAlignmentScore: Int
            let topPriorityFix: String
            let rhetoricFeedback: String
            let modelRevision: String
        }

        guard let data = rawJSON.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(Payload.self, from: data) else {
            throw GeminiCoachError.decodingFailed
        }

        return RhetoricAuditResult(
            verifiedFillerIndices: decoded.verifiedFillerIndices,
            hedgingPhrases: decoded.hedgingPhrases,
            toneAlignmentScore: min(100, max(0, decoded.toneAlignmentScore)),
            topPriorityFix: decoded.topPriorityFix,
            rhetoricFeedback: decoded.rhetoricFeedback,
            modelRevision: decoded.modelRevision,
            backendUsed: .geminiCloud
        )
    }

    func generateConvoReply(_ request: ConvoTurnRequest) async throws -> String {
        let historyText = request.history.suffix(8).map { msg in
            "\(msg.role == .user ? "Speaker" : request.personaName): \(msg.text)"
        }.joined(separator: "\n")

        let userTurn = """
        Conversation history:
        \(historyText)
        Speaker: \(request.latestUserTranscript)
        """

        return try await sendRequest(
            systemInstruction: request.systemPrompt,
            userText: userTurn,
            responseMimeType: nil
        )
    }

    func generateAdaptiveDrill(weakestMetric: MetricType, track: GoalTrack) async throws -> GeneratedDrillSpec {
        let prompt = """
        Return ONLY valid JSON with keys "title", "cueText", "promptText" for a 60-second speaking drill.
        Weakest Metric: \(weakestMetric.displayName) (\(weakestMetric.targetDescription))
        Goal Track: \(track.displayName)
        """

        let rawJSON = try await sendRequest(
            systemInstruction: "You design practical 60-second executive speaking drills. Return strictly JSON.",
            userText: prompt,
            responseMimeType: "application/json"
        )

        struct Payload: Decodable {
            let title: String
            let cueText: String
            let promptText: String
        }

        guard let data = rawJSON.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(Payload.self, from: data) else {
            throw GeminiCoachError.decodingFailed
        }

        return GeneratedDrillSpec(title: decoded.title, cueText: decoded.cueText, promptText: decoded.promptText)
    }

    func generateNotecardOutline(topic: String) async throws -> [String] {
        let prompt = """
        Return ONLY valid JSON with key "cards" (array of 3 to 5 concise bullet-point cue card strings) for this presentation topic:
        \(topic)
        """

        let rawJSON = try await sendRequest(
            systemInstruction: "You create glanceable speaker cue cards. Return strictly JSON.",
            userText: prompt,
            responseMimeType: "application/json"
        )

        struct Payload: Decodable {
            let cards: [String]
        }

        guard let data = rawJSON.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(Payload.self, from: data) else {
            throw GeminiCoachError.decodingFailed
        }

        return decoded.cards
    }

    // MARK: - HTTP Transport

    private func sendRequest(
        systemInstruction: String,
        userText: String,
        responseMimeType: String?
    ) async throws -> String {
        guard let apiKey = KeychainHelper.loadGeminiAPIKey() else {
            throw GeminiCoachError.missingAPIKey
        }

        var generationConfig: [String: Any] = ["temperature": 0.4]
        if let responseMimeType {
            generationConfig["responseMimeType"] = responseMimeType
        }

        let body: [String: Any] = [
            "systemInstruction": [
                "parts": [["text": systemInstruction]]
            ],
            "contents": [
                [
                    "role": "user",
                    "parts": [["text": userText]]
                ]
            ],
            "generationConfig": generationConfig
        ]

        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 25
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse else {
            throw GeminiCoachError.invalidResponse
        }

        guard (200...299).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw GeminiCoachError.httpError(http.statusCode, message)
        }

        struct GeminiResponse: Decodable {
            struct Candidate: Decodable {
                struct Content: Decodable {
                    struct Part: Decodable {
                        let text: String?
                    }
                    let parts: [Part]?
                }
                let content: Content?
            }
            let candidates: [Candidate]?
        }

        let decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
        guard let text = decoded.candidates?.first?.content?.parts?.first?.text else {
            throw GeminiCoachError.invalidResponse
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
