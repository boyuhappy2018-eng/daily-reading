import Foundation
import Testing
@testable import DailyReadingCore

@Suite("Google Gemini Native Engine, Search Grounding & Socratic Seminar")
struct GeminiEngineTests {
    @Test("AICompanionConfiguration defaults to native Google Gemini 4 Hydrogen with Google Search grounding")
    func verifyGeminiDefaultConfigurationAndMigration() throws {
        let fresh = AICompanionConfiguration()
        #expect(fresh.provider == .googleGemini)
        #expect(fresh.modelName == "gemini-4-hydrogen")
        #expect(AICompanionConfiguration.recommendedGeminiModels.contains("gemini-4-hydrogen"))
        #expect(AICompanionConfiguration.recommendedGeminiModels.contains("gemini-4-carbon"))
        #expect(fresh.endpointURL == "https://generativelanguage.googleapis.com/v1beta")
        #expect(fresh.enableGoogleSearchGrounding == true)

        // Legacy empty config from earlier version upgrades smoothly to Google Gemini
        let legacyEmptyJSON = """
        {
          "endpointURL": "https://api.openai.com/v1/chat/completions",
          "modelName": "gpt-4o-mini",
          "apiKey": "",
          "remoteFeedURL": ""
        }
        """
        let migrated = try JSONDecoder().decode(AICompanionConfiguration.self, from: Data(legacyEmptyJSON.utf8))
        #expect(migrated.provider == .googleGemini)
        #expect(migrated.modelName == "gemini-4-hydrogen")
        #expect(migrated.enableGoogleSearchGrounding == true)

        // Legacy config with an explicit OpenAI key preserves compatibility
        let legacyOpenAIJSON = """
        {
          "endpointURL": "https://api.openai.com/v1/chat/completions",
          "modelName": "gpt-4o",
          "apiKey": "sk-test-key",
          "remoteFeedURL": ""
        }
        """
        let preserved = try JSONDecoder().decode(AICompanionConfiguration.self, from: Data(legacyOpenAIJSON.utf8))
        #expect(preserved.provider == .openAICompatible)
        #expect(preserved.modelName == "gpt-4o")
        #expect(preserved.apiKey == "sk-test-key")
    }

    @Test("Gemini endpoint URL normalization and groundingMetadata citation extraction")
    func verifyEndpointAndGroundingResponseParsing() throws {
        let u1 = GeminiClient.buildGeminiGenerateURL(
            baseURL: "https://generativelanguage.googleapis.com/v1beta",
            model: "gemini-2.5-pro"
        )
        #expect(u1?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-pro:generateContent")

        let u2 = GeminiClient.buildGeminiGenerateURL(
            baseURL: "https://generativelanguage.googleapis.com/",
            model: "gemini-2.5-flash"
        )
        #expect(u2?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent")

        let sampleGeminiPayload = """
        {
          "candidates": [
            {
              "content": {
                "role": "model",
                "parts": [
                  { "text": "Bacon opens with compact Baconian triads that sharpen institutional tension." },
                  { "text": "Notice how each clause weighs practical utility against contemplation." }
                ]
              },
              "groundingMetadata": {
                "webSearchQueries": ["Francis Bacon Of Studies 1625 revision", "Bacon essays triadic parallelism"],
                "groundingChunks": [
                  { "web": { "uri": "https://en.wikisource.org/wiki/Of_Studies", "title": "Of Studies - Wikisource" } },
                  { "web": { "uri": "https://plato.stanford.edu/entries/francis-bacon/", "title": "Francis Bacon (SEP)" } },
                  { "web": { "uri": "https://en.wikisource.org/wiki/Of_Studies", "title": "Duplicate URI should dedupe" } }
                ]
              }
            }
          ]
        }
        """

        let parsed = try GeminiClient.parseGeminiResponse(
            data: Data(sampleGeminiPayload.utf8),
            modelUsed: "gemini-2.5-pro"
        )
        #expect(parsed.modelUsed == "gemini-2.5-pro")
        #expect(parsed.text.contains("Bacon opens with compact Baconian triads"))
        #expect(parsed.searchQueries.count == 2)
        #expect(parsed.citations.count == 2)
        #expect(parsed.citations[0].title == "Of Studies - Wikisource")
        #expect(parsed.citations[1].uri == "https://plato.stanford.edu/entries/francis-bacon/")
    }

    @Test("GeminiSeminarEngine builds passage-grounded system instructions and extracts prose-wrapped JSON cleanly")
    func verifySeminarSystemInstructionAndOutermostJSON() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")
        let day3 = try #require(curriculum.readings.first { $0.dayNumber == 3 })

        let instruction = GeminiSeminarEngine.buildSeminarSystemInstruction(
            entry: day3,
            craftNotes: curriculum.craftNotes,
            recentReadings: curriculum.readings
        )
        #expect(instruction.contains(day3.workTitle))
        #expect(instruction.contains(day3.author))
        #expect(instruction.contains(day3.openQuestion))
        #expect(instruction.contains("Day 1:"))
        #expect(instruction.contains("google_search"))

        let wrapped = """
        Here is the verified next curriculum unit grounded in historical sources:
        ```json
        {"readings": [], "craftNotes": []}
        ```
        """
        let extracted = AICurriculumService.extractOutermostJSONObject(AICurriculumService.stripMarkdownCodeFence(wrapped))
        #expect(extracted == "{\"readings\": [], \"craftNotes\": []}")
    }
}
