import Foundation

public enum VocabReviewGrade: String, CaseIterable, Codable, Hashable, Sendable {
    case again = "Review Tomorrow"
    case good = "Solid Recall"
    case mastered = "Mastered"
}

public struct EnrichedVocabItem: Hashable, Sendable, Identifiable {
    public var id: String { "\(dayNumber)-\(word.lowercased())" }
    public let dayNumber: Int
    public let author: String
    public let workTitle: String
    public var word: String
    public var partOfSpeech: String
    public var definition: String
    public var mastered: Bool
    public var reviewCount: Int
    public var nextReviewDateBJT: String?
}

public enum VocabReviewEngine {
    public static func flattenVocabulary(from readings: [ReadingEntryDTO]) -> [EnrichedVocabItem] {
        readings
            .sorted { $0.dayNumber < $1.dayNumber }
            .flatMap { entry in
                entry.vocabulary.map { vocab in
                    EnrichedVocabItem(
                        dayNumber: vocab.dayNumber ?? entry.dayNumber,
                        author: entry.author,
                        workTitle: entry.workTitle,
                        word: vocab.word,
                        partOfSpeech: vocab.partOfSpeech,
                        definition: vocab.definition,
                        mastered: vocab.mastered ?? false,
                        reviewCount: vocab.reviewCount ?? 0,
                        nextReviewDateBJT: vocab.nextReviewDateBJT
                    )
                }
            }
    }

    public static func filterVocabulary(
        items: [EnrichedVocabItem],
        query: String = "",
        onlyUnmastered: Bool = false,
        partOfSpeechFilter: String? = nil
    ) -> [EnrichedVocabItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return items.filter { item in
            if onlyUnmastered && item.mastered { return false }
            if let pos = partOfSpeechFilter, !pos.isEmpty, pos != "All" {
                if !item.partOfSpeech.lowercased().contains(pos.lowercased()) {
                    return false
                }
            }
            guard !trimmed.isEmpty else { return true }
            return item.word.lowercased().contains(trimmed)
                || item.definition.lowercased().contains(trimmed)
                || item.author.lowercased().contains(trimmed)
                || item.workTitle.lowercased().contains(trimmed)
        }
    }

    /// Lightweight spaced-repetition interval update in BJT (`+1`, `+3`, `+7`, `+14` days).
    public static func scheduleNextReview(
        for vocab: inout VocabWordDTO,
        grade: VocabReviewGrade,
        todayBJT: String
    ) {
        let currentCount = vocab.reviewCount ?? 0
        switch grade {
        case .again:
            vocab.mastered = false
            vocab.reviewCount = max(0, currentCount)
            vocab.nextReviewDateBJT = BJTScheduler.addingDays(1, toDateBJT: todayBJT)
        case .good:
            let nextCount = currentCount + 1
            vocab.reviewCount = nextCount
            let intervalDays = nextCount == 1 ? 3 : (nextCount == 2 ? 7 : 14)
            vocab.mastered = nextCount >= 3
            vocab.nextReviewDateBJT = BJTScheduler.addingDays(intervalDays, toDateBJT: todayBJT)
        case .mastered:
            vocab.reviewCount = currentCount + 1
            vocab.mastered = true
            vocab.nextReviewDateBJT = BJTScheduler.addingDays(14, toDateBJT: todayBJT)
        }
    }
}
