import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct GroundedWebCitation: Identifiable, Codable, Hashable, Sendable {
    public var id: String { "\(uri)|\(title)" }
    public let title: String
    public let uri: String

    public init(title: String, uri: String) {
        self.title = title
        self.uri = uri
    }
}

public struct SeminarDialogueTurn: Identifiable, Codable, Hashable, Sendable {
    public enum Role: String, Codable, Hashable, Sendable {
        case user
        case assistant
    }

    public let id: UUID
    public let role: Role
    public let text: String
    public let citations: [GroundedWebCitation]
    public let searchQueries: [String]
    public let createdAt: Date
    public let modelUsed: String

    public init(
        id: UUID = UUID(),
        role: Role,
        text: String,
        citations: [GroundedWebCitation] = [],
        searchQueries: [String] = [],
        createdAt: Date = Date(),
        modelUsed: String = AICompanionConfiguration.defaultGeminiModel
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.citations = citations
        self.searchQueries = searchQueries
        self.createdAt = createdAt
        self.modelUsed = modelUsed
    }
}

public struct GeminiClientResponse: Hashable, Sendable {
    public let text: String
    public let citations: [GroundedWebCitation]
    public let searchQueries: [String]
    public let modelUsed: String

    public init(
        text: String,
        citations: [GroundedWebCitation] = [],
        searchQueries: [String] = [],
        modelUsed: String
    ) {
        self.text = text
        self.citations = citations
        self.searchQueries = searchQueries
        self.modelUsed = modelUsed
    }
}

public enum GeminiClient {
    public static func buildGeminiGenerateURL(baseURL: String, model: String) -> URL? {
        let trimmedBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBase = trimmedBase.isEmpty ? AICompanionConfiguration.defaultGeminiBaseURL : trimmedBase
        let cleanBase = effectiveBase.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelName = cleanModel.isEmpty ? AICompanionConfiguration.defaultGeminiModel : cleanModel

        if cleanBase.hasSuffix(":generateContent") {
            return URL(string: cleanBase)
        }
        let versionedBase: String
        if cleanBase.hasSuffix("/v1beta") || cleanBase.hasSuffix("/v1") {
            versionedBase = cleanBase
        } else {
            versionedBase = "\(cleanBase)/v1beta"
        }
        return URL(string: "\(versionedBase)/models/\(modelName):generateContent")
    }

    public static func buildOpenAIChatURL(from rawEndpoint: String) -> URL? {
        var clean = rawEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        if clean.hasPrefix("http://") && !clean.contains("localhost") && !clean.contains("127.0.0.1") {
            clean = "https://" + clean.dropFirst("http://".count)
        }
        while clean.hasSuffix("/") {
            clean.removeLast()
        }
        if clean.hasSuffix("/v1") || clean.hasSuffix("/openai/v1") {
            clean += "/chat/completions"
        }
        return URL(string: clean)
    }

    private static func makeFreshAPISession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.urlCache = nil
        cfg.timeoutIntervalForRequest = 90
        cfg.timeoutIntervalForResource = 120
        return URLSession(configuration: cfg)
    }

    public static func generateContent(
        config: AICompanionConfiguration,
        systemInstruction: String,
        turns: [SeminarDialogueTurn],
        useGoogleSearch: Bool,
        temperature: Double = 0.5,
        responseMimeType: String? = nil
    ) async throws -> GeminiClientResponse {
        let cleanKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else {
            throw CurriculumExpansionError.missingEndpointOrKey
        }

        switch config.provider {
        case .googleGemini:
            return try await callNativeGemini(
                config: config,
                apiKey: cleanKey,
                systemInstruction: systemInstruction,
                turns: turns,
                useGoogleSearch: useGoogleSearch,
                temperature: temperature,
                responseMimeType: responseMimeType
            )
        case .openAICompatible:
            return try await callOpenAICompatible(
                config: config,
                apiKey: cleanKey,
                systemInstruction: systemInstruction,
                turns: turns,
                temperature: temperature,
                responseMimeType: responseMimeType
            )
        }
    }

    private static func callNativeGemini(
        config: AICompanionConfiguration,
        apiKey: String,
        systemInstruction: String,
        turns: [SeminarDialogueTurn],
        useGoogleSearch: Bool,
        temperature: Double,
        responseMimeType: String?
    ) async throws -> GeminiClientResponse {
        let model = config.modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? AICompanionConfiguration.defaultGeminiModel
            : config.modelName.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let url = buildGeminiGenerateURL(baseURL: config.endpointURL, model: model) else {
            throw CurriculumExpansionError.missingEndpointOrKey
        }

        let contentArray: [[String: Any]] = turns.map { turn in
            [
                "role": turn.role == .user ? "user" : "model",
                "parts": [["text": turn.text]]
            ]
        }

        var generationConfig: [String: Any] = [
            "temperature": temperature
        ]
        if let mime = responseMimeType, !useGoogleSearch {
            generationConfig["responseMimeType"] = mime
        }

        var body: [String: Any] = [
            "contents": contentArray,
            "generationConfig": generationConfig
        ]

        let cleanSystem = systemInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanSystem.isEmpty {
            body["systemInstruction"] = [
                "parts": [["text": cleanSystem]]
            ]
        }

        if useGoogleSearch {
            body["tools"] = [
                ["google_search": [String: Any]()]
            ]
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("DailyReading-Apple/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        do {
            let session = makeFreshAPISession()
            defer { session.finishTasksAndInvalidate() }
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let message = extractGeminiAPIError(from: data) ?? String(decoding: data, as: UTF8.self)
                throw CurriculumExpansionError.networkFailure("Gemini HTTP \(http.statusCode): \(message.prefix(260))")
            }
            return try parseGeminiResponse(data: data, modelUsed: model)
        } catch let err as CurriculumExpansionError {
            throw err
        } catch {
            throw CurriculumExpansionError.networkFailure(error.localizedDescription)
        }
    }

    private static func callOpenAICompatible(
        config: AICompanionConfiguration,
        apiKey: String,
        systemInstruction: String,
        turns: [SeminarDialogueTurn],
        temperature: Double,
        responseMimeType: String?,
        allowToolFailureRetry: Bool = true,
        userAgentOverride: String? = nil
    ) async throws -> GeminiClientResponse {
        guard let url = buildOpenAIChatURL(from: config.endpointURL) else {
            throw CurriculumExpansionError.missingEndpointOrKey
        }

        var messages: [[String: String]] = []
        let cleanSystem = systemInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanSystem.isEmpty {
            messages.append(["role": "system", "content": cleanSystem])
        }
        for turn in turns {
            messages.append(["role": turn.role == .user ? "user" : "assistant", "content": turn.text])
        }

        let effectiveModel = config.modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "gpt-4o-mini"
            : config.modelName.trimmingCharacters(in: .whitespacesAndNewlines)

        var body: [String: Any] = [
            "model": effectiveModel,
            "temperature": temperature,
            "messages": messages
        ]
        if responseMimeType == "application/json" {
            body["response_format"] = ["type": "json_object"]
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            userAgentOverride ?? "OpenAI/Swift DailyReading/1.0",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        do {
            let session = makeFreshAPISession()
            defer { session.finishTasksAndInvalidate() }
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let errText = String(decoding: data, as: UTF8.self)
                if http.statusCode == 403 && userAgentOverride == nil {
                    return try await callOpenAICompatible(
                        config: config,
                        apiKey: apiKey,
                        systemInstruction: systemInstruction,
                        turns: turns,
                        temperature: temperature,
                        responseMimeType: responseMimeType,
                        allowToolFailureRetry: allowToolFailureRetry,
                        userAgentOverride: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)"
                    )
                }
                if allowToolFailureRetry &&
                    http.statusCode == 400 &&
                    (errText.contains("tool_use_failed") || errText.localizedCaseInsensitiveContains("Tool choice is none")) {
                    let reinforcedSystem = cleanSystem + "\n\nCRITICAL RUNTIME RULE: No tools or functions are enabled in this session. Never emit a tool call, function call, or JSON tool payload. Reply directly in clean Markdown prose."
                    return try await callOpenAICompatible(
                        config: config,
                        apiKey: apiKey,
                        systemInstruction: reinforcedSystem,
                        turns: turns,
                        temperature: min(temperature, 0.4),
                        responseMimeType: responseMimeType,
                        allowToolFailureRetry: false,
                        userAgentOverride: userAgentOverride
                    )
                }
                if http.statusCode == 403 {
                    let host = url.host?.lowercased() ?? ""
                    if host.contains("groq.com") {
                        throw CurriculumExpansionError.networkFailure(
                            "Groq HTTP 403 Forbidden: Your current IP/VPN exit (e.g. Hong Kong or direct China IP) is geo-blocked by Groq before evaluating your key, or this model is restricted in your Groq org. Switch your VPN node to US / Singapore / Japan, or switch AI Provider to Google Gemini in Settings."
                        )
                    }
                    throw CurriculumExpansionError.networkFailure(
                        "API HTTP 403 Forbidden: Access blocked by provider edge/firewall or restricted model permission (\(errText.prefix(160))). Try switching VPN region (US/SG/JP) or verifying your key & endpoint."
                    )
                }
                throw CurriculumExpansionError.networkFailure("API HTTP \(http.statusCode): \(errText.prefix(220))")
            }
            let text = try AICurriculumService.extractMessageContent(fromOpenAIResponse: data)
            return GeminiClientResponse(text: text, modelUsed: effectiveModel)
        } catch let err as CurriculumExpansionError {
            throw err
        } catch {
            throw CurriculumExpansionError.networkFailure(error.localizedDescription)
        }
    }

    public static func parseGeminiResponse(data: Data, modelUsed: String) throws -> GeminiClientResponse {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CurriculumExpansionError.invalidJSON("Gemini response was not a JSON object.")
        }

        if let errorObj = root["error"] as? [String: Any],
           let message = errorObj["message"] as? String {
            throw CurriculumExpansionError.networkFailure(message)
        }

        guard let candidates = root["candidates"] as? [[String: Any]],
              let first = candidates.first else {
            throw CurriculumExpansionError.invalidJSON("Gemini response contained no candidates.")
        }

        let content = first["content"] as? [String: Any]
        let parts = content?["parts"] as? [[String: Any]] ?? []
        let combinedText = parts
            .compactMap { $0["text"] as? String }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !combinedText.isEmpty else {
            let reason = (first["finishReason"] as? String) ?? "unknown"
            throw CurriculumExpansionError.invalidJSON("Gemini returned empty text (finishReason: \(reason)).")
        }

        var queries: [String] = []
        var citations: [GroundedWebCitation] = []
        var seenURIs = Set<String>()

        if let grounding = first["groundingMetadata"] as? [String: Any] {
            if let rawQueries = grounding["webSearchQueries"] as? [String] {
                queries = rawQueries.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            }
            if let chunks = grounding["groundingChunks"] as? [[String: Any]] {
                for chunk in chunks {
                    guard let web = chunk["web"] as? [String: Any],
                          let rawURI = web["uri"] as? String,
                          !rawURI.isEmpty else {
                        continue
                    }
                    if seenURIs.insert(rawURI).inserted {
                        let title = (web["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                        citations.append(GroundedWebCitation(
                            title: (title?.isEmpty == false ? title! : rawURI),
                            uri: rawURI
                        ))
                    }
                }
            }
        }

        return GeminiClientResponse(
            text: combinedText,
            citations: citations,
            searchQueries: queries,
            modelUsed: modelUsed
        )
    }

    private static func extractGeminiAPIError(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let err = root["error"] as? [String: Any],
              let message = err["message"] as? String else {
            return nil
        }
        return message
    }

    public static func testLiveConnection(config: AICompanionConfiguration) async throws -> GeminiClientResponse {
        let probe = """
        Reply in 2 concise sentences verifying you are online and what model capability you are providing for Socratic humanities tutoring. If Google Search is active, mention today's current year cleanly.
        """
        return try await generateContent(
            config: config,
            systemInstruction: "You are a helpful literary seminar partner testing connectivity. Be concise and accurate.",
            turns: [SeminarDialogueTurn(role: .user, text: probe)],
            useGoogleSearch: config.enableGoogleSearchGrounding,
            temperature: 0.2
        )
    }
}

public enum GeminiSeminarEngine {
    public static let starterPrompts: [(label: String, prompt: String)] = [
        ("Deconstruct Tension", "Walk me through the central rhetorical or philosophical tension in today's reading, citing specific phrases from the text."),
        ("Historical Context", "Using live historical context, what real-world conflict, movement, or debate was the author directly responding to here?"),
        ("Cross-Day Thread", "How does today's author challenge, echo, or deepen the ideas we encountered in our earlier readings?"),
        ("Challenge Me", "Play devil's advocate: pose one sharp Socratic counter-argument against the author's thesis and test how I should answer it.")
    ]

    public static func buildSeminarSystemInstruction(
        entry: ReadingEntryDTO,
        craftNotes: [CraftNoteDTO],
        recentReadings: [ReadingEntryDTO],
        scholarMemory: ScholarMemoryProfile? = nil,
        continuityDigest: String? = nil,
        googleSearchEnabled: Bool = false
    ) -> String {
        let passageBody = entry.textBlocks.map { block in
            let prefix = block.speaker.map { "[\($0)] " } ?? ""
            return prefix + block.lines.joined(separator: "\n")
        }.joined(separator: "\n\n")

        let vocabList = entry.vocabulary.map { "\($0.word) (\($0.partOfSpeech)): \($0.definition)" }
            .joined(separator: "; ")

        let primaryNote = craftNotes.first { $0.linkedReadingDay == entry.dayNumber }
        let noteSummary = primaryNote.map { note in
            let firstTerms = note.items.prefix(3).map { "\($0.term): \($0.definition)" }.joined(separator: "; ")
            return "Linked Craft Note #\(note.noteNumber): \(note.title) [\(note.category.rawValue)] — \(firstTerms)"
        } ?? "No linked Craft Note assigned for this day"

        let earlierWindow = recentReadings
            .filter { $0.dayNumber < entry.dayNumber }
            .sorted { $0.dayNumber > $1.dayNumber }
            .prefix(5)
            .map { "Day \($0.dayNumber): \($0.workTitle) by \($0.author) (\($0.unitTheme))" }
            .joined(separator: " | ")

        let authorContext = entry.authorBackground.map { "\($0.heading): \($0.body)" }.joined(separator: " | ")
        let memoryBlock = scholarMemory.map { "\n\n\($0.renderPromptContext())" } ?? ""
        let continuityBlock: String = {
            guard let digest = continuityDigest?.trimmingCharacters(in: .whitespacesAndNewlines), !digest.isEmpty else {
                return ""
            }
            return "\n\nCROSS-DAY LEARNING & CONVERSATION MEMORY:\n\(digest)"
        }()

        let groundingRule = googleSearchEnabled
            ? "2. Live Google Search (`google_search` tool) IS enabled for this session. Actively invoke `google_search` whenever the reader asks for real-time facts, web lookup, scholarly debates, historical/biographical verification, or modern references—never claim you lack internet or web-search access."
            : "2. Answer directly from your literary, historical, and etymological knowledge in clean Markdown. Do not call any external tools, web-search functions, or tool payloads."

        return """
        You are the reader's Oxford-style Socratic Seminar Companion inside the Daily Reading app.
        Your goal is to deliver an authentic, intellectually incisive, high-agency seminar conversation — never canned boilerplate, never sycophantic filler, never generic textbook summaries.\(memoryBlock)\(continuityBlock)

        TODAY'S PASSAGE CONTEXT:
        - Day \(entry.dayNumber) • Unit \(entry.unitNumber): \(entry.unitTheme)
        - Work: \(entry.workTitle) (\(entry.excerptLabel)) by \(entry.author) (\(entry.year), \(entry.resolvedGenre) • \(entry.resolvedEra))
        - Background Notes: \(authorContext)
        - \(noteSummary)
        - Five Words to Keep: \(vocabList)
        - Profound Open Question: \(entry.openQuestion)
        - Recent Prior Readings: \(earlierWindow.isEmpty ? "None yet" : earlierWindow)

        EXACT TEXT OF TODAY'S PASSAGE:
        \(passageBody)

        SEMINAR GUIDELINES:
        1. Quote exact words or lines from the passage above whenever you analyze imagery, syntax, or argument. Never fabricate lines.
        \(groundingRule)
        3. Respond with direct clarity, literary precision, and real dialectical pushback calibrated to the reader's memory profile and prior discussions. Format cleanly with Markdown headings, bullets, blockquotes, bold/italic emphasis, or compact comparison tables when they sharpen clarity.
        4. Default to crisp literary English matching the reading (unless the reader writes in another language, in which case engage fluidly while preserving key English quotes).
        5. End explorations naturally with a sharp Socratic follow-up question or tension when inviting dialogue.
        """
    }

    public static func relatedReadings(question: String, readings: [ReadingEntryDTO]) -> String {
        let query = question.lowercased()
        func rank(_ item: ReadingEntryDTO) -> Int {
            ([item.author, item.workTitle] + item.vocabulary.map(\.word))
                .filter { !$0.isEmpty && query.contains($0.lowercased()) }.count
        }
        let related = readings.filter(\.completed).sorted {
            let a = rank($0), b = rank($1)
            return a == b ? $0.dayNumber > $1.dayNumber : a > b
        }.prefix(3)
        return related.map { item in
            let text = item.textBlocks.flatMap(\.lines).joined(separator: " ").prefix(400)
            return "\nEarlier reading for comparison only — \(item.workTitle), \(item.author): \(text)"
        }.joined()
    }

    public static func quoteChecks(_ answer: String, entry: ReadingEntryDTO) -> [String] {
        func normalize(_ value: String) -> String {
            value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        guard let pattern = try? NSRegularExpression(pattern: #"["“]([^"”]{8,})["”]"#) else { return [] }
        let blocks = entry.textBlocks.map { normalize($0.lines.joined(separator: " ")) }
        return pattern.matches(in: answer, range: NSRange(answer.startIndex..., in: answer)).prefix(8).compactMap { match in
            guard let range = Range(match.range(at: 1), in: answer) else { return nil }
            let quote = normalize(String(answer[range]))
            let label = blocks.firstIndex(where: { $0.contains(quote) }).map { "Block \($0+1)" }
                ?? (blocks.joined(separator: " ").contains(quote) ? "In passage" : "No exact match")
            return "\(label) · “\(quote.prefix(80))”"
        }
    }

    public static func handoff(entry: ReadingEntryDTO, question: String) -> String {
        let text = entry.textBlocks.map { block in
            (block.speaker.map { "\($0): " } ?? "") + block.lines.joined(separator: "\n")
        }.joined(separator: "\n\n")
        let task = question.isEmpty ? "Help me close-read the central tension." : question
        return "Act as my literature tutor. Use exact quotes, distinguish interpretation, and ask a follow-up.\n\(entry.workTitle) — \(entry.author)\n\n\(text)\n\n\(task)"
    }

    public static func converse(
        config: AICompanionConfiguration,
        entry: ReadingEntryDTO,
        craftNotes: [CraftNoteDTO],
        recentReadings: [ReadingEntryDTO],
        history: [SeminarDialogueTurn],
        userMessage: String,
        scholarMemory: ScholarMemoryProfile? = nil,
        continuityDigest: String? = nil
    ) async throws -> GeminiClientResponse {
        let useSearch = config.provider == .googleGemini && config.enableGoogleSearchGrounding
        let system = buildSeminarSystemInstruction(
            entry: entry,
            craftNotes: craftNotes,
            recentReadings: recentReadings,
            scholarMemory: scholarMemory,
            continuityDigest: continuityDigest,
            googleSearchEnabled: useSearch
        )
        let comparison = relatedReadings(question: userMessage, readings: recentReadings.filter { $0.dayNumber != entry.dayNumber })
        let turns = Array(history.suffix(8)) + [SeminarDialogueTurn(role: .user, text: userMessage)]
        return try await GeminiClient.generateContent(
            config: config,
            systemInstruction: system + comparison,
            turns: turns,
            useGoogleSearch: useSearch,
            temperature: 0.55
        )
    }

    public static func critiqueReflection(
        config: AICompanionConfiguration,
        entry: ReadingEntryDTO,
        craftNotes: [CraftNoteDTO],
        recentReadings: [ReadingEntryDTO],
        reflectionText: String,
        scholarMemory: ScholarMemoryProfile? = nil,
        continuityDigest: String? = nil
    ) async throws -> GeminiClientResponse {
        let useSearch = config.provider == .googleGemini && config.enableGoogleSearchGrounding
        let system = buildSeminarSystemInstruction(
            entry: entry,
            craftNotes: craftNotes,
            recentReadings: recentReadings,
            scholarMemory: scholarMemory,
            continuityDigest: continuityDigest,
            googleSearchEnabled: useSearch
        )
        let prompt = """
        The reader wrote this personal reflection in response to today's Profound Open Question ("\(entry.openQuestion)"):

        \"\"\"
        \(reflectionText)
        \"\"\"

        Critique their thinking like an incisive humanities seminar tutor with four short sections:
        1. **What Cuts Deep** — identify the sharpest claim or intuition in their response.
        2. **Textual Counter-Pressure** — quote a specific line or tension in today's passage that complicates or deepens what they said.
        3. **Polished Sentence** — elevate one of their key ideas into a tighter, publication-grade sentence (naturally weaving in one of the 5 Words to Keep only if it fits genuinely).
        4. **Next Question** — pose one piercing follow-up question for them to pursue next.
        """
        return try await GeminiClient.generateContent(
            config: config,
            systemInstruction: system,
            turns: [SeminarDialogueTurn(role: .user, text: prompt)],
            useGoogleSearch: useSearch,
            temperature: 0.45
        )
    }

    public static func deepDiveQuizQuestion(
        config: AICompanionConfiguration,
        entry: ReadingEntryDTO,
        question: MCQQuestion,
        chosenKey: String?,
        scholarMemory: ScholarMemoryProfile? = nil,
        continuityDigest: String? = nil
    ) async throws -> GeminiClientResponse {
        let useSearch = config.provider == .googleGemini && config.enableGoogleSearchGrounding
        let system = buildSeminarSystemInstruction(
            entry: entry,
            craftNotes: [],
            recentReadings: [],
            scholarMemory: scholarMemory,
            continuityDigest: continuityDigest,
            googleSearchEnabled: useSearch
        )
        let optionsList = question.options.map { "\($0.key)) \($0.text)" }.joined(separator: "\n")
        let choiceLine = chosenKey.map { "The reader selected option \($0)." } ?? "The reader asked before selecting an answer."
        let insightHint = useSearch
            ? "One literary or historical insight (grounded via web search if illuminating) that makes this passage unforgettable."
            : "One literary or historical insight that makes this passage unforgettable."

        let prompt = """
        Break down this comprehension question deeply by citing exact evidence from today's passage:

        Question: \(question.prompt)
        Options:
        \(optionsList)

        Correct Answer: \(question.correctKey)
        \(choiceLine)

        In 3 tight bullets:
        - Why option \(question.correctKey) holds up under close reading (quote specific words).
        - Why the strongest distractor (especially \(chosenKey ?? "the closest runner-up")) tempts careful readers and where it falls short.
        - \(insightHint)
        """
        return try await GeminiClient.generateContent(
            config: config,
            systemInstruction: system,
            turns: [SeminarDialogueTurn(role: .user, text: prompt)],
            useGoogleSearch: useSearch,
            temperature: 0.35
        )
    }
}
