import Foundation
import Testing
@testable import DailyReadingCore

@Suite("4-Tier Cadence: 7-Day Weekly Quiz, 28-Day Monthly Exam & 84-Day Retrospective")
struct CheckpointAndExamTests {
    @Test("Days 1-6 schedule Daily Craft Notes; Day 7 schedules Unit Synthesis + Weekly Craft Quiz with NO Craft Note")
    func verifyWeeklyCheckpointTrigger() {
        for day in 1...6 {
            let plan = CheckpointCadenceEngine.plan(forDay: day)
            #expect(plan.eveningModule == .dailyCraftNote)
            #expect(plan.includesUnitSynthesisCard == false)
            #expect(plan.expectedCraftNoteNumber == day)
            #expect(plan.expectedWeekQuizNumber == nil)
        }

        let day7 = CheckpointCadenceEngine.plan(forDay: 7)
        #expect(day7.unitNumber == 1)
        #expect(day7.dayWithinUnit == 7)
        #expect(day7.includesUnitSynthesisCard == true)
        #expect(day7.eveningModule == .weeklyCraftQuiz)
        #expect(day7.expectedCraftNoteNumber == nil)
        #expect(day7.expectedWeekQuizNumber == 1)
        #expect(CheckpointCadenceEngine.craftNoteNumbers(forWeek: 1) == [1, 2, 3, 4, 5, 6])

        // Day 8 starts Unit 2 with Craft Note #7 (since Day 7 had no Craft Note!)
        let day8 = CheckpointCadenceEngine.plan(forDay: 8)
        #expect(day8.unitNumber == 2)
        #expect(day8.eveningModule == .dailyCraftNote)
        #expect(day8.expectedCraftNoteNumber == 7)
    }

    @Test("Every 28th day triggers Monthly Milestone Exam and every 84th day adds Quarterly Retrospective")
    func verifyMonthlyAndQuarterlyTriggers() throws {
        let day28 = CheckpointCadenceEngine.plan(forDay: 28)
        #expect(day28.eveningModule == .monthlyMilestoneExam)
        #expect(day28.expectedCraftNoteNumber == nil)
        #expect(day28.expectedMonthlyExamNumber == 1)
        #expect(day28.includesQuarterlyRetrospective == false)

        let day56 = CheckpointCadenceEngine.plan(forDay: 56)
        #expect(day56.eveningModule == .monthlyMilestoneExam)
        #expect(day56.expectedMonthlyExamNumber == 2)
        #expect(day56.includesQuarterlyRetrospective == false)

        let day84 = CheckpointCadenceEngine.plan(forDay: 84)
        #expect(day84.eveningModule == .monthlyMilestoneExam)
        #expect(day84.expectedMonthlyExamNumber == 3)
        #expect(day84.includesQuarterlyRetrospective == true)

        // Grade bundled Monthly Exam #1 (12 integrative questions)
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum()
        var exam1 = try #require(curriculum.monthlyExams.first)
        #expect(exam1.questions.count == 12)

        var allCorrect: [String: String] = [:]
        for q in exam1.questions {
            allCorrect[q.id] = q.correctKey
        }
        let result = QuizGradingEngine.applyMonthlySubmission(
            to: &exam1,
            answers: allCorrect,
            synthesisReflection: "Machiavelli and Macbeth both reveal how power seized without legitimacy corrodes inward security."
        )
        #expect(result.correctCount == 12)
        #expect(exam1.status == .completed)
        #expect(exam1.score == 12)
        #expect(exam1.strengthsAndFocus?.contains("Zero blind spots") == true)
    }
}
