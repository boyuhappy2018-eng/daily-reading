import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct AICompanionConfiguration: Codable, Hashable, Sendable {
    public var endpointURL: String
    public var modelName: String
    public var apiKey: String
    public var remoteFeedURL: String

    public init(
        endpointURL: String = "https://api.openai.com/v1/chat/completions",
        modelName: String = "gpt-4o-mini",
        apiKey: String = "",
        remoteFeedURL: String = ""
    ) {
        self.endpointURL = endpointURL
        self.modelName = modelName
        self.apiKey = apiKey
        self.remoteFeedURL = remoteFeedURL
    }
}

public enum CurriculumExpansionError: Error, LocalizedError, Sendable {
    case invalidJSON(String)
    case validationFailed([CurriculumValidationIssue])
    case missingEndpointOrKey
    case networkFailure(String)

    public var errorDescription: String? {
        switch self {
        case .invalidJSON(let detail):
            return "Could not decode curriculum pack JSON: \(detail)"
        case .validationFailed(let issues):
            let summary = issues.prefix(3).map { "\($0.scope): \($0.message)" }.joined(separator: " | ")
            return "Pack failed Daily Reading quality checks: \(summary)"
        case .missingEndpointOrKey:
            return "Enter an OpenAI-compatible API endpoint and key first, or copy the prompt to generate JSON externally."
        case .networkFailure(let detail):
            return "Network request failed: \(detail)"
        }
    }
}

public enum AICurriculumService {
    /// Decodes and validates either a `SupplementalCurriculumPackDTO` or a full `CurriculumPayloadDTO`
    /// (so both incremental Unit Packs and full Google-Sheet backups can be imported seamlessly).
    public static func decodeAndValidatePack(from jsonData: Data) throws -> SupplementalCurriculumPackDTO {
        let rawText = String(decoding: jsonData, as: UTF8.self)
        let cleanedData = Data(stripMarkdownCodeFence(rawText).utf8)
        let decoder = JSONDecoder()
        let pack: SupplementalCurriculumPackDTO
        if let supplemental = try? decoder.decode(SupplementalCurriculumPackDTO.self, from: cleanedData) {
            pack = supplemental
        } else if let full = try? decoder.decode(CurriculumPayloadDTO.self, from: cleanedData) {
            pack = SupplementalCurriculumPackDTO(
                readings: full.readings,
                craftNotes: full.craftNotes,
                weeklyCraftQuizzes: full.weeklyCraftQuizzes,
                monthlyExams: full.monthlyExams
            )
        } else {
            throw CurriculumExpansionError.invalidJSON("JSON does not match SupplementalCurriculumPackDTO or CurriculumPayloadDTO.")
        }

        let issues = CurriculumValidator.validate(pack: pack)
        if !issues.isEmpty {
            throw CurriculumExpansionError.validationFailed(issues)
        }
        return pack
    }

    /// Builds a self-contained prompt that produces a validated 7-day Unit Pack (Days N...N+6,
    /// 6 Craft Notes across the 5-domain rotation, Week Quiz, and Monthly Exam on every 28th day).
    /// Can be executed via the in-app OpenAI-compatible client OR copied into any free LLM web chat.
    public static func buildNextUnitPrompt(
        existingReadings: [ReadingEntryDTO],
        existingCraftNotes: [CraftNoteDTO],
        timezoneIdentifier: String = "Asia/Shanghai"
    ) -> String {
        let lastDay = existingReadings.map(\.dayNumber).max() ?? 0
        let startDay = lastDay + 1
        let endDay = startDay + 6
        let nextUnitNumber = (startDay - 1) / 7 + 1
        let blueprint = CurriculumHorizonPlanner.blueprint(forUnit: nextUnitNumber)

        let lastNote = existingCraftNotes.map(\.noteNumber).max() ?? 0
        let firstNote = lastNote + 1
        let lastNote6 = firstNote + 5
        let includesMonthlyExam = (endDay % 28 == 0)

        let lastDateBJT = existingReadings.sorted(by: { $0.dayNumber < $1.dayNumber }).last?.dateBJT ?? "2026-12-02"
        let firstDateBJT = BJTScheduler.addingDays(1, toDateBJT: lastDateBJT, timezoneIdentifier: timezoneIdentifier) ?? "2026-12-03"
        let priorAuthors = Array(Set(existingReadings.map(\.author))).sorted().joined(separator: ", ")

        return """
        You are the Curriculum Editor for Daily Reading (100% English, IB Grade 10->12 Literature & Philosophy).
        Generate ONLY raw valid JSON (no markdown fences) matching `SupplementalCurriculumPackDTO` for:
        - Unit \(blueprint.unitNumber): \(blueprint.title)
        - Days \(startDay)–\(endDay) starting at dateBJT "\(firstDateBJT)" (increment +1 day each in Asia/Shanghai)
        - Target Tier: \(blueprint.gradeLevelTier)
        - Suggested Canonical Authors (cross-era spiral; avoid repeating recent authors: \(priorAuthors)): \(blueprint.suggestedAuthors.joined(separator: ", "))

        STRICT RULES:
        1. Every passage must be a verbatim, authoritative public-domain work/excerpt (or pre-1930 translation) with real sourceLabel + HTTPS sourceURL.
        2. Preserve stanza line breaks in `textBlocks` (`type`: "stanza" | "prose_paragraph" | "verse_quote" | "dialogue", `lines`: string[]). Never collapse stanzas.
        3. If `isExcerpt == true`, provide a crisp 1-sentence `excerptContext`. If `isExcerpt == false` (standalone poem/short essay), OMIT `excerptContext`.
        4. Include EXACTLY 5 `vocabulary` items from the passage (`word`, `partOfSpeech`, concise `definition` <= 15 words).
        5. Include 1 profound `openQuestion` (1 sentence), `authorBackground` (2-3 sections), and EXACTLY 3 `quiz` MCQs (`id`: "Q1".."Q3", options A–D, `correctKey`, `explanation`).
        6. Day \(endDay) MUST include `unitSynthesis` (`unitNumber`: \(nextUnitNumber), `unitTheme`, `synthesisHeadline`, `intellectualSynthesis`, `crossEraConnections`).
        7. Include `craftNotes` #\(firstNote)–#\(lastNote6) (Days \(startDay)–\(startDay + 5)) rotating across the 5 domains ("Poetics & Prosody", "Rhetorical & Literary Devices", "Literary Movements & Theory", "Core Philosophical Concepts", "Close-Reading & Seminar Craft").
        8. Include `weeklyCraftQuizzes` for weekNumber \(nextUnitNumber) (dateBJT = Day \(endDay)'s date) with 6 MCQs (1 per Craft Note #\(firstNote)–#\(lastNote6), `sourceRef`: "Note #...").
        9. \(includesMonthlyExam ? "Include `monthlyExams` #\(endDay / 28) with 12 integrative MCQs + optionalSynthesisPrompt." : "Set `monthlyExams`: [].")
        """
    }

    /// Fetches a remote JSON curriculum feed (`SupplementalCurriculumPackDTO` or `CurriculumPayloadDTO`).
    public static func fetchRemoteFeed(from urlString: String) async throws -> SupplementalCurriculumPackDTO {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https" || url.scheme == "http" else {
            throw CurriculumExpansionError.networkFailure("Please enter a valid HTTPS feed URL.")
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw CurriculumExpansionError.networkFailure("HTTP \(http.statusCode) while fetching curriculum feed.")
            }
            return try decodeAndValidatePack(from: data)
        } catch let err as CurriculumExpansionError {
            throw err
        } catch {
            throw CurriculumExpansionError.networkFailure(error.localizedDescription)
        }
    }

    /// Calls any OpenAI-compatible Chat Completions endpoint (OpenAI, DeepSeek, Gemini OpenAI endpoint,
    /// OpenRouter, or Ollama) to generate, decode, and validate the next 7-day Unit Pack.
    public static func generateNextUnitWithAI(
        config: AICompanionConfiguration,
        existingReadings: [ReadingEntryDTO],
        existingCraftNotes: [CraftNoteDTO],
        timezoneIdentifier: String = "Asia/Shanghai"
    ) async throws -> SupplementalCurriculumPackDTO {
        let cleanEndpoint = config.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanEndpoint.isEmpty, !cleanKey.isEmpty, let url = URL(string: cleanEndpoint) else {
            throw CurriculumExpansionError.missingEndpointOrKey
        }

        let prompt = buildNextUnitPrompt(
            existingReadings: existingReadings,
            existingCraftNotes: existingCraftNotes,
            timezoneIdentifier: timezoneIdentifier
        )

        let bodyDict: [String: Any] = [
            "model": config.modelName.isEmpty ? "gpt-4o-mini" : config.modelName,
            "temperature": 0.25,
            "response_format": ["type": "json_object"],
            "messages": [
                ["role": "system", "content": "You output strictly valid JSON conforming to the Daily Reading schema in 100% English."],
                ["role": "user", "content": prompt]
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: bodyDict)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let errText = String(decoding: data, as: UTF8.self)
                throw CurriculumExpansionError.networkFailure("API HTTP \(http.statusCode): \(errText.prefix(220))")
            }

            let rawJSONText = try extractMessageContent(fromOpenAIResponse: data)
            let cleanedJSON = stripMarkdownCodeFence(rawJSONText)
            return try decodeAndValidatePack(from: Data(cleanedJSON.utf8))
        } catch let err as CurriculumExpansionError {
            throw err
        } catch {
            throw CurriculumExpansionError.networkFailure(error.localizedDescription)
        }
    }

    public static func extractMessageContent(fromOpenAIResponse data: Data) throws -> String {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw CurriculumExpansionError.invalidJSON("OpenAI-compatible response missing choices[0].message.content")
        }
        return content
    }

    public static func stripMarkdownCodeFence(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            let lines = trimmed.components(separatedBy: .newlines)
            let droppedFirst = lines.dropFirst()
            let droppedLast = (droppedFirst.last?.trimmingCharacters(in: .whitespaces) == "```")
                ? droppedFirst.dropLast()
                : droppedFirst
            return droppedLast.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }
}
