import Foundation

/// Provider-agnostic long-term reader memory & intellectual preference profile.
/// Stored locally on device (and included in exports) so switching between Gemini,
/// Groq, OpenAI, or any future API provider never erases your seminar continuity.
public struct ScholarMemoryProfile: Codable, Hashable, Sendable {
    public enum CritiqueTone: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
        case warmGuide = "Warm Mentor"
        case socraticBalanced = "Socratic Seminar"
        case oxbridgeSharp = "Oxbridge Rigorous"

        public var id: String { rawValue }
    }

    public enum DifficultyLevel: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
        case accessible = "Accessible Classic"
        case ibSeminar = "IB / Honors Seminar"
        case universityDeep = "University Tutorial"

        public var id: String { rawValue }
    }

    public var readerBioAndGoals: String
    public var favoriteThemesAndAuthors: String
    public var critiqueTone: CritiqueTone
    public var preferredDifficulty: DifficultyLevel
    public var pinnedMemories: [String]
    public var longFormPreferenceNotes: String
    public var updatedAt: Date

    public init(
        readerBioAndGoals: String = "High-school humanities scholar building deep fluency across world literature, rhetoric, and philosophy.",
        favoriteThemesAndAuthors: String = "Tragic ambition, moral philosophy, lyric precision, cross-era intellectual dialogues.",
        critiqueTone: CritiqueTone = .socraticBalanced,
        preferredDifficulty: DifficultyLevel = .ibSeminar,
        pinnedMemories: [String] = [],
        longFormPreferenceNotes: String = "",
        updatedAt: Date = Date()
    ) {
        self.readerBioAndGoals = readerBioAndGoals
        self.favoriteThemesAndAuthors = favoriteThemesAndAuthors
        self.critiqueTone = critiqueTone
        self.preferredDifficulty = preferredDifficulty
        self.pinnedMemories = pinnedMemories
        self.longFormPreferenceNotes = longFormPreferenceNotes
        self.updatedAt = updatedAt
    }

    public func renderPromptContext() -> String {
        var lines: [String] = [
            "PERSISTENT READER MEMORY (PROVIDER-INDEPENDENT):",
            "- Scholar Goals: \(readerBioAndGoals)",
            "- Thematic & Authorial Affinities: \(favoriteThemesAndAuthors)",
            "- Desired Tutor Style: \(critiqueTone.rawValue) | Target Rigor: \(preferredDifficulty.rawValue)"
        ]
        if !pinnedMemories.isEmpty {
            let formatted = pinnedMemories.prefix(12).enumerated().map { "  \($0.offset + 1). \($0.element)" }.joined(separator: "\n")
            lines.append("- Pinned Long-Term Memories:\n\(formatted)")
        }
        let notes = longFormPreferenceNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            lines.append("- Detailed Reader Preferences:\n  \(notes)")
        }
        return lines.joined(separator: "\n")
    }
}

/// Interactive choices presented to the reader BEFORE generating the next 7-day Unit.
public struct UnitGenerationChoices: Codable, Hashable, Sendable {
    public enum FocusPriority: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
        case balancedCanon = "Balanced World Canon"
        case reinforceWeakSpots = "Reinforce Missed Quiz Skills"
        case philosophyHeavy = "Philosophy & Rhetoric Heavy"
        case poetryAndDrama = "Poetry & Dramatic Verse"
        case modernBridges = "Cross-Era Comparisons"

        public var id: String { rawValue }
    }

    public var selectedThemeOption: String
    public var difficulty: ScholarMemoryProfile.DifficultyLevel
    public var focusPriority: FocusPriority
    public var customAuthorOrTopicNote: String
    public var incorporatePastPerformanceAndChat: Bool

    public init(
        selectedThemeOption: String = "",
        difficulty: ScholarMemoryProfile.DifficultyLevel = .ibSeminar,
        focusPriority: FocusPriority = .balancedCanon,
        customAuthorOrTopicNote: String = "",
        incorporatePastPerformanceAndChat: Bool = true
    ) {
        self.selectedThemeOption = selectedThemeOption
        self.difficulty = difficulty
        self.focusPriority = focusPriority
        self.customAuthorOrTopicNote = customAuthorOrTopicNote
        self.incorporatePastPerformanceAndChat = incorporatePastPerformanceAndChat
    }
}

/// On-demand special reading request whenever the reader wants a custom bonus episode.
public struct SpecialEditionRequest: Codable, Hashable, Sendable {
    public enum TargetLength: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
        case short = "5-6 min (Concise Lyric or Aphorism)"
        case standard = "7-10 min (Standard Seminar Passage)"
        case deep = "12-15 min (Extended Deep Read)"

        public var id: String { rawValue }

        public var estimatedMinutesBadge: String {
            switch self {
            case .short: return "5-6 min"
            case .standard: return "8-10 min"
            case .deep: return "12-15 min"
            }
        }
    }

    public var topicOrPrompt: String
    public var preferredAuthorOrEra: String
    public var preferredGenre: String
    public var targetLength: TargetLength
    public var customConstraints: String

    public init(
        topicOrPrompt: String = "",
        preferredAuthorOrEra: String = "",
        preferredGenre: String = "Any Literary / Philosophical Form",
        targetLength: TargetLength = .standard,
        customConstraints: String = ""
    ) {
        self.topicOrPrompt = topicOrPrompt
        self.preferredAuthorOrEra = preferredAuthorOrEra
        self.preferredGenre = preferredGenre
        self.targetLength = targetLength
        self.customConstraints = customConstraints
    }
}

/// Structured record of any missed or skipped MCQ question for the Progress Mistake Notebook.
public struct MistakeBookItem: Identifiable, Hashable, Sendable {
    public enum SourceKind: String, Hashable, Sendable {
        case dailyReading = "Daily Quick Check"
        case weeklyQuiz = "Weekly Craft Quiz"
        case monthlyExam = "Monthly Milestone Exam"
    }

    public var id: String { "\(sourceKind.rawValue)-\(sourceNumber)-\(question.id)" }
    public let sourceKind: SourceKind
    public let sourceNumber: Int
    public let sourceTitle: String
    public let authorOrDomain: String
    public let dateBJT: String
    public let question: MCQQuestion
    public let chosenKey: String
    public let wasSkipped: Bool

    public init(
        sourceKind: SourceKind,
        sourceNumber: Int,
        sourceTitle: String,
        authorOrDomain: String,
        dateBJT: String,
        question: MCQQuestion,
        chosenKey: String,
        wasSkipped: Bool
    ) {
        self.sourceKind = sourceKind
        self.sourceNumber = sourceNumber
        self.sourceTitle = sourceTitle
        self.authorOrDomain = authorOrDomain
        self.dateBJT = dateBJT
        self.question = question
        self.chosenKey = chosenKey
        self.wasSkipped = wasSkipped
    }
}

public struct GenreAccuracyStat: Identifiable, Hashable, Sendable {
    public var id: String { label }
    public let label: String
    public let readingsCompleted: Int
    public let correctAnswers: Int
    public let totalQuestions: Int

    public var accuracyFraction: Double {
        guard totalQuestions > 0 else { return 0 }
        return Double(correctAnswers) / Double(totalQuestions)
    }
}

/// Compact adaptive digest built automatically from the user's real performance,
/// missed questions, reflections, and recent AI seminar chats.
public enum LearningAdaptiveContextBuilder {
    public static func extractMistakeBook(
        readings: [ReadingEntryDTO],
        weeklyQuizzes: [WeeklyCraftQuizDTO],
        monthlyExams: [MonthlyExamDTO]
    ) -> [MistakeBookItem] {
        var items: [MistakeBookItem] = []

        for entry in readings.sorted(by: { $0.dayNumber > $1.dayNumber }) where entry.completed {
            guard let answers = entry.userAnswers else { continue }
            for q in entry.quiz {
                let rawChoice = (answers[q.id] ?? "").uppercased()
                guard !rawChoice.isEmpty, rawChoice != q.correctKey.uppercased() else { continue }
                items.append(MistakeBookItem(
                    sourceKind: .dailyReading,
                    sourceNumber: entry.dayNumber,
                    sourceTitle: "Day \(entry.dayNumber): \(entry.workTitle)",
                    authorOrDomain: "\(entry.author) · \(entry.resolvedGenre)",
                    dateBJT: entry.dateBJT,
                    question: q,
                    chosenKey: rawChoice,
                    wasSkipped: rawChoice == AnswerChoice.skip.rawValue
                ))
            }
        }

        for quiz in weeklyQuizzes.sorted(by: { $0.weekNumber > $1.weekNumber }) where quiz.status == .completed {
            guard let answers = quiz.userAnswers else { continue }
            for q in quiz.questions {
                let rawChoice = (answers[q.id] ?? "").uppercased()
                guard !rawChoice.isEmpty, rawChoice != q.correctKey.uppercased() else { continue }
                items.append(MistakeBookItem(
                    sourceKind: .weeklyQuiz,
                    sourceNumber: quiz.weekNumber,
                    sourceTitle: "Week \(quiz.weekNumber) Craft Quiz",
                    authorOrDomain: q.sourceRef ?? "Craft Notes",
                    dateBJT: quiz.dateBJT,
                    question: q,
                    chosenKey: rawChoice,
                    wasSkipped: rawChoice == AnswerChoice.skip.rawValue
                ))
            }
        }

        for exam in monthlyExams.sorted(by: { $0.examNumber > $1.examNumber }) where exam.status == .completed {
            guard let answers = exam.userAnswers else { continue }
            for q in exam.questions {
                let rawChoice = (answers[q.id] ?? "").uppercased()
                guard !rawChoice.isEmpty, rawChoice != q.correctKey.uppercased() else { continue }
                items.append(MistakeBookItem(
                    sourceKind: .monthlyExam,
                    sourceNumber: exam.examNumber,
                    sourceTitle: "Monthly Milestone Exam #\(exam.examNumber)",
                    authorOrDomain: q.sourceRef ?? "Integrative Synthesis",
                    dateBJT: exam.dateBJT,
                    question: q,
                    chosenKey: rawChoice,
                    wasSkipped: rawChoice == AnswerChoice.skip.rawValue
                ))
            }
        }

        return items
    }

    public static func computeGenreAccuracy(readings: [ReadingEntryDTO]) -> [GenreAccuracyStat] {
        var bucket: [String: (completed: Int, correct: Int, total: Int)] = [:]
        for entry in readings where entry.completed {
            let key = entry.resolvedGenre
            var current = bucket[key] ?? (0, 0, 0)
            current.completed += 1
            if let answers = entry.userAnswers {
                for q in entry.quiz {
                    current.total += 1
                    if (answers[q.id] ?? "").uppercased() == q.correctKey.uppercased() {
                        current.correct += 1
                    }
                }
            }
            bucket[key] = current
        }
        return bucket.map { key, val in
            GenreAccuracyStat(
                label: key,
                readingsCompleted: val.completed,
                correctAnswers: val.correct,
                totalQuestions: val.total
            )
        }
        .sorted { $0.readingsCompleted > $1.readingsCompleted || ($0.readingsCompleted == $1.readingsCompleted && $0.label < $1.label) }
    }

    public static func buildAdaptivePerformanceDigest(
        readings: [ReadingEntryDTO],
        weeklyQuizzes: [WeeklyCraftQuizDTO],
        monthlyExams: [MonthlyExamDTO],
        seminarHistoryByDay: [Int: [SeminarDialogueTurn]]
    ) -> String {
        let mistakes = extractMistakeBook(
            readings: readings,
            weeklyQuizzes: weeklyQuizzes,
            monthlyExams: monthlyExams
        )
        let recentReflections = readings
            .filter { ($0.personalReflection?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) }
            .sorted { $0.dayNumber > $1.dayNumber }
            .prefix(4)
            .map { "Day \($0.dayNumber) (\($0.author)): \"\($0.personalReflection!.prefix(180))\"" }

        let recentUserChats = seminarHistoryByDay
            .sorted { $0.key > $1.key }
            .flatMap { day, turns in
                turns.filter { $0.role == .user }.suffix(2).map { "Day \(day) inquiry: \"\($0.text.prefix(150))\"" }
            }
            .prefix(6)

        var sections: [String] = []
        if mistakes.isEmpty {
            sections.append("- Missed Quiz Patterns: Zero missed questions so far (strong baseline accuracy; feel free to raise analytical nuance).")
        } else {
            let summary = mistakes.prefix(5).map {
                "[\($0.sourceTitle)] \($0.question.prompt.prefix(110)) (picked \($0.chosenKey), correct \($0.question.correctKey))"
            }.joined(separator: "; ")
            sections.append("- Missed Quiz Weak Spots to Reinforce: \(summary)")
        }

        if !recentReflections.isEmpty {
            sections.append("- Recent Personal Reflections:\n  " + recentReflections.joined(separator: "\n  "))
        }

        if !recentUserChats.isEmpty {
            sections.append("- Recent Seminar Dialogue Interests:\n  " + recentUserChats.joined(separator: "\n  "))
        }

        return sections.joined(separator: "\n")
    }
}
