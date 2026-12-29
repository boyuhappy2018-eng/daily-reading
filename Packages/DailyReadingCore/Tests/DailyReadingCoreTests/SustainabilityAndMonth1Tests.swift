import Foundation
import Testing
@testable import DailyReadingCore

@Suite("Full Month 1 Validation, 3-Year Horizon Planner & AI Curriculum Expansion")
struct SustainabilityAndMonth1Tests {
    @Test("All 28 Month 1 readings, 24 Craft Notes, and 4 Weekly Craft Quizzes pass CurriculumValidator with 0 issues")
    func verifyMonth1PassesStrictValidator() throws {
        let month1Expansion = try CurriculumBundleLoader.loadMonth1Units2To4Pack()
        let issues = CurriculumValidator.validate(pack: month1Expansion)
        #expect(issues.isEmpty)

        let fullCurriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")
        let fullPack = SupplementalCurriculumPackDTO(
            readings: fullCurriculum.readings,
            craftNotes: fullCurriculum.craftNotes,
            weeklyCraftQuizzes: fullCurriculum.weeklyCraftQuizzes,
            monthlyExams: fullCurriculum.monthlyExams
        )
        #expect(CurriculumValidator.validate(pack: fullPack).isEmpty)

        for day in [7, 14, 21, 28] {
            let entry = try #require(fullCurriculum.readings.first { $0.dayNumber == day })
            #expect(entry.unitSynthesis != nil)
        }
    }

    @Test("CurriculumHorizonPlanner tracks 224/yr 672-day canon, forecasts Unit 5, and rolls into Year 2 early")
    func verifyHorizonPlannerAndPromptGeneration() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")
        let status = CurriculumHorizonPlanner.inspectHorizon(readings: curriculum.readings)

        #expect(status.loadedDaysCount == 28)
        #expect(CurriculumHorizonPlanner.readingsPerYear == 224)
        #expect(status.readingsPerYear == 224)
        #expect(status.unitsPerYear == 32)
        #expect(status.threeYearTargetDays == 672)
        #expect(status.currentYearNumber == 1)
        #expect(status.nextUnitBlueprint.unitNumber == 5)
        #expect(status.nextUnitBlueprint.dayRange == 29...35)
        #expect(!status.nextUnitBlueprint.title.isEmpty)

        // Completing 224 readings rolls seamlessly into Year 2 regardless of calendar date
        let base = curriculum.readings[0]
        let yearOneReadings = (1...224).map { day -> ReadingEntryDTO in
            var copy = base
            copy.dayNumber = day
            copy.unitNumber = ((day - 1) / 7) + 1
            copy.completed = true
            return copy
        }
        let yearTwoStatus = CurriculumHorizonPlanner.inspectHorizon(readings: yearOneReadings)
        #expect(yearTwoStatus.completedDaysCount == 224)
        #expect(yearTwoStatus.currentYearNumber == 2)
        #expect(yearTwoStatus.completedInCurrentYear == 0)
        #expect(yearTwoStatus.nextUnitBlueprint.unitNumber == 33)
        #expect(yearTwoStatus.nextUnitBlueprint.gradeLevelTier.contains("Year 2"))

        let prompt = AICurriculumService.buildNextUnitPrompt(
            existingReadings: curriculum.readings,
            existingCraftNotes: curriculum.craftNotes
        )
        #expect(prompt.contains("Unit 5"))
        #expect(prompt.contains("29"))
        #expect(prompt.contains("Craft Note"))
    }

    @Test("CurriculumValidator rejects missing vocab, missing excerptContext, and CJK violations")
    func verifyValidatorCatchesDefects() {
        let brokenReading = ReadingEntryDTO(
            dayNumber: 29,
            dateBJT: "2026-12-29",
            unitNumber: 5,
            unitTheme: "Unit 5: Test",
            author: "Author",
            workTitle: "Work",
            excerptLabel: "Passage",
            year: "1800",
            sourceLabel: "Wikisource",
            sourceURL: "https://example.org",
            estimatedMinutes: "5 min",
            isExcerpt: true,
            excerptContext: nil,
            textBlocks: [ReadingTextBlock(type: .proseParagraph, lines: ["Sample line."])],
            authorBackground: [],
            vocabulary: [],
            openQuestion: "",
            quiz: []
        )
        let badPack = SupplementalCurriculumPackDTO(
            readings: [brokenReading],
            craftNotes: [],
            weeklyCraftQuizzes: [],
            monthlyExams: []
        )
        let issues = CurriculumValidator.validate(pack: badPack)
        #expect(issues.count >= 4)
    }

    @Test("AICurriculumService strips markdown code fences and validates JSON pack round-trip")
    func verifyAIJSONParsingWithFences() throws {
        let month1 = try CurriculumBundleLoader.loadMonth1Units2To4Pack()
        let singleDayPack = SupplementalCurriculumPackDTO(
            readings: [month1.readings[0]],
            craftNotes: [month1.craftNotes[0]],
            weeklyCraftQuizzes: [],
            monthlyExams: []
        )
        let rawData = try JSONEncoder().encode(singleDayPack)
        let fencedString = "```json\n" + String(decoding: rawData, as: UTF8.self) + "\n```"

        let decoded = try AICurriculumService.decodeAndValidatePack(from: Data(fencedString.utf8))
        #expect(decoded.readings.count == 1)
        #expect(decoded.readings[0].dayNumber == 8)
    }
}
