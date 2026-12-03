import Foundation
import SwiftData
import Testing
import DailyReadingCore
@testable import DailyReading

@Suite("SwiftData Persistence, CloudKit Model Mapping & Store Integration")
@MainActor
struct SwiftDataIntegrationTests {
    @Test("First-launch bootstrap populates all 5 SwiftData @Model entities and preserves Day 1-2 stats")
    func verifySwiftDataSeedAndUnit1Bootstrap() throws {
        let outcome = try ModelContainerFactory.makeProductionContainer(inMemory: true)
        let store = CurriculumStore(containerOutcome: outcome)
        store.simulatedDateOverrideBJT = "2026-12-02"

        #expect(store.readings.count == 28)
        #expect(store.craftNotes.count == 24)
        #expect(store.weeklyQuizzes.count == 4)
        #expect(store.monthlyExams.count == 1)
        #expect(store.flattenedVocabulary.count == 140)
        #expect(store.horizonSnapshot.loadedDaysCount == 28)
        #expect(store.horizonSnapshot.nextUnitBlueprint.unitNumber == 5)

        let stats = store.summaryStats
        #expect(stats.totalDaysAssigned == 2)
        #expect(stats.totalDaysCompleted == 2)
        #expect(stats.currentStreakDays == 2)
        #expect(stats.averageQuizScore == 3.0)
        #expect(stats.craftNotesCompleted == 2)
    }

    @Test("Submitting Day 3 quiz updates SwiftData ReadingEntry, increments streak to 3, and exports cleanly")
    func verifySwiftDataMutationAndExport() throws {
        let outcome = try ModelContainerFactory.makeProductionContainer(inMemory: true)
        let store = CurriculumStore(containerOutcome: outcome)
        store.simulatedDateOverrideBJT = "2026-12-03"

        let result = try #require(
            store.submitDailyQuiz(
                dayNumber: 3,
                answers: ["Q1": "A", "Q2": "B", "Q3": "B"]
            )
        )
        #expect(result.correctCount == 3)
        #expect(result.isPerfect == true)
        #expect(store.summaryStats.totalDaysCompleted == 3)
        #expect(store.summaryStats.currentStreakDays == 3)
        #expect(store.summaryStats.averageQuizScore == 3.0)

        store.savePersonalReflection(dayNumber: 3, reflection: "Vaulting ambition catches itself in the mirror.")
        #expect(store.readings[2].personalReflection == "Vaulting ambition catches itself in the mirror.")

        let exportBundle = try store.makeExportBundle()
        #expect(exportBundle.csvByTab.count == 5)
        #expect(exportBundle.csvByTab[.readingLog]?.contains("Vaulting ambition") == true)
    }
}
