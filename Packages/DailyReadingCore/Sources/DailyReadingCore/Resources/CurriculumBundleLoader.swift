import Foundation

public struct SupplementalCurriculumPackDTO: Codable, Hashable, Sendable {
    public var readings: [ReadingEntryDTO]
    public var craftNotes: [CraftNoteDTO]
    public var weeklyCraftQuizzes: [WeeklyCraftQuizDTO]
    public var monthlyExams: [MonthlyExamDTO]

    public init(
        readings: [ReadingEntryDTO],
        craftNotes: [CraftNoteDTO],
        weeklyCraftQuizzes: [WeeklyCraftQuizDTO],
        monthlyExams: [MonthlyExamDTO]
    ) {
        self.readings = readings
        self.craftNotes = craftNotes
        self.weeklyCraftQuizzes = weeklyCraftQuizzes
        self.monthlyExams = monthlyExams
    }
}

public enum CurriculumLoaderError: Error, LocalizedError, Sendable {
    case resourceNotFound(String)
    case decodingFailed(String, String)

    public var errorDescription: String? {
        switch self {
        case .resourceNotFound(let name):
            return "Curriculum resource '\(name).json' could not be found in bundle."
        case .decodingFailed(let name, let detail):
            return "Failed to decode '\(name).json': \(detail)"
        }
    }
}

public enum CurriculumBundleLoader {
    /// Loads the exact Section 7 Synced Production Seed Payload (Days 1–2 completed, Craft Notes #1–2 completed).
    public static func loadProductionSeedPayload() throws -> CurriculumPayloadDTO {
        let data = try loadJSONData(named: "SeedPayload_Days1_2")
        do {
            return try JSONDecoder().decode(CurriculumPayloadDTO.self, from: data)
        } catch {
            throw CurriculumLoaderError.decodingFailed("SeedPayload_Days1_2", error.localizedDescription)
        }
    }

    /// Loads the verified public-domain Unit 1 continuation pack (Days 3–7, Craft Notes #3–6,
    /// Week 1's 6-question Craft Quiz, and Monthly Milestone Exam #1).
    public static func loadUnit1ContinuationPack() throws -> SupplementalCurriculumPackDTO {
        let data = try loadJSONData(named: "Curriculum_Unit1_Full")
        do {
            return try JSONDecoder().decode(SupplementalCurriculumPackDTO.self, from: data)
        } catch {
            throw CurriculumLoaderError.decodingFailed("Curriculum_Unit1_Full", error.localizedDescription)
        }
    }

    /// Loads the verified public-domain Month 1 expansion pack (Units 2–4: Days 8–28,
    /// Craft Notes #7–24, and Weekly Craft Quizzes #2–4).
    public static func loadMonth1Units2To4Pack() throws -> SupplementalCurriculumPackDTO {
        let data = try loadJSONData(named: "Curriculum_Month1_Units2_to_4")
        do {
            return try JSONDecoder().decode(SupplementalCurriculumPackDTO.self, from: data)
        } catch {
            throw CurriculumLoaderError.decodingFailed("Curriculum_Month1_Units2_to_4", error.localizedDescription)
        }
    }

    /// Merges the Section 7 completed seed payload (Days 1–2) with Unit 1 (Days 3–7) and
    /// Month 1 Units 2–4 (Days 8–28, Craft Notes #7–24, Weekly Quizzes #2–4, Monthly Exam #1),
    /// strictly preserving Day 1–2 completion state, 2-day streak, 3/3 quiz scores, and
    /// `totalDaysCompleted == 2` on `2026-12-02`.
    public static func loadBootstrappedCurriculum(
        asOfDateBJT: String? = nil
    ) throws -> CurriculumPayloadDTO {
        let seed = try loadProductionSeedPayload()
        let unit1 = try loadUnit1ContinuationPack()
        let month1Expansion = try loadMonth1Units2To4Pack()

        let packs = [unit1, month1Expansion]

        var readingsByDay: [Int: ReadingEntryDTO] = [:]
        for pack in packs {
            for entry in pack.readings {
                readingsByDay[entry.dayNumber] = normalizeVocabDayNumbers(entry)
            }
        }
        // Seed entries always take precedence so user's completed Day 1-2 progress is never overwritten
        for seedEntry in seed.readings {
            readingsByDay[seedEntry.dayNumber] = normalizeVocabDayNumbers(seedEntry)
        }

        var notesByNumber: [Int: CraftNoteDTO] = [:]
        for pack in packs {
            for note in pack.craftNotes {
                notesByNumber[note.noteNumber] = note
            }
        }
        for seedNote in seed.craftNotes {
            notesByNumber[seedNote.noteNumber] = seedNote
        }

        var weeklyByNumber: [Int: WeeklyCraftQuizDTO] = [:]
        for pack in packs {
            for quiz in pack.weeklyCraftQuizzes {
                weeklyByNumber[quiz.weekNumber] = quiz
            }
        }
        for seedQuiz in seed.weeklyCraftQuizzes {
            weeklyByNumber[seedQuiz.weekNumber] = seedQuiz
        }

        var monthlyByNumber: [Int: MonthlyExamDTO] = [:]
        for pack in packs {
            for exam in pack.monthlyExams {
                monthlyByNumber[exam.examNumber] = exam
            }
        }
        for seedExam in seed.monthlyExams {
            monthlyByNumber[seedExam.examNumber] = seedExam
        }

        let mergedReadings = readingsByDay.values.sorted { $0.dayNumber < $1.dayNumber }
        let mergedNotes = notesByNumber.values.sorted { $0.noteNumber < $1.noteNumber }
        let mergedWeekly = weeklyByNumber.values.sorted { $0.weekNumber < $1.weekNumber }
        let mergedMonthly = monthlyByNumber.values.sorted { $0.examNumber < $1.examNumber }

        let referenceDate = asOfDateBJT ?? seed.metadata.lastSyncedDateBJT
        let stats = StreakAndStatsEngine.computeSummaryStats(
            readings: mergedReadings,
            craftNotes: mergedNotes,
            asOfDateBJT: referenceDate
        )

        return CurriculumPayloadDTO(
            metadata: seed.metadata,
            summaryStats: stats,
            readings: mergedReadings,
            craftNotes: mergedNotes,
            weeklyCraftQuizzes: mergedWeekly,
            monthlyExams: mergedMonthly
        )
    }

    private static func normalizeVocabDayNumbers(_ entry: ReadingEntryDTO) -> ReadingEntryDTO {
        var copy = entry
        copy.vocabulary = entry.vocabulary.map { item in
            var v = item
            if v.dayNumber == nil {
                v.dayNumber = entry.dayNumber
            }
            return v
        }
        return copy
    }

    private static func loadJSONData(named resourceName: String) throws -> Data {
        let candidateBundles: [Bundle] = [Bundle.module, Bundle.main]
        for bundle in candidateBundles {
            if let url = bundle.url(forResource: resourceName, withExtension: "json"),
               let data = try? Data(contentsOf: url) {
                return data
            }
        }
        throw CurriculumLoaderError.resourceNotFound(resourceName)
    }
}
