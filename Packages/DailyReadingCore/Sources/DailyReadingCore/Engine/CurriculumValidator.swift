import Foundation

public struct CurriculumValidationIssue: Hashable, Sendable, Identifiable {
    public var id: String { "\(scope): \(message)" }
    public let scope: String
    public let message: String
}

public enum CurriculumValidator {
    /// Enforces Section 3 & Section 6 rules on any bundled, imported, or AI-generated curriculum pack
    /// before it is merged into SwiftData.
    public static func validate(pack: SupplementalCurriculumPackDTO) -> [CurriculumValidationIssue] {
        var issues: [CurriculumValidationIssue] = []

        if pack.readings.isEmpty {
            issues.append(CurriculumValidationIssue(scope: "Pack", message: "Pack contains zero readings."))
        }

        for entry in pack.readings {
            let tag = "Day \(entry.dayNumber)"
            if entry.textBlocks.isEmpty || entry.textBlocks.allSatisfy({ $0.lines.isEmpty }) {
                issues.append(CurriculumValidationIssue(scope: tag, message: "Passage textBlocks must contain verbatim lines."))
            }
            if entry.isExcerpt {
                let ctx = entry.excerptContext?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if ctx.isEmpty {
                    issues.append(CurriculumValidationIssue(scope: tag, message: "Excerpt reading requires a 1-sentence excerptContext."))
                }
            } else if let ctx = entry.excerptContext, !ctx.isEmpty {
                issues.append(CurriculumValidationIssue(scope: tag, message: "Standalone work (isExcerpt == false) must omit excerptContext."))
            }
            if entry.vocabulary.count != 5 {
                issues.append(CurriculumValidationIssue(scope: tag, message: "Must include exactly 5 Words to Keep (found \(entry.vocabulary.count))."))
            }
            if entry.quiz.count != 3 {
                issues.append(CurriculumValidationIssue(scope: tag, message: "Must include exactly 3 Quick Check MCQs (found \(entry.quiz.count))."))
            }
            if entry.openQuestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                issues.append(CurriculumValidationIssue(scope: tag, message: "Open Question to Sit With cannot be empty."))
            }
            if containsCJK(entry.workTitle + " " + entry.unitTheme + " " + entry.openQuestion) {
                issues.append(CurriculumValidationIssue(scope: tag, message: "100% English policy violated (non-English CJK text detected)."))
            }
        }

        for quiz in pack.weeklyCraftQuizzes {
            let tag = "Week \(quiz.weekNumber) Quiz"
            if quiz.questions.count != 6 {
                issues.append(CurriculumValidationIssue(scope: tag, message: "Weekly Craft Quiz must contain 6 questions (found \(quiz.questions.count))."))
            }
            if quiz.noteNumbersCovered.count != 6 {
                issues.append(CurriculumValidationIssue(scope: tag, message: "Weekly Craft Quiz must reference 6 Craft Notes (found \(quiz.noteNumbersCovered.count))."))
            }
        }

        for exam in pack.monthlyExams {
            let tag = "Monthly Exam #\(exam.examNumber)"
            if exam.questions.count != 12 {
                issues.append(CurriculumValidationIssue(scope: tag, message: "Monthly Milestone Exam must contain 12 questions (found \(exam.questions.count))."))
            }
        }

        return issues
    }

    private static func containsCJK(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            if (0x4E00...0x9FFF).contains(scalar.value) {
                return true
            }
        }
        return false
    }
}
