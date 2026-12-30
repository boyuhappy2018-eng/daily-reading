import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum AIProviderKind: String, Codable, Hashable, CaseIterable, Sendable {
    case googleGemini = "google_gemini"
    case openAICompatible = "openai_compatible"

    public var displayName: String {
        switch self {
        case .googleGemini: return "Google Gemini (Native + Search)"
        case .openAICompatible: return "OpenAI-Compatible"
        }
    }

    /// Accepts both Swift snake_case (`google_gemini`, `openai_compatible`) and PWA camelCase
    /// (`googleGemini`, `openAICompatible`) wire strings for lossless cross-platform sync.
    public static func fromSyncString(_ raw: String) -> AIProviderKind? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "google_gemini", "googlegemini", "gemini":
            return .googleGemini
        case "openai_compatible", "openaicompatible", "openai", "groq":
            return .openAICompatible
        default:
            return nil
        }
    }
}

public struct AICompanionConfiguration: Codable, Hashable, Sendable {
    public var provider: AIProviderKind
    public var endpointURL: String
    public var modelName: String
    public var apiKey: String
    public var enableGoogleSearchGrounding: Bool
    public var remoteFeedURL: String

    public static let defaultGeminiBaseURL = "https://generativelanguage.googleapis.com/v1beta"
    public static let defaultGeminiModel = "gemini-4-hydrogen"
    public static let recommendedGeminiModels: [String] = [
        "gemini-helium",
        "gemini-4-neon",
        "gemini-4-carbon",
        "gemini-4-hydrogen",
        "gemini-3.8-flash",
        "gemini-2.5-pro"
    ]

    public init(
        provider: AIProviderKind = .googleGemini,
        endpointURL: String = AICompanionConfiguration.defaultGeminiBaseURL,
        modelName: String = AICompanionConfiguration.defaultGeminiModel,
        apiKey: String = "",
        enableGoogleSearchGrounding: Bool = true,
        remoteFeedURL: String = ""
    ) {
        self.provider = provider
        self.endpointURL = endpointURL
        self.modelName = modelName
        self.apiKey = apiKey
        self.enableGoogleSearchGrounding = enableGoogleSearchGrounding
        self.remoteFeedURL = remoteFeedURL
    }

    private enum CodingKeys: String, CodingKey {
        case provider
        case endpointURL
        case modelName
        case apiKey
        case enableGoogleSearchGrounding
        case remoteFeedURL
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedKey = try container.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
        let decodedEndpoint = try container.decodeIfPresent(String.self, forKey: .endpointURL) ?? ""
        let decodedModel = try container.decodeIfPresent(String.self, forKey: .modelName) ?? ""
        let decodedFeed = try container.decodeIfPresent(String.self, forKey: .remoteFeedURL) ?? ""
        let decodedSearch = try container.decodeIfPresent(Bool.self, forKey: .enableGoogleSearchGrounding) ?? true

        if let explicitProvider = try container.decodeIfPresent(AIProviderKind.self, forKey: .provider) {
            self.provider = explicitProvider
            self.endpointURL = decodedEndpoint.isEmpty ? Self.defaultGeminiBaseURL : decodedEndpoint
            self.modelName = decodedModel.isEmpty ? Self.defaultGeminiModel : decodedModel
        } else if !decodedKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  decodedEndpoint.localizedCaseInsensitiveContains("openai") || decodedModel.localizedCaseInsensitiveContains("gpt") {
            self.provider = .openAICompatible
            self.endpointURL = decodedEndpoint
            self.modelName = decodedModel
        } else {
            self.provider = .googleGemini
            self.endpointURL = Self.defaultGeminiBaseURL
            self.modelName = Self.defaultGeminiModel
        }

        self.apiKey = decodedKey
        self.enableGoogleSearchGrounding = decodedSearch
        self.remoteFeedURL = decodedFeed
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
            return "Enter a key for the selected provider in Settings first."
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
        let stripped = extractOutermostJSONObject(stripMarkdownCodeFence(rawText))
        let cleanedData = Data(stripped.utf8)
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

    public static func suggestedThemeChoices(forUnit unitNumber: Int) -> [String] {
        let blueprint = CurriculumHorizonPlanner.blueprint(forUnit: unitNumber)
        return [
            blueprint.title,
            "Unit \(unitNumber): Solitude, Conscience & Inner Freedom",
            "Unit \(unitNumber): Irony, Satire & Social Illusion",
            "Unit \(unitNumber): Aesthetics, Beauty & the Art of Seeing"
        ]
    }

    /// Builds a self-contained prompt that produces a validated 7-day Unit Pack (Days N...N+6,
    /// 6 Craft Notes across the 5-domain rotation, Week Quiz, and Monthly Exam on every 28th day).
    /// Incorporates optional reader choices, persistent Scholar Memory, and adaptive quiz/chat telemetry.
    public static func buildNextUnitPrompt(
        existingReadings: [ReadingEntryDTO],
        existingCraftNotes: [CraftNoteDTO],
        timezoneIdentifier: String = "Asia/Shanghai",
        choices: UnitGenerationChoices? = nil,
        scholarMemory: ScholarMemoryProfile? = nil,
        adaptiveDigest: String? = nil
    ) -> String {
        let existingReadings = existingReadings.scheduled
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

        let chosenTheme = (choices?.selectedThemeOption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? choices!.selectedThemeOption
            : blueprint.title

        var personalizationBlocks: [String] = []
        if let choices {
            var lines = [
                "READER PRE-GENERATION CHOICES FOR UNIT \(nextUnitNumber):",
                "- Selected Theme Direction: \(chosenTheme)",
                "- Target Rigor: \(choices.difficulty.rawValue)",
                "- Pedagogical Focus Priority: \(choices.focusPriority.rawValue)"
            ]
            let customNote = choices.customAuthorOrTopicNote.trimmingCharacters(in: .whitespacesAndNewlines)
            if !customNote.isEmpty {
                lines.append("- Specific Reader Request / Preferred Authors: \(customNote)")
            }
            personalizationBlocks.append(lines.joined(separator: "\n"))
        }
        if let scholarMemory {
            personalizationBlocks.append(scholarMemory.renderPromptContext())
        }
        if choices?.incorporatePastPerformanceAndChat != false,
           let digest = adaptiveDigest,
           !digest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            personalizationBlocks.append("ADAPTIVE PERFORMANCE, REFLECTIONS & SEMINAR DIALOGUE TELEMETRY:\n\(digest)")
        }
        let personalizationSection = personalizationBlocks.isEmpty
            ? ""
            : "\n\n" + personalizationBlocks.joined(separator: "\n\n") + "\n"

        return """
        You are the Curriculum Editor for Daily Reading (100% English, IB Grade 10->12 Literature & Philosophy).
        Generate ONLY raw valid JSON (no markdown fences) matching `SupplementalCurriculumPackDTO` for:
        - Unit \(blueprint.unitNumber): \(chosenTheme)
        - Days \(startDay)–\(endDay) starting at dateBJT "\(firstDateBJT)" (increment +1 day each in Asia/Shanghai)
        - Target Tier: \(choices?.difficulty.rawValue ?? blueprint.gradeLevelTier)
        - Suggested Canonical Authors (cross-era spiral; avoid repeating recent authors: \(priorAuthors)): \(blueprint.suggestedAuthors.joined(separator: ", "))\(personalizationSection)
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

    /// Calls native Google Gemini (with live Google Search grounding) by default, or any OpenAI-compatible
    /// endpoint as fallback, to generate, decode, and validate the next 7-day Unit Pack.
    public static func generateNextUnitWithAI(
        config: AICompanionConfiguration,
        existingReadings: [ReadingEntryDTO],
        existingCraftNotes: [CraftNoteDTO],
        timezoneIdentifier: String = "Asia/Shanghai",
        choices: UnitGenerationChoices? = nil,
        scholarMemory: ScholarMemoryProfile? = nil,
        adaptiveDigest: String? = nil
    ) async throws -> SupplementalCurriculumPackDTO {
        let cleanKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else {
            throw CurriculumExpansionError.missingEndpointOrKey
        }

        let prompt = buildNextUnitPrompt(
            existingReadings: existingReadings,
            existingCraftNotes: existingCraftNotes,
            timezoneIdentifier: timezoneIdentifier,
            choices: choices,
            scholarMemory: scholarMemory,
            adaptiveDigest: adaptiveDigest
        )

        let systemText = """
        You are an uncompromising classical humanities & rhetoric curriculum architect.
        Verify every public-domain text title, author, publication year, and biographical fact carefully (use live Search if enabled) so nothing is misattributed or hallucinated.
        Tailor thematic framing, open questions, and MCQ distractors to the reader's persistent memory, choices, and past quiz patterns.
        Output strictly valid raw JSON conforming to the Daily Reading schema in 100% crisp English with zero surrounding commentary.
        """

        let response = try await GeminiClient.generateContent(
            config: config,
            systemInstruction: systemText,
            turns: [SeminarDialogueTurn(role: .user, text: prompt)],
            useGoogleSearch: config.enableGoogleSearchGrounding,
            temperature: 0.25,
            responseMimeType: config.enableGoogleSearchGrounding ? nil : "application/json"
        )

        let cleanedJSON = extractOutermostJSONObject(stripMarkdownCodeFence(response.text))
        var pack = try decodeAndValidatePack(from: Data(cleanedJSON.utf8))
        let last = existingReadings.scheduled.max { $0.dayNumber < $1.dayNumber }
        let start = (last?.dayNumber ?? 0) + 1
        let unit = (start - 1) / 7 + 1
        let firstNote = (existingCraftNotes.map(\.noteNumber).max() ?? 0) + 1
        let days = pack.readings.sorted { $0.dayNumber < $1.dayNumber }
        guard days.count == 7, days.scheduled.count == 7,
              days.enumerated().allSatisfy({ i, day in
                  day.dayNumber == start + i && day.unitNumber == unit && !day.completed &&
                  day.dateBJT == BJTScheduler.addingDays(i + 1, toDateBJT: last?.dateBJT ?? "2026-12-02", timezoneIdentifier: timezoneIdentifier)
              }),
              pack.craftNotes.map(\.noteNumber).sorted() == Array(firstNote..<(firstNote + 6)),
              pack.weeklyCraftQuizzes.map(\.weekNumber) == [unit],
              pack.monthlyExams.map(\.examNumber) == (unit % 4 == 0 ? [unit / 4] : []) else {
            throw CurriculumExpansionError.invalidJSON("The generated unit has incomplete or misaligned days, notes or assessments. Nothing imported.")
        }
        for i in pack.readings.indices { pack.readings[i].clearGeneratedProgress() }
        for i in pack.craftNotes.indices { pack.craftNotes[i].readCompleted = false }
        for i in pack.weeklyCraftQuizzes.indices {
            pack.weeklyCraftQuizzes[i].status = .pending
            pack.weeklyCraftQuizzes[i].score = nil
            pack.weeklyCraftQuizzes[i].userAnswers = nil
            pack.weeklyCraftQuizzes[i].notes = nil
        }
        for i in pack.monthlyExams.indices {
            pack.monthlyExams[i].status = .pending
            pack.monthlyExams[i].score = nil
            pack.monthlyExams[i].userAnswers = nil
            pack.monthlyExams[i].notes = nil
            pack.monthlyExams[i].strengthsAndFocus = nil
        }
        return pack
    }

    /// Commissions a bespoke on-demand Special Edition Reading tailored to whatever mood, author,
    /// genre, length, or intellectual curiosity the reader specifies right now.
    public static func generateSpecialEditionReading(
        config: AICompanionConfiguration,
        request: SpecialEditionRequest,
        existingReadings: [ReadingEntryDTO],
        scholarMemory: ScholarMemoryProfile,
        adaptiveDigest: String,
        timezoneIdentifier: String = "Asia/Shanghai"
    ) async throws -> ReadingEntryDTO {
        let cleanKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else {
            throw CurriculumExpansionError.missingEndpointOrKey
        }

        let nextDayNumber = Int.random(in: 100_000...999_999_999)
        let todayBJT = BJTScheduler.dateStringBJT(from: Date(), timezoneIdentifier: timezoneIdentifier)
        let unitNumber = 0
        let prompt = """
        Commission ONE bespoke Special Edition Reading for Daily Reading as a single raw JSON object matching `ReadingEntryDTO` (no markdown fences, 100% crisp English).

        READER'S SPECIAL REQUEST:
        - Mood / Topic / Prompt: \(request.topicOrPrompt)
        - Preferred Author or Era: \(request.preferredAuthorOrEra.isEmpty ? "Curator's best match" : request.preferredAuthorOrEra)
        - Preferred Genre: \(request.preferredGenre)
        - Target Reading Length: \(request.targetLength.rawValue) (set `estimatedMinutes` to "\(request.targetLength.estimatedMinutesBadge)")
        - Extra Custom Requirements: \(request.customConstraints.isEmpty ? "None" : request.customConstraints)

        \(scholarMemory.renderPromptContext())

        RECENT READING & CHAT CONTEXT:
        \(adaptiveDigest)

        REQUIRED JSON FIELDS FOR `ReadingEntryDTO`:
        - "dayNumber": \(nextDayNumber)
        - "dateBJT": "\(todayBJT)"
        - "unitNumber": \(unitNumber)
        - "unitTheme": "Special Edition · Reader Commission"
        - "eraLabel": string, "genreLabel": string
        - "author": string, "workTitle": string, "excerptLabel": string, "year": string, "translator": string or null
        - "sourceLabel": authoritative public-domain source, "sourceURL": valid HTTPS link
        - "estimatedMinutes": "\(request.targetLength.estimatedMinutesBadge)"
        - "isExcerpt": boolean (if true, include crisp 1-sentence "excerptContext"; if false, omit "excerptContext")
        - "textBlocks": array of {"type": "stanza"|"prose_paragraph"|"verse_quote"|"dialogue", "lines": [string]} preserving exact stanza breaks
        - "authorBackground": 2-3 objects of {"heading": string, "body": string}
        - "vocabulary": EXACTLY 5 objects of {"word": string, "partOfSpeech": string, "definition": string, "mastered": false, "dayNumber": \(nextDayNumber)}
        - "openQuestion": 1 profound, provocative seminar question
        - "quiz": EXACTLY 3 objects of {"id": "Q1".."Q3", "prompt": string, "options": [{"key":"A","text":...},...D], "correctKey": "A"|"B"|"C"|"D", "explanation": string, "sourceRef": string}
        - "completed": false
        """

        let systemText = """
        You are an elite literary curator commissioning a bespoke Special Edition reading for a thoughtful reader.
        Select a genuine, authoritative public-domain literary or philosophical text (never invent fake quotes), preserve stanza/paragraph structure faithfully, and return ONLY valid raw JSON for `ReadingEntryDTO`.
        """

        let response = try await GeminiClient.generateContent(
            config: config,
            systemInstruction: systemText,
            turns: [SeminarDialogueTurn(role: .user, text: prompt)],
            useGoogleSearch: config.enableGoogleSearchGrounding,
            temperature: 0.35,
            responseMimeType: config.enableGoogleSearchGrounding ? nil : "application/json"
        )

        let cleanedJSON = extractOutermostJSONObject(stripMarkdownCodeFence(response.text))
        let data = Data(cleanedJSON.utf8)
        var entry: ReadingEntryDTO
        if let direct = try? JSONDecoder().decode(ReadingEntryDTO.self, from: data) {
            entry = direct
        } else if let wrapped = try? JSONDecoder().decode(SupplementalCurriculumPackDTO.self, from: data),
                  let first = wrapped.readings.first {
            entry = first
        } else {
            throw CurriculumExpansionError.invalidJSON("AI response could not be decoded into a Special Edition ReadingEntryDTO.")
        }

        entry.dayNumber = nextDayNumber
        entry.unitNumber = unitNumber
        entry.dateBJT = todayBJT
        entry.unitTheme = "Special Edition · Reader Commission"
        entry.clearGeneratedProgress()
        let issues = CurriculumValidator.validate(
            pack: SupplementalCurriculumPackDTO(
                readings: [entry],
                craftNotes: [],
                weeklyCraftQuizzes: [],
                monthlyExams: []
            )
        )
        if !issues.isEmpty {
            throw CurriculumExpansionError.validationFailed(issues)
        }
        return entry
    }

    public static func extractMessageContent(fromOpenAIResponse data: Data) throws -> String {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw CurriculumExpansionError.invalidJSON("OpenAI-compatible response missing choices[0].message.content")
        }
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CurriculumExpansionError.invalidJSON("Empty model reply. Please retry.")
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
        if let fenceStart = trimmed.range(of: "```json") ?? trimmed.range(of: "```") {
            let afterHeader = trimmed[fenceStart.upperBound...]
            if let fenceEnd = afterHeader.range(of: "```") {
                return String(afterHeader[..<fenceEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return trimmed
    }

    public static func extractOutermostJSONObject(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let firstBrace = trimmed.firstIndex(of: "{"),
              let lastBrace = trimmed.lastIndex(of: "}"),
              firstBrace <= lastBrace else {
            return trimmed
        }
        return String(trimmed[firstBrace...lastBrace])
    }
}

private extension ReadingEntryDTO {
    mutating func clearGeneratedProgress() {
        completed = false
        score = nil
        userAnswers = nil
        completedAtISO = nil
        personalReflection = nil
        for i in vocabulary.indices {
            vocabulary[i].dayNumber = dayNumber
            vocabulary[i].reviewCount = 0
            vocabulary[i].mastered = false
            vocabulary[i].nextReviewDateBJT = nil
        }
    }
}
