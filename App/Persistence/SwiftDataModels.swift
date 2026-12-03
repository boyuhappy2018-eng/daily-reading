import Foundation
import SwiftData
import DailyReadingCore

// MARK: - 1. ReadingEntry (@Model — CloudKit Private Database Ready)

@Model
public final class ReadingEntry {
    // CloudKit rule: every stored property has a default value or is Optional; no @Attribute(.unique).
    public var dayNumber: Int = 1
    public var dateBJT: String = "2026-12-01"
    public var unitNumber: Int = 1
    public var unitTheme: String = ""
    public var eraLabel: String? = nil
    public var genreLabel: String? = nil
    public var author: String = ""
    public var workTitle: String = ""
    public var excerptLabel: String = ""
    public var year: String = ""
    public var translator: String? = nil
    public var sourceLabel: String = ""
    public var sourceURL: String = ""
    public var estimatedMinutes: String = "6-8 min"
    public var isExcerpt: Bool = true
    public var excerptContext: String? = nil

    // Structured JSON payloads for CloudKit-safe nested Codable collections
    public var textBlocksJSON: Data = Data()
    public var surroundingSummaryJSON: Data = Data()
    public var authorBackgroundJSON: Data = Data()
    public var vocabularyJSON: Data = Data()
    public var quizJSON: Data = Data()
    public var unitSynthesisJSON: Data? = nil
    public var userAnswersJSON: Data? = nil

    public var openQuestion: String = ""
    public var completed: Bool = false
    public var completedAtISO: String? = nil
    public var score: Int? = nil
    public var personalReflection: String? = nil
    public var updatedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \VocabWord.readingEntry)
    public var vocabItems: [VocabWord]? = []

    public init() {}

    public convenience init(from dto: ReadingEntryDTO) {
        self.init()
        self.apply(from: dto)
    }

    public func apply(from dto: ReadingEntryDTO) {
        let encoder = JSONEncoder()
        self.dayNumber = dto.dayNumber
        self.dateBJT = dto.dateBJT
        self.unitNumber = dto.unitNumber
        self.unitTheme = dto.unitTheme
        self.eraLabel = dto.eraLabel
        self.genreLabel = dto.genreLabel
        self.author = dto.author
        self.workTitle = dto.workTitle
        self.excerptLabel = dto.excerptLabel
        self.year = dto.year
        self.translator = dto.translator
        self.sourceLabel = dto.sourceLabel
        self.sourceURL = dto.sourceURL
        self.estimatedMinutes = dto.estimatedMinutes
        self.isExcerpt = dto.isExcerpt
        self.excerptContext = dto.isExcerpt ? dto.excerptContext : nil
        self.textBlocksJSON = (try? encoder.encode(dto.textBlocks)) ?? Data()
        self.surroundingSummaryJSON = (try? encoder.encode(dto.surroundingSummary ?? [])) ?? Data()
        self.authorBackgroundJSON = (try? encoder.encode(dto.authorBackground)) ?? Data()
        self.vocabularyJSON = (try? encoder.encode(dto.vocabulary)) ?? Data()
        self.quizJSON = (try? encoder.encode(dto.quiz)) ?? Data()
        self.unitSynthesisJSON = dto.unitSynthesis.flatMap { try? encoder.encode($0) }
        self.userAnswersJSON = dto.userAnswers.flatMap { try? encoder.encode($0) }
        self.openQuestion = dto.openQuestion
        self.completed = dto.completed
        self.completedAtISO = dto.completedAtISO
        self.score = dto.score
        self.personalReflection = dto.personalReflection
        self.updatedAt = Date()
    }

    public func toDTO(overridingVocab words: [VocabWord]? = nil) -> ReadingEntryDTO {
        let decoder = JSONDecoder()
        let decodedBlocks = (try? decoder.decode([ReadingTextBlock].self, from: textBlocksJSON)) ?? []
        let decodedSummary = (try? decoder.decode([String].self, from: surroundingSummaryJSON))
        let decodedBg = (try? decoder.decode([AuthorBackgroundSection].self, from: authorBackgroundJSON)) ?? []
        let fallbackVocab = (try? decoder.decode([VocabWordDTO].self, from: vocabularyJSON)) ?? []
        let resolvedVocab: [VocabWordDTO] = {
            let candidate = words ?? vocabItems ?? []
            if !candidate.isEmpty {
                return candidate
                    .sorted { $0.sortIndex < $1.sortIndex }
                    .map { $0.toDTO() }
            }
            return fallbackVocab
        }()
        let decodedQuiz = (try? decoder.decode([MCQQuestion].self, from: quizJSON)) ?? []
        let decodedSynthesis = unitSynthesisJSON.flatMap { try? decoder.decode(UnitSynthesisDTO.self, from: $0) }
        let decodedAnswers = userAnswersJSON.flatMap { try? decoder.decode([String: String].self, from: $0) }

        return ReadingEntryDTO(
            dayNumber: dayNumber,
            dateBJT: dateBJT,
            unitNumber: unitNumber,
            unitTheme: unitTheme,
            eraLabel: eraLabel,
            genreLabel: genreLabel,
            author: author,
            workTitle: workTitle,
            excerptLabel: excerptLabel,
            year: year,
            translator: translator,
            sourceLabel: sourceLabel,
            sourceURL: sourceURL,
            estimatedMinutes: estimatedMinutes,
            isExcerpt: isExcerpt,
            excerptContext: isExcerpt ? excerptContext : nil,
            textBlocks: decodedBlocks,
            surroundingSummary: (decodedSummary?.isEmpty == true) ? nil : decodedSummary,
            authorBackground: decodedBg,
            vocabulary: resolvedVocab,
            openQuestion: openQuestion,
            quiz: decodedQuiz,
            unitSynthesis: decodedSynthesis,
            completed: completed,
            completedAtISO: completedAtISO,
            userAnswers: decodedAnswers,
            score: score,
            personalReflection: personalReflection
        )
    }
}

// MARK: - 2. VocabWord (@Model — CloudKit Private Database Ready)

@Model
public final class VocabWord {
    public var wordKey: String = ""
    public var dayNumber: Int = 1
    public var sortIndex: Int = 0
    public var word: String = ""
    public var partOfSpeech: String = ""
    public var definition: String = ""
    public var mastered: Bool = false
    public var reviewCount: Int = 0
    public var nextReviewDateBJT: String? = nil
    public var readingEntry: ReadingEntry? = nil

    public init() {}

    public convenience init(from dto: VocabWordDTO, dayNumber: Int, sortIndex: Int, parent: ReadingEntry? = nil) {
        self.init()
        self.wordKey = "\(dayNumber)-\(dto.word.lowercased())"
        self.dayNumber = dayNumber
        self.sortIndex = sortIndex
        self.word = dto.word
        self.partOfSpeech = dto.partOfSpeech
        self.definition = dto.definition
        self.mastered = dto.mastered ?? false
        self.reviewCount = dto.reviewCount ?? 0
        self.nextReviewDateBJT = dto.nextReviewDateBJT
        self.readingEntry = parent
    }

    public func toDTO() -> VocabWordDTO {
        VocabWordDTO(
            word: word,
            partOfSpeech: partOfSpeech,
            definition: definition,
            mastered: mastered,
            dayNumber: dayNumber,
            reviewCount: reviewCount,
            nextReviewDateBJT: nextReviewDateBJT
        )
    }
}

// MARK: - 3. CraftNote (@Model — CloudKit Private Database Ready)

@Model
public final class CraftNote {
    public var noteNumber: Int = 1
    public var dateBJT: String = "2026-12-01"
    public var categoryRaw: String = CraftCategory.poeticsAndProsody.rawValue
    public var title: String = ""
    public var linkedReadingDay: Int? = nil
    public var linkedReadingLabel: String? = nil
    public var notationLegend: String? = nil
    public var itemsJSON: Data = Data()
    public var keyTakeawaysJSON: Data = Data()
    public var readCompleted: Bool = false
    public var updatedAt: Date = Date()

    public init() {}

    public convenience init(from dto: CraftNoteDTO) {
        self.init()
        self.apply(from: dto)
    }

    public func apply(from dto: CraftNoteDTO) {
        let encoder = JSONEncoder()
        self.noteNumber = dto.noteNumber
        self.dateBJT = dto.dateBJT
        self.categoryRaw = dto.category.rawValue
        self.title = dto.title
        self.linkedReadingDay = dto.linkedReadingDay
        self.linkedReadingLabel = dto.linkedReadingLabel
        self.notationLegend = dto.notationLegend
        self.itemsJSON = (try? encoder.encode(dto.items)) ?? Data()
        self.keyTakeawaysJSON = (try? encoder.encode(dto.keyTakeaways)) ?? Data()
        self.readCompleted = dto.readCompleted
        self.updatedAt = Date()
    }

    public func toDTO() -> CraftNoteDTO {
        let decoder = JSONDecoder()
        let items = (try? decoder.decode([CraftTermItem].self, from: itemsJSON)) ?? []
        let takeaways = (try? decoder.decode([String].self, from: keyTakeawaysJSON)) ?? []
        return CraftNoteDTO(
            noteNumber: noteNumber,
            dateBJT: dateBJT,
            category: CraftCategory(rawValue: categoryRaw) ?? .poeticsAndProsody,
            title: title,
            linkedReadingDay: linkedReadingDay,
            linkedReadingLabel: linkedReadingLabel,
            notationLegend: notationLegend,
            items: items,
            keyTakeaways: takeaways,
            readCompleted: readCompleted
        )
    }
}

// MARK: - 4. WeeklyCraftQuiz (@Model — CloudKit Private Database Ready)

@Model
public final class WeeklyCraftQuiz {
    public var weekNumber: Int = 1
    public var dateBJT: String = "2026-12-07"
    public var noteNumbersCoveredJSON: Data = Data()
    public var statusRaw: String = AssessmentStatus.pending.rawValue
    public var questionsJSON: Data = Data()
    public var userAnswersJSON: Data? = nil
    public var score: Int? = nil
    public var notes: String? = nil
    public var updatedAt: Date = Date()

    public init() {}

    public convenience init(from dto: WeeklyCraftQuizDTO) {
        self.init()
        self.apply(from: dto)
    }

    public func apply(from dto: WeeklyCraftQuizDTO) {
        let encoder = JSONEncoder()
        self.weekNumber = dto.weekNumber
        self.dateBJT = dto.dateBJT
        self.noteNumbersCoveredJSON = (try? encoder.encode(dto.noteNumbersCovered)) ?? Data()
        self.statusRaw = dto.status.rawValue
        self.questionsJSON = (try? encoder.encode(dto.questions)) ?? Data()
        self.userAnswersJSON = dto.userAnswers.flatMap { try? encoder.encode($0) }
        self.score = dto.score
        self.notes = dto.notes
        self.updatedAt = Date()
    }

    public func toDTO() -> WeeklyCraftQuizDTO {
        let decoder = JSONDecoder()
        let covered = (try? decoder.decode([Int].self, from: noteNumbersCoveredJSON)) ?? []
        let questions = (try? decoder.decode([MCQQuestion].self, from: questionsJSON)) ?? []
        let answers = userAnswersJSON.flatMap { try? decoder.decode([String: String].self, from: $0) }
        return WeeklyCraftQuizDTO(
            weekNumber: weekNumber,
            dateBJT: dateBJT,
            noteNumbersCovered: covered,
            status: AssessmentStatus(rawValue: statusRaw) ?? .pending,
            questions: questions,
            userAnswers: answers,
            score: score,
            notes: notes
        )
    }
}

// MARK: - 5. MonthlyExam (@Model — CloudKit Private Database Ready)

@Model
public final class MonthlyExam {
    public var examNumber: Int = 1
    public var dateBJT: String = "2026-12-28"
    public var unitsCovered: String = ""
    public var statusRaw: String = AssessmentStatus.pending.rawValue
    public var questionsJSON: Data = Data()
    public var optionalSynthesisPrompt: String = ""
    public var userAnswersJSON: Data? = nil
    public var score: Int? = nil
    public var strengthsAndFocus: String? = nil
    public var notes: String? = nil
    public var updatedAt: Date = Date()

    public init() {}

    public convenience init(from dto: MonthlyExamDTO) {
        self.init()
        self.apply(from: dto)
    }

    public func apply(from dto: MonthlyExamDTO) {
        let encoder = JSONEncoder()
        self.examNumber = dto.examNumber
        self.dateBJT = dto.dateBJT
        self.unitsCovered = dto.unitsCovered
        self.statusRaw = dto.status.rawValue
        self.questionsJSON = (try? encoder.encode(dto.questions)) ?? Data()
        self.optionalSynthesisPrompt = dto.optionalSynthesisPrompt
        self.userAnswersJSON = dto.userAnswers.flatMap { try? encoder.encode($0) }
        self.score = dto.score
        self.strengthsAndFocus = dto.strengthsAndFocus
        self.notes = dto.notes
        self.updatedAt = Date()
    }

    public func toDTO() -> MonthlyExamDTO {
        let decoder = JSONDecoder()
        let questions = (try? decoder.decode([MCQQuestion].self, from: questionsJSON)) ?? []
        let answers = userAnswersJSON.flatMap { try? decoder.decode([String: String].self, from: $0) }
        return MonthlyExamDTO(
            examNumber: examNumber,
            dateBJT: dateBJT,
            unitsCovered: unitsCovered,
            status: AssessmentStatus(rawValue: statusRaw) ?? .pending,
            questions: questions,
            optionalSynthesisPrompt: optionalSynthesisPrompt,
            userAnswers: answers,
            score: score,
            strengthsAndFocus: strengthsAndFocus,
            notes: notes
        )
    }
}
