import Foundation

public enum EveningModuleKind: String, Codable, Hashable, Sendable, Equatable {
    case dailyCraftNote = "daily_craft_note"
    case weeklyCraftQuiz = "weekly_craft_quiz"
    case monthlyMilestoneExam = "monthly_milestone_exam"
}

public struct DayCadencePlan: Hashable, Sendable, Equatable {
    public let dayNumber: Int
    public let unitNumber: Int
    public let dayWithinUnit: Int
    public let includesMorningReading: Bool
    public let includesUnitSynthesisCard: Bool
    public let includesNightlyOwlCheckIn: Bool
    public let eveningModule: EveningModuleKind
    public let includesQuarterlyRetrospective: Bool
    public let expectedCraftNoteNumber: Int?
    public let expectedWeekQuizNumber: Int?
    public let expectedMonthlyExamNumber: Int?
}

public enum CheckpointCadenceEngine {
    /// Implements Section 2: The 4-Tier Sustainable Learning System:
    /// - Days 1–6 of every 7-day unit: Morning Reading (06:30) + Nightly Check-in (22:00) + Craft Note (22:30).
    /// - Every 7th day (Day 7, 14, 21...): Morning Reading + Unit Review & Synthesis + Weekly Craft Quiz (NO new Craft Note),
    ///   except every 28th day where the 22:30 slot escalates to the Monthly Milestone Exam (NO new Craft Note).
    /// - Every 84th day (Day 84, 168...): Pairs Quarterly Term Canon Retrospective with the 3rd Monthly Exam.
    public static func plan(forDay dayNumber: Int) -> DayCadencePlan {
        let safeDay = max(1, dayNumber)
        let unitNumber = (safeDay - 1) / 7 + 1
        let dayWithinUnit = (safeDay - 1) % 7 + 1

        let isSeventhDay = (safeDay % 7 == 0)
        let isTwentyEighthDay = (safeDay % 28 == 0)
        let isEightyFourthDay = (safeDay % 84 == 0)

        let eveningModule: EveningModuleKind
        let craftNoteNum: Int?
        let weekQuizNum: Int?
        let monthlyExamNum: Int?

        if isTwentyEighthDay {
            eveningModule = .monthlyMilestoneExam
            craftNoteNum = nil
            weekQuizNum = safeDay / 7
            monthlyExamNum = safeDay / 28
        } else if isSeventhDay {
            eveningModule = .weeklyCraftQuiz
            craftNoteNum = nil
            weekQuizNum = safeDay / 7
            monthlyExamNum = nil
        } else {
            eveningModule = .dailyCraftNote
            // Every 7-day cycle has 6 craft notes (Days 1-6 of the unit -> 6 notes per week)
            craftNoteNum = (unitNumber - 1) * 6 + dayWithinUnit
            weekQuizNum = nil
            monthlyExamNum = nil
        }

        return DayCadencePlan(
            dayNumber: safeDay,
            unitNumber: unitNumber,
            dayWithinUnit: dayWithinUnit,
            includesMorningReading: true,
            includesUnitSynthesisCard: isSeventhDay,
            includesNightlyOwlCheckIn: true,
            eveningModule: eveningModule,
            includesQuarterlyRetrospective: isEightyFourthDay,
            expectedCraftNoteNumber: craftNoteNum,
            expectedWeekQuizNumber: weekQuizNum,
            expectedMonthlyExamNumber: monthlyExamNum
        )
    }

    /// Returns the 6 Craft Note numbers covered by a given `weekNumber` (strictly Days 1–6 of that week).
    public static func craftNoteNumbers(forWeek weekNumber: Int) -> [Int] {
        let safeWeek = max(1, weekNumber)
        let start = (safeWeek - 1) * 6 + 1
        return Array(start...(start + 5))
    }
}
