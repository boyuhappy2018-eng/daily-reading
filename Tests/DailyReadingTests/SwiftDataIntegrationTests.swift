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

    @Test("CurriculumStore persists disk snapshots, recovers wiped SwiftData (including VocabWord mastery), and cleanly resets without resurrection")
    func verifyDiskSnapshotAutoRecoveryAndReset() throws {
        let vaultDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DailyReadingStoreVault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: vaultDir) }

        // Session 1: Complete Day 3, save reflection, master Day 3's first vocab word
        do {
            let outcome1 = try ModelContainerFactory.makeProductionContainer(inMemory: true)
            let store1 = CurriculumStore(containerOutcome: outcome1, snapshotDirectoryURL: vaultDir)
            store1.simulatedDateOverrideBJT = "2026-12-03"
            _ = store1.submitDailyQuiz(dayNumber: 3, answers: ["Q1": "A", "Q2": "B", "Q3": "B"])
            store1.savePersonalReflection(dayNumber: 3, reflection: "Recovered across SQLite rebuild.")
            let day3FirstWord = try #require(store1.readings.first { $0.dayNumber == 3 }?.vocabulary.first?.word)
            store1.gradeVocabReview(dayNumber: 3, word: day3FirstWord, grade: .mastered)
        }

        // Session 2: Simulate wiped/fresh SwiftData database pointing at same snapshot vault
        let outcome2 = try ModelContainerFactory.makeProductionContainer(inMemory: true)
        let store2 = CurriculumStore(containerOutcome: outcome2, snapshotDirectoryURL: vaultDir)
        let recoveredDay3 = try #require(store2.readings.first { $0.dayNumber == 3 })
        #expect(recoveredDay3.completed == true)
        #expect(recoveredDay3.score == 3)
        #expect(recoveredDay3.personalReflection == "Recovered across SQLite rebuild.")
        #expect(recoveredDay3.vocabulary.first?.mastered == true)

        // Reset -> clears SwiftData, VocabWord rows, and overwrites state.json + state.bak.json
        store2.resetProgressToFreshDayOne()
        store2.reloadFromSwiftData()
        let resetDay3 = try #require(store2.readings.first { $0.dayNumber == 3 })
        #expect(resetDay3.completed == false)
        #expect(resetDay3.personalReflection == nil)
        #expect(resetDay3.vocabulary.first?.mastered == false)

        // Session 3: Relaunching from same snapshot directory must stay reset to clean Day 1
        let outcome3 = try ModelContainerFactory.makeProductionContainer(inMemory: true)
        let store3 = CurriculumStore(containerOutcome: outcome3, snapshotDirectoryURL: vaultDir)
        let cleanDay3 = try #require(store3.readings.first { $0.dayNumber == 3 })
        #expect(cleanDay3.completed == false)
        #expect(cleanDay3.vocabulary.first?.mastered == false)
    }
}
