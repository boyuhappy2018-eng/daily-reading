import SwiftUI
import DailyReadingCore

public struct QuickCheckQuizView: View {
    public let entry: ReadingEntryDTO
    public let store: CurriculumStore
    public let onOpenGeminiTutor: (() -> Void)?

    @State private var selections: [String: String] = [:]
    @State private var latestSubmission: QuizSubmissionResult? = nil
    @State private var isRetaking: Bool = false

    public init(
        entry: ReadingEntryDTO,
        store: CurriculumStore,
        onOpenGeminiTutor: (() -> Void)? = nil
    ) {
        self.entry = entry
        self.store = store
        self.onOpenGeminiTutor = onOpenGeminiTutor
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var effectiveEvaluation: QuizSubmissionResult? {
        if isRetaking { return nil }
        if let latestSubmission { return latestSubmission }
        if entry.completed, let saved = entry.userAnswers {
            return QuizGradingEngine.evaluate(questions: entry.quiz, userAnswers: saved)
        }
        return nil
    }

    private var allQuestionsAnsweredOrSkipped: Bool {
        entry.quiz.allSatisfy { q in
            guard let choice = selections[q.id] else { return false }
            return !choice.isEmpty
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            headerBanner

            if let eval = effectiveEvaluation {
                resultBanner(eval)
            }

            ForEach(Array(entry.quiz.enumerated()), id: \.element.id) { index, question in
                questionCard(index: index + 1, question: question, evaluation: effectiveEvaluation)
            }

            actionFooter
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette)
        .onAppear(perform: syncSelectionsFromEntry)
        .onChange(of: entry.dayNumber) { _, _ in
            latestSubmission = nil
            isRetaking = false
            syncSelectionsFromEntry()
        }
        .accessibilityIdentifier("quick_check_quiz_card")
    }

    private var headerBanner: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Label("Quick Check · 3 Comprehension Questions", systemImage: "checklist.checked")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
                    .foregroundStyle(palette.primaryInk)
                Text("Select A–D (or Skip) and submit for instant grading and streak credit.")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            }
            Spacer()
            if let score = entry.score, entry.completed, !isRetaking {
                Text("\(score)/\(entry.quiz.count)")
                    .font(.headline.monospacedDigit())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(palette.success.opacity(0.15))
                    .foregroundStyle(palette.success)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("quiz_score_pill")
            }
        }
    }

    private func resultBanner(_ eval: QuizSubmissionResult) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: eval.isPerfect ? "laurel.leading" : "checkmark.seal.fill")
                .font(.title3)
                .foregroundStyle(palette.success)

            VStack(alignment: .leading, spacing: 4) {
                Text(eval.feedbackSummary)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Text("Active Streak: \(store.summaryStats.currentStreakDays) days · Tonight's 22:00 guilt-trip automatically disarmed.")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.success.opacity(0.11))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func questionCard(
        index: Int,
        question: MCQQuestion,
        evaluation: QuizSubmissionResult?
    ) -> some View {
        let qEval = evaluation?.evaluations.first { $0.questionId == question.id }
        let chosenKey = qEval?.selectedKey ?? selections[question.id]

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Q\(index).")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.accent)
                Text(question.prompt)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ForEach(question.options) { option in
                let isSelected = (chosenKey == option.key)
                let isCorrectOption = (option.key == question.correctKey)

                Button {
                    guard evaluation == nil else { return }
                    selections[question.id] = option.key
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Text(option.key)
                            .font(.caption.weight(.bold))
                            .frame(width: 24, height: 24)
                            .background(badgeBackground(isSelected: isSelected, isCorrectOption: isCorrectOption, evaluated: qEval != nil))
                            .foregroundStyle(badgeForeground(isSelected: isSelected, isCorrectOption: isCorrectOption, evaluated: qEval != nil))
                            .clipShape(Circle())

                        Text(option.text)
                            .font(.footnote)
                            .foregroundStyle(palette.primaryInk)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 4)

                        if qEval != nil {
                            if isCorrectOption {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(palette.success)
                            } else if isSelected {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(Color.red)
                            }
                        }
                    }
                    .padding(10)
                    .background(rowBackground(isSelected: isSelected, isCorrectOption: isCorrectOption, evaluated: qEval != nil))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isSelected ? palette.accent.opacity(0.6) : palette.borderHairline.opacity(0.7),
                                lineWidth: isSelected ? 1.5 : 1
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("quiz_\(question.id)_option_\(option.key)")
            }

            if evaluation == nil {
                HStack {
                    Spacer()
                    Button {
                        selections[question.id] = AnswerChoice.skip.rawValue
                    } label: {
                        Text(chosenKey == "SKIP" ? "Skipped (Selected)" : "Skip Question")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(chosenKey == "SKIP" ? palette.warning : palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                }
            }

            if let qEval {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "lightbulb.fill")
                            .font(.caption)
                            .foregroundStyle(palette.accent)
                        Text(qEval.explanation)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack {
                        Spacer()
                        Button {
                            onOpenGeminiTutor?()
                            Task {
                                await store.requestQuizDeepDive(
                                    dayNumber: entry.dayNumber,
                                    question: question,
                                    chosenKey: qEval.selectedKey
                                )
                            }
                        } label: {
                            Label("Ask Gemini Why", systemImage: "sparkles")
                                .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.subtleSurface.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(14)
        .background(palette.subtleSurface.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private var actionFooter: some View {
        if effectiveEvaluation == nil {
            HStack {
                Text("\(selections.count)/\(entry.quiz.count) selected")
                    .font(.caption)
                    .foregroundStyle(palette.mutedInk)
                Spacer()
                Button {
                    latestSubmission = store.submitDailyQuiz(
                        dayNumber: entry.dayNumber,
                        answers: selections
                    )
                    isRetaking = false
                } label: {
                    Label("Submit & Complete Reading", systemImage: "paperplane.fill")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)
                .disabled(!allQuestionsAnsweredOrSkipped)
                .accessibilityIdentifier("submit_daily_quiz_button")
            }
        } else {
            HStack {
                Text("Logged permanently in Reading Archive & CSV Export.")
                    .font(.caption)
                    .foregroundStyle(palette.mutedInk)
                Spacer()
                Button("Re-Practice Questions") {
                    selections = [:]
                    latestSubmission = nil
                    isRetaking = true
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
            }
        }
    }

    private func syncSelectionsFromEntry() {
        if let saved = entry.userAnswers {
            selections = saved
        } else {
            selections = [:]
        }
    }

    private func badgeBackground(isSelected: Bool, isCorrectOption: Bool, evaluated: Bool) -> Color {
        if evaluated {
            if isCorrectOption { return palette.success }
            if isSelected { return Color.red }
        }
        return isSelected ? palette.accent : palette.subtleSurface
    }

    private func badgeForeground(isSelected: Bool, isCorrectOption: Bool, evaluated: Bool) -> Color {
        if (evaluated && (isCorrectOption || isSelected)) || isSelected {
            return .white
        }
        return palette.primaryInk
    }

    private func rowBackground(isSelected: Bool, isCorrectOption: Bool, evaluated: Bool) -> Color {
        if evaluated {
            if isCorrectOption { return palette.success.opacity(0.10) }
            if isSelected { return Color.red.opacity(0.08) }
        }
        return isSelected ? palette.accentSoftFill : palette.elevatedCard
    }
}
