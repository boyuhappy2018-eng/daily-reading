import Foundation
import Testing
@testable import DailyReadingCore

@Suite("Scholar Memory, Mistake Notebook, Adaptive Unit Choices & Smart Notifications")
struct AdaptiveMemoryAndNotificationsTests {
    @Test("ScholarMemoryProfile renders provider-agnostic memory context and survives Codable round-trip")
    func verifyScholarMemoryAndPromptIntegration() throws {
        let profile = ScholarMemoryProfile(
            readerBioAndGoals: "Exploring moral tragedy and classical rhetoric.",
            favoriteThemesAndAuthors: "Shakespeare, Stoicism, Tang poetry",
            critiqueTone: .oxbridgeSharp,
            preferredDifficulty: .universityDeep,
            pinnedMemories: ["Prefers sharp counter-arguments over soft praise", "Interested in comparative East-West ethics"],
            longFormPreferenceNotes: "Always highlight subtle irony and rhythm shifts."
        )
        let encoded = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(ScholarMemoryProfile.self, from: encoded)
        #expect(decoded == profile)

        let rendered = decoded.renderPromptContext()
        #expect(rendered.contains("Oxbridge Rigorous"))
        #expect(rendered.contains("Prefers sharp counter-arguments"))

        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")
        let choices = UnitGenerationChoices(
            selectedThemeOption: "Unit 5: Solitude, Conscience & Inner Freedom",
            difficulty: .universityDeep,
            focusPriority: .reinforceWeakSpots,
            customAuthorOrTopicNote: "Include Montaigne and Seneca",
            incorporatePastPerformanceAndChat: true
        )
        let prompt = AICurriculumService.buildNextUnitPrompt(
            existingReadings: curriculum.readings,
            existingCraftNotes: curriculum.craftNotes,
            choices: choices,
            scholarMemory: profile,
            adaptiveDigest: "- Missed Quiz Weak Spots: irony vs paradox"
        )
        #expect(prompt.contains("Unit 5: Solitude, Conscience & Inner Freedom"))
        #expect(prompt.contains("Include Montaigne and Seneca"))
        #expect(prompt.contains("irony vs paradox"))
        #expect(prompt.contains("Oxbridge Rigorous"))
    }

    @Test("LearningAdaptiveContextBuilder extracts Mistake Notebook items and Genre accuracy cleanly")
    func verifyMistakeNotebookExtraction() throws {
        var curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-03")
        // Simulate Day 3 completed with 1 missed MCQ (Q1 wrong) and 1 skipped MCQ (Q2 SKIP)
        if let idx = curriculum.readings.firstIndex(where: { $0.dayNumber == 3 }) {
            let q1 = curriculum.readings[idx].quiz[0]
            let q2 = curriculum.readings[idx].quiz[1]
            let q3 = curriculum.readings[idx].quiz[2]
            let wrongKey = q1.correctKey == "A" ? "B" : "A"
            curriculum.readings[idx].completed = true
            curriculum.readings[idx].score = 1
            curriculum.readings[idx].userAnswers = [
                q1.id: wrongKey,
                q2.id: "SKIP",
                q3.id: q3.correctKey
            ]
        }

        let mistakes = LearningAdaptiveContextBuilder.extractMistakeBook(
            readings: curriculum.readings,
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams
        )
        #expect(mistakes.count == 2)
        #expect(mistakes.contains { !$0.wasSkipped })
        #expect(mistakes.contains { $0.wasSkipped })

        let genreStats = LearningAdaptiveContextBuilder.computeGenreAccuracy(readings: curriculum.readings)
        #expect(!genreStats.isEmpty)
    }

    @Test("Smart contextual notifications fire upcoming Weekly Quiz and Monthly Exam countdown reminders")
    func verifyExamCountdownAndMistakeClinicNotifications() throws {
        var curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-06")
        let prefs = ReaderPreferences(
            enableExamCountdownAlerts: true,
            enableMistakeReviewAlerts: true,
            enableAfternoonSparkAlert: true
        )

        // Day 6 -> 1 day before Week 1 Craft Quiz (Day 7)
        let day6Date = try #require(BJTScheduler.parseDateBJT("2026-12-06", hour: 10, minute: 0))
        let day6Extras = BJTScheduler.buildSmartContextualNotifications(
            now: day6Date,
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            preferences: prefs
        )
        #expect(day6Extras.contains { $0.slot == .examCountdown && $0.title.contains("Week 1 Craft Quiz Tomorrow") })
        #expect(day6Extras.contains { $0.slot == .afternoonReadingSpark })

        // Day 27 -> 1 day before Monthly Milestone Exam #1 (Day 28)
        let day27Date = try #require(BJTScheduler.parseDateBJT("2026-12-27", hour: 10, minute: 0))
        let day27Extras = BJTScheduler.buildSmartContextualNotifications(
            now: day27Date,
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            preferences: prefs
        )
        #expect(day27Extras.contains { $0.slot == .examCountdown && $0.title.contains("Monthly Milestone Exam #1") })

        // Legacy ReaderPreferences JSON decodes cleanly with new defaults
        let legacyPrefsJSON = """
        {
          "theme": "Sepia",
          "fontFamily": "Palatino",
          "fontSizePoints": 20,
          "lineSpacingPoints": 8,
          "showLineNumbersForVerse": false,
          "timezoneIdentifier": "Asia/Shanghai",
          "morningDropHour": 6,
          "morningDropMinute": 30,
          "nightlyCheckInHour": 22,
          "nightlyCheckInMinute": 0,
          "eveningCraftHour": 22,
          "eveningCraftMinute": 30,
          "notificationsEnabled": true
        }
        """
        let decodedPrefs = try JSONDecoder().decode(ReaderPreferences.self, from: Data(legacyPrefsJSON.utf8))
        #expect(decodedPrefs.theme == .sepia)
        #expect(decodedPrefs.globalFontScale == 1.0)
        #expect(decodedPrefs.minimalistMode == false)
        #expect(decodedPrefs.readingColumnWidth == .standard)
        #expect(decodedPrefs.enableExamCountdownAlerts == true)
    }

    @Test("ReadingCadenceGate locks tomorrow and all subsequent days until earlier check-ins are completed")
    func verifyCompletionGatedCadence() throws {
        var curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-06")
        // Seed Days 1-2 are completed; Day 3 (2026-12-03) is NOT completed.
        // Even when effectiveDateBJT is 2026-12-06, Days 4, 5, 6 must remain LOCKED until Day 3 is completed.
        let visibleBeforeDay3 = ReadingCadenceGate.visibleReadings(
            allReadings: curriculum.readings,
            effectiveDateBJT: "2026-12-06",
            spoilerProtectionActive: true
        )
        #expect(visibleBeforeDay3.scheduled.map(\.dayNumber) == [1, 2, 3])
        #expect(visibleBeforeDay3.contains { $0.dayNumber == 1001 && $0.isSpecialEdition })
        let noticeBeforeDay3 = ReadingCadenceGate.lockNotice(
            allReadings: curriculum.readings,
            effectiveDateBJT: "2026-12-06",
            morningHour: 6,
            morningMinute: 30
        )
        #expect(noticeBeforeDay3.contains("Complete Day 3"))

        // Manual override unlocks Day 4 immediately even while Day 3 is incomplete
        let visibleWithManualDay4 = ReadingCadenceGate.visibleReadings(
            allReadings: curriculum.readings,
            effectiveDateBJT: "2026-12-06",
            spoilerProtectionActive: true,
            requireCompletionBeforeAdvancing: true,
            manuallyUnlockedDays: [4]
        )
        #expect(visibleWithManualDay4.scheduled.map(\.dayNumber) == [1, 2, 3, 4])

        // Turning off requireCompletionBeforeAdvancing unlocks all days up to effectiveDateBJT
        let visibleDateOnly = ReadingCadenceGate.visibleReadings(
            allReadings: curriculum.readings,
            effectiveDateBJT: "2026-12-06",
            spoilerProtectionActive: true,
            requireCompletionBeforeAdvancing: false
        )
        #expect(visibleDateOnly.scheduled.map(\.dayNumber) == [1, 2, 3, 4, 5, 6])

        // Complete Days 3, 4, 5, 6 -> Day 7 (2026-12-07) still stays locked on 2026-12-06 until tomorrow!
        for day in 3...6 {
            if let idx = curriculum.readings.firstIndex(where: { $0.dayNumber == day }) {
                curriculum.readings[idx].completed = true
            }
        }
        let visibleAfterDay6 = ReadingCadenceGate.visibleReadings(
            allReadings: curriculum.readings,
            effectiveDateBJT: "2026-12-06",
            spoilerProtectionActive: true
        )
        #expect(visibleAfterDay6.scheduled.map(\.dayNumber) == [1, 2, 3, 4, 5, 6])
        let noticeAfterDay6 = ReadingCadenceGate.lockNotice(
            allReadings: curriculum.readings,
            effectiveDateBJT: "2026-12-06",
            morningHour: 6,
            morningMinute: 30
        )
        #expect(noticeAfterDay6.contains("tomorrow 06:30"))
    }

    @Test("scheduleOffsetDays defaults to 0, re-anchors Day 7 without mutating dateBJT, and syncs via anchor edit clock")
    func verifyScheduleOffsetAnchorAndSync() throws {
        let legacyJSON = #"{"theme":"Paper","notificationsEnabled":true}"#
        let decodedLegacy = try JSONDecoder().decode(ReaderPreferences.self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.scheduleOffsetDays == 0)

        let prefs = ReaderPreferences(scheduleOffsetDays: 22)
        let roundTrip = try JSONDecoder().decode(ReaderPreferences.self, from: JSONEncoder().encode(prefs))
        #expect(roundTrip.scheduleOffsetDays == 22)

        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")
        let day7 = try #require(curriculum.readings.first { $0.dayNumber == 7 })
        let realToday = "2026-12-29"
        let offset = try #require(BJTScheduler.daysBetween(startBJT: day7.dateBJT, endBJT: realToday))
        let shiftedDate = BJTScheduler.scheduleDateBJT(from: realToday, offsetDays: offset)
        #expect(shiftedDate == day7.dateBJT)
        #expect(BJTScheduler.displayDateBJT(for: day7.dateBJT, offsetDays: offset) == realToday)

        let manualPreDay7 = [3, 4, 5, 6]
        let visible = ReadingCadenceGate.visibleReadings(
            allReadings: curriculum.readings,
            effectiveDateBJT: shiftedDate,
            spoilerProtectionActive: true,
            requireCompletionBeforeAdvancing: true,
            manuallyUnlockedDays: manualPreDay7,
            anchoredDayNumber: 7
        )
        #expect(visible.scheduled.map(\.dayNumber) == [1, 2, 3, 4, 5, 6, 7])
        #expect(!visible.contains { $0.dayNumber == 8 })
        let active = ReadingCadenceGate.activeReadingForSchedule(
            readings: curriculum.readings,
            effectiveDateBJT: shiftedDate,
            manuallyUnlockedDays: manualPreDay7,
            anchoredDayNumber: 7
        )
        #expect(active?.dayNumber == 7)

        let nowDec29 = try #require(BJTScheduler.parseDateBJT(realToday, hour: 10, minute: 0))
        let anchoredPrefs = ReaderPreferences(
            enableAfternoonSparkAlert: true,
            manuallyUnlockedDays: manualPreDay7,
            scheduleOffsetDays: offset
        )
        let schedule = BJTScheduler.buildDailySchedule(
            now: nowDec29,
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            preferences: anchoredPrefs
        )
        #expect(schedule[0].title.contains("Day 7"))
        let smart = BJTScheduler.buildSmartContextualNotifications(
            now: nowDec29,
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams,
            preferences: anchoredPrefs
        )
        #expect(smart.contains { $0.slot == .afternoonReadingSpark && $0.body.contains("Day 7") })

        // Sync merge with explicit "anchor" clock replaces stale unlocked Day 8 rather than unioning it back in
        var localEnv = DailyReadingSyncEnvelope(
            updatedAtISO: "2026-12-29T08:00:00Z",
            deviceLabel: "Mac",
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams,
            scholarMemory: ScholarMemoryProfile(),
            seminarHistoryByDay: [:],
            preferences: anchoredPrefs
        )
        localEnv.edits["anchor"] = 500
        var remoteEnv = localEnv
        remoteEnv.deviceLabel = "iPhone"
        remoteEnv.updatedAtISO = "2026-12-29T08:05:00Z"
        remoteEnv.preferences = ReaderPreferences(manuallyUnlockedDays: [3, 4, 5, 6, 7, 8], scheduleOffsetDays: 0)
        remoteEnv.edits["anchor"] = 100

        let merged = DailyReadingSyncMerger.merge(local: localEnv, remote: remoteEnv, deviceLabel: "Mac")
        #expect(merged.preferences.scheduleOffsetDays == offset)
        #expect(merged.preferences.manuallyUnlockedDays == manualPreDay7)
        #expect(!merged.preferences.manuallyUnlockedDays.contains(8))

        // Real-calendar streak must NEVER be inflated by scheduleOffsetDays, while schedule debt drops to 0
        #expect(StreakAndStatsEngine.computeScheduleDebtDays(
            readings: curriculum.readings,
            scheduleEffectiveDateBJT: realToday,
            manuallyUnlockedDays: []
        ) > 0)
        #expect(StreakAndStatsEngine.computeScheduleDebtDays(
            readings: curriculum.readings,
            scheduleEffectiveDateBJT: shiftedDate,
            manuallyUnlockedDays: manualPreDay7
        ) == 0)

        var realStreakReadings = curriculum.readings
        // Days 1-2 were completed on 2026-12-01 and 2026-12-02; suppose user also completed Day 6 on 2026-12-28 and Day 7 on 2026-12-29
        if let i6 = realStreakReadings.firstIndex(where: { $0.dayNumber == 6 }) {
            realStreakReadings[i6].completed = true
            realStreakReadings[i6].completedAtISO = "2026-12-28T20:00:00+08:00"
        }
        if let i7 = realStreakReadings.firstIndex(where: { $0.dayNumber == 7 }) {
            realStreakReadings[i7].completed = true
            realStreakReadings[i7].completedAtISO = "2026-12-29T10:00:00+08:00"
        }
        let realStats = StreakAndStatsEngine.computeSummaryStats(
            readings: realStreakReadings,
            craftNotes: curriculum.craftNotes,
            asOfDateBJT: shiftedDate,
            streakAsOfDateBJT: realToday,
            useActualCompletionDatesForStreak: true
        )
        #expect(realStats.currentStreakDays == 2)
        #expect(realStats.longestStreakDays == 2)

        // Catch-up history unions across devices without losing records
        var hLocal = localEnv
        var hRemote = remoteEnv
        hLocal.preferences.catchUpHistory = [
            CatchUpAnchorEvent(id: "ev1", usedOnDateBJT: "2026-12-20", anchoredDayNumber: 5, clearedDebtDays: 15, createdAtISO: "2026-12-20T09:00:00Z")
        ]
        hRemote.preferences.catchUpHistory = [
            CatchUpAnchorEvent(id: "ev2", usedOnDateBJT: "2026-12-29", anchoredDayNumber: 7, clearedDebtDays: 22, createdAtISO: "2026-12-29T09:00:00Z")
        ]
        let mergedHist = DailyReadingSyncMerger.merge(local: hLocal, remote: hRemote, deviceLabel: "Mac")
        #expect(mergedHist.preferences.catchUpHistory.map(\.id) == ["ev1", "ev2"])
        #expect(AICompanionConfiguration.recommendedGeminiModels.contains("gemini-helium"))

        // Regression 1: Manual early unlock of Day 8 (with anchoredDayNumber nil or 7) MUST NOT auto-unlock Day 9 or show Unlock Day 10
        var days1to7Done = curriculum.readings
        for d in 1...7 {
            if let idx = days1to7Done.firstIndex(where: { $0.dayNumber == d }) {
                days1to7Done[idx].completed = true
                days1to7Done[idx].completedAtISO = "2026-12-30T10:00:00+08:00"
            }
        }
        for anchorOpt in [nil, 7] as [Int?] {
            let vis = ReadingCadenceGate.visibleReadings(
                allReadings: days1to7Done,
                effectiveDateBJT: "2026-12-30",
                spoilerProtectionActive: true,
                requireCompletionBeforeAdvancing: true,
                manuallyUnlockedDays: [8],
                anchoredDayNumber: anchorOpt
            )
            #expect(vis.scheduled.map(\.dayNumber) == [1, 2, 3, 4, 5, 6, 7, 8])
            #expect(ReadingCadenceGate.nextManuallyUnlockableDay(
                allReadings: days1to7Done,
                effectiveDateBJT: "2026-12-30",
                spoilerProtectionActive: true,
                requireCompletionBeforeAdvancing: true,
                manuallyUnlockedDays: [8],
                anchoredDayNumber: anchorOpt
            ) == 9)
        }

        // Regression 2: Anchoring after completing Day 7 locks Day 8 & Day 9 until tomorrow
        let anchoredAfter7 = ReadingCadenceGate.visibleReadings(
            allReadings: days1to7Done,
            effectiveDateBJT: day7.dateBJT,
            spoilerProtectionActive: true,
            requireCompletionBeforeAdvancing: true,
            manuallyUnlockedDays: [],
            anchoredDayNumber: 7
        )
        #expect(anchoredAfter7.scheduled.map(\.dayNumber) == [1, 2, 3, 4, 5, 6, 7])
        #expect(ReadingCadenceGate.nextManuallyUnlockableDay(
            allReadings: days1to7Done,
            effectiveDateBJT: day7.dateBJT,
            spoilerProtectionActive: true,
            requireCompletionBeforeAdvancing: true,
            manuallyUnlockedDays: [],
            anchoredDayNumber: 7
        ) == 8)

        // Regression 3: Skipping unfinished Days 3-6 via reanchorScheduleToDay(7) keeps Day 7 unlocked today AND tomorrow while Day 8 waits
        let day7NextDate = try #require(BJTScheduler.addingDays(1, toDateBJT: day7.dateBJT))
        let skippedNextDay = ReadingCadenceGate.visibleReadings(
            allReadings: curriculum.readings,
            effectiveDateBJT: day7NextDate,
            spoilerProtectionActive: true,
            requireCompletionBeforeAdvancing: true,
            manuallyUnlockedDays: [3, 4, 5, 6],
            anchoredDayNumber: 7
        )
        #expect(skippedNextDay.scheduled.map(\.dayNumber) == [1, 2, 3, 4, 5, 6, 7])
        #expect(!skippedNextDay.contains { $0.dayNumber == 8 })
    }
}
