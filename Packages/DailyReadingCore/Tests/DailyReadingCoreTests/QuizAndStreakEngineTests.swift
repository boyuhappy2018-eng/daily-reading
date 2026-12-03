import Foundation
import Testing
@testable import DailyReadingCore

@Suite("Quiz Grading, Score Calculation & Streak Increment Logic")
struct QuizAndStreakEngineTests {
    @Test("Daily Quick Check grades A-D selections, handles SKIP, and increments active streak")
    func verifyDailyGradingAndStreakIncrement() throws {
        var curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-03")

        // Before completing Day 3 on 2026-12-03, yesterday's 2-day streak is still alive!
        let preStats = StreakAndStatsEngine.computeSummaryStats(
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            asOfDateBJT: "2026-12-03"
        )
        #expect(preStats.totalDaysAssigned == 3)
        #expect(preStats.totalDaysCompleted == 2)
        #expect(preStats.currentStreakDays == 2)

        // Submit Day 3 (Shakespeare's Macbeth): Q1=A (correct), Q2=B (correct), Q3=SKIP
        let completionTime = try #require(BJTScheduler.parseDateBJT("2026-12-03", hour: 8, minute: 15))
        let result = QuizGradingEngine.applyDailySubmission(
            to: &curriculum.readings[2],
            answers: ["Q1": "A", "Q2": "B", "Q3": "SKIP"],
            completedAt: completionTime
        )
        #expect(result.correctCount == 2)
        #expect(result.skippedCount == 1)
        #expect(result.isPerfect == false)
        #expect(curriculum.readings[2].completed == true)
        #expect(curriculum.readings[2].score == 2)
        #expect(curriculum.readings[2].completedAtISO?.hasSuffix("+08:00") == true)

        let postStats = StreakAndStatsEngine.computeSummaryStats(
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            asOfDateBJT: "2026-12-03"
        )
        #expect(postStats.totalDaysCompleted == 3)
        #expect(postStats.currentStreakDays == 3)
        #expect(postStats.longestStreakDays == 3)
        // Average of (3 + 3 + 2) / 3 = 2.667
        #expect(postStats.averageQuizScore == 2.667)
        #expect(postStats.perfectScoresCount == 2)
    }

    @Test("Missing an assigned day resets currentStreakDays while preserving longestStreakDays")
    func verifyStreakBreakAndRecovery() throws {
        var curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-04")
        // Leave Day 3 (2026-12-03) incomplete, complete Day 4 (2026-12-04) with 3/3
        _ = QuizGradingEngine.applyDailySubmission(
            to: &curriculum.readings[3],
            answers: ["Q1": "A", "Q2": "B", "Q3": "B"]
        )

        let stats = StreakAndStatsEngine.computeSummaryStats(
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            asOfDateBJT: "2026-12-04"
        )
        #expect(stats.currentStreakDays == 1)
        #expect(stats.longestStreakDays == 2)
        #expect(stats.perfectScoresCount == 3)
    }
}
