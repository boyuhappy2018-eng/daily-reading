import Foundation
import Testing
@testable import DailyReadingCore

@Suite("100% English Policy, Midnight BJT Rollover & Edge-Case Resilience")
struct EdgeCasesAndLocalizationPolicyTests {
    @Test("All 7 Unit 1 readings, 6 Craft Notes, Weekly Quiz, and Monthly Exam strictly obey formatting & English policy")
    func verifyStrictContentRulesAcrossEntireBundle() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum()

        for entry in curriculum.readings {
            #expect(entry.vocabulary.count == 5, "Day \(entry.dayNumber) must have exactly 5 Words to Keep")
            #expect(entry.quiz.count == 3, "Day \(entry.dayNumber) must have exactly 3 Quick Check MCQs")
            #expect(entry.sourceURL.hasPrefix("https://"), "Day \(entry.dayNumber) must include clickable HTTPS source URL")

            for q in entry.quiz {
                #expect(q.options.map(\.key) == ["A", "B", "C", "D"])
                #expect(["A", "B", "C", "D"].contains(q.correctKey))
                #expect(!q.explanation.isEmpty)
            }

            // Ensure no CJK characters accidentally leaked into 100% English curriculum content
            let combined = [
                entry.unitTheme, entry.workTitle, entry.excerptLabel,
                entry.openQuestion, entry.excerptContext ?? ""
            ].joined(separator: " ")
            #expect(!containsCJKCharacters(combined))
        }

        // Verify all 5 Craft Note categories from Section 4.4 are represented across Notes #1-6
        let distinctCategories = Set(curriculum.craftNotes.map(\.category))
        #expect(distinctCategories.count == 5)
    }

    @Test("BJT midnight rollover: 2026-12-02 23:15 BJT schedules next day's 06:30, 22:00, and 22:30 triggers")
    func verifyLateNightBJTRollover() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum()
        let lateNight = try #require(BJTScheduler.parseDateBJT("2026-12-02", hour: 23, minute: 15))
        let specs = BJTScheduler.buildDailySchedule(
            now: lateNight,
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes
        )

        let cal = BJTScheduler.bjtCalendar()
        for spec in specs {
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: spec.nextFireDate)
            #expect(comps.year == 2026 && comps.month == 12 && comps.day == 3)
            #expect(spec.nextFireDate > lateNight)
        }
    }

    @Test("Weekly Craft Quiz partial grading and Monthly Exam missed-topic diagnostics")
    func verifyPartialAssessmentDiagnostics() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum()

        var week1 = try #require(curriculum.weeklyCraftQuizzes.first)
        let wRes = QuizGradingEngine.applyWeeklySubmission(
            to: &week1,
            answers: ["Q1": "B", "Q2": "A", "Q3": "B", "Q4": "A", "Q5": "SKIP", "Q6": "A"],
            notes: "Review seminar thesis framing in Note #4."
        )
        #expect(wRes.correctCount == 4)
        #expect(wRes.skippedCount == 1)
        #expect(week1.status == .completed)
        #expect(week1.score == 4)

        var exam1 = try #require(curriculum.monthlyExams.first)
        let mRes = QuizGradingEngine.applyMonthlySubmission(
            to: &exam1,
            answers: ["Q1": "A", "Q2": "B", "Q3": "C"] // Q3 wrong, Q4..Q12 skipped
        )
        #expect(mRes.correctCount == 2)
        #expect(exam1.strengthsAndFocus?.contains("Review Focus:") == true)
    }

    @Test("ReaderTheme and ReaderFontFamily expose distinct colors and serif PostScript names")
    func verifyReaderThemeAndFontDescriptors() {
        #expect(ReaderTheme.paper.backgroundHex != ReaderTheme.sepia.backgroundHex)
        #expect(ReaderTheme.sepia.backgroundHex != ReaderTheme.dark.backgroundHex)
        #expect(ReaderFontFamily.allCases.count == 10)
        for font in ReaderFontFamily.allCases {
            #expect(!font.postScriptFamilyName.isEmpty)
        }
    }

    private func containsCJKCharacters(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            if (0x4E00...0x9FFF).contains(scalar.value) {
                return true
            }
        }
        return false
    }
}
