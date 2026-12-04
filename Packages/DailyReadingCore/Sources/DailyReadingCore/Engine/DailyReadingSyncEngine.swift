import Foundation

/// Portable, secret-free sync payload exchanged between the native macOS/iOS app
/// and the permanent offline iPhone/iPad PWA via Private GitHub Gist or Mac LAN Sync.
/// Never contains AI API keys or GitHub sync tokens.
public struct DailyReadingSyncEnvelope: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var updatedAtISO: String
    public var deviceLabel: String
    public var readings: [ReadingEntryDTO]
    public var craftNotes: [CraftNoteDTO]
    public var weeklyQuizzes: [WeeklyCraftQuizDTO]
    public var monthlyExams: [MonthlyExamDTO]
    public var scholarMemory: ScholarMemoryProfile
    public var seminarHistoryByDay: [String: [SeminarDialogueTurn]]
    public var preferences: ReaderPreferences

    public init(
        schemaVersion: Int = 1,
        updatedAtISO: String = DailyReadingSyncCoder.isoString(from: Date()),
        deviceLabel: String = "DailyReading",
        readings: [ReadingEntryDTO],
        craftNotes: [CraftNoteDTO],
        weeklyQuizzes: [WeeklyCraftQuizDTO],
        monthlyExams: [MonthlyExamDTO],
        scholarMemory: ScholarMemoryProfile,
        seminarHistoryByDay: [String: [SeminarDialogueTurn]],
        preferences: ReaderPreferences
    ) {
        self.schemaVersion = schemaVersion
        self.updatedAtISO = updatedAtISO
        self.deviceLabel = deviceLabel
        self.readings = readings
        self.craftNotes = craftNotes
        self.weeklyQuizzes = weeklyQuizzes
        self.monthlyExams = monthlyExams
        self.scholarMemory = scholarMemory
        self.seminarHistoryByDay = seminarHistoryByDay
        self.preferences = preferences
    }
}

/// Compact pairing payload embedded ONLY in the URL `#pair=...` hash fragment of the QR code
/// (hash fragments are never transmitted to static hosts like GitHub Pages).
public struct DailyReadingPairingPayload: Codable, Hashable, Sendable {
    public var gistId: String?
    public var githubToken: String?
    public var lanURL: String?
    public var deviceName: String?

    public init(
        gistId: String? = nil,
        githubToken: String? = nil,
        lanURL: String? = nil,
        deviceName: String? = nil
    ) {
        self.gistId = gistId
        self.githubToken = githubToken
        self.lanURL = lanURL
        self.deviceName = deviceName
    }
}

public enum DailyReadingSyncCoder {
    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public static func isoString(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    public static func parseISO(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsed = fractional.date(from: value) {
            return parsed
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: value)
    }

    public static func encodePairingFragment(_ payload: DailyReadingPairingPayload) -> String? {
        guard let data = try? JSONEncoder().encode(payload) else { return nil }
        return data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func decodePairingFragment(_ fragment: String) -> DailyReadingPairingPayload? {
        var base64 = fragment
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: base64) else { return nil }
        return try? JSONDecoder().decode(DailyReadingPairingPayload.self, from: data)
    }
}

public enum DailyReadingSyncMerger {
    public static func merge(
        local: DailyReadingSyncEnvelope,
        remote: DailyReadingSyncEnvelope,
        deviceLabel: String = "DailyReading"
    ) -> DailyReadingSyncEnvelope {
        let localDate = DailyReadingSyncCoder.parseISO(local.updatedAtISO) ?? .distantPast
        let remoteDate = DailyReadingSyncCoder.parseISO(remote.updatedAtISO) ?? .distantPast
        let remoteIsNewer = remoteDate > localDate

        let mergedReadings = mergeReadings(local: local.readings, remote: remote.readings, remoteIsNewer: remoteIsNewer)
        let mergedCraftNotes = mergeCraftNotes(local: local.craftNotes, remote: remote.craftNotes)
        let mergedWeekly = mergeWeeklyQuizzes(local: local.weeklyQuizzes, remote: remote.weeklyQuizzes, remoteIsNewer: remoteIsNewer)
        let mergedMonthly = mergeMonthlyExams(local: local.monthlyExams, remote: remote.monthlyExams, remoteIsNewer: remoteIsNewer)
        let mergedMemory = mergeScholarMemory(local: local.scholarMemory, remote: remote.scholarMemory)
        let mergedSeminar = mergeSeminarHistories(local: local.seminarHistoryByDay, remote: remote.seminarHistoryByDay)
        let mergedPrefs = remoteIsNewer ? remote.preferences : local.preferences

        let newestISO = DailyReadingSyncCoder.isoString(from: max(max(localDate, remoteDate), Date()))

        return DailyReadingSyncEnvelope(
            schemaVersion: max(local.schemaVersion, remote.schemaVersion),
            updatedAtISO: newestISO,
            deviceLabel: deviceLabel,
            readings: mergedReadings,
            craftNotes: mergedCraftNotes,
            weeklyQuizzes: mergedWeekly,
            monthlyExams: mergedMonthly,
            scholarMemory: mergedMemory,
            seminarHistoryByDay: mergedSeminar,
            preferences: mergedPrefs
        )
    }

    private static func mergeReadings(
        local: [ReadingEntryDTO],
        remote: [ReadingEntryDTO],
        remoteIsNewer: Bool
    ) -> [ReadingEntryDTO] {
        var byDay: [Int: ReadingEntryDTO] = [:]
        for item in local {
            byDay[item.dayNumber] = item
        }

        for r in remote {
            guard let l = byDay[r.dayNumber] else {
                byDay[r.dayNumber] = r
                continue
            }
            byDay[r.dayNumber] = mergeSingleReading(local: l, remote: r, remoteIsNewer: remoteIsNewer)
        }

        return byDay.values.sorted { $0.dayNumber < $1.dayNumber }
    }

    private static func mergeSingleReading(
        local: ReadingEntryDTO,
        remote: ReadingEntryDTO,
        remoteIsNewer: Bool
    ) -> ReadingEntryDTO {
        var merged = local

        // Completion, answers, and score: completed wins; if both completed, newer timestamp (or higher score) wins
        if remote.completed && !local.completed {
            merged.completed = true
            merged.completedAtISO = remote.completedAtISO
            merged.userAnswers = remote.userAnswers
            merged.score = remote.score
        } else if local.completed && remote.completed {
            let lTime = DailyReadingSyncCoder.parseISO(local.completedAtISO) ?? .distantPast
            let rTime = DailyReadingSyncCoder.parseISO(remote.completedAtISO) ?? .distantPast
            if rTime > lTime || (rTime == lTime && (remote.score ?? 0) > (local.score ?? 0)) {
                merged.completedAtISO = remote.completedAtISO
                merged.userAnswers = remote.userAnswers
                merged.score = remote.score
            }
        }

        // Personal reflection: non-empty wins; if both non-empty and different, newer envelope wins
        let lRef = (local.personalReflection ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rRef = (remote.personalReflection ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if lRef.isEmpty && !rRef.isEmpty {
            merged.personalReflection = remote.personalReflection
        } else if !lRef.isEmpty && !rRef.isEmpty && lRef != rRef {
            merged.personalReflection = remoteIsNewer ? remote.personalReflection : local.personalReflection
        }

        // Vocabulary mastery per word: mastered wins, max reviewCount, latest nextReviewDateBJT
        var remoteVocabByWord: [String: VocabWordDTO] = [:]
        for v in remote.vocabulary {
            remoteVocabByWord[v.word.lowercased()] = v
        }
        merged.vocabulary = local.vocabulary.map { lv in
            guard let rv = remoteVocabByWord[lv.word.lowercased()] else { return lv }
            var v = lv
            v.mastered = (lv.mastered == true) || (rv.mastered == true)
            v.reviewCount = max(lv.reviewCount ?? 0, rv.reviewCount ?? 0)
            if let rNext = rv.nextReviewDateBJT, !rNext.isEmpty {
                if let lNext = lv.nextReviewDateBJT, !lNext.isEmpty {
                    v.nextReviewDateBJT = max(lNext, rNext)
                } else {
                    v.nextReviewDateBJT = rNext
                }
            }
            return v
        }

        return merged
    }

    private static func mergeCraftNotes(
        local: [CraftNoteDTO],
        remote: [CraftNoteDTO]
    ) -> [CraftNoteDTO] {
        var byNum: [Int: CraftNoteDTO] = [:]
        for item in local {
            byNum[item.noteNumber] = item
        }
        for r in remote {
            if var existing = byNum[r.noteNumber] {
                existing.readCompleted = existing.readCompleted || r.readCompleted
                byNum[r.noteNumber] = existing
            } else {
                byNum[r.noteNumber] = r
            }
        }
        return byNum.values.sorted { $0.noteNumber < $1.noteNumber }
    }

    private static func mergeWeeklyQuizzes(
        local: [WeeklyCraftQuizDTO],
        remote: [WeeklyCraftQuizDTO],
        remoteIsNewer: Bool
    ) -> [WeeklyCraftQuizDTO] {
        var byWeek: [Int: WeeklyCraftQuizDTO] = [:]
        for item in local {
            byWeek[item.weekNumber] = item
        }
        for r in remote {
            guard let l = byWeek[r.weekNumber] else {
                byWeek[r.weekNumber] = r
                continue
            }
            if r.status == .completed && l.status != .completed {
                byWeek[r.weekNumber] = r
            } else if r.status == .completed && l.status == .completed {
                let rScore = r.score ?? 0
                let lScore = l.score ?? 0
                if rScore > lScore || (rScore == lScore && remoteIsNewer) {
                    byWeek[r.weekNumber] = r
                }
            }
        }
        return byWeek.values.sorted { $0.weekNumber < $1.weekNumber }
    }

    private static func mergeMonthlyExams(
        local: [MonthlyExamDTO],
        remote: [MonthlyExamDTO],
        remoteIsNewer: Bool
    ) -> [MonthlyExamDTO] {
        var byExam: [Int: MonthlyExamDTO] = [:]
        for item in local {
            byExam[item.examNumber] = item
        }
        for r in remote {
            guard let l = byExam[r.examNumber] else {
                byExam[r.examNumber] = r
                continue
            }
            if r.status == .completed && l.status != .completed {
                byExam[r.examNumber] = r
            } else if r.status == .completed && l.status == .completed {
                let rScore = r.score ?? 0
                let lScore = l.score ?? 0
                if rScore > lScore || (rScore == lScore && remoteIsNewer) {
                    byExam[r.examNumber] = r
                }
            }
        }
        return byExam.values.sorted { $0.examNumber < $1.examNumber }
    }

    private static func mergeScholarMemory(
        local: ScholarMemoryProfile,
        remote: ScholarMemoryProfile
    ) -> ScholarMemoryProfile {
        let base = remote.updatedAt > local.updatedAt ? remote : local
        var merged = base
        var seen = Set<String>()
        var combinedPins: [String] = []
        for pin in (base.pinnedMemories + (remote.updatedAt > local.updatedAt ? local.pinnedMemories : remote.pinnedMemories)) {
            let trimmed = pin.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if seen.insert(trimmed.lowercased()).inserted {
                combinedPins.append(trimmed)
            }
        }
        merged.pinnedMemories = combinedPins
        merged.updatedAt = max(local.updatedAt, remote.updatedAt)
        return merged
    }

    private static func mergeSeminarHistories(
        local: [String: [SeminarDialogueTurn]],
        remote: [String: [SeminarDialogueTurn]]
    ) -> [String: [SeminarDialogueTurn]] {
        let allKeys = Set(local.keys).union(remote.keys)
        var result: [String: [SeminarDialogueTurn]] = [:]
        for key in allKeys {
            var byId: [UUID: SeminarDialogueTurn] = [:]
            for turn in (local[key] ?? []) {
                byId[turn.id] = turn
            }
            for turn in (remote[key] ?? []) {
                byId[turn.id] = turn
            }
            result[key] = byId.values.sorted { lhs, rhs in
                if lhs.createdAt != rhs.createdAt {
                    return lhs.createdAt < rhs.createdAt
                }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        }
        return result
    }
}
