import Foundation
import Testing
@testable import DailyReadingCore

@Suite("Seed Data & Full Unit 1 Curriculum Integrity")
struct SeedAndCurriculumTests {
    @Test("Section 7 seed JSON loads and preserves exact Day 1-2 summaryStats")
    func verifyExactSeedStats() throws {
        let seed = try CurriculumBundleLoader.loadProductionSeedPayload()
        #expect(seed.metadata.appName == "Daily Reading")
        #expect(seed.metadata.timezone == "Asia/Shanghai")
        #expect(seed.metadata.lastSyncedDateBJT == "2026-12-02")
        #expect(seed.metadata.nextScheduledDay == 3)
        #expect(seed.metadata.nextScheduledCraftNote == 3)
        #expect(seed.readings.count == 2)
        #expect(seed.craftNotes.count == 2)

        let computed = StreakAndStatsEngine.computeSummaryStats(
            readings: seed.readings,
            craftNotes: seed.craftNotes,
            asOfDateBJT: "2026-12-02"
        )
        #expect(computed.totalDaysAssigned == 2)
        #expect(computed.totalDaysCompleted == 2)
        #expect(computed.completionRate == 1.0)
        #expect(computed.currentStreakDays == 2)
        #expect(computed.longestStreakDays == 2)
        #expect(computed.averageQuizScore == 3.0)
        #expect(computed.perfectScoresCount == 2)
        #expect(computed.craftNotesCompleted == 2)
        #expect(computed == seed.summaryStats)
    }

    @Test("Bootstrapped curriculum merges Seed Days 1-2 with verified Month 1 Days 3-28 without altering Day 1-2 stats")
    func verifyFullMonth1Bootstrap() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")

        #expect(curriculum.readings.scheduled.map(\.dayNumber) == Array(1...28))
        #expect(curriculum.readings.contains { $0.dayNumber == 1001 && $0.isSpecialEdition && $0.workTitle == "The Experience Machine" })
        #expect(curriculum.craftNotes.map(\.noteNumber) == Array(1...24))
        #expect(curriculum.weeklyCraftQuizzes.count == 4)
        #expect(curriculum.monthlyExams.count == 1)

        // Exact Day 1-2 completion & stats preserved on 2026-12-02
        #expect(curriculum.summaryStats.totalDaysAssigned == 2)
        #expect(curriculum.summaryStats.totalDaysCompleted == 2)
        #expect(curriculum.summaryStats.currentStreakDays == 2)
        #expect(curriculum.summaryStats.averageQuizScore == 3.0)
        #expect(curriculum.summaryStats.craftNotesCompleted == 2)

        // Days 3-28 ready to read
        for day in 3...28 {
            let entry = try #require(curriculum.readings.first { $0.dayNumber == day })
            #expect(entry.completed == false)
            #expect(entry.vocabulary.count == 5)
            #expect(entry.quiz.count == 3)
            #expect(!entry.openQuestion.isEmpty)
            #expect(!entry.sourceURL.isEmpty)
        }

        // Week 1 quiz strictly covers Craft Notes #1-6 with 6 questions
        let week1 = try #require(curriculum.weeklyCraftQuizzes.first)
        #expect(week1.noteNumbersCovered == [1, 2, 3, 4, 5, 6])
        #expect(week1.questions.count == 6)
        #expect(week1.questions.compactMap(\.sourceRef) == ["Note #1", "Note #2", "Note #3", "Note #4", "Note #5", "Note #6"])
    }

    @Test("Vocabulary Bank flattens all 140 Month 1 words plus Special Editions and supports search + spaced repetition")
    func verifyVocabularyBankAndSpacedRepetition() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum()
        let flattened = VocabReviewEngine.flattenVocabulary(from: curriculum.readings)
        #expect(flattened.count == curriculum.readings.count * 5)
        #expect(VocabReviewEngine.flattenVocabulary(from: curriculum.readings.scheduled).count == 140)

        let matches = VocabReviewEngine.filterVocabulary(items: flattened, query: "patrimony")
        #expect(matches.count == 1)
        #expect(matches.first?.author == "Niccolò Machiavelli")

        var word = VocabWordDTO(word: "suppliant", partOfSpeech: "n.", definition: "humble petitioner")
        VocabReviewEngine.scheduleNextReview(for: &word, grade: .good, todayBJT: "2026-12-02")
        #expect(word.reviewCount == 1)
        #expect(word.nextReviewDateBJT == "2026-12-05")
        #expect(word.mastered == false)

        VocabReviewEngine.scheduleNextReview(for: &word, grade: .mastered, todayBJT: "2026-12-05")
        #expect(word.mastered == true)
        #expect(word.nextReviewDateBJT == "2026-12-19")
    }
}
