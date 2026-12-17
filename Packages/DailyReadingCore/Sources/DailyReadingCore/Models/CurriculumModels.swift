import Foundation

// MARK: - Block & Vocabulary Primitives

public enum ReadingTextBlockType: String, Codable, CaseIterable, Hashable, Sendable {
    case stanza = "stanza"
    case proseParagraph = "prose_paragraph"
    case verseQuote = "verse_quote"
    case dialogue = "dialogue"

    public var displayLabel: String {
        switch self {
        case .stanza: return "Verse Stanza"
        case .proseParagraph: return "Prose Paragraph"
        case .verseQuote: return "Verse Quotation"
        case .dialogue: return "Dramatic Dialogue"
        }
    }
}

public struct ReadingTextBlock: Codable, Hashable, Sendable, Identifiable {
    public var id: String {
        "\(type.rawValue)-\(indentLevel ?? 0)-\(lines.joined(separator: "|").hashValue)"
    }
    public var type: ReadingTextBlockType
    public var lines: [String]
    public var indentLevel: Int?
    public var speaker: String?

    public init(
        type: ReadingTextBlockType,
        lines: [String],
        indentLevel: Int? = nil,
        speaker: String? = nil
    ) {
        self.type = type
        self.lines = lines
        self.indentLevel = indentLevel
        self.speaker = speaker
    }
}

public struct VocabWordDTO: Codable, Hashable, Sendable, Identifiable {
    public var id: String { "\(dayNumber ?? 0)-\(word.lowercased())" }
    public var word: String
    public var partOfSpeech: String
    public var definition: String
    public var mastered: Bool?
    public var dayNumber: Int?
    public var reviewCount: Int?
    public var nextReviewDateBJT: String?

    public init(
        word: String,
        partOfSpeech: String,
        definition: String,
        mastered: Bool? = false,
        dayNumber: Int? = nil,
        reviewCount: Int? = 0,
        nextReviewDateBJT: String? = nil
    ) {
        self.word = word
        self.partOfSpeech = partOfSpeech
        self.definition = definition
        self.mastered = mastered
        self.dayNumber = dayNumber
        self.reviewCount = reviewCount
        self.nextReviewDateBJT = nextReviewDateBJT
    }
}

// MARK: - Multiple Choice Questions & Answers

public enum AnswerChoice: String, Codable, CaseIterable, Hashable, Sendable {
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"
    case skip = "SKIP"

    public static var selectableOptions: [AnswerChoice] { [.a, .b, .c, .d] }
}

public struct MCQOption: Codable, Hashable, Sendable, Identifiable {
    public var id: String { key }
    public var key: String
    public var text: String

    public init(key: String, text: String) {
        self.key = key
        self.text = text
    }
}

public struct MCQQuestion: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var prompt: String
    public var options: [MCQOption]
    public var correctKey: String
    public var explanation: String
    public var sourceRef: String?

    public init(
        id: String,
        prompt: String,
        options: [MCQOption],
        correctKey: String,
        explanation: String,
        sourceRef: String? = nil
    ) {
        self.id = id
        self.prompt = prompt
        self.options = options
        self.correctKey = correctKey
        self.explanation = explanation
        self.sourceRef = sourceRef
    }
}

public struct AuthorBackgroundSection: Codable, Hashable, Sendable, Identifiable {
    public var id: String { heading }
    public var heading: String
    public var body: String

    public init(heading: String, body: String) {
        self.heading = heading
        self.body = body
    }
}

// MARK: - Unit Review & Synthesis (Every 7th Day)

public struct UnitSynthesisDTO: Codable, Hashable, Sendable {
    public var unitNumber: Int
    public var unitTheme: String
    public var synthesisHeadline: String
    public var intellectualSynthesis: [String]
    public var crossEraConnections: [String]

    public init(
        unitNumber: Int,
        unitTheme: String,
        synthesisHeadline: String,
        intellectualSynthesis: [String],
        crossEraConnections: [String]
    ) {
        self.unitNumber = unitNumber
        self.unitTheme = unitTheme
        self.synthesisHeadline = synthesisHeadline
        self.intellectualSynthesis = intellectualSynthesis
        self.crossEraConnections = crossEraConnections
    }
}

// MARK: - Primary Curriculum Entities

public struct ReadingEntryDTO: Codable, Hashable, Sendable, Identifiable {
    public var id: Int { dayNumber }
    public var isSpecialEdition: Bool { unitTheme.hasPrefix("Special Edition") }
    public var studyLabel: String { isSpecialEdition ? "Special Edition" : "Day \(dayNumber)" }
    public var dayNumber: Int
    public var dateBJT: String
    public var unitNumber: Int
    public var unitTheme: String
    public var eraLabel: String?
    public var genreLabel: String?
    public var author: String
    public var workTitle: String
    public var excerptLabel: String
    public var year: String
    public var translator: String?
    public var sourceLabel: String
    public var sourceURL: String
    public var estimatedMinutes: String
    public var isExcerpt: Bool
    public var excerptContext: String?
    public var textBlocks: [ReadingTextBlock]
    public var surroundingSummary: [String]?
    public var authorBackground: [AuthorBackgroundSection]
    public var vocabulary: [VocabWordDTO]
    public var openQuestion: String
    public var quiz: [MCQQuestion]
    public var unitSynthesis: UnitSynthesisDTO?

    // User Progress State
    public var completed: Bool
    public var completedAtISO: String?
    public var userAnswers: [String: String]?
    public var score: Int?
    public var personalReflection: String?

    public init(
        dayNumber: Int,
        dateBJT: String,
        unitNumber: Int,
        unitTheme: String,
        eraLabel: String? = nil,
        genreLabel: String? = nil,
        author: String,
        workTitle: String,
        excerptLabel: String,
        year: String,
        translator: String? = nil,
        sourceLabel: String,
        sourceURL: String,
        estimatedMinutes: String,
        isExcerpt: Bool,
        excerptContext: String? = nil,
        textBlocks: [ReadingTextBlock],
        surroundingSummary: [String]? = nil,
        authorBackground: [AuthorBackgroundSection],
        vocabulary: [VocabWordDTO],
        openQuestion: String,
        quiz: [MCQQuestion],
        unitSynthesis: UnitSynthesisDTO? = nil,
        completed: Bool = false,
        completedAtISO: String? = nil,
        userAnswers: [String: String]? = nil,
        score: Int? = nil,
        personalReflection: String? = nil
    ) {
        self.dayNumber = dayNumber
        self.dateBJT = dateBJT
        self.unitNumber = unitNumber
        self.unitTheme = unitTheme
        self.eraLabel = eraLabel
        self.genreLabel = genreLabel
        self.author = author
        self.workTitle = workTitle
        self.excerptLabel = excerptLabel
        self.year = year
        self.translator = translator
        self.sourceLabel = sourceLabel
        self.sourceURL = sourceURL
        self.estimatedMinutes = estimatedMinutes
        self.isExcerpt = isExcerpt
        self.excerptContext = excerptContext
        self.textBlocks = textBlocks
        self.surroundingSummary = surroundingSummary
        self.authorBackground = authorBackground
        self.vocabulary = vocabulary
        self.openQuestion = openQuestion
        self.quiz = quiz
        self.unitSynthesis = unitSynthesis
        self.completed = completed
        self.completedAtISO = completedAtISO
        self.userAnswers = userAnswers
        self.score = score
        self.personalReflection = personalReflection
    }

    public var resolvedEra: String {
        if let eraLabel, !eraLabel.isEmpty { return eraLabel }
        switch dayNumber {
        case 1: return "Antiquity"
        case 2: return "Renaissance & Early Modern"
        case 3: return "Renaissance & Early Modern"
        case 4: return "19th-Century Philosophy"
        case 5: return "Antiquity"
        case 6: return "Romanticism"
        case 7: return "Romanticism"
        default: return "World Canon"
        }
    }

    public var resolvedGenre: String {
        if let genreLabel, !genreLabel.isEmpty { return genreLabel }
        switch dayNumber {
        case 1: return "Epic Poetry"
        case 2: return "Political Treatise"
        case 3: return "Tragic Drama"
        case 4: return "Moral Philosophy"
        case 5: return "Greek Tragedy"
        case 6: return "Lyric Poetry"
        case 7: return "Sonnet"
        default: return "Canonical Text"
        }
    }
}

// MARK: - Craft Notes (5-Domain Rotation)

public enum CraftCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case poeticsAndProsody = "Poetics & Prosody"
    case rhetoricalAndLiteraryDevices = "Rhetorical & Literary Devices"
    case literaryMovementsAndTheory = "Literary Movements & Theory"
    case corePhilosophicalConcepts = "Core Philosophical Concepts"
    case closeReadingAndSeminarCraft = "Close-Reading & Seminar Craft"

    public var shortLabel: String {
        switch self {
        case .poeticsAndProsody: return "Prosody"
        case .rhetoricalAndLiteraryDevices: return "Rhetoric"
        case .literaryMovementsAndTheory: return "Theory"
        case .corePhilosophicalConcepts: return "Philosophy"
        case .closeReadingAndSeminarCraft: return "Seminar Craft"
        }
    }
}

public struct CraftExample: Codable, Hashable, Sendable, Identifiable {
    public var id: String { "\(citation)-\(quote.hashValue)" }
    public var citation: String
    public var quote: String

    public init(citation: String, quote: String) {
        self.citation = citation
        self.quote = quote
    }
}

public struct CraftTermItem: Codable, Hashable, Sendable, Identifiable {
    public var id: String { term }
    public var term: String
    public var definition: String
    public var effect: String?
    public var examples: [CraftExample]

    public init(term: String, definition: String, effect: String? = nil, examples: [CraftExample]) {
        self.term = term
        self.definition = definition
        self.effect = effect
        self.examples = examples
    }
}

public struct CraftNoteDTO: Codable, Hashable, Sendable, Identifiable {
    public var id: Int { noteNumber }
    public var noteNumber: Int
    public var dateBJT: String
    public var category: CraftCategory
    public var title: String
    public var linkedReadingDay: Int?
    public var linkedReadingLabel: String?
    public var notationLegend: String?
    public var items: [CraftTermItem]
    public var keyTakeaways: [String]
    public var readCompleted: Bool

    public init(
        noteNumber: Int,
        dateBJT: String,
        category: CraftCategory,
        title: String,
        linkedReadingDay: Int? = nil,
        linkedReadingLabel: String? = nil,
        notationLegend: String? = nil,
        items: [CraftTermItem],
        keyTakeaways: [String],
        readCompleted: Bool = false
    ) {
        self.noteNumber = noteNumber
        self.dateBJT = dateBJT
        self.category = category
        self.title = title
        self.linkedReadingDay = linkedReadingDay
        self.linkedReadingLabel = linkedReadingLabel
        self.notationLegend = notationLegend
        self.items = items
        self.keyTakeaways = keyTakeaways
        self.readCompleted = readCompleted
    }
}

// MARK: - Weekly Craft Quiz & Monthly Milestone Exam

public enum AssessmentStatus: String, Codable, CaseIterable, Hashable, Sendable {
    case pending = "Pending"
    case completed = "Completed"
}

public struct WeeklyCraftQuizDTO: Codable, Hashable, Sendable, Identifiable {
    public var id: Int { weekNumber }
    public var weekNumber: Int
    public var dateBJT: String
    public var noteNumbersCovered: [Int]
    public var status: AssessmentStatus
    public var questions: [MCQQuestion]
    public var userAnswers: [String: String]?
    public var score: Int?
    public var notes: String?

    public init(
        weekNumber: Int,
        dateBJT: String,
        noteNumbersCovered: [Int],
        status: AssessmentStatus = .pending,
        questions: [MCQQuestion],
        userAnswers: [String: String]? = nil,
        score: Int? = nil,
        notes: String? = nil
    ) {
        self.weekNumber = weekNumber
        self.dateBJT = dateBJT
        self.noteNumbersCovered = noteNumbersCovered
        self.status = status
        self.questions = questions
        self.userAnswers = userAnswers
        self.score = score
        self.notes = notes
    }
}

public struct MonthlyExamDTO: Codable, Hashable, Sendable, Identifiable {
    public var id: Int { examNumber }
    public var examNumber: Int
    public var dateBJT: String
    public var unitsCovered: String
    public var status: AssessmentStatus
    public var questions: [MCQQuestion]
    public var optionalSynthesisPrompt: String
    public var userAnswers: [String: String]?
    public var score: Int?
    public var strengthsAndFocus: String?
    public var notes: String?

    public init(
        examNumber: Int,
        dateBJT: String,
        unitsCovered: String,
        status: AssessmentStatus = .pending,
        questions: [MCQQuestion],
        optionalSynthesisPrompt: String,
        userAnswers: [String: String]? = nil,
        score: Int? = nil,
        strengthsAndFocus: String? = nil,
        notes: String? = nil
    ) {
        self.examNumber = examNumber
        self.dateBJT = dateBJT
        self.unitsCovered = unitsCovered
        self.status = status
        self.questions = questions
        self.optionalSynthesisPrompt = optionalSynthesisPrompt
        self.userAnswers = userAnswers
        self.score = score
        self.strengthsAndFocus = strengthsAndFocus
        self.notes = notes
    }
}

// MARK: - Seed & Export Container Payloads

public struct AppMetadataDTO: Codable, Hashable, Sendable {
    public var appName: String
    public var timezone: String
    public var lastSyncedDateBJT: String
    public var nextScheduledDay: Int
    public var nextScheduledCraftNote: Int
    public var googleSheetReferenceId: String?

    public init(
        appName: String = "Daily Reading",
        timezone: String = "Asia/Shanghai",
        lastSyncedDateBJT: String,
        nextScheduledDay: Int,
        nextScheduledCraftNote: Int,
        googleSheetReferenceId: String? = nil
    ) {
        self.appName = appName
        self.timezone = timezone
        self.lastSyncedDateBJT = lastSyncedDateBJT
        self.nextScheduledDay = nextScheduledDay
        self.nextScheduledCraftNote = nextScheduledCraftNote
        self.googleSheetReferenceId = googleSheetReferenceId
    }
}

public struct SummaryStatsDTO: Codable, Hashable, Sendable, Equatable {
    public var totalDaysAssigned: Int
    public var totalDaysCompleted: Int
    public var completionRate: Double
    public var currentStreakDays: Int
    public var longestStreakDays: Int
    public var averageQuizScore: Double
    public var perfectScoresCount: Int
    public var craftNotesCompleted: Int

    public init(
        totalDaysAssigned: Int,
        totalDaysCompleted: Int,
        completionRate: Double,
        currentStreakDays: Int,
        longestStreakDays: Int,
        averageQuizScore: Double,
        perfectScoresCount: Int,
        craftNotesCompleted: Int
    ) {
        self.totalDaysAssigned = totalDaysAssigned
        self.totalDaysCompleted = totalDaysCompleted
        self.completionRate = completionRate
        self.currentStreakDays = currentStreakDays
        self.longestStreakDays = longestStreakDays
        self.averageQuizScore = averageQuizScore
        self.perfectScoresCount = perfectScoresCount
        self.craftNotesCompleted = craftNotesCompleted
    }
}

public struct CurriculumPayloadDTO: Codable, Hashable, Sendable {
    public var metadata: AppMetadataDTO
    public var summaryStats: SummaryStatsDTO
    public var readings: [ReadingEntryDTO]
    public var craftNotes: [CraftNoteDTO]
    public var weeklyCraftQuizzes: [WeeklyCraftQuizDTO]
    public var monthlyExams: [MonthlyExamDTO]

    public init(
        metadata: AppMetadataDTO,
        summaryStats: SummaryStatsDTO,
        readings: [ReadingEntryDTO],
        craftNotes: [CraftNoteDTO],
        weeklyCraftQuizzes: [WeeklyCraftQuizDTO],
        monthlyExams: [MonthlyExamDTO]
    ) {
        self.metadata = metadata
        self.summaryStats = summaryStats
        self.readings = readings
        self.craftNotes = craftNotes
        self.weeklyCraftQuizzes = weeklyCraftQuizzes
        self.monthlyExams = monthlyExams
    }
}
