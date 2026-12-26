import SwiftUI
import DailyReadingCore

public struct WeeklyCraftQuizView: View {
    public let quiz: WeeklyCraftQuizDTO
    public let store: CurriculumStore

    @State private var selections: [String: String] = [:]
    @State private var latestResult: QuizSubmissionResult? = nil
    @State private var optionalNotes: String = ""

    public init(quiz: WeeklyCraftQuizDTO, store: CurriculumStore) {
        self.quiz = quiz
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var evaluation: QuizSubmissionResult? {
        if let latestResult { return latestResult }
        if quiz.status == .completed, let saved = quiz.userAnswers {
            return QuizGradingEngine.evaluate(questions: quiz.questions, userAnswers: saved)
        }
        return nil
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("WEEK \(quiz.weekNumber) CRAFT KNOWLEDGE CHECK · \(quiz.dateBJT)")
                        .font(.caption2.weight(.bold))
                        .tracking(1.0)
                        .foregroundStyle(palette.accent)

                    Text("6 Questions Covering Craft Notes \(quiz.noteNumbersCovered.map { "#\($0)" }.joined(separator: ", "))")
                        .font(LiteraryTypography.sectionHeadingFont(size: 20))
                        .foregroundStyle(palette.primaryInk)

                    Text("Replaces tonight's Craft Note on Day 7—1 approachable question per concept from Days 1–6.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                Spacer()
                if let score = quiz.score, quiz.status == .completed {
                    Text("\(score)/6")
                        .font(.headline.monospacedDigit())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(palette.success.opacity(0.15))
                        .foregroundStyle(palette.success)
                        .clipShape(Capsule())
                }
            }

            if let eval = evaluation {
                Text(eval.feedbackSummary)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.success)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.success.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            ForEach(Array(quiz.questions.enumerated()), id: \.element.id) { idx, question in
                let qEval = evaluation?.evaluations.first { $0.questionId == question.id }
                let selected = qEval?.selectedKey ?? selections[question.id]

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Q\(idx + 1)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.accent)
                        if let ref = question.sourceRef {
                            Text("· \(ref)")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(palette.mutedInk)
                        }
                    }

                    Text(question.prompt)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(question.options) { opt in
                        let isChosen = (selected == opt.key)
                        let isRight = (opt.key == question.correctKey)

                        Button {
                            guard evaluation == nil else { return }
                            selections[question.id] = opt.key
                        } label: {
                            HStack(spacing: 10) {
                                Text(opt.key)
                                    .font(.caption.weight(.bold))
                                    .frame(width: 22, height: 22)
                                    .background(isChosen ? palette.accent : palette.subtleSurface)
                                    .foregroundStyle(isChosen ? Color.white : palette.primaryInk)
                                    .clipShape(Circle())

                                Text(opt.text)
                                    .font(.footnote)
                                    .foregroundStyle(palette.primaryInk)
                                    .multilineTextAlignment(.leading)

                                Spacer()

                                if qEval != nil && isRight {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(palette.success)
                                }
                            }
                            .padding(9)
                            .background(isChosen ? palette.accentSoftFill : palette.elevatedCard)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    if let qEval {
                        Text(qEval.explanation)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.top, 2)
                    }
                }
                .padding(12)
                .background(palette.subtleSurface.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if evaluation == nil {
                HStack {
                    Text("\(selections.count)/\(quiz.questions.count) answered")
                        .font(.caption)
                        .foregroundStyle(palette.mutedInk)
                    Spacer()
                    Button("Submit Weekly Craft Check") {
                        latestResult = store.submitWeeklyQuiz(
                            weekNumber: quiz.weekNumber,
                            answers: selections,
                            notes: optionalNotes
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .disabled(selections.isEmpty)
                }
            }
        }
        .padding(20)
        .literaryCard(palette: palette, cornerRadius: 16)
        .onAppear {
            selections = quiz.userAnswers ?? [:]
            optionalNotes = quiz.notes ?? ""
        }
    }
}

public struct MonthlyExamView: View {
    public let exam: MonthlyExamDTO
    public let store: CurriculumStore

    @State private var selections: [String: String] = [:]
    @State private var synthesisDraft: String = ""
    @State private var latestResult: QuizSubmissionResult? = nil

    public init(exam: MonthlyExamDTO, store: CurriculumStore) {
        self.exam = exam
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var evaluation: QuizSubmissionResult? {
        if let latestResult { return latestResult }
        if exam.status == .completed, let saved = exam.userAnswers {
            return QuizGradingEngine.evaluate(questions: exam.questions, userAnswers: saved)
        }
        return nil
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("MONTHLY MILESTONE EXAM #\(exam.examNumber) · \(exam.dateBJT)")
                        .font(.caption2.weight(.bold))
                        .tracking(1.0)
                        .foregroundStyle(palette.accent)
                    Text("12 Integrative Questions + Optional Seminar Synthesis")
                        .font(LiteraryTypography.sectionHeadingFont(size: 21))
                        .foregroundStyle(palette.primaryInk)
                    Text(exam.unitsCovered)
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                Spacer()
                if let score = exam.score, exam.status == .completed {
                    Text("\(score)/12")
                        .font(.headline.monospacedDigit())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(palette.success.opacity(0.15))
                        .foregroundStyle(palette.success)
                        .clipShape(Capsule())
                }
            }

            if let diagnostics = exam.strengthsAndFocus, !diagnostics.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Auto-Generated Diagnostic Summary", systemImage: "sparkles")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.accent)
                    Text(diagnostics)
                        .font(.footnote)
                        .foregroundStyle(palette.primaryInk)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.accentSoftFill)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            ForEach(Array(exam.questions.enumerated()), id: \.element.id) { idx, question in
                let qEval = evaluation?.evaluations.first { $0.questionId == question.id }
                let selected = qEval?.selectedKey ?? selections[question.id]

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Question \(idx + 1) of 12")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.accent)
                        if let ref = question.sourceRef {
                            Text("· \(ref)")
                                .font(.caption2)
                                .foregroundStyle(palette.mutedInk)
                        }
                    }

                    Text(question.prompt)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(question.options) { opt in
                        let isChosen = (selected == opt.key)
                        let isRight = (opt.key == question.correctKey)

                        Button {
                            guard evaluation == nil else { return }
                            selections[question.id] = opt.key
                        } label: {
                            HStack(spacing: 10) {
                                Text(opt.key)
                                    .font(.caption.weight(.bold))
                                    .frame(width: 22, height: 22)
                                    .background(isChosen ? palette.accent : palette.subtleSurface)
                                    .foregroundStyle(isChosen ? Color.white : palette.primaryInk)
                                    .clipShape(Circle())

                                Text(opt.text)
                                    .font(.footnote)
                                    .foregroundStyle(palette.primaryInk)
                                    .multilineTextAlignment(.leading)

                                Spacer()

                                if qEval != nil && isRight {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(palette.success)
                                }
                            }
                            .padding(9)
                            .background(isChosen ? palette.accentSoftFill : palette.elevatedCard)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    if let qEval {
                        Text(qEval.explanation)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                }
                .padding(12)
                .background(palette.subtleSurface.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            // Optional Seminar Synthesis Prompt
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Optional Seminar Synthesis Prompt")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Text("Optional · Private Reflection")
                        .font(.caption2.italic())
                        .foregroundStyle(palette.mutedInk)
                }

                Text(exam.optionalSynthesisPrompt)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryInk)

                TextEditor(text: $synthesisDraft)
                    .font(.footnote)
                    .frame(minHeight: 90)
                    .padding(8)
                    .scrollContentBackground(.hidden)
                    .background(palette.subtleSurface.opacity(0.75))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(14)
            .background(palette.subtleSurface.opacity(0.35))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            if evaluation == nil {
                HStack {
                    Text("\(selections.count)/12 selected")
                        .font(.caption)
                        .foregroundStyle(palette.mutedInk)
                    Spacer()
                    Button("Submit Monthly Milestone Exam") {
                        latestResult = store.submitMonthlyExam(
                            examNumber: exam.examNumber,
                            answers: selections,
                            synthesisResponse: synthesisDraft
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .disabled(selections.isEmpty)
                }
            }
        }
        .padding(20)
        .literaryCard(palette: palette, cornerRadius: 16)
        .onAppear {
            selections = exam.userAnswers ?? [:]
            synthesisDraft = exam.notes ?? ""
        }
    }
}

public struct AssessmentsHubView: View {
    public let store: CurriculumStore
    @State private var selectedSection: Int = 0

    public init(store: CurriculumStore) {
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Picker("Assessment Tier", selection: $selectedSection) {
                    Text("Weekly Craft Check (Day 7)").tag(0)
                    Text("Monthly Milestone (Day 28)").tag(1)
                }
                .pickerStyle(.segmented)

                if selectedSection == 0 {
                    ForEach(store.weeklyQuizzes) { quiz in
                        WeeklyCraftQuizView(quiz: quiz, store: store)
                    }
                } else {
                    ForEach(store.monthlyExams) { exam in
                        MonthlyExamView(exam: exam, store: store)
                    }
                }
            }
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(18)
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        #if os(iOS)
        .navigationTitle("Quizzes & Milestone Exams")
        #endif
    }
}
