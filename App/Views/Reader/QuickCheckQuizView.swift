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

    private var scale: Double {
        store.preferences.globalFontScale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: LiteraryTypography.scaled(16, by: scale)) {
            headerBanner

            if let eval = effectiveEvaluation {
                resultBanner(eval)
            }

            ForEach(Array(entry.quiz.enumerated()), id: \.element.id) { index, question in
                questionCard(index: index + 1, question: question, evaluation: effectiveEvaluation)
            }

            actionFooter
        }
        .padding(LiteraryTypography.scaled(18, by: scale))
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
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Label("Quick Check · 3 Comprehension Questions", systemImage: "checklist.checked")
                    .font(LiteraryTypography.uiFont(17, weight: .semibold, design: .serif, scale: scale))
                    .foregroundStyle(palette.primaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Select an option (or Skip) and submit for instant grading and streak credit.")
                    .font(LiteraryTypography.uiFont(11.5, scale: scale))
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            if let score = entry.score, entry.completed, !isRetaking {
                Text("\(score)/\(entry.quiz.count)")
                    .font(LiteraryTypography.uiFont(14, weight: .bold, scale: scale).monospacedDigit())
                    .padding(.horizontal, LiteraryTypography.scaled(11, by: scale))
                    .padding(.vertical, LiteraryTypography.scaled(5, by: scale))
                    .background(palette.success.opacity(0.15))
                    .foregroundStyle(palette.success)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("quiz_score_pill")
            }
        }
    }

    private func resultBanner(_ eval: QuizSubmissionResult) -> some View {
        HStack(alignment: .top, spacing: LiteraryTypography.scaled(11, by: scale)) {
            Image(systemName: eval.isPerfect ? "laurel.leading" : "checkmark.seal.fill")
                .font(LiteraryTypography.uiFont(17, weight: .semibold, scale: scale))
                .foregroundStyle(palette.success)

            VStack(alignment: .leading, spacing: 4) {
                Text(eval.feedbackSummary)
                    .font(LiteraryTypography.uiFont(13.5, weight: .semibold, scale: scale))
                    .foregroundStyle(palette.primaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Active Streak: \(store.summaryStats.currentStreakDays) days · Tonight's 22:00 guilt-trip automatically disarmed.")
                    .font(LiteraryTypography.uiFont(11.5, scale: scale))
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(LiteraryTypography.scaled(13, by: scale))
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
        let badgeDim = LiteraryTypography.scaled(24, by: scale)

        return VStack(alignment: .leading, spacing: LiteraryTypography.scaled(10, by: scale)) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Q\(index).")
                    .font(LiteraryTypography.uiFont(13.5, weight: .bold, scale: scale))
                    .foregroundStyle(palette.accent)
                Text(question.prompt)
                    .font(LiteraryTypography.uiFont(13.5, weight: .semibold, scale: scale))
                    .foregroundStyle(palette.primaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ForEach(Array(question.displayOptions(day: entry.dayNumber).enumerated()), id: \.element.key) { index, option in
                let isSelected = (chosenKey == option.key)
                let isCorrectOption = (option.key == question.correctKey)

                Button {
                    guard evaluation == nil else { return }
                    selections[question.id] = option.key
                } label: {
                    HStack(alignment: .top, spacing: LiteraryTypography.scaled(10, by: scale)) {
                        Text(String(index + 1))
                            .font(LiteraryTypography.uiFont(11.5, weight: .bold, scale: scale))
                            .frame(width: badgeDim, height: badgeDim)
                            .background(badgeBackground(isSelected: isSelected, isCorrectOption: isCorrectOption, evaluated: qEval != nil))
                            .foregroundStyle(badgeForeground(isSelected: isSelected, isCorrectOption: isCorrectOption, evaluated: qEval != nil))
                            .clipShape(Circle())

                        Text(option.text)
                            .font(LiteraryTypography.uiFont(12.5, scale: scale))
                            .foregroundStyle(palette.primaryInk)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 4)

                        if qEval != nil {
                            if isCorrectOption {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(LiteraryTypography.uiFont(14, scale: scale))
                                    .foregroundStyle(palette.success)
                            } else if isSelected {
                                Image(systemName: "xmark.circle.fill")
                                    .font(LiteraryTypography.uiFont(14, scale: scale))
                                    .foregroundStyle(Color.red)
                            }
                        }
                    }
                    .padding(LiteraryTypography.scaled(10, by: scale))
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
                            .font(LiteraryTypography.uiFont(11, weight: .medium, scale: scale))
                            .foregroundStyle(chosenKey == "SKIP" ? palette.warning : palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                }
            }

            if let qEval {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "lightbulb.fill")
                            .font(LiteraryTypography.uiFont(12, scale: scale))
                            .foregroundStyle(palette.accent)
                        Text(qEval.explanation)
                            .font(LiteraryTypography.uiFont(12, scale: scale))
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
                                .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
                .padding(LiteraryTypography.scaled(10, by: scale))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.subtleSurface.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(LiteraryTypography.scaled(13, by: scale))
        .background(palette.subtleSurface.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private var actionFooter: some View {
        if effectiveEvaluation == nil {
            HStack {
                Text("\(selections.count)/\(entry.quiz.count) selected")
                    .font(LiteraryTypography.uiFont(12, scale: scale))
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
                        .font(LiteraryTypography.uiFont(13, weight: .semibold, scale: scale))
                        .padding(.horizontal, LiteraryTypography.scaled(12, by: scale))
                        .padding(.vertical, LiteraryTypography.scaled(7, by: scale))
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)
                .disabled(!allQuestionsAnsweredOrSkipped)
                .accessibilityIdentifier("submit_daily_quiz_button")
            }
        } else {
            HStack {
                Text("Logged permanently in Reading Archive & CSV Export.")
                    .font(LiteraryTypography.uiFont(11.5, scale: scale))
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Re-Practice Questions") {
                    selections = [:]
                    latestSubmission = nil
                    isRetaking = true
                }
                .font(LiteraryTypography.uiFont(12, weight: .semibold, scale: scale))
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
