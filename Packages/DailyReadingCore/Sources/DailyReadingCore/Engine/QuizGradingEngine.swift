import Foundation

public struct QuestionEvaluation: Hashable, Sendable, Identifiable {
    public var id: String { questionId }
    public let questionId: String
    public let selectedKey: String
    public let correctKey: String
    public let isCorrect: Bool
    public let isSkipped: Bool
    public let explanation: String
    public let sourceRef: String?
}

public struct QuizSubmissionResult: Hashable, Sendable {
    public let totalQuestions: Int
    public let correctCount: Int
    public let skippedCount: Int
    public let normalizedAnswers: [String: String]
    public let evaluations: [QuestionEvaluation]
    public let accuracy: Double
    public let isPerfect: Bool
    public let feedbackSummary: String
}

public enum QuizGradingEngine {
    public static func evaluate(
        questions: [MCQQuestion],
        userAnswers: [String: String]
    ) -> QuizSubmissionResult {
        var evaluations: [QuestionEvaluation] = []
        var normalized: [String: String] = [:]
        var correctCount = 0
        var skippedCount = 0

        for question in questions {
            let rawSelection = userAnswers[question.id]?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased() ?? AnswerChoice.skip.rawValue
            let selection = ["A", "B", "C", "D", "SKIP"].contains(rawSelection) ? rawSelection : "SKIP"
            normalized[question.id] = selection

            let skipped = (selection == "SKIP")
            let correct = (!skipped && selection == question.correctKey.uppercased())
            if skipped { skippedCount += 1 }
            if correct { correctCount += 1 }

            evaluations.append(
                QuestionEvaluation(
                    questionId: question.id,
                    selectedKey: selection,
                    correctKey: question.correctKey.uppercased(),
                    isCorrect: correct,
                    isSkipped: skipped,
                    explanation: question.explanation,
                    sourceRef: question.sourceRef
                )
            )
        }

        let total = questions.count
        let accuracy = total > 0 ? Double(correctCount) / Double(total) : 0.0
        let isPerfect = (total > 0 && correctCount == total)

        let summary: String
        if isPerfect {
            summary = "Exemplary close reading (\(correctCount)/\(total)). Every textual nuance registered cleanly."
        } else if accuracy >= 0.66 {
            summary = "Strong command (\(correctCount)/\(total)). Review the highlighted note below to sharpen precision."
        } else {
            summary = "Thoughtful attempt (\(correctCount)/\(total)). Revisit the passage lines alongside each explanation."
        }

        return QuizSubmissionResult(
            totalQuestions: total,
            correctCount: correctCount,
            skippedCount: skippedCount,
            normalizedAnswers: normalized,
            evaluations: evaluations,
            accuracy: accuracy,
            isPerfect: isPerfect,
            feedbackSummary: summary
        )
    }

    public static func applyDailySubmission(
        to entry: inout ReadingEntryDTO,
        answers: [String: String],
        completedAt: Date = Date(),
        timezoneIdentifier: String = "Asia/Shanghai"
    ) -> QuizSubmissionResult {
        let result = evaluate(questions: entry.quiz, userAnswers: answers)
        entry.completed = true
        entry.userAnswers = result.normalizedAnswers
        entry.score = result.correctCount
        entry.completedAtISO = BJTScheduler.iso8601String(from: completedAt, timezoneIdentifier: timezoneIdentifier)
        return result
    }

    public static func applyWeeklySubmission(
        to quiz: inout WeeklyCraftQuizDTO,
        answers: [String: String],
        notes: String? = nil
    ) -> QuizSubmissionResult {
        let result = evaluate(questions: quiz.questions, userAnswers: answers)
        quiz.status = .completed
        quiz.userAnswers = result.normalizedAnswers
        quiz.score = result.correctCount
        if let notes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            quiz.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result
    }

    public static func applyMonthlySubmission(
        to exam: inout MonthlyExamDTO,
        answers: [String: String],
        synthesisReflection: String? = nil
    ) -> QuizSubmissionResult {
        let result = evaluate(questions: exam.questions, userAnswers: answers)
        exam.status = .completed
        exam.userAnswers = result.normalizedAnswers
        exam.score = result.correctCount
        if let synthesisReflection, !synthesisReflection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            exam.notes = synthesisReflection.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        exam.strengthsAndFocus = generateMonthlyDiagnostics(from: result)
        return result
    }

    public static func generateMonthlyDiagnostics(from result: QuizSubmissionResult) -> String {
        let strongRefs = result.evaluations.filter(\.isCorrect).compactMap(\.sourceRef)
        let missedRefs = result.evaluations.filter { !$0.isCorrect }.compactMap(\.sourceRef)

        let strengthsText: String
        if strongRefs.isEmpty {
            strengthsText = "Strengths: Completed integrative milestone check across multiple eras."
        } else {
            let topStrengths = Array(NSOrderedSet(array: strongRefs).compactMap { $0 as? String }.prefix(3))
            strengthsText = "Strengths: Confident mastery across \(topStrengths.joined(separator: ", "))."
        }

        let focusText: String
        if missedRefs.isEmpty {
            focusText = "Review Focus: Zero blind spots detected—ready for seminar-level comparative synthesis."
        } else {
            let topMissed = Array(NSOrderedSet(array: missedRefs).compactMap { $0 as? String }.prefix(3))
            focusText = "Review Focus: Revisit \(topMissed.joined(separator: ", ")) in your Craft Deck."
        }

        return "\(strengthsText) \(focusText)"
    }
}

public extension MCQQuestion {
    // Stable Fisher–Yates order. Stored answers always use original keys.
    func displayOptions(day: Int) -> [MCQOption] {
        var seed = "\(day):\(id)".utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
        var result = options
        for i in result.indices.reversed() where i > 0 {
            seed = seed &* 1664525 &+ 1013904223
            result.swapAt(i, Int(seed >> 8) % (i + 1))
        }
        return result
    }
}
