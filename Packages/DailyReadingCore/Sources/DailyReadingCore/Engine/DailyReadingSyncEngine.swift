import Foundation

/// Portable, secret-free sync payload exchanged between the native macOS/iOS app
/// and the permanent offline iPhone/iPad PWA via Private GitHub Gist or Mac LAN Sync.
/// Never contains AI API keys or GitHub sync tokens.
public struct DailyReadingSyncEnvelope: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var updatedAtISO: String
    public var lastResetAtISO: String?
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
        preferences: ReaderPreferences,
        lastResetAtISO: String? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.updatedAtISO = updatedAtISO
        self.lastResetAtISO = lastResetAtISO
        self.deviceLabel = deviceLabel
        self.readings = readings
        self.craftNotes = craftNotes
        self.weeklyQuizzes = weeklyQuizzes
        self.monthlyExams = monthlyExams
        self.scholarMemory = scholarMemory
        self.seminarHistoryByDay = seminarHistoryByDay
        self.preferences = preferences
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case updatedAtISO
        case lastResetAtISO
        case deviceLabel
        case readings
        case craftNotes
        case weeklyQuizzes
        case monthlyExams
        case scholarMemory
        case seminarHistoryByDay
        case preferences
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.updatedAtISO = try c.decodeIfPresent(String.self, forKey: .updatedAtISO) ?? "2026-12-02T00:00:00.000Z"
        self.lastResetAtISO = try c.decodeIfPresent(String.self, forKey: .lastResetAtISO)
        self.deviceLabel = try c.decodeIfPresent(String.self, forKey: .deviceLabel) ?? "DailyReading"
        self.readings = try c.decodeIfPresent([ReadingEntryDTO].self, forKey: .readings) ?? []
        self.craftNotes = try c.decodeIfPresent([CraftNoteDTO].self, forKey: .craftNotes) ?? []
        self.weeklyQuizzes = try c.decodeIfPresent([WeeklyCraftQuizDTO].self, forKey: .weeklyQuizzes) ?? []
        self.monthlyExams = try c.decodeIfPresent([MonthlyExamDTO].self, forKey: .monthlyExams) ?? []
        self.scholarMemory = try c.decodeIfPresent(ScholarMemoryProfile.self, forKey: .scholarMemory) ?? ScholarMemoryProfile()
        self.seminarHistoryByDay = try c.decodeIfPresent([String: [SeminarDialogueTurn]].self, forKey: .seminarHistoryByDay) ?? [:]
        self.preferences = try c.decodeIfPresent(ReaderPreferences.self, forKey: .preferences) ?? ReaderPreferences()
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
    public static func strippingProgressForReset(
        _ envelope: DailyReadingSyncEnvelope,
        resetAtISO: String
    ) -> DailyReadingSyncEnvelope {
        var clean = envelope
        clean.updatedAtISO = resetAtISO
        clean.lastResetAtISO = resetAtISO
        clean.readings = envelope.readings.map { r in
            var nr = r
            nr.completed = false
            nr.completedAtISO = nil
            nr.userAnswers = nil
            nr.score = nil
            nr.personalReflection = nil
            nr.vocabulary = r.vocabulary.map { v in
                var nv = v
                nv.mastered = false
                nv.reviewCount = 0
                nv.nextReviewDateBJT = nil
                return nv
            }
            return nr
        }
        clean.craftNotes = envelope.craftNotes.map { note in
            var nn = note
            nn.readCompleted = false
            return nn
        }
        clean.weeklyQuizzes = envelope.weeklyQuizzes.map { q in
            var nq = q
            nq.status = .pending
            nq.userAnswers = nil
            nq.score = nil
            nq.notes = nil
            return nq
        }
        clean.monthlyExams = envelope.monthlyExams.map { e in
            var ne = e
            ne.status = .pending
            ne.userAnswers = nil
            ne.score = nil
            ne.notes = nil
            return ne
        }
        clean.seminarHistoryByDay = [:]
        clean.preferences.manuallyUnlockedDays = []
        return clean
    }

    public static func merge(
        local: DailyReadingSyncEnvelope,
        remote: DailyReadingSyncEnvelope,
        deviceLabel: String = "DailyReading"
    ) -> DailyReadingSyncEnvelope {
        let rawLocalDate = DailyReadingSyncCoder.parseISO(local.updatedAtISO) ?? .distantPast
        let rawRemoteDate = DailyReadingSyncCoder.parseISO(remote.updatedAtISO) ?? .distantPast
        let localResetDate = DailyReadingSyncCoder.parseISO(local.lastResetAtISO)
        let remoteResetDate = DailyReadingSyncCoder.parseISO(remote.lastResetAtISO)

        // Prevent pre-reset progress on a stale device from resurrecting after a Clean-Slate Reset
        let effectiveLocal: DailyReadingSyncEnvelope
        if let rReset = remoteResetDate, rReset > rawLocalDate, let rResetISO = remote.lastResetAtISO {
            effectiveLocal = strippingProgressForReset(local, resetAtISO: rResetISO)
        } else {
            effectiveLocal = local
        }

        let effectiveRemote: DailyReadingSyncEnvelope
        if let lReset = localResetDate, lReset > rawRemoteDate, let lResetISO = local.lastResetAtISO {
            effectiveRemote = strippingProgressForReset(remote, resetAtISO: lResetISO)
        } else {
            effectiveRemote = remote
        }

        let localDate = DailyReadingSyncCoder.parseISO(effectiveLocal.updatedAtISO) ?? .distantPast
        let remoteDate = DailyReadingSyncCoder.parseISO(effectiveRemote.updatedAtISO) ?? .distantPast
        let remoteIsNewer = remoteDate > localDate

        let mergedReadings = mergeReadings(local: effectiveLocal.readings, remote: effectiveRemote.readings, remoteIsNewer: remoteIsNewer)
        let mergedCraftNotes = mergeCraftNotes(local: effectiveLocal.craftNotes, remote: effectiveRemote.craftNotes)
        let mergedWeekly = mergeWeeklyQuizzes(local: effectiveLocal.weeklyQuizzes, remote: effectiveRemote.weeklyQuizzes, remoteIsNewer: remoteIsNewer)
        let mergedMonthly = mergeMonthlyExams(local: effectiveLocal.monthlyExams, remote: effectiveRemote.monthlyExams, remoteIsNewer: remoteIsNewer)
        let mergedMemory = mergeScholarMemory(local: effectiveLocal.scholarMemory, remote: effectiveRemote.scholarMemory)
        let mergedSeminar = mergeSeminarHistories(local: effectiveLocal.seminarHistoryByDay, remote: effectiveRemote.seminarHistoryByDay)

        var mergedPrefs = remoteIsNewer ? effectiveRemote.preferences : effectiveLocal.preferences
        let combinedManualDays = Set(effectiveLocal.preferences.manuallyUnlockedDays)
            .union(effectiveRemote.preferences.manuallyUnlockedDays)
            .sorted()
        mergedPrefs.manuallyUnlockedDays = combinedManualDays

        let mergedResetDate: Date? = {
            switch (localResetDate, remoteResetDate) {
            case let (l?, r?): return max(l, r)
            case let (l?, nil): return l
            case let (nil, r?): return r
            case (nil, nil): return nil
            }
        }()
        let mergedResetISO = mergedResetDate.map { DailyReadingSyncCoder.isoString(from: $0) }

        let newestDateCandidate = max(localDate, remoteDate)
        let newestDate = max(newestDateCandidate > .distantPast ? newestDateCandidate : Date(), mergedResetDate ?? .distantPast)
        let newestISO = DailyReadingSyncCoder.isoString(from: newestDate)

        return DailyReadingSyncEnvelope(
            schemaVersion: max(effectiveLocal.schemaVersion, effectiveRemote.schemaVersion),
            updatedAtISO: newestISO,
            deviceLabel: deviceLabel,
            readings: mergedReadings,
            craftNotes: mergedCraftNotes,
            weeklyQuizzes: mergedWeekly,
            monthlyExams: mergedMonthly,
            scholarMemory: mergedMemory,
            seminarHistoryByDay: mergedSeminar,
            preferences: mergedPrefs,
            lastResetAtISO: mergedResetISO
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

/// Atomic dual-file local disk vault (`state.json` + validated `state.bak.json` rotation)
/// inspired by zero-data-loss desktop architectures, guaranteeing recovery if SwiftData/SQLite
/// ever experiences an unexpected empty read, crash, or macOS idle glitch.
public enum DiskSnapshotVault {
    public static let primaryFilename = "state.json"
    public static let backupFilename = "state.bak.json"

    public static func defaultApplicationSupportDirectory() -> URL? {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("DailyReading", isDirectory: true)
    }

    public static func stateFileURL(in directory: URL) -> URL {
        directory.appendingPathComponent(primaryFilename)
    }

    public static func backupFileURL(in directory: URL) -> URL {
        directory.appendingPathComponent(backupFilename)
    }

    public static func saveSnapshot(
        _ envelope: DailyReadingSyncEnvelope,
        to directory: URL,
        overwriteBackupToo: Bool = false
    ) throws {
        guard !envelope.readings.isEmpty else { return }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let primaryURL = stateFileURL(in: directory)
        let backupURL = backupFileURL(in: directory)
        let encoded = try DailyReadingSyncCoder.makeEncoder().encode(envelope)

        if overwriteBackupToo {
            try encoded.write(to: backupURL, options: .atomic)
            try encoded.write(to: primaryURL, options: .atomic)
            return
        }

        // Only rotate the previous primary snapshot into `.bak.json` when it decodes cleanly,
        // so a truncated/corrupt primary can never overwrite a healthy backup.
        if let existingData = try? Data(contentsOf: primaryURL),
           let decodedPrior = try? DailyReadingSyncCoder.makeDecoder().decode(DailyReadingSyncEnvelope.self, from: existingData),
           !decodedPrior.readings.isEmpty {
            try existingData.write(to: backupURL, options: .atomic)
        }

        try encoded.write(to: primaryURL, options: .atomic)
    }

    public static func loadLatestValidSnapshot(
        from directory: URL
    ) -> (envelope: DailyReadingSyncEnvelope, sourceFilename: String)? {
        let decoder = DailyReadingSyncCoder.makeDecoder()
        for (url, name) in [
            (stateFileURL(in: directory), primaryFilename),
            (backupFileURL(in: directory), backupFilename)
        ] {
            guard let data = try? Data(contentsOf: url),
                  let decoded = try? decoder.decode(DailyReadingSyncEnvelope.self, from: data),
                  !decoded.readings.isEmpty else {
                continue
            }
            return (decoded, name)
        }
        return nil
    }

    public static func snapshotBringsUnmergedChanges(
        current: DailyReadingSyncEnvelope,
        snapshot: DailyReadingSyncEnvelope
    ) -> Bool {
        let currentDate = DailyReadingSyncCoder.parseISO(current.updatedAtISO) ?? .distantPast
        let snapshotDate = DailyReadingSyncCoder.parseISO(snapshot.updatedAtISO) ?? .distantPast
        if let currentReset = DailyReadingSyncCoder.parseISO(current.lastResetAtISO),
           currentReset >= snapshotDate {
            return false
        }
        if let snapshotReset = DailyReadingSyncCoder.parseISO(snapshot.lastResetAtISO),
           snapshotReset > currentDate {
            return true
        }

        let currentByDay = Dictionary(uniqueKeysWithValues: current.readings.map { ($0.dayNumber, $0) })
        for snapReading in snapshot.readings {
            guard let cur = currentByDay[snapReading.dayNumber] else { return true }
            if snapReading.completed && !cur.completed { return true }
            if snapReading.completed && cur.completed && (snapReading.score ?? 0) > (cur.score ?? 0) {
                return true
            }
            let snapRef = (snapReading.personalReflection ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let curRef = (cur.personalReflection ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !snapRef.isEmpty && curRef.isEmpty { return true }

            let curVocabByWord = Dictionary(uniqueKeysWithValues: cur.vocabulary.map { ($0.word.lowercased(), $0) })
            for sv in snapReading.vocabulary where sv.mastered == true {
                if curVocabByWord[sv.word.lowercased()]?.mastered != true {
                    return true
                }
            }
        }

        let curNotes = Dictionary(uniqueKeysWithValues: current.craftNotes.map { ($0.noteNumber, $0) })
        for sn in snapshot.craftNotes where sn.readCompleted {
            if curNotes[sn.noteNumber]?.readCompleted != true { return true }
        }

        let curWeekly = Dictionary(uniqueKeysWithValues: current.weeklyQuizzes.map { ($0.weekNumber, $0) })
        for sw in snapshot.weeklyQuizzes where sw.status == .completed {
            if curWeekly[sw.weekNumber]?.status != .completed { return true }
        }

        let curMonthly = Dictionary(uniqueKeysWithValues: current.monthlyExams.map { ($0.examNumber, $0) })
        for sm in snapshot.monthlyExams where sm.status == .completed {
            if curMonthly[sm.examNumber]?.status != .completed { return true }
        }

        for (dayKey, snapTurns) in snapshot.seminarHistoryByDay {
            let curIds = Set((current.seminarHistoryByDay[dayKey] ?? []).map(\.id))
            if snapTurns.contains(where: { !curIds.contains($0.id) }) {
                return true
            }
        }

        let curPins = Set(current.scholarMemory.pinnedMemories.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        for pin in snapshot.scholarMemory.pinnedMemories {
            let trimmed = pin.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !trimmed.isEmpty && !curPins.contains(trimmed) {
                return true
            }
        }
        if snapshot.scholarMemory.updatedAt > current.scholarMemory.updatedAt
            && snapshot.scholarMemory != current.scholarMemory {
            return true
        }
        if snapshotDate > currentDate && snapshot.preferences != current.preferences {
            return true
        }

        return false
    }
}

