import Foundation

public enum GoogleSheetTab: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case readingLog = "Reading Log"
    case summary = "Summary"
    case craftNotes = "Craft Notes"
    case weeklyCraftQuiz = "Weekly Craft Quiz"
    case monthlyExams = "Monthly Exams"

    public var id: String { rawValue }

    public var suggestedFileName: String {
        switch self {
        case .readingLog: return "DailyReading_Tab1_Reading_Log.csv"
        case .summary: return "DailyReading_Tab2_Summary.csv"
        case .craftNotes: return "DailyReading_Tab3_Craft_Notes.csv"
        case .weeklyCraftQuiz: return "DailyReading_Tab4_Weekly_Craft_Quiz.csv"
        case .monthlyExams: return "DailyReading_Tab5_Monthly_Exams.csv"
        }
    }
}

public struct ExportBundle: Hashable, Sendable {
    public let exportedAtISO: String
    public let jsonPayload: String
    public let csvByTab: [GoogleSheetTab: String]

    public var combinedCSVReport: String {
        GoogleSheetTab.allCases.compactMap { tab in
            guard let csv = csvByTab[tab] else { return nil }
            return "# === TAB: \(tab.rawValue) ===\n\(csv)"
        }.joined(separator: "\n\n")
    }
}

public enum GoogleSheetsExporter {
    public static func generateExportBundle(
        payload: CurriculumPayloadDTO,
        exportedAt: Date = Date(),
        timezoneIdentifier: String = "Asia/Shanghai"
    ) throws -> ExportBundle {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let jsonData = try encoder.encode(payload)
        let jsonString = String(decoding: jsonData, as: UTF8.self)

        var tabs: [GoogleSheetTab: String] = [:]
        tabs[.readingLog] = exportReadingLogCSV(readings: payload.readings)
        tabs[.summary] = exportSummaryCSV(metadata: payload.metadata, stats: payload.summaryStats)
        tabs[.craftNotes] = exportCraftNotesCSV(notes: payload.craftNotes)
        tabs[.weeklyCraftQuiz] = exportWeeklyQuizzesCSV(quizzes: payload.weeklyCraftQuizzes)
        tabs[.monthlyExams] = exportMonthlyExamsCSV(exams: payload.monthlyExams)

        return ExportBundle(
            exportedAtISO: BJTScheduler.iso8601String(from: exportedAt, timezoneIdentifier: timezoneIdentifier),
            jsonPayload: jsonString,
            csvByTab: tabs
        )
    }

    public static func exportReadingLogCSV(readings: [ReadingEntryDTO]) -> String {
        let headers = [
            "Day #", "Date (BJT)", "Unit #", "Unit Theme", "Author", "Work Title",
            "Excerpt / Scope", "Year", "Translator", "Source Label", "Source URL",
            "Is Excerpt", "Completed", "Completed At (ISO)", "Q1", "Q2", "Q3",
            "Score (/3)", "5 Words to Keep", "Personal Reflection"
        ]
        var rows: [[String]] = [headers]
        for entry in readings.sorted(by: { $0.dayNumber < $1.dayNumber }) {
            let vocabSummary = entry.vocabulary.map { "\($0.word) (\($0.partOfSpeech))" }.joined(separator: "; ")
            rows.append([
                String(entry.dayNumber),
                entry.dateBJT,
                String(entry.unitNumber),
                entry.unitTheme,
                entry.author,
                entry.workTitle,
                entry.excerptLabel,
                entry.year,
                entry.translator ?? "",
                entry.sourceLabel,
                entry.sourceURL,
                entry.isExcerpt ? "TRUE" : "FALSE",
                entry.completed ? "TRUE" : "FALSE",
                entry.completedAtISO ?? "",
                entry.userAnswers?["Q1"] ?? "",
                entry.userAnswers?["Q2"] ?? "",
                entry.userAnswers?["Q3"] ?? "",
                entry.score.map { "\($0)/3" } ?? "",
                vocabSummary,
                entry.personalReflection ?? ""
            ])
        }
        return serializeCSV(rows: rows)
    }

    public static func exportSummaryCSV(metadata: AppMetadataDTO, stats: SummaryStatsDTO) -> String {
        let rows: [[String]] = [
            ["Metric", "Value"],
            ["App Name", metadata.appName],
            ["Timezone", metadata.timezone],
            ["Last Synced Date (BJT)", metadata.lastSyncedDateBJT],
            ["Next Scheduled Day", String(metadata.nextScheduledDay)],
            ["Next Scheduled Craft Note", String(metadata.nextScheduledCraftNote)],
            ["Google Sheet Reference ID", metadata.googleSheetReferenceId ?? ""],
            ["Total Days Assigned", String(stats.totalDaysAssigned)],
            ["Total Days Completed", String(stats.totalDaysCompleted)],
            ["Completion Rate", String(format: "%.1f%%", stats.completionRate * 100.0)],
            ["Current Streak (Days)", String(stats.currentStreakDays)],
            ["Longest Streak (Days)", String(stats.longestStreakDays)],
            ["Average Quiz Score (/3)", String(format: "%.2f", stats.averageQuizScore)],
            ["Perfect Scores Count", String(stats.perfectScoresCount)],
            ["Craft Notes Completed", String(stats.craftNotesCompleted)]
        ]
        return serializeCSV(rows: rows)
    }

    public static func exportCraftNotesCSV(notes: [CraftNoteDTO]) -> String {
        let headers = [
            "Note #", "Date (BJT)", "Domain Category", "Title", "Linked Reading Day",
            "Linked Reading Label", "Terms Covered", "Key Takeaways", "Read Completed"
        ]
        var rows: [[String]] = [headers]
        for note in notes.sorted(by: { $0.noteNumber < $1.noteNumber }) {
            let terms = note.items.map(\.term).joined(separator: "; ")
            let takeaways = note.keyTakeaways.joined(separator: " | ")
            rows.append([
                String(note.noteNumber),
                note.dateBJT,
                note.category.rawValue,
                note.title,
                note.linkedReadingDay.map(String.init) ?? "",
                note.linkedReadingLabel ?? "",
                terms,
                takeaways,
                note.readCompleted ? "TRUE" : "FALSE"
            ])
        }
        return serializeCSV(rows: rows)
    }

    public static func exportWeeklyQuizzesCSV(quizzes: [WeeklyCraftQuizDTO]) -> String {
        let headers = [
            "Week #", "Date (BJT)", "Notes Covered", "Status",
            "Q1", "Q2", "Q3", "Q4", "Q5", "Q6", "Score (/6)", "Notes"
        ]
        var rows: [[String]] = [headers]
        for quiz in quizzes.sorted(by: { $0.weekNumber < $1.weekNumber }) {
            let covered = quiz.noteNumbersCovered.map { "#\($0)" }.joined(separator: ", ")
            rows.append([
                String(quiz.weekNumber),
                quiz.dateBJT,
                covered,
                quiz.status.rawValue,
                quiz.userAnswers?["Q1"] ?? "",
                quiz.userAnswers?["Q2"] ?? "",
                quiz.userAnswers?["Q3"] ?? "",
                quiz.userAnswers?["Q4"] ?? "",
                quiz.userAnswers?["Q5"] ?? "",
                quiz.userAnswers?["Q6"] ?? "",
                quiz.score.map { "\($0)/6" } ?? "",
                quiz.notes ?? ""
            ])
        }
        return serializeCSV(rows: rows)
    }

    public static func exportMonthlyExamsCSV(exams: [MonthlyExamDTO]) -> String {
        let headers = [
            "Exam #", "Date (BJT)", "Units Covered", "Status",
            "Score (/12)", "Strengths & Review Focus", "Optional Synthesis Response"
        ]
        var rows: [[String]] = [headers]
        for exam in exams.sorted(by: { $0.examNumber < $1.examNumber }) {
            rows.append([
                String(exam.examNumber),
                exam.dateBJT,
                exam.unitsCovered,
                exam.status.rawValue,
                exam.score.map { "\($0)/12" } ?? "",
                exam.strengthsAndFocus ?? "",
                exam.notes ?? ""
            ])
        }
        return serializeCSV(rows: rows)
    }

    /// RFC-4180 compliant CSV serializer escaping commas, double quotes, and newlines cleanly.
    public static func serializeCSV(rows: [[String]]) -> String {
        rows.map { row in
            row.map(escapeCSVField).joined(separator: ",")
        }.joined(separator: "\n")
    }

    public static func escapeCSVField(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            let doubledQuotes = field.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(doubledQuotes)\""
        }
        return field
    }
}
