import Foundation

/// Local NLP detector for built-in/custom filler words, hedging qualifiers, and inclusive language flags.
struct FillerDetector: Sendable {
    struct AnalysisOutput: Sendable {
        let annotatedWords: [TimedWord]
        let fillerMatches: [FillerMatch]
        let wordChoiceMatches: [WordChoiceMatch]
        let inclusiveMatches: [InclusiveLanguageMatch]
        let fillerBreakdown: [String: Int]
    }

    static let builtInFillers: [String] = [
        "you know",
        "i mean",
        "or whatever",
        "and stuff",
        "um/uh",
        "um",
        "umm",
        "uh",
        "uhh",
        "er",
        "erm",
        "ah",
        "ahh",
        "hm",
        "hmm",
        "like",
        "basically",
        "actually",
        "literally",
        "honestly",
        "right"
    ]

    static let hedgingPhrases: [String] = [
        "i just wanted to",
        "i kind of think",
        "i sort of think",
        "i think maybe",
        "does that make sense",
        "if that makes sense",
        "just wanted to",
        "make sense",
        "i feel like",
        "i'm sorry",
        "kind of",
        "sort of",
        "i guess",
        "maybe",
        "just",
        "probably",
        "hopefully",
        "sorry"
    ]

    static let inclusiveDictionary: [String: String] = [
        "hey guys": "hey everyone",
        "you guys": "you all",
        "guys": "everyone or team",
        "mankind": "humankind",
        "manpower": "workforce",
        "chairman": "chairperson",
        "blacklist": "blocklist",
        "whitelist": "allowlist",
        "sanity check": "confidence check",
        "crazy": "unexpected or wild",
        "insane": "extraordinary"
    ]

    private static let likePrecedingGuard: Set<String> = [
        "would", "could", "should", "looks", "look", "feels", "feel",
        "sounds", "sound", "seems", "seem", "tastes", "taste",
        "i", "we", "they", "you", "really", "dont", "don't", "do"
    ]

    private static let likeFollowingGuard: Set<String> = [
        "to", "that", "this", "a", "the", "it"
    ]

    private static let rightPrecedingGuard: Set<String> = [
        "the", "a", "your", "my", "turn", "all", "that's", "thats", "you're", "youre"
    ]

    private static let rightFollowingGuard: Set<String> = [
        "now", "here", "away", "side", "hand", "way", "there", "answer"
    ]

    func analyze(words: [TimedWord], customFillerWords: [String] = []) -> AnalysisOutput {
        guard !words.isEmpty else {
            return AnalysisOutput(
                annotatedWords: [],
                fillerMatches: [],
                wordChoiceMatches: [],
                inclusiveMatches: [],
                fillerBreakdown: [:]
            )
        }

        var annotated = words
        let normalizedTokens = words.map { $0.normalizedText }

        // Build unified filler phrase list (longest phrases first).
        let customTokens = customFillerWords
            .map {
                $0.lowercased()
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: .punctuationCharacters)
            }
            .filter { !$0.isEmpty }

        let customSet = Set(customTokens)
        let builtInSet = Set(Self.builtInFillers)
        let allFillerPhrases = Array(builtInSet.union(customSet))
            .map { ($0, $0.split(separator: " ").map(String.init)) }
            .sorted { $0.1.count > $1.1.count }

        let sortedHedging = Self.hedgingPhrases
            .map { ($0, $0.split(separator: " ").map(String.init)) }
            .sorted { $0.1.count > $1.1.count }

        let sortedInclusive = Self.inclusiveDictionary
            .map { ($0.key, $0.key.split(separator: " ").map(String.init), $0.value) }
            .sorted { $0.1.count > $1.1.count }

        // 1. Detect Fillers
        var fillerMatches: [FillerMatch] = []
        var fillerBreakdown: [String: Int] = [:]
        var consumedFillerIndices = Set<Int>()

        var index = 0
        while index < normalizedTokens.count {
            var matched = false
            for (phrase, parts) in allFillerPhrases {
                let end = index + parts.count
                guard end <= normalizedTokens.count else { continue }
                let slice = Array(normalizedTokens[index..<end])
                guard slice == parts else { continue }

                // Skip if any index already belongs to a longer matched filler.
                let indices = Array(index..<end)
                guard indices.allSatisfy({ !consumedFillerIndices.contains($0) }) else { continue }

                // Contextual guard for "like" used as a verb or preposition.
                if phrase == "like" && !customSet.contains("like") && isContextualLike(tokens: normalizedTokens, at: index) {
                    continue
                }
                if phrase == "right" && !customSet.contains("right") && isContextualRight(tokens: normalizedTokens, at: index) {
                    continue
                }

                consumedFillerIndices.formUnion(indices)
                for idx in indices where !annotated[idx].flags.contains(.filler) {
                    annotated[idx].flags.append(.filler)
                }

                fillerMatches.append(
                    FillerMatch(
                        phrase: phrase,
                        wordIndices: indices,
                        timestamp: words[index].timestamp,
                        isCustom: customSet.contains(phrase)
                    )
                )
                fillerBreakdown[phrase, default: 0] += 1
                index = end
                matched = true
                break
            }
            if !matched {
                index += 1
            }
        }

        // Preserve acoustic or alternative-substring fillers pre-tagged on TimedWords.
        for idx in annotated.indices where annotated[idx].flags.contains(.filler) && !consumedFillerIndices.contains(idx) {
            consumedFillerIndices.insert(idx)
            let phrase = annotated[idx].normalizedText.isEmpty ? "um/uh" : annotated[idx].normalizedText
            fillerMatches.append(
                FillerMatch(
                    phrase: phrase,
                    wordIndices: [idx],
                    timestamp: annotated[idx].timestamp,
                    isCustom: false
                )
            )
            fillerBreakdown[phrase, default: 0] += 1
        }
        fillerMatches.sort { $0.timestamp < $1.timestamp }

        // 2. Detect Hedging / Word Choice
        var wordChoiceMatches: [WordChoiceMatch] = []
        var consumedHedgeIndices = Set<Int>()
        index = 0
        while index < normalizedTokens.count {
            var matched = false
            for (phrase, parts) in sortedHedging {
                let end = index + parts.count
                guard end <= normalizedTokens.count else { continue }
                let slice = Array(normalizedTokens[index..<end])
                guard slice == parts else { continue }

                let indices = Array(index..<end)
                guard indices.allSatisfy({ !consumedHedgeIndices.contains($0) }) else { continue }

                consumedHedgeIndices.formUnion(indices)
                for idx in indices where !annotated[idx].flags.contains(.hedging) {
                    annotated[idx].flags.append(.hedging)
                }

                wordChoiceMatches.append(
                    WordChoiceMatch(
                        phrase: phrase,
                        wordIndices: indices,
                        timestamp: words[index].timestamp
                    )
                )
                index = end
                matched = true
                break
            }
            if !matched {
                index += 1
            }
        }

        // Preserve acoustic or alternative-substring fillers pre-tagged on TimedWords.
        for idx in annotated.indices where annotated[idx].flags.contains(.filler) && !consumedFillerIndices.contains(idx) {
            consumedFillerIndices.insert(idx)
            let phrase = annotated[idx].normalizedText.isEmpty ? "um/uh" : annotated[idx].normalizedText
            fillerMatches.append(
                FillerMatch(
                    phrase: phrase,
                    wordIndices: [idx],
                    timestamp: annotated[idx].timestamp,
                    isCustom: false
                )
            )
            fillerBreakdown[phrase, default: 0] += 1
        }
        fillerMatches.sort { $0.timestamp < $1.timestamp }

        // 3. Detect Inclusive Language Flags
        var inclusiveMatches: [InclusiveLanguageMatch] = []
        var consumedInclusiveIndices = Set<Int>()
        index = 0
        while index < normalizedTokens.count {
            var matched = false
            for (phrase, parts, alternative) in sortedInclusive {
                let end = index + parts.count
                guard end <= normalizedTokens.count else { continue }
                let slice = Array(normalizedTokens[index..<end])
                guard slice == parts else { continue }

                let indices = Array(index..<end)
                guard indices.allSatisfy({ !consumedInclusiveIndices.contains($0) }) else { continue }

                consumedInclusiveIndices.formUnion(indices)
                for idx in indices where !annotated[idx].flags.contains(.inclusiveFlag) {
                    annotated[idx].flags.append(.inclusiveFlag)
                }

                inclusiveMatches.append(
                    InclusiveLanguageMatch(
                        phrase: phrase,
                        suggestedAlternative: alternative,
                        wordIndices: indices,
                        timestamp: words[index].timestamp
                    )
                )
                index = end
                matched = true
                break
            }
            if !matched {
                index += 1
            }
        }

        // Preserve acoustic or alternative-substring fillers pre-tagged on TimedWords.
        for idx in annotated.indices where annotated[idx].flags.contains(.filler) && !consumedFillerIndices.contains(idx) {
            consumedFillerIndices.insert(idx)
            let phrase = annotated[idx].normalizedText.isEmpty ? "um/uh" : annotated[idx].normalizedText
            fillerMatches.append(
                FillerMatch(
                    phrase: phrase,
                    wordIndices: [idx],
                    timestamp: annotated[idx].timestamp,
                    isCustom: false
                )
            )
            fillerBreakdown[phrase, default: 0] += 1
        }
        fillerMatches.sort { $0.timestamp < $1.timestamp }

        return AnalysisOutput(
            annotatedWords: annotated,
            fillerMatches: fillerMatches,
            wordChoiceMatches: wordChoiceMatches,
            inclusiveMatches: inclusiveMatches,
            fillerBreakdown: fillerBreakdown
        )
    }

    private func isContextualLike(tokens: [String], at index: Int) -> Bool {
        let prev = index > 0 ? tokens[index - 1] : nil
        let next = index + 1 < tokens.count ? tokens[index + 1] : nil

        if let prev, Self.likePrecedingGuard.contains(prev) {
            return true
        }
        if let prev, let next,
           Self.likeFollowingGuard.contains(next),
           ["i", "we", "they", "you", "he", "she"].contains(prev) {
            return true
        }
        return false
    }

    private func isContextualRight(tokens: [String], at index: Int) -> Bool {
        let prev = index > 0 ? tokens[index - 1] : nil
        let next = index + 1 < tokens.count ? tokens[index + 1] : nil

        if let prev, Self.rightPrecedingGuard.contains(prev) {
            return true
        }
        if let next, Self.rightFollowingGuard.contains(next) {
            return true
        }
        return false
    }
}
