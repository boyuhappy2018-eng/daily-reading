import Foundation
import Observation
import SwiftData
import CoreData
import DailyReadingCore

@Observable
@MainActor
public final class CurriculumStore {
    public private(set) var modelContainer: ModelContainer
    public private(set) var syncMode: SyncBackendMode

    public private(set) var readings: [ReadingEntryDTO] = []
    public private(set) var craftNotes: [CraftNoteDTO] = []
    public private(set) var weeklyQuizzes: [WeeklyCraftQuizDTO] = []
    public private(set) var monthlyExams: [MonthlyExamDTO] = []
    public private(set) var metadata: AppMetadataDTO = AppMetadataDTO(
        lastSyncedDateBJT: "2026-12-02",
        nextScheduledDay: 3,
        nextScheduledCraftNote: 3,
        googleSheetReferenceId: "1fj2EMqhUM6HJmiFXPStR5M7ROdthkyrgTCE9qlOuDgE"
    )

    public var preferences: ReaderPreferences {
        didSet {
            savePreferences()
            Task {
                await NotificationManager.shared.syncSchedule(
                    readings: readings,
                    craftNotes: craftNotes,
                    preferences: preferences
                )
            }
        }
    }

    public var aiConfiguration: AICompanionConfiguration {
        didSet {
            saveAIConfiguration()
        }
    }

    /// Optional BJT simulation override in Settings for testing Day 7 / Day 28 / Owl states;
    /// `nil` uses real wall-clock `Asia/Shanghai` date, defaulting to `"2026-12-02"` when anchored to seed.
    public var simulatedDateOverrideBJT: String? = nil
    public var bypassSpoilersForTesting: Bool = false
    public var liveClockTick: Date = Date()
    public var isExpandingCurriculum: Bool = false
    public var isCommissioningSpecialEdition: Bool = false
    public var expansionStatusMessage: String? = nil

    // Provider-Independent Long-Term Reader Memory & Continuous Seminar History
    public var scholarMemory: ScholarMemoryProfile {
        didSet {
            saveScholarMemory()
        }
    }

    public var seminarHistoryByDay: [Int: [SeminarDialogueTurn]] = [:] {
        didSet {
            saveSeminarHistory()
        }
    }

    public var isTutorThinkingByDay: [Int: Bool] = [:]
    public var tutorErrorByDay: [Int: String] = [:]
    public var failedSeminarMessageByDay: [Int: String] = [:]
    public var reflectionCritiqueByDay: [Int: GeminiClientResponse] = [:]
    public var isCritiquingReflectionByDay: [Int: Bool] = [:]
    public var connectionTestMessage: String? = nil
    public var isTestingConnection: Bool = false
    public var onLocalDataMutated: (() -> Void)? = nil
    public var onAIConfigMutated: (() -> Void)? = nil
    public private(set) var lastDiskSnapshotStatus: String? = nil
    public let snapshotDirectoryURL: URL?

    private var isApplyingRemoteSync: Bool = false
    private var lastContentMutationAt: Date = CurriculumStore.seedBaselineDate
    private var lastResetAtISO: String? = nil
    private var aiConfigUpdatedAtISO: String? = nil
    private var edits: [String: Int64] = [:] {
        didSet {
            if syncMode != .inMemoryTesting { UserDefaults.standard.set(edits, forKey: "DailyReading.edits") }
        }
    }

    private func mark(_ key: String) {
        edits[key] = max((edits[key] ?? 0) + 1, Int64(Date().timeIntervalSince1970 * 1000))
    }

    private var remoteChangeObserver: NSObjectProtocol?

    private let preferencesDefaultsKey = "DailyReading.readerPreferences.v1"
    private let aiConfigDefaultsKey = "DailyReading.aiConfiguration.v1"
    private let aiConfigUpdatedAtDefaultsKey = "DailyReading.aiConfigUpdatedAtISO.v1"
    private let scholarMemoryDefaultsKey = "DailyReading.scholarMemory.v1"
    private let seminarHistoryDefaultsKey = "DailyReading.seminarHistoryByDay.v1"
    private let lastMutationDefaultsKey = "DailyReading.lastMutationAtISO.v1"
    private let lastResetDefaultsKey = "DailyReading.lastResetAtISO.v1"
    private static let seedBaselineDate = DailyReadingSyncCoder.parseISO("2026-12-02T00:00:00.000Z") ?? Date(timeIntervalSince1970: 1_764_633_600)

    public init(containerOutcome: ContainerCreationOutcome, snapshotDirectoryURL: URL? = nil) {
        self.modelContainer = containerOutcome.container
        self.syncMode = containerOutcome.syncMode
        if let snapshotDirectoryURL {
            self.snapshotDirectoryURL = snapshotDirectoryURL
        } else if containerOutcome.syncMode == .inMemoryTesting {
            self.snapshotDirectoryURL = nil
        } else {
            self.snapshotDirectoryURL = DiskSnapshotVault.defaultApplicationSupportDirectory()
        }

        if containerOutcome.syncMode != .inMemoryTesting {
            self.preferences = Self.loadSavedPreferences(key: preferencesDefaultsKey)
            self.aiConfiguration = Self.loadSavedAIConfiguration(key: aiConfigDefaultsKey)
            self.aiConfigUpdatedAtISO = UserDefaults.standard.string(forKey: aiConfigUpdatedAtDefaultsKey)
            self.scholarMemory = Self.loadSavedScholarMemory(key: scholarMemoryDefaultsKey)
            self.seminarHistoryByDay = Self.loadSavedSeminarHistory(key: seminarHistoryDefaultsKey)
            self.lastResetAtISO = UserDefaults.standard.string(forKey: lastResetDefaultsKey)
        } else {
            self.preferences = ReaderPreferences()
            self.aiConfiguration = AICompanionConfiguration()
            self.aiConfigUpdatedAtISO = nil
            self.scholarMemory = ScholarMemoryProfile(updatedAt: Self.seedBaselineDate)
            self.seminarHistoryByDay = [:]
            self.lastResetAtISO = nil
        }

        if syncMode != .inMemoryTesting {
            tutorMode = UserDefaults.standard.string(forKey: "DailyReading.tutorMode") ?? "Passage"
            edits = UserDefaults.standard.dictionary(forKey: "DailyReading.edits") as? [String: Int64] ?? [:]
        }
        bootstrapIfNeeded()
        reloadFromSwiftData()

        if containerOutcome.syncMode != .inMemoryTesting,
           let storedMutationISO = UserDefaults.standard.string(forKey: lastMutationDefaultsKey),
           let parsedMutation = DailyReadingSyncCoder.parseISO(storedMutationISO) {
            self.lastContentMutationAt = parsedMutation
        } else {
            self.lastContentMutationAt = computeDerivedBaselineMutationDate()
        }

        recoverFromDiskSnapshotIfNeeded()
        if containerOutcome.syncMode != .inMemoryTesting {
            var migrated = self.preferences
            if Self.applyOneTimePageCurlMigration(to: &migrated) {
                self.preferences = migrated
                savePreferences()
                mark("preferences")
            }
        }
        ensureInitialDiskSnapshotExists()
        observeCloudKitRemoteChanges()
    }

    @discardableResult
    public static func applyOneTimePageCurlMigration(
        to preferences: inout ReaderPreferences,
        defaults: UserDefaults = .standard,
        key: String = "DailyReading.migratedPageCurlDefault.v37"
    ) -> Bool {
        guard !defaults.bool(forKey: key) else { return false }
        defaults.set(true, forKey: key)
        if preferences.pageTurnStyle == .slide {
            preferences.pageTurnStyle = .curl
            return true
        }
        return false
    }

    // MARK: - Derived Pedagogical State

    public var effectiveDateBJT: String {
        if let override = simulatedDateOverrideBJT, !override.isEmpty {
            return override
        }
        return BJTScheduler.dateStringBJT(
            from: liveClockTick,
            timezoneIdentifier: preferences.timezoneIdentifier
        )
    }

    public var scheduleEffectiveDateBJT: String {
        BJTScheduler.scheduleDateBJT(
            from: effectiveDateBJT,
            offsetDays: preferences.scheduleOffsetDays,
            timezoneIdentifier: preferences.timezoneIdentifier
        )
    }

    public func displayDateBJT(for canonicalDateBJT: String) -> String {
        BJTScheduler.displayDateBJT(
            for: canonicalDateBJT,
            offsetDays: preferences.scheduleOffsetDays,
            timezoneIdentifier: preferences.timezoneIdentifier
        )
    }

    public var isSpoilerProtectionActive: Bool {
        preferences.hideFutureSpoilers && !bypassSpoilersForTesting
    }

    public func isReadingUnlocked(_ entry: ReadingEntryDTO) -> Bool {
        ReadingCadenceGate.isReadingUnlocked(
            entry,
            allReadings: readings,
            effectiveDateBJT: scheduleEffectiveDateBJT,
            spoilerProtectionActive: isSpoilerProtectionActive,
            requireCompletionBeforeAdvancing: preferences.requireCompletionBeforeAdvancing,
            manuallyUnlockedDays: preferences.manuallyUnlockedDays,
            anchoredDayNumber: preferences.anchoredDayNumber
        )
    }

    public var visibleReadings: [ReadingEntryDTO] {
        ReadingCadenceGate.visibleReadings(
            allReadings: readings,
            effectiveDateBJT: scheduleEffectiveDateBJT,
            spoilerProtectionActive: isSpoilerProtectionActive,
            requireCompletionBeforeAdvancing: preferences.requireCompletionBeforeAdvancing,
            manuallyUnlockedDays: preferences.manuallyUnlockedDays,
            anchoredDayNumber: preferences.anchoredDayNumber
        )
    }

    public var nextManuallyUnlockableDay: Int? {
        ReadingCadenceGate.nextManuallyUnlockableDay(
            allReadings: readings,
            effectiveDateBJT: scheduleEffectiveDateBJT,
            spoilerProtectionActive: isSpoilerProtectionActive,
            requireCompletionBeforeAdvancing: preferences.requireCompletionBeforeAdvancing,
            manuallyUnlockedDays: preferences.manuallyUnlockedDays,
            anchoredDayNumber: preferences.anchoredDayNumber
        )
    }

    public func unlockNextDayAnyway() {
        guard let nextDay = nextManuallyUnlockableDay else { return }
        if !preferences.manuallyUnlockedDays.contains(nextDay) {
            mark("anchor")
            var updated = preferences
            updated.manuallyUnlockedDays.append(nextDay)
            updated.manuallyUnlockedDays.sort()
            preferences = updated
        }
    }

    public var currentAnchoredScheduleDay: Int? {
        readings.scheduled.first(where: { $0.dateBJT == scheduleEffectiveDateBJT })?.dayNumber
    }

    public var completedTodayStandardDay: Int? {
        let today = effectiveDateBJT
        return readings.scheduled.compactMap { entry -> Int? in
            guard entry.completed,
                  let iso = entry.completedAtISO,
                  let parsed = DailyReadingSyncCoder.parseISO(iso),
                  BJTScheduler.dateStringBJT(from: parsed, timezoneIdentifier: preferences.timezoneIdentifier) == today else {
                return nil
            }
            return entry.dayNumber
        }.max()
    }

    public var recommendedAnchorDay: Int {
        if let doneToday = completedTodayStandardDay {
            return doneToday
        }
        let standard = readings.scheduled.sorted { $0.dayNumber < $1.dayNumber }
        let skipLimit = preferences.anchoredDayNumber ?? 0
        return standard.first(where: {
            !$0.completed && !($0.dayNumber < skipLimit && preferences.manuallyUnlockedDays.contains($0.dayNumber))
        })?.dayNumber ?? standard.first(where: { !$0.completed })?.dayNumber ?? standard.last?.dayNumber ?? 1
    }

    public var currentScheduleDebtDays: Int {
        StreakAndStatsEngine.computeScheduleDebtDays(
            readings: readings,
            scheduleEffectiveDateBJT: scheduleEffectiveDateBJT,
            manuallyUnlockedDays: preferences.manuallyUnlockedDays
        )
    }

    public func reanchorScheduleToDay(_ dayNumber: Int) {
        let standard = readings.scheduled.sorted { $0.dayNumber < $1.dayNumber }
        guard let target = standard.first(where: { $0.dayNumber == dayNumber }),
              let offset = BJTScheduler.daysBetween(
                startBJT: target.dateBJT,
                endBJT: effectiveDateBJT,
                timezoneIdentifier: preferences.timezoneIdentifier
              ) else {
            return
        }
        let previousDueDays = standard.filter { $0.dateBJT <= scheduleEffectiveDateBJT }.count
        let clearedDebt = max(0, previousDueDays - dayNumber)
        let shouldLogEvent = (target.dateBJT != scheduleEffectiveDateBJT) || clearedDebt > 0

        var adjustedManual = Set(preferences.manuallyUnlockedDays.filter { $0 < dayNumber })
        for entry in standard where entry.dayNumber < dayNumber && !entry.completed {
            adjustedManual.insert(entry.dayNumber)
        }
        mark("anchor")
        var updated = preferences
        updated.scheduleOffsetDays = offset
        updated.anchoredDayNumber = dayNumber
        updated.manuallyUnlockedDays = adjustedManual.sorted()
        if shouldLogEvent {
            updated.catchUpHistory.append(
                CatchUpAnchorEvent(
                    usedOnDateBJT: effectiveDateBJT,
                    anchoredDayNumber: dayNumber,
                    clearedDebtDays: clearedDebt,
                    createdAtISO: DailyReadingSyncCoder.isoString(from: Date())
                )
            )
        }
        preferences = updated
    }

    public func resetScheduleOffset() {
        mark("anchor")
        var updated = preferences
        updated.scheduleOffsetDays = 0
        updated.anchoredDayNumber = nil
        preferences = updated
    }

    public var sidebarLockNotice: String {
        ReadingCadenceGate.lockNotice(
            allReadings: readings,
            effectiveDateBJT: scheduleEffectiveDateBJT,
            morningHour: preferences.morningDropHour,
            morningMinute: preferences.morningDropMinute,
            requireCompletionBeforeAdvancing: preferences.requireCompletionBeforeAdvancing,
            manuallyUnlockedDays: preferences.manuallyUnlockedDays,
            anchoredDayNumber: preferences.anchoredDayNumber
        )
    }

    public var isEveningCraftUnlockedNow: Bool {
        if !isSpoilerProtectionActive { return true }
        if simulatedDateOverrideBJT != nil { return true }
        let cal = BJTScheduler.bjtCalendar(timezoneIdentifier: preferences.timezoneIdentifier)
        let comps = cal.dateComponents([.hour, .minute], from: liveClockTick)
        let currentMins = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let unlockMins = preferences.eveningCraftHour * 60 + preferences.eveningCraftMinute
        return currentMins >= unlockMins
    }

    public var eveningCraftCountdownText: String {
        let cal = BJTScheduler.bjtCalendar(timezoneIdentifier: preferences.timezoneIdentifier)
        let comps = cal.dateComponents([.hour, .minute], from: liveClockTick)
        let currentMins = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let unlockMins = preferences.eveningCraftHour * 60 + preferences.eveningCraftMinute
        let diff = max(0, unlockMins - currentMins)
        let hours = diff / 60
        let mins = diff % 60
        if hours > 0 {
            return "Unlocks in \(hours)h \(mins)m"
        }
        return "Unlocks in \(mins)m"
    }

    public var visibleCraftNotes: [CraftNoteDTO] {
        guard isSpoilerProtectionActive else { return craftNotes }
        let unlockedDays = Set(visibleReadings.map(\.dayNumber))
        let today = scheduleEffectiveDateBJT
        return craftNotes.filter { note in
            if note.readCompleted { return true }
            if let linked = note.linkedReadingDay, !unlockedDays.contains(linked) {
                return false
            }
            if note.dateBJT < today { return true }
            if note.dateBJT == today { return isEveningCraftUnlockedNow }
            return false
        }
    }

    public var summaryStats: SummaryStatsDTO {
        StreakAndStatsEngine.computeSummaryStats(
            readings: readings,
            craftNotes: craftNotes,
            asOfDateBJT: scheduleEffectiveDateBJT,
            streakAsOfDateBJT: effectiveDateBJT,
            useActualCompletionDatesForStreak: simulatedDateOverrideBJT == nil,
            timezoneIdentifier: preferences.timezoneIdentifier
        )
    }

    public var seedAnchoredStats: SummaryStatsDTO {
        StreakAndStatsEngine.computeSummaryStats(
            readings: readings,
            craftNotes: craftNotes,
            asOfDateBJT: metadata.lastSyncedDateBJT
        )
    }

    public var primaryTodayReading: ReadingEntryDTO? {
        ReadingCadenceGate.activeReadingForSchedule(
            readings: readings,
            effectiveDateBJT: scheduleEffectiveDateBJT,
            manuallyUnlockedDays: preferences.manuallyUnlockedDays,
            anchoredDayNumber: preferences.anchoredDayNumber
        )
    }

    public var activeOwlEvaluation: OwlCheckInEvaluation {
        LiteraryOwlEngine.evaluate(
            forDateBJT: scheduleEffectiveDateBJT,
            readings: readings,
            targetReading: primaryTodayReading
        )
    }

    public func flushDiskSnapshotNow() {
        saveDiskSnapshot(overwriteBackupToo: false)
    }

    public var flattenedVocabulary: [EnrichedVocabItem] {
        VocabReviewEngine.flattenVocabulary(from: readings)
    }

    public var unitProgressList: [UnitProgressSummary] {
        StreakAndStatsEngine.buildUnitProgress(readings: readings)
    }

    public var streakHeatmap: [StreakHeatmapDay] {
        StreakAndStatsEngine.buildHeatmap(readings: readings, asOfDateBJT: effectiveDateBJT, windowDays: 28)
    }

    public var horizonSnapshot: HorizonStatusSnapshot {
        CurriculumHorizonPlanner.inspectHorizon(readings: readings)
    }

    public var nextUnitPromptPreview: String {
        AICurriculumService.buildNextUnitPrompt(
            existingReadings: readings,
            existingCraftNotes: craftNotes,
            timezoneIdentifier: preferences.timezoneIdentifier
        )
    }

    // MARK: - First-Launch Seed & Unit 1 Bootstrap + CloudKit Deduplication

    public func bootstrapIfNeeded() {
        let context = modelContainer.mainContext
        do {
            let bootstrapped = try CurriculumBundleLoader.loadBootstrappedCurriculum()
            self.metadata = bootstrapped.metadata

            let existingReadings = try context.fetch(FetchDescriptor<ReadingEntry>())
            var readingMap: [Int: ReadingEntry] = [:]

            // Deduplicate any CloudKit-merged rows by `dayNumber`, keeping completed/newest state
            for model in existingReadings {
                if let prior = readingMap[model.dayNumber] {
                    if model.completed && !prior.completed {
                        context.delete(prior)
                        readingMap[model.dayNumber] = model
                    } else {
                        context.delete(model)
                    }
                } else {
                    readingMap[model.dayNumber] = model
                }
            }

            for dto in bootstrapped.readings where readingMap[dto.dayNumber] == nil {
                let entryModel = ReadingEntry(from: dto)
                context.insert(entryModel)
                var createdWords: [VocabWord] = []
                for (idx, vocabDTO) in dto.vocabulary.enumerated() {
                    let wordModel = VocabWord(from: vocabDTO, dayNumber: dto.dayNumber, sortIndex: idx, parent: entryModel)
                    context.insert(wordModel)
                    createdWords.append(wordModel)
                }
                entryModel.vocabItems = createdWords
            }

            let existingNotes = try context.fetch(FetchDescriptor<CraftNote>())
            let existingNoteNums = Set(existingNotes.map(\.noteNumber))
            for noteDTO in bootstrapped.craftNotes where !existingNoteNums.contains(noteDTO.noteNumber) {
                context.insert(CraftNote(from: noteDTO))
            }

            let existingWeekly = try context.fetch(FetchDescriptor<WeeklyCraftQuiz>())
            let existingWeeks = Set(existingWeekly.map(\.weekNumber))
            for weekDTO in bootstrapped.weeklyCraftQuizzes where !existingWeeks.contains(weekDTO.weekNumber) {
                context.insert(WeeklyCraftQuiz(from: weekDTO))
            }

            let existingMonthly = try context.fetch(FetchDescriptor<MonthlyExam>())
            let existingExams = Set(existingMonthly.map(\.examNumber))
            for examDTO in bootstrapped.monthlyExams where !existingExams.contains(examDTO.examNumber) {
                context.insert(MonthlyExam(from: examDTO))
            }

            if context.hasChanges {
                try context.save()
            }
        } catch {
            // Keep store operational with in-memory fallback if disk write fails
        }
    }

    public func reloadFromSwiftData() {
        let primaryContext = modelContainer.mainContext
        var activeContext = primaryContext

        var fetchedReadings: [ReadingEntry] = []
        if let primary = try? primaryContext.fetch(
            FetchDescriptor<ReadingEntry>(sortBy: [SortDescriptor(\.dayNumber, order: .forward)])
        ), !primary.isEmpty {
            fetchedReadings = primary
        } else {
            // After long macOS idle/sleep, mainContext can temporarily return empty or throw;
            // retry with a fresh ModelContext before ever touching in-memory state.
            let freshContext = ModelContext(modelContainer)
            if let recovered = try? freshContext.fetch(
                FetchDescriptor<ReadingEntry>(sortBy: [SortDescriptor(\.dayNumber, order: .forward)])
            ), !recovered.isEmpty {
                fetchedReadings = recovered
                activeContext = freshContext
            } else if self.readings.isEmpty {
                bootstrapIfNeeded()
                if let postBoot = try? primaryContext.fetch(
                    FetchDescriptor<ReadingEntry>(sortBy: [SortDescriptor(\.dayNumber, order: .forward)])
                ), !postBoot.isEmpty {
                    fetchedReadings = postBoot
                }
            }
        }

        if !fetchedReadings.isEmpty {
            let allWords = (try? activeContext.fetch(FetchDescriptor<VocabWord>())) ?? []
            let wordsByDay = Dictionary(grouping: allWords, by: \.dayNumber)
            self.readings = fetchedReadings.map { model in
                model.toDTO(overridingVocab: wordsByDay[model.dayNumber])
            }
        }

        if let fetchedNotes = try? activeContext.fetch(
            FetchDescriptor<CraftNote>(sortBy: [SortDescriptor(\.noteNumber, order: .forward)])
        ), (!fetchedNotes.isEmpty || self.craftNotes.isEmpty) {
            self.craftNotes = fetchedNotes.map { $0.toDTO() }
        }

        if let fetchedWeekly = try? activeContext.fetch(
            FetchDescriptor<WeeklyCraftQuiz>(sortBy: [SortDescriptor(\.weekNumber, order: .forward)])
        ), (!fetchedWeekly.isEmpty || self.weeklyQuizzes.isEmpty) {
            self.weeklyQuizzes = fetchedWeekly.map { $0.toDTO() }
        }

        if let fetchedMonthly = try? activeContext.fetch(
            FetchDescriptor<MonthlyExam>(sortBy: [SortDescriptor(\.examNumber, order: .forward)])
        ), (!fetchedMonthly.isEmpty || self.monthlyExams.isEmpty) {
            self.monthlyExams = fetchedMonthly.map { $0.toDTO() }
        }
    }

    // MARK: - User Actions & Mutations

    @discardableResult
    public func submitDailyQuiz(
        dayNumber: Int,
        answers: [String: String],
        completedAt: Date = Date()
    ) -> QuizSubmissionResult? {
        guard let index = readings.firstIndex(where: { $0.dayNumber == dayNumber }) else { return nil }
        var updatedDTO = readings[index]
        let result = QuizGradingEngine.applyDailySubmission(
            to: &updatedDTO,
            answers: answers,
            completedAt: completedAt,
            timezoneIdentifier: preferences.timezoneIdentifier
        )

        guard persistReadingDTO(updatedDTO) else { return nil }

        if preferences.manuallyUnlockedDays.contains(dayNumber) {
            mark("anchor")
            var updatedPrefs = preferences
            updatedPrefs.manuallyUnlockedDays.removeAll { $0 == dayNumber }
            preferences = updatedPrefs
        }

        Task {
            await NotificationManager.shared.cancelNightlyGuiltTripForCompletedDay(
                readings: readings,
                craftNotes: craftNotes,
                preferences: preferences
            )
        }
        return result
    }

    @discardableResult
    public func savePersonalReflection(dayNumber: Int, reflection: String) -> Bool {
        guard var dto = readings.first(where: { $0.dayNumber == dayNumber }) else { return false }
        let trimmed = reflection.trimmingCharacters(in: .whitespacesAndNewlines)
        dto.personalReflection = trimmed.isEmpty ? nil : trimmed
        return persistReadingDTO(dto, editKey: "reflection:\(dayNumber)")
    }

    public func toggleCraftNoteCompleted(noteNumber: Int) {
        let context = modelContainer.mainContext
        let targetNum = noteNumber
        let descriptor = FetchDescriptor<CraftNote>(predicate: #Predicate { $0.noteNumber == targetNum })
        if let model = (try? context.fetch(descriptor))?.first {
            model.readCompleted.toggle()
            model.updatedAt = Date()
            guard commitLocal(context) else { return }
            mark("craft:\(noteNumber)")
            reloadFromSwiftData()
            notifyLocalMutation()
        }
    }

    public func gradeVocabReview(dayNumber: Int, word: String, grade: VocabReviewGrade) {
        let context = modelContainer.mainContext
        let targetDay = dayNumber
        let descriptor = FetchDescriptor<VocabWord>(predicate: #Predicate { $0.dayNumber == targetDay })
        if let match = (try? context.fetch(descriptor))?.first(where: { $0.word.caseInsensitiveCompare(word) == .orderedSame }) {
            var dto = match.toDTO()
            VocabReviewEngine.scheduleNextReview(for: &dto, grade: grade, todayBJT: effectiveDateBJT)
            match.mastered = dto.mastered ?? false
            match.reviewCount = dto.reviewCount ?? 0
            match.nextReviewDateBJT = dto.nextReviewDateBJT
            guard commitLocal(context) else { return }
            mark("word:\(dayNumber):\(word.lowercased())")
            reloadFromSwiftData()
            notifyLocalMutation()
        }
    }

    @discardableResult
    public func submitWeeklyQuiz(
        weekNumber: Int,
        answers: [String: String],
        notes: String? = nil
    ) -> QuizSubmissionResult? {
        guard var dto = weeklyQuizzes.first(where: { $0.weekNumber == weekNumber }) else { return nil }
        let result = QuizGradingEngine.applyWeeklySubmission(to: &dto, answers: answers, notes: notes)

        let context = modelContainer.mainContext
        let targetWeek = weekNumber
        let descriptor = FetchDescriptor<WeeklyCraftQuiz>(predicate: #Predicate { $0.weekNumber == targetWeek })
        if let model = (try? context.fetch(descriptor))?.first {
            model.apply(from: dto)
            guard commitLocal(context) else { return nil }
        } else { return nil }
        reloadFromSwiftData()
        notifyLocalMutation()
        return result
    }

    @discardableResult
    public func submitMonthlyExam(
        examNumber: Int,
        answers: [String: String],
        synthesisResponse: String? = nil
    ) -> QuizSubmissionResult? {
        guard var dto = monthlyExams.first(where: { $0.examNumber == examNumber }) else { return nil }
        let result = QuizGradingEngine.applyMonthlySubmission(
            to: &dto,
            answers: answers,
            synthesisReflection: synthesisResponse
        )

        let context = modelContainer.mainContext
        let targetExam = examNumber
        let descriptor = FetchDescriptor<MonthlyExam>(predicate: #Predicate { $0.examNumber == targetExam })
        if let model = (try? context.fetch(descriptor))?.first {
            model.apply(from: dto)
            guard commitLocal(context) else { return nil }
        } else { return nil }
        reloadFromSwiftData()
        notifyLocalMutation()
        return result
    }

    public func makeExportBundle() throws -> ExportBundle {
        let nextDay = (readings.scheduled.filter(\.completed).map(\.dayNumber).max() ?? 2) + 1
        let nextNote = (craftNotes.filter(\.readCompleted).map(\.noteNumber).max() ?? 2) + 1
        let currentMeta = AppMetadataDTO(
            appName: metadata.appName,
            timezone: preferences.timezoneIdentifier,
            lastSyncedDateBJT: effectiveDateBJT,
            nextScheduledDay: nextDay,
            nextScheduledCraftNote: nextNote,
            googleSheetReferenceId: metadata.googleSheetReferenceId
        )
        let payload = CurriculumPayloadDTO(
            metadata: currentMeta,
            summaryStats: summaryStats,
            readings: readings,
            craftNotes: craftNotes,
            weeklyCraftQuizzes: weeklyQuizzes,
            monthlyExams: monthlyExams
        )
        return try GoogleSheetsExporter.generateExportBundle(
            payload: payload,
            timezoneIdentifier: preferences.timezoneIdentifier
        )
    }

    public func resetToSeedAndUnit1Defaults() {
        let context = modelContainer.mainContext
        try? context.delete(model: VocabWord.self)
        try? context.delete(model: ReadingEntry.self)
        try? context.delete(model: CraftNote.self)
        try? context.delete(model: WeeklyCraftQuiz.self)
        try? context.delete(model: MonthlyExam.self)
        try? context.save()

        simulatedDateOverrideBJT = nil
        bootstrapIfNeeded()
        reloadFromSwiftData()
    }

    // MARK: - Long-Term Sustainability & Curriculum Expansion (Units 5+ through Day 1,095)

    @discardableResult
    public func importCurriculumPack(_ pack: SupplementalCurriculumPackDTO) -> String {
        let context = modelContainer.mainContext
        let issues = CurriculumValidator.validate(pack: pack)
        guard issues.isEmpty else { return issues.map(\.message).joined(separator: " ") }
        for item in pack.readings {
            if readings.contains(where: { $0.dayNumber == item.dayNumber && ($0.workTitle != item.workTitle || $0.dateBJT != item.dateBJT) ||
                ($0.dayNumber != item.dayNumber && $0.dateBJT == item.dateBJT && !$0.unitTheme.hasPrefix("Special Edition") && !item.unitTheme.hasPrefix("Special Edition")) }) {
                expansionStatusMessage = "Course conflict on day \(item.dayNumber). Nothing imported."
                return expansionStatusMessage ?? ""
            }
        }
        var addedDays = 0
        var addedNotes = 0
        var addedQuizzes = 0
        var addedExams = 0

        let existingReadings = (try? context.fetch(FetchDescriptor<ReadingEntry>())) ?? []
        var existingByDay: [Int: ReadingEntry] = [:]
        for entry in existingReadings {
            existingByDay[entry.dayNumber] = entry
        }

        for dto in pack.readings.sorted(by: { $0.dayNumber < $1.dayNumber }) {
            // Never overwrite a completed reading or erase existing user answers/reflections
            if existingByDay[dto.dayNumber] == nil {
                let entryModel = ReadingEntry(from: dto)
                context.insert(entryModel)
                var createdWords: [VocabWord] = []
                for (idx, vocabDTO) in dto.vocabulary.enumerated() {
                    var normalized = vocabDTO
                    if normalized.dayNumber == nil {
                        normalized.dayNumber = dto.dayNumber
                    }
                    let wordModel = VocabWord(from: normalized, dayNumber: dto.dayNumber, sortIndex: idx, parent: entryModel)
                    context.insert(wordModel)
                    createdWords.append(wordModel)
                }
                entryModel.vocabItems = createdWords
                addedDays += 1
            }
        }

        let existingNotes = (try? context.fetch(FetchDescriptor<CraftNote>())) ?? []
        let existingNoteNums = Set(existingNotes.map(\.noteNumber))
        for noteDTO in pack.craftNotes where !existingNoteNums.contains(noteDTO.noteNumber) {
            context.insert(CraftNote(from: noteDTO))
            addedNotes += 1
        }

        let existingWeekly = (try? context.fetch(FetchDescriptor<WeeklyCraftQuiz>())) ?? []
        let existingWeekNums = Set(existingWeekly.map(\.weekNumber))
        for weekDTO in pack.weeklyCraftQuizzes where !existingWeekNums.contains(weekDTO.weekNumber) {
            context.insert(WeeklyCraftQuiz(from: weekDTO))
            addedQuizzes += 1
        }

        let existingMonthly = (try? context.fetch(FetchDescriptor<MonthlyExam>())) ?? []
        let existingExamNums = Set(existingMonthly.map(\.examNumber))
        for examDTO in pack.monthlyExams where !existingExamNums.contains(examDTO.examNumber) {
            context.insert(MonthlyExam(from: examDTO))
            addedExams += 1
        }

        do { try context.save() } catch {
            context.rollback()
            expansionStatusMessage = error.localizedDescription
            return error.localizedDescription
        }
        reloadFromSwiftData()
        if addedDays > 0 || addedNotes > 0 || addedQuizzes > 0 || addedExams > 0 {
            notifyLocalMutation()
        }

        let summary = "Imported +\(addedDays) readings, +\(addedNotes) Craft Notes, +\(addedQuizzes) Weekly Quizzes, +\(addedExams) Monthly Exams (Total loaded: \(readings.count) days)."
        expansionStatusMessage = summary
        return summary
    }

    @discardableResult
    public func importCurriculumJSONString(_ rawText: String) throws -> String {
        let data = Data(rawText.utf8)
        let pack = try AICurriculumService.decodeAndValidatePack(from: data)
        return importCurriculumPack(pack)
    }

    public func syncRemoteFeed() async {
        isExpandingCurriculum = true
        defer { isExpandingCurriculum = false }
        do {
            let pack = try await AICurriculumService.fetchRemoteFeed(from: aiConfiguration.remoteFeedURL)
            _ = importCurriculumPack(pack)
        } catch {
            expansionStatusMessage = error.localizedDescription
        }
    }

    public var mistakeBook: [MistakeBookItem] {
        LearningAdaptiveContextBuilder.extractMistakeBook(
            readings: readings,
            weeklyQuizzes: weeklyQuizzes,
            monthlyExams: monthlyExams
        )
    }

    public var genreAccuracyStats: [GenreAccuracyStat] {
        LearningAdaptiveContextBuilder.computeGenreAccuracy(readings: readings)
    }

    public var tutorMode = "Passage" {
        didSet { if syncMode != .inMemoryTesting { UserDefaults.standard.set(tutorMode, forKey: "DailyReading.tutorMode") } }
    }
    public var reflectionDraftPrefix: String { "DailyReading.draft.\(lastResetAtISO ?? "initial")." }
    private var tutorConfig: AICompanionConfiguration {
        aiConfiguration
    }

    public var adaptivePerformanceDigest: String {
        guard tutorMode != "Passage" else { return "" }
        let context = readings.map { item in
            var copy = item
            if tutorMode != "Deep" { copy.personalReflection = nil }
            return copy
        }
        return buildDigest(context)
    }

    private func buildDigest(_ context: [ReadingEntryDTO]) -> String {
        LearningAdaptiveContextBuilder.buildAdaptivePerformanceDigest(
            readings: context,
            weeklyQuizzes: weeklyQuizzes,
            monthlyExams: monthlyExams,
            seminarHistoryByDay: tutorMode == "Deep" ? seminarHistoryByDay : [:]
        )
    }

    public var smartContextualNotifications: [ScheduledNotificationSpec] {
        let referenceDate = BJTScheduler.parseDateBJT(
            effectiveDateBJT,
            hour: 10,
            minute: 0,
            timezoneIdentifier: preferences.timezoneIdentifier
        ) ?? Date()
        return BJTScheduler.buildSmartContextualNotifications(
            now: referenceDate,
            readings: readings,
            craftNotes: craftNotes,
            weeklyQuizzes: weeklyQuizzes,
            monthlyExams: monthlyExams,
            preferences: preferences
        )
    }

    public func addPinnedMemory(_ note: String) {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !scholarMemory.pinnedMemories.contains(trimmed) {
            mark("pin:\(trimmed.lowercased())")
            scholarMemory.pinnedMemories.insert(trimmed, at: 0)
            scholarMemory.updatedAt = Date()
        }
    }

    public func removePinnedMemory(_ note: String) {
        mark("pin:\(note.lowercased())")
        scholarMemory.pinnedMemories.removeAll { $0 == note }
        scholarMemory.updatedAt = Date()
    }

    public func generateNextUnitWithAI(choices: UnitGenerationChoices? = nil) async -> SupplementalCurriculumPackDTO? {
        isExpandingCurriculum = true
        defer { isExpandingCurriculum = false }
        do {
            let pack = try await AICurriculumService.generateNextUnitWithAI(
                config: aiConfiguration,
                existingReadings: readings,
                existingCraftNotes: craftNotes,
                timezoneIdentifier: preferences.timezoneIdentifier,
                choices: choices,
                scholarMemory: tutorMode == "Passage" ? nil : scholarMemory,
                adaptiveDigest: adaptivePerformanceDigest
            )
            return pack
        } catch {
            expansionStatusMessage = error.localizedDescription
            return nil
        }
    }

    public func commissionSpecialEdition(request: SpecialEditionRequest) async -> ReadingEntryDTO? {
        isCommissioningSpecialEdition = true
        expansionStatusMessage = nil
        defer { isCommissioningSpecialEdition = false }
        do {
            let entry = try await AICurriculumService.generateSpecialEditionReading(
                config: aiConfiguration,
                request: request,
                existingReadings: readings,
                scholarMemory: tutorMode == "Passage" ? ScholarMemoryProfile() : scholarMemory,
                adaptiveDigest: adaptivePerformanceDigest,
                timezoneIdentifier: preferences.timezoneIdentifier
            )
            guard !readings.contains(where: { $0.dayNumber == entry.dayNumber }) else {
                throw CurriculumExpansionError.invalidJSON("Reading ID already in use. Retry the commission.")
            }
            return entry
        } catch {
            expansionStatusMessage = error.localizedDescription
            return nil
        }
    }

    public func acceptGenerated(_ pack: SupplementalCurriculumPackDTO) -> Bool {
        guard Set(pack.readings.map(\.dayNumber)).isDisjoint(with: readings.map(\.dayNumber)) else {
            expansionStatusMessage = "The library changed while reviewing. Existing entries kept."
            return false
        }
        _ = importCurriculumPack(pack)
        return Set(pack.readings.map(\.dayNumber)).isSubset(of: readings.map(\.dayNumber))
    }

    // MARK: - Gemini Socratic Seminar & Grounded Feedback

    public func seminarTurns(for dayNumber: Int) -> [SeminarDialogueTurn] {
        seminarHistoryByDay[dayNumber] ?? []
    }

    public func clearSeminarHistory(dayNumber: Int) {
        mark("clear:\(dayNumber)")
        seminarHistoryByDay[dayNumber] = []
        tutorErrorByDay[dayNumber] = nil
        failedSeminarMessageByDay[dayNumber] = nil
        reflectionCritiqueByDay[dayNumber] = nil
    }

    public func sendSeminarMessage(dayNumber: Int, message: String) async {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isTutorThinkingByDay[dayNumber] != true, !trimmed.isEmpty,
              let entry = readings.first(where: { $0.dayNumber == dayNumber }) else {
            return
        }

        let priorHistory = seminarHistoryByDay[dayNumber] ?? []
        let userTurn = SeminarDialogueTurn(role: .user, text: trimmed)
        let startedReset = lastResetAtISO
        let startedClear = edits["clear:\(dayNumber)"]
        tutorErrorByDay[dayNumber] = nil
        failedSeminarMessageByDay[dayNumber] = nil
        isTutorThinkingByDay[dayNumber] = true
        defer { isTutorThinkingByDay[dayNumber] = false }

        do {
            let response = try await GeminiSeminarEngine.converse(
                config: tutorConfig,
                entry: entry,
                craftNotes: craftNotes,
                recentReadings: tutorMode == "Passage" ? [] : readings.filter(\.completed),
                history: tutorMode == "Passage" ? [] : priorHistory,
                userMessage: trimmed,
                scholarMemory: tutorMode == "Passage" ? nil : scholarMemory,
                continuityDigest: adaptivePerformanceDigest
            )
            let assistantTurn = SeminarDialogueTurn(
                role: .assistant,
                text: response.text,
                citations: response.citations,
                searchQueries: response.searchQueries,
                modelUsed: response.modelUsed
            )
            var current = seminarHistoryByDay[dayNumber] ?? []
            guard startedReset == lastResetAtISO, startedClear == edits["clear:\(dayNumber)"] else { return }
            current.append(userTurn)
            current.append(assistantTurn)
            seminarHistoryByDay[dayNumber] = current
        } catch {
            guard startedReset == lastResetAtISO, startedClear == edits["clear:\(dayNumber)"] else { return }
            failedSeminarMessageByDay[dayNumber] = trimmed
            tutorErrorByDay[dayNumber] = error.localizedDescription
        }
    }

    public func requestReflectionCritique(dayNumber: Int, reflectionText: String) async {
        let trimmed = reflectionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isTutorThinkingByDay[dayNumber] != true, !trimmed.isEmpty,
              let entry = readings.first(where: { $0.dayNumber == dayNumber }) else {
            return
        }

        guard isCritiquingReflectionByDay[dayNumber] != true,
              savePersonalReflection(dayNumber: dayNumber, reflection: trimmed) else { return }
        let startedReset = lastResetAtISO
        let startedClear = edits["clear:\(dayNumber)"]
        let startedReflection = edits["reflection:\(dayNumber)"]
        tutorErrorByDay[dayNumber] = nil
        isCritiquingReflectionByDay[dayNumber] = true
        defer { isCritiquingReflectionByDay[dayNumber] = false }

        do {
            let response = try await GeminiSeminarEngine.critiqueReflection(
                config: tutorConfig,
                entry: entry,
                craftNotes: craftNotes,
                recentReadings: tutorMode == "Passage" ? [] : readings.filter(\.completed),
                reflectionText: trimmed,
                scholarMemory: tutorMode == "Passage" ? nil : scholarMemory,
                continuityDigest: adaptivePerformanceDigest
            )
            guard startedReset == lastResetAtISO, startedClear == edits["clear:\(dayNumber)"],
                  startedReflection == edits["reflection:\(dayNumber)"] else { return }
            reflectionCritiqueByDay[dayNumber] = response
        } catch {
            guard startedReset == lastResetAtISO, startedClear == edits["clear:\(dayNumber)"] else { return }
            tutorErrorByDay[dayNumber] = error.localizedDescription
        }
    }

    public func requestQuizDeepDive(dayNumber: Int, question: MCQQuestion, chosenKey: String?) async {
        guard let entry = readings.first(where: { $0.dayNumber == dayNumber }) else {
            return
        }

        guard isTutorThinkingByDay[dayNumber] != true else { return }
        let userPromptSummary = "Break down Quiz Question: \"\(question.prompt)\""
        let userTurn = SeminarDialogueTurn(role: .user, text: userPromptSummary)
        let startedReset = lastResetAtISO
        let startedClear = edits["clear:\(dayNumber)"]
        tutorErrorByDay[dayNumber] = nil
        failedSeminarMessageByDay[dayNumber] = nil
        isTutorThinkingByDay[dayNumber] = true
        defer { isTutorThinkingByDay[dayNumber] = false }

        do {
            let response = try await GeminiSeminarEngine.deepDiveQuizQuestion(
                config: tutorConfig,
                entry: entry,
                question: question,
                chosenKey: chosenKey,
                scholarMemory: tutorMode == "Passage" ? nil : scholarMemory,
                continuityDigest: adaptivePerformanceDigest
            )
            let assistantTurn = SeminarDialogueTurn(
                role: .assistant,
                text: response.text,
                citations: response.citations,
                searchQueries: response.searchQueries,
                modelUsed: response.modelUsed
            )
            var current = seminarHistoryByDay[dayNumber] ?? []
            guard startedReset == lastResetAtISO, startedClear == edits["clear:\(dayNumber)"] else { return }
            current.append(userTurn)
            current.append(assistantTurn)
            seminarHistoryByDay[dayNumber] = current
        } catch {
            guard startedReset == lastResetAtISO, startedClear == edits["clear:\(dayNumber)"] else { return }
            tutorErrorByDay[dayNumber] = error.localizedDescription
        }
    }

    public func testGeminiConnection() async {
        isTestingConnection = true
        connectionTestMessage = nil
        defer { isTestingConnection = false }
        do {
            let result = try await GeminiClient.testLiveConnection(config: aiConfiguration)
            let searchSuffix = result.searchQueries.isEmpty
                ? ""
                : " · Search grounded (\(result.searchQueries.joined(separator: ", ")))"
            connectionTestMessage = "Connected [\(result.modelUsed)\(searchSuffix)]: \(result.text)"
        } catch {
            connectionTestMessage = "Connection check failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Cross-Device Sync, Disk Snapshot & Clean Slate Helpers

    public var diskSnapshotStateFileURL: URL? {
        guard let dir = snapshotDirectoryURL else { return nil }
        return DiskSnapshotVault.stateFileURL(in: dir)
    }

    public func notifyLocalMutation() {
        guard !isApplyingRemoteSync else { return }
        lastContentMutationAt = max(Date(), lastContentMutationAt.addingTimeInterval(0.001))
        if syncMode != .inMemoryTesting {
            UserDefaults.standard.set(
                DailyReadingSyncCoder.isoString(from: lastContentMutationAt),
                forKey: lastMutationDefaultsKey
            )
        }
        saveDiskSnapshot(overwriteBackupToo: false)
        onLocalDataMutated?()
    }

    public func buildSyncEnvelope() -> DailyReadingSyncEnvelope {
        let stringKeyedHistory = Dictionary(
            uniqueKeysWithValues: seminarHistoryByDay.map { (String($0.key), $0.value) }
        )
        #if os(macOS)
        let deviceName = Host.current().localizedName ?? "Mac"
        #else
        let deviceName = "iOS Device"
        #endif
        var result = DailyReadingSyncEnvelope(
            schemaVersion: 2,
            updatedAtISO: DailyReadingSyncCoder.isoString(from: lastContentMutationAt),
            deviceLabel: deviceName,
            readings: readings,
            craftNotes: craftNotes,
            weeklyQuizzes: weeklyQuizzes,
            monthlyExams: monthlyExams,
            scholarMemory: scholarMemory,
            seminarHistoryByDay: stringKeyedHistory,
            preferences: preferences,
            lastResetAtISO: lastResetAtISO
        )
        result.edits = edits
        return result
    }

    public func buildSyncedAIConfig() -> SyncedAIConfig? {
        let key = aiConfiguration.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        return SyncedAIConfig(
            provider: aiConfiguration.provider.rawValue,
            endpointURL: aiConfiguration.endpointURL,
            modelName: aiConfiguration.modelName,
            apiKey: key,
            enableGoogleSearchGrounding: aiConfiguration.enableGoogleSearchGrounding,
            updatedAtISO: aiConfigUpdatedAtISO ?? DailyReadingSyncCoder.isoString(from: Date())
        )
    }

    @discardableResult
    public func applyRemoteAIConfigIfNewer(_ remote: SyncedAIConfig) -> Bool {
        let cleanKey = remote.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else { return false }
        let localKeyEmpty = aiConfiguration.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let localDate = DailyReadingSyncCoder.parseISO(aiConfigUpdatedAtISO) ?? .distantPast
        let remoteDate = DailyReadingSyncCoder.parseISO(remote.updatedAtISO) ?? .distantPast
        guard localKeyEmpty || remoteDate > localDate else { return false }

        let detected = AIKeyAutoDetector.detect(from: cleanKey)
        guard let provider = AIProviderKind.fromSyncString(remote.provider) ?? detected?.provider else { return false }
        var normalizedEndpoint = remote.endpointURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if provider == .googleGemini {
            if normalizedEndpoint.isEmpty || normalizedEndpoint == "https://generativelanguage.googleapis.com" {
                normalizedEndpoint = AICompanionConfiguration.defaultGeminiBaseURL
            }
        } else if normalizedEndpoint.isEmpty {
            normalizedEndpoint = detected?.endpointURL ?? "https://api.groq.com/openai/v1/chat/completions"
        }
        isApplyingRemoteSync = true
        defer { isApplyingRemoteSync = false }
        aiConfiguration = AICompanionConfiguration(
            provider: provider,
            endpointURL: normalizedEndpoint,
            modelName: remote.modelName,
            apiKey: cleanKey,
            enableGoogleSearchGrounding: remote.enableGoogleSearchGrounding,
            remoteFeedURL: aiConfiguration.remoteFeedURL
        )
        aiConfigUpdatedAtISO = remote.updatedAtISO
        if syncMode != .inMemoryTesting {
            UserDefaults.standard.set(remote.updatedAtISO, forKey: aiConfigUpdatedAtDefaultsKey)
        }
        return true
    }

    @discardableResult
    public func applyMergedSyncEnvelope(_ envelope: DailyReadingSyncEnvelope) -> Bool {
        guard !envelope.readings.isEmpty else { return false }
        isApplyingRemoteSync = true

        let context = modelContainer.mainContext
        for dto in envelope.readings {
            persistReadingDTO(dto, commitSave: false)
        }

        for noteDTO in envelope.craftNotes {
            let targetNum = noteDTO.noteNumber
            let descriptor = FetchDescriptor<CraftNote>(predicate: #Predicate { $0.noteNumber == targetNum })
            if let existing = (try? context.fetch(descriptor))?.first {
                existing.readCompleted = noteDTO.readCompleted
                existing.updatedAt = Date()
            } else {
                context.insert(CraftNote(from: noteDTO))
            }
        }

        for quizDTO in envelope.weeklyQuizzes {
            let targetWeek = quizDTO.weekNumber
            let descriptor = FetchDescriptor<WeeklyCraftQuiz>(predicate: #Predicate { $0.weekNumber == targetWeek })
            if let existing = (try? context.fetch(descriptor))?.first {
                existing.apply(from: quizDTO)
            } else {
                context.insert(WeeklyCraftQuiz(from: quizDTO))
            }
        }

        for examDTO in envelope.monthlyExams {
            let targetExam = examDTO.examNumber
            let descriptor = FetchDescriptor<MonthlyExam>(predicate: #Predicate { $0.examNumber == targetExam })
            if let existing = (try? context.fetch(descriptor))?.first {
                existing.apply(from: examDTO)
            } else {
                context.insert(MonthlyExam(from: examDTO))
            }
        }

        do { try context.save() } catch {
            context.rollback()
            isApplyingRemoteSync = false
            return false
        }
        edits = envelope.edits
        reloadFromSwiftData()

        self.scholarMemory = envelope.scholarMemory
        var restoredHistory: [Int: [SeminarDialogueTurn]] = [:]
        for (k, v) in envelope.seminarHistoryByDay {
            if let day = Int(k) {
                restoredHistory[day] = v
            }
        }
        self.seminarHistoryByDay = restoredHistory
        self.preferences = envelope.preferences

        if let incomingUpdated = DailyReadingSyncCoder.parseISO(envelope.updatedAtISO),
           incomingUpdated > lastContentMutationAt {
            lastContentMutationAt = incomingUpdated
            if syncMode != .inMemoryTesting {
                UserDefaults.standard.set(envelope.updatedAtISO, forKey: lastMutationDefaultsKey)
            }
        }
        if let incomingResetISO = envelope.lastResetAtISO,
           let incomingResetDate = DailyReadingSyncCoder.parseISO(incomingResetISO) {
            let currentResetDate = DailyReadingSyncCoder.parseISO(lastResetAtISO) ?? .distantPast
            if incomingResetDate >= currentResetDate {
                lastResetAtISO = incomingResetISO
                if syncMode != .inMemoryTesting {
                    UserDefaults.standard.set(incomingResetISO, forKey: lastResetDefaultsKey)
                }
            }
        }

        isApplyingRemoteSync = false
        let resetApplied = DailyReadingSyncCoder.parseISO(envelope.lastResetAtISO) ?? .distantPast
        saveDiskSnapshot(overwriteBackupToo: resetApplied >= lastContentMutationAt && resetApplied > .distantPast)
        return true
    }

    @discardableResult
    public func importBackupEnvelope(_ imported: DailyReadingSyncEnvelope) -> String {
        let local = buildSyncEnvelope()
        do { try DailyReadingSyncCoder.validate(imported, against: local) } catch { return error.localizedDescription }
        let merged = DailyReadingSyncMerger.merge(
            local: local,
            remote: imported,
            deviceLabel: local.deviceLabel
        )
        guard applyMergedSyncEnvelope(merged) else { return "Backup could not be saved." }
        // Ensure imported changes bump local mutation & push cleanly to Cloud Gist
        lastContentMutationAt = max(Date(), DailyReadingSyncCoder.parseISO(merged.updatedAtISO) ?? Date())
        if syncMode != .inMemoryTesting {
            UserDefaults.standard.set(
                DailyReadingSyncCoder.isoString(from: lastContentMutationAt),
                forKey: lastMutationDefaultsKey
            )
        }
        saveDiskSnapshot(overwriteBackupToo: false)
        onLocalDataMutated?()

        let completedCount = readings.filter(\.completed).count
        let chatTurns = seminarHistoryByDay.values.reduce(0) { $0 + $1.count }
        return "Merged backup from \(imported.deviceLabel): \(completedCount)/\(readings.count) days completed, \(chatTurns) AI chat turns."
    }

    public func resetProgressToFreshDayOne() {
        isApplyingRemoteSync = true
        let context = modelContainer.mainContext

        for dto in readings {
            var cleared = dto
            cleared.completed = false
            cleared.completedAtISO = nil
            cleared.userAnswers = nil
            cleared.score = nil
            cleared.personalReflection = nil
            cleared.vocabulary = dto.vocabulary.map { v in
                var nv = v
                nv.mastered = false
                nv.reviewCount = 0
                nv.nextReviewDateBJT = nil
                return nv
            }
            persistReadingDTO(cleared, commitSave: false)
        }

        if let allNotes = try? context.fetch(FetchDescriptor<CraftNote>()) {
            for note in allNotes {
                note.readCompleted = false
                note.updatedAt = Date()
            }
        }
        if let allWeekly = try? context.fetch(FetchDescriptor<WeeklyCraftQuiz>()) {
            for q in allWeekly {
                var dto = q.toDTO()
                dto.status = .pending
                dto.userAnswers = nil
                dto.score = nil
                dto.notes = nil
                q.apply(from: dto)
            }
        }
        if let allMonthly = try? context.fetch(FetchDescriptor<MonthlyExam>()) {
            for e in allMonthly {
                var dto = e.toDTO()
                dto.status = .pending
                dto.userAnswers = nil
                dto.score = nil
                dto.notes = nil
                e.apply(from: dto)
            }
        }

        guard commitLocal(context) else { isApplyingRemoteSync = false; return }
        edits = [:]
        reloadFromSwiftData()

        seminarHistoryByDay = [:]
        reflectionCritiqueByDay = [:]
        if !preferences.manuallyUnlockedDays.isEmpty {
            preferences.manuallyUnlockedDays = []
        }
        if preferences.scheduleOffsetDays != 0 {
            preferences.scheduleOffsetDays = 0
        }
        if preferences.anchoredDayNumber != nil {
            preferences.anchoredDayNumber = nil
        }
        if !preferences.catchUpHistory.isEmpty {
            preferences.catchUpHistory = []
        }

        isApplyingRemoteSync = false

        // Guarantee reset timestamp beats any pre-reset clock skew so completed items stay cleared
        let resetDate = max(Date(), lastContentMutationAt.addingTimeInterval(1))
        let resetISO = DailyReadingSyncCoder.isoString(from: resetDate)
        lastResetAtISO = resetISO
        lastContentMutationAt = resetDate
        if syncMode != .inMemoryTesting {
            UserDefaults.standard.set(resetISO, forKey: lastResetDefaultsKey)
            UserDefaults.standard.set(resetISO, forKey: lastMutationDefaultsKey)
        }

        saveDiskSnapshot(overwriteBackupToo: true)
        onLocalDataMutated?()
    }

    // MARK: - Private Helpers

    private func commitLocal(_ context: ModelContext) -> Bool {
        do { try context.save(); return true }
        catch {
            context.rollback()
            expansionStatusMessage = "Could not save: " + error.localizedDescription
            return false
        }
    }

    @discardableResult
    private func persistReadingDTO(_ dto: ReadingEntryDTO, commitSave: Bool = true, editKey: String? = nil) -> Bool {
        let context = modelContainer.mainContext
        let targetDay = dto.dayNumber
        let descriptor = FetchDescriptor<ReadingEntry>(predicate: #Predicate { $0.dayNumber == targetDay })
        let parentModel: ReadingEntry
        if let existing = (try? context.fetch(descriptor))?.first {
            existing.apply(from: dto)
            parentModel = existing
        } else {
            let inserted = ReadingEntry(from: dto)
            context.insert(inserted)
            parentModel = inserted
        }

        // Keep VocabWord SwiftData relationship rows synchronized with DTO vocabulary mastery
        let wordDescriptor = FetchDescriptor<VocabWord>(predicate: #Predicate { $0.dayNumber == targetDay })
        let existingWords = (try? context.fetch(wordDescriptor)) ?? []
        var existingByWord: [String: VocabWord] = [:]
        for w in existingWords {
            existingByWord[w.word.lowercased()] = w
        }
        for (idx, vocabDTO) in dto.vocabulary.enumerated() {
            let key = vocabDTO.word.lowercased()
            if let existingWord = existingByWord[key] {
                existingWord.sortIndex = idx
                existingWord.partOfSpeech = vocabDTO.partOfSpeech
                existingWord.definition = vocabDTO.definition
                existingWord.mastered = vocabDTO.mastered ?? false
                existingWord.reviewCount = vocabDTO.reviewCount ?? 0
                existingWord.nextReviewDateBJT = vocabDTO.nextReviewDateBJT
                if existingWord.readingEntry == nil {
                    existingWord.readingEntry = parentModel
                }
            } else {
                var normalized = vocabDTO
                if normalized.dayNumber == nil {
                    normalized.dayNumber = targetDay
                }
                let created = VocabWord(from: normalized, dayNumber: targetDay, sortIndex: idx, parent: parentModel)
                context.insert(created)
            }
        }

        if commitSave {
            guard commitLocal(context) else { return false }
            if let editKey { mark(editKey) }
            reloadFromSwiftData()
            notifyLocalMutation()
        }
        return true
    }

    private func recoverFromDiskSnapshotIfNeeded() {
        guard let dir = snapshotDirectoryURL,
              let loaded = DiskSnapshotVault.loadLatestValidSnapshot(from: dir) else {
            return
        }
        let current = buildSyncEnvelope()
        guard DiskSnapshotVault.snapshotBringsUnmergedChanges(current: current, snapshot: loaded.envelope) else {
            return
        }
        let merged = DailyReadingSyncMerger.merge(
            local: current,
            remote: loaded.envelope,
            deviceLabel: current.deviceLabel
        )
        applyMergedSyncEnvelope(merged)
        lastDiskSnapshotStatus = "Recovered data from local vault (\(loaded.sourceFilename))"
    }

    private func ensureInitialDiskSnapshotExists() {
        guard let dir = snapshotDirectoryURL else { return }
        let primaryURL = DiskSnapshotVault.stateFileURL(in: dir)
        if !FileManager.default.fileExists(atPath: primaryURL.path) {
            saveDiskSnapshot(overwriteBackupToo: false)
        }
    }

    private func saveDiskSnapshot(overwriteBackupToo: Bool) {
        guard let dir = snapshotDirectoryURL else { return }
        let envelope = buildSyncEnvelope()
        do {
            try DiskSnapshotVault.saveSnapshot(envelope, to: dir, overwriteBackupToo: overwriteBackupToo)
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm:ss"
            lastDiskSnapshotStatus = "Auto-saved state.json + state.bak.json at \(formatter.string(from: Date()))"
        } catch {
            // Keep UI smooth even if temporary filesystem permissions restrict Application Support
        }
    }

    private func computeDerivedBaselineMutationDate() -> Date {
        let nonSeedCompleted = readings.contains { $0.dayNumber > 2 && $0.completed }
        let hasExtraHistory = !seminarHistoryByDay.isEmpty || craftNotes.contains { $0.noteNumber > 2 && $0.readCompleted }
        if !nonSeedCompleted && !hasExtraHistory {
            return Self.seedBaselineDate
        }
        var latest = Self.seedBaselineDate
        for reading in readings {
            if let iso = reading.completedAtISO, let parsed = DailyReadingSyncCoder.parseISO(iso) {
                latest = max(latest, parsed)
            }
        }
        if scholarMemory.updatedAt > Self.seedBaselineDate {
            latest = max(latest, scholarMemory.updatedAt)
        }
        return latest
    }

    private func observeCloudKitRemoteChanges() {
        remoteChangeObserver = NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.reloadFromSwiftData()
                await NotificationManager.shared.syncSchedule(
                    readings: self.readings,
                    craftNotes: self.craftNotes,
                    weeklyQuizzes: self.weeklyQuizzes,
                    monthlyExams: self.monthlyExams,
                    preferences: self.preferences
                )
            }
        }
    }

    private func savePreferences() {
        if syncMode != .inMemoryTesting, let data = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(data, forKey: preferencesDefaultsKey)
        }
        notifyLocalMutation()
    }

    private func saveAIConfiguration() {
        guard syncMode != .inMemoryTesting else { return }
        var publicSettings = aiConfiguration
        publicSettings.apiKey = ""
        guard ReadingSecrets.save(aiConfiguration.apiKey, as: aiConfigDefaultsKey) else {
            expansionStatusMessage = "Keychain unavailable. API settings are temporary."
            return
        }
        if let data = try? JSONEncoder().encode(publicSettings) {
            UserDefaults.standard.set(data, forKey: aiConfigDefaultsKey)
        }
        if !isApplyingRemoteSync {
            let nowISO = DailyReadingSyncCoder.isoString(from: Date())
            aiConfigUpdatedAtISO = nowISO
            UserDefaults.standard.set(nowISO, forKey: aiConfigUpdatedAtDefaultsKey)
            onAIConfigMutated?()
        }
    }

    private func saveScholarMemory() {
        if syncMode != .inMemoryTesting, let data = try? JSONEncoder().encode(scholarMemory) {
            UserDefaults.standard.set(data, forKey: scholarMemoryDefaultsKey)
        }
        notifyLocalMutation()
    }

    private func saveSeminarHistory() {
        if syncMode != .inMemoryTesting {
            let stringKeyed = Dictionary(uniqueKeysWithValues: seminarHistoryByDay.map { (String($0.key), $0.value) })
            if let data = try? JSONEncoder().encode(stringKeyed) {
                UserDefaults.standard.set(data, forKey: seminarHistoryDefaultsKey)
            }
        }
        notifyLocalMutation()
    }

    private static func loadSavedPreferences(key: String) -> ReaderPreferences {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(ReaderPreferences.self, from: data) else {
            return ReaderPreferences()
        }
        return decoded
    }

    private static func loadSavedAIConfiguration(key: String) -> AICompanionConfiguration {
        guard let data = UserDefaults.standard.data(forKey: key),
              var decoded = try? JSONDecoder().decode(AICompanionConfiguration.self, from: data) else {
            return AICompanionConfiguration()
        }
        if !decoded.apiKey.isEmpty, ReadingSecrets.save(decoded.apiKey, as: key) {
            var sanitized = decoded
            sanitized.apiKey = ""
            if let data = try? JSONEncoder().encode(sanitized) { UserDefaults.standard.set(data, forKey: key) }
        } else if decoded.apiKey.isEmpty {
            decoded.apiKey = ReadingSecrets.read(key) ?? ""
        }
        return decoded
    }

    private static func loadSavedScholarMemory(key: String) -> ScholarMemoryProfile {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(ScholarMemoryProfile.self, from: data) else {
            return ScholarMemoryProfile(updatedAt: seedBaselineDate)
        }
        return decoded
    }

    private static func loadSavedSeminarHistory(key: String) -> [Int: [SeminarDialogueTurn]] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: [SeminarDialogueTurn]].self, from: data) else {
            return [:]
        }
        var result: [Int: [SeminarDialogueTurn]] = [:]
        for (k, v) in decoded {
            if let day = Int(k) {
                result[day] = v
            }
        }
        return result
    }
}
