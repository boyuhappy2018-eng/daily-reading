import Foundation

public enum DailyNotificationSlot: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case morningReadingDrop = "daily_reading_morning_0630"
    case nightlyOwlCheckIn = "daily_reading_owl_2200"
    case eveningCraftModule = "daily_reading_craft_2230"
    case examCountdown = "daily_reading_exam_countdown_1830"
    case mistakeReviewNudge = "daily_reading_mistake_clinic_1930"
    case afternoonReadingSpark = "daily_reading_afternoon_spark_1600"

    public var id: String { rawValue }
}

public struct ScheduledNotificationSpec: Hashable, Sendable, Identifiable {
    public var id: String { identifier }
    public let identifier: String
    public let slot: DailyNotificationSlot
    public let title: String
    public let subtitle: String
    public let body: String
    public let hour: Int
    public let minute: Int
    public let timezoneIdentifier: String
    public let nextFireDate: Date
    public let isSuppressedDueToCrossDeviceCompletion: Bool
}

public enum BJTScheduler {
    public static let defaultTimezoneIdentifier = "Asia/Shanghai"

    public static func resolvedTimeZone(_ identifier: String = defaultTimezoneIdentifier) -> TimeZone {
        TimeZone(identifier: identifier)
            ?? TimeZone(secondsFromGMT: 8 * 3600)
            ?? .current
    }

    public static func bjtCalendar(timezoneIdentifier: String = defaultTimezoneIdentifier) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "en_US_POSIX")
        cal.timeZone = resolvedTimeZone(timezoneIdentifier)
        return cal
    }

    public static func dateStringBJT(
        from date: Date = Date(),
        timezoneIdentifier: String = defaultTimezoneIdentifier
    ) -> String {
        let cal = bjtCalendar(timezoneIdentifier: timezoneIdentifier)
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 12
        let d = comps.day ?? 2
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public static func parseDateBJT(
        _ dateString: String,
        hour: Int = 0,
        minute: Int = 0,
        timezoneIdentifier: String = defaultTimezoneIdentifier
    ) -> Date? {
        let parts = dateString.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let cal = bjtCalendar(timezoneIdentifier: timezoneIdentifier)
        var comps = DateComponents()
        comps.timeZone = cal.timeZone
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return cal.date(from: comps)
    }

    public static func addingDays(
        _ days: Int,
        toDateBJT dateString: String,
        timezoneIdentifier: String = defaultTimezoneIdentifier
    ) -> String? {
        guard let base = parseDateBJT(dateString, hour: 12, minute: 0, timezoneIdentifier: timezoneIdentifier) else {
            return nil
        }
        let cal = bjtCalendar(timezoneIdentifier: timezoneIdentifier)
        guard let shifted = cal.date(byAdding: .day, value: days, to: base) else { return nil }
        return dateStringBJT(from: shifted, timezoneIdentifier: timezoneIdentifier)
    }

    public static func daysBetween(
        startBJT: String,
        endBJT: String,
        timezoneIdentifier: String = defaultTimezoneIdentifier
    ) -> Int? {
        guard let start = parseDateBJT(startBJT, hour: 12, minute: 0, timezoneIdentifier: timezoneIdentifier),
              let end = parseDateBJT(endBJT, hour: 12, minute: 0, timezoneIdentifier: timezoneIdentifier) else {
            return nil
        }
        let cal = bjtCalendar(timezoneIdentifier: timezoneIdentifier)
        return cal.dateComponents([.day], from: start, to: end).day
    }

    /// Shifts real calendar date backward by `offsetDays` so canonical curriculum `dateBJT` values stay immutable.
    public static func scheduleDateBJT(
        from realDateBJT: String,
        offsetDays: Int,
        timezoneIdentifier: String = defaultTimezoneIdentifier
    ) -> String {
        guard offsetDays != 0 else { return realDateBJT }
        return addingDays(-offsetDays, toDateBJT: realDateBJT, timezoneIdentifier: timezoneIdentifier) ?? realDateBJT
    }

    /// Maps a canonical reading `dateBJT` onto the user's re-anchored real calendar display date.
    public static func displayDateBJT(
        for canonicalDateBJT: String,
        offsetDays: Int,
        timezoneIdentifier: String = defaultTimezoneIdentifier
    ) -> String {
        guard offsetDays != 0 else { return canonicalDateBJT }
        return addingDays(offsetDays, toDateBJT: canonicalDateBJT, timezoneIdentifier: timezoneIdentifier) ?? canonicalDateBJT
    }

    public static func iso8601String(
        from date: Date,
        timezoneIdentifier: String = defaultTimezoneIdentifier
    ) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = resolvedTimeZone(timezoneIdentifier)
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    /// Computes the next occurrence strictly after `now` for `(hour, minute)` in the target timezone (default `Asia/Shanghai`).
    public static func nextTriggerDate(
        after now: Date = Date(),
        hour: Int,
        minute: Int,
        timezoneIdentifier: String = defaultTimezoneIdentifier
    ) -> Date {
        let cal = bjtCalendar(timezoneIdentifier: timezoneIdentifier)
        var todayComps = cal.dateComponents([.year, .month, .day], from: now)
        todayComps.timeZone = cal.timeZone
        todayComps.hour = hour
        todayComps.minute = minute
        todayComps.second = 0

        if let candidate = cal.date(from: todayComps), candidate > now {
            return candidate
        }
        let fallback = cal.date(from: todayComps) ?? now
        return cal.date(byAdding: .day, value: 1, to: fallback) ?? now.addingTimeInterval(86400)
    }

    /// Builds the daily notification schedule (`06:30`, `22:00`, `22:30` BJT) and reconciles cross-device completion state:
    /// When `todayReading.completed == true` (for instance synced via CloudKit from Mac to iPhone),
    /// any guilt-trip nudge is automatically suppressed and replaced with celebratory streak copy.
    public static func buildDailySchedule(
        now: Date = Date(),
        readings: [ReadingEntryDTO],
        craftNotes: [CraftNoteDTO],
        preferences: ReaderPreferences = ReaderPreferences(),
        suppressCelebratoryNightlyIfCompleted: Bool = false
    ) -> [ScheduledNotificationSpec] {
        let tz = preferences.timezoneIdentifier
        let realTodayBJT = dateStringBJT(from: now, timezoneIdentifier: tz)
        let todayBJT = scheduleDateBJT(
            from: realTodayBJT,
            offsetDays: preferences.scheduleOffsetDays,
            timezoneIdentifier: tz
        )
        let sorted = readings.scheduled.sorted { $0.dayNumber < $1.dayNumber }

        let activeReading = sorted.first(where: { $0.dateBJT == todayBJT })
            ?? sorted.first(where: { !$0.completed && !preferences.manuallyUnlockedDays.contains($0.dayNumber) })
            ?? sorted.first(where: { !$0.completed })
            ?? sorted.last

        let dayNumber = activeReading?.dayNumber ?? 1
        let cadence = CheckpointCadenceEngine.plan(forDay: dayNumber)
        let streaks = StreakAndStatsEngine.computeStreaks(readings: sorted, asOfDateBJT: todayBJT)

        // 1. 06:30 AM BJT — Morning Reading Drop
        let morningFire = nextTriggerDate(
            after: now,
            hour: preferences.morningDropHour,
            minute: preferences.morningDropMinute,
            timezoneIdentifier: tz
        )
        let openingLineSnippet: String = {
            let raw = activeReading?.textBlocks.first?.lines.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !raw.isEmpty else { return "" }
            let clipped = raw.count > 72 ? String(raw.prefix(69)) + "…" : raw
            return " “\(clipped)”"
        }()

        let morningTitle = "Day \(dayNumber) Reading Drop · \(activeReading?.author ?? "Canonical Voice")"
        let morningSubtitle = activeReading?.workTitle ?? "Daily Reading"
        let morningBody = "Spend \(activeReading?.estimatedMinutes ?? "6-8 min") with \(activeReading?.author ?? "today's text") (\(activeReading?.excerptLabel ?? "Full Passage")) to lock in your \(streaks.current + 1)-day streak.\(openingLineSnippet)"

        // 2. 22:00 PM BJT — Duolingo-Style Owl Check-In
        let owlEval = LiteraryOwlEngine.evaluate(
            forDateBJT: todayBJT,
            readings: sorted
        )
        let owlFire = nextTriggerDate(
            after: now,
            hour: preferences.nightlyCheckInHour,
            minute: preferences.nightlyCheckInMinute,
            timezoneIdentifier: tz
        )
        let suppressOwl = (owlEval.state == .celebrate && suppressCelebratoryNightlyIfCompleted)

        // 3. 22:30 PM BJT — Evening Craft Note / Weekly Quiz / Monthly Exam
        let eveningFire = nextTriggerDate(
            after: now,
            hour: preferences.eveningCraftHour,
            minute: preferences.eveningCraftMinute,
            timezoneIdentifier: tz
        )
        let (eveningTitle, eveningSubtitle, eveningBody): (String, String, String) = {
            switch cadence.eveningModule {
            case .dailyCraftNote:
                let note = craftNotes.first { $0.noteNumber == cadence.expectedCraftNoteNumber }
                return (
                    "Evening Literary Craft Note #\(cadence.expectedCraftNoteNumber ?? 1)",
                    note?.title ?? "Close-Reading Reference Card",
                    "2 minutes before lights-out: master \(note?.title ?? "tonight's literary device") and sharpen your close-reading lens."
                )
            case .weeklyCraftQuiz:
                return (
                    "Week \(cadence.expectedWeekQuizNumber ?? 1) Craft Knowledge Check",
                    "6 Approachable Questions · Unit \(cadence.unitNumber)",
                    "No new Craft Note tonight—take 3 calm minutes to confirm all 6 concepts from Days \(max(1, dayNumber - 6))–\(dayNumber - 1)."
                )
            case .monthlyMilestoneExam:
                return (
                    "Monthly Milestone Exam #\(cadence.expectedMonthlyExamNumber ?? 1)",
                    "12 Integrative Questions + Optional Seminar Prompt",
                    "Four units complete. Synthesize 28 canonical readings and 24 craft concepts in tonight's milestone check."
                )
            }
        }()

        return [
            ScheduledNotificationSpec(
                identifier: "\(DailyNotificationSlot.morningReadingDrop.rawValue)_\(todayBJT)",
                slot: .morningReadingDrop,
                title: morningTitle,
                subtitle: morningSubtitle,
                body: morningBody,
                hour: preferences.morningDropHour,
                minute: preferences.morningDropMinute,
                timezoneIdentifier: tz,
                nextFireDate: morningFire,
                isSuppressedDueToCrossDeviceCompletion: false
            ),
            ScheduledNotificationSpec(
                identifier: "\(DailyNotificationSlot.nightlyOwlCheckIn.rawValue)_\(todayBJT)",
                slot: .nightlyOwlCheckIn,
                title: owlEval.headline,
                subtitle: owlEval.badgeLabel,
                body: owlEval.message,
                hour: preferences.nightlyCheckInHour,
                minute: preferences.nightlyCheckInMinute,
                timezoneIdentifier: tz,
                nextFireDate: owlFire,
                isSuppressedDueToCrossDeviceCompletion: suppressOwl
            ),
            ScheduledNotificationSpec(
                identifier: "\(DailyNotificationSlot.eveningCraftModule.rawValue)_\(todayBJT)",
                slot: .eveningCraftModule,
                title: eveningTitle,
                subtitle: eveningSubtitle,
                body: eveningBody,
                hour: preferences.eveningCraftHour,
                minute: preferences.eveningCraftMinute,
                timezoneIdentifier: tz,
                nextFireDate: eveningFire,
                isSuppressedDueToCrossDeviceCompletion: false
            )
        ]
    }

    /// Generates intelligent, context-aware supplementary notifications:
    /// - Upcoming Weekly Craft Quiz (Day 6) & Monthly Milestone Exam (Day 26–27) countdown heads-ups
    /// - Mistake Notebook review clinic nudge when unreviewed missed questions exist
    /// - Optional 16:00 BJT literary teaser quote if today's reading is still unread
    public static func buildSmartContextualNotifications(
        now: Date = Date(),
        readings: [ReadingEntryDTO],
        craftNotes: [CraftNoteDTO],
        weeklyQuizzes: [WeeklyCraftQuizDTO] = [],
        monthlyExams: [MonthlyExamDTO] = [],
        preferences: ReaderPreferences = ReaderPreferences()
    ) -> [ScheduledNotificationSpec] {
        let tz = preferences.timezoneIdentifier
        let realTodayBJT = dateStringBJT(from: now, timezoneIdentifier: tz)
        let todayBJT = scheduleDateBJT(
            from: realTodayBJT,
            offsetDays: preferences.scheduleOffsetDays,
            timezoneIdentifier: tz
        )
        let sorted = readings.scheduled.sorted { $0.dayNumber < $1.dayNumber }
        let activeReading = sorted.first(where: { $0.dateBJT == todayBJT })
            ?? sorted.first(where: { !$0.completed && !preferences.manuallyUnlockedDays.contains($0.dayNumber) })
            ?? sorted.first(where: { !$0.completed })
            ?? sorted.last
        let dayNumber = activeReading?.dayNumber ?? 1
        var extras: [ScheduledNotificationSpec] = []

        // A. Upcoming Exam Countdown (1 day before Weekly Quiz or 1-2 days before Monthly Exam)
        if preferences.enableExamCountdownAlerts {
            let daysUntilMonthly = 28 - ((dayNumber - 1) % 28 + 1)
            let daysUntilWeekly = 7 - ((dayNumber - 1) % 7 + 1)

            if (1...2).contains(daysUntilMonthly) {
                let examNum = ((dayNumber - 1) / 28) + 1
                let fire = nextTriggerDate(after: now, hour: 18, minute: 30, timezoneIdentifier: tz)
                extras.append(ScheduledNotificationSpec(
                    identifier: "\(DailyNotificationSlot.examCountdown.rawValue)_\(todayBJT)",
                    slot: .examCountdown,
                    title: daysUntilMonthly == 1
                        ? "Tomorrow: Monthly Milestone Exam #\(examNum)"
                        : "48 Hours Until Monthly Milestone Exam #\(examNum)",
                    subtitle: "28 Voices · 4 Thematic Units Converge",
                    body: "Skim your Craft Deck and Mistake Notebook for 3 minutes tonight—tomorrow's milestone celebrates a full month of classical reading.",
                    hour: 18,
                    minute: 30,
                    timezoneIdentifier: tz,
                    nextFireDate: fire,
                    isSuppressedDueToCrossDeviceCompletion: false
                ))
            } else if daysUntilWeekly == 1 {
                let weekNum = ((dayNumber - 1) / 7) + 1
                let fire = nextTriggerDate(after: now, hour: 18, minute: 30, timezoneIdentifier: tz)
                extras.append(ScheduledNotificationSpec(
                    identifier: "\(DailyNotificationSlot.examCountdown.rawValue)_\(todayBJT)",
                    slot: .examCountdown,
                    title: "Heads-Up: Week \(weekNum) Craft Quiz Tomorrow",
                    subtitle: "6 Concepts from Unit \(weekNum) Ready for Curtain Call",
                    body: "A quick glance at Craft Notes #\(max(1, (weekNum - 1) * 6 + 1))–#\(weekNum * 6) tonight makes tomorrow's 6-question check effortless.",
                    hour: 18,
                    minute: 30,
                    timezoneIdentifier: tz,
                    nextFireDate: fire,
                    isSuppressedDueToCrossDeviceCompletion: false
                ))
            }
        }

        // B. Mistake Clinic Refresher (only when missed/skipped questions exist)
        if preferences.enableMistakeReviewAlerts {
            let mistakes = LearningAdaptiveContextBuilder.extractMistakeBook(
                readings: sorted,
                weeklyQuizzes: weeklyQuizzes,
                monthlyExams: monthlyExams
            )
            if let latestMistake = mistakes.first {
                let fire = nextTriggerDate(after: now, hour: 19, minute: 30, timezoneIdentifier: tz)
                extras.append(ScheduledNotificationSpec(
                    identifier: "\(DailyNotificationSlot.mistakeReviewNudge.rawValue)_\(todayBJT)",
                    slot: .mistakeReviewNudge,
                    title: "Mistake Clinic · \(mistakes.count) Question\(mistakes.count == 1 ? "" : "s") Worth Revisiting",
                    subtitle: latestMistake.sourceTitle,
                    body: "Turn a past stumble into permanent mastery—revisit \(latestMistake.sourceTitle) or ask your AI Tutor why option \(latestMistake.question.correctKey) wins.",
                    hour: 19,
                    minute: 30,
                    timezoneIdentifier: tz,
                    nextFireDate: fire,
                    isSuppressedDueToCrossDeviceCompletion: false
                ))
            }
        }

        // C. Optional Afternoon Reading Whisper (suppressed once today's reading is completed)
        if preferences.enableAfternoonSparkAlert, let entry = activeReading, !entry.completed {
            let line = entry.textBlocks.first?.lines.first ?? entry.openQuestion
            let clipped = line.count > 85 ? String(line.prefix(82)) + "…" : line
            let fire = nextTriggerDate(after: now, hour: 16, minute: 0, timezoneIdentifier: tz)
            extras.append(ScheduledNotificationSpec(
                identifier: "\(DailyNotificationSlot.afternoonReadingSpark.rawValue)_\(todayBJT)",
                slot: .afternoonReadingSpark,
                title: "Afternoon Interlude · \(entry.author)",
                subtitle: entry.workTitle,
                body: "“\(clipped)” — Take \(entry.estimatedMinutes) with Day \(entry.dayNumber) when you catch a breather.",
                hour: 16,
                minute: 0,
                timezoneIdentifier: tz,
                nextFireDate: fire,
                isSuppressedDueToCrossDeviceCompletion: false
            ))
        }

        return extras
    }
}

public enum ReadingCadenceGate {
    /// Completion-gated unlock rule (with optional manual override):
    /// - Completed readings, Special Editions, and manually unlocked days are always visible.
    /// - When `requireCompletionBeforeAdvancing == true` (default), tomorrow's reading waits until
    ///   all earlier standard readings are completed, UNLESS skipped via catch-up anchor (`< anchoredDayNumber`).
    public static func isReadingUnlocked(
        _ entry: ReadingEntryDTO,
        allReadings: [ReadingEntryDTO],
        effectiveDateBJT: String,
        spoilerProtectionActive: Bool,
        requireCompletionBeforeAdvancing: Bool = true,
        manuallyUnlockedDays: [Int] = [],
        anchoredDayNumber: Int? = nil
    ) -> Bool {
        if !spoilerProtectionActive { return true }
        if entry.completed { return true }
        if entry.unitTheme.hasPrefix("Special Edition") { return true }
        if manuallyUnlockedDays.contains(entry.dayNumber) { return true }

        if !requireCompletionBeforeAdvancing {
            return entry.dateBJT <= effectiveDateBJT
        }

        let standardReadings = allReadings
            .filter { !$0.unitTheme.hasPrefix("Special Edition") }
            .sorted { $0.dayNumber < $1.dayNumber }

        let skipLimit = anchoredDayNumber ?? 0
        guard let firstUnfinished = standardReadings.first(where: {
            !$0.completed && !($0.dayNumber < skipLimit && manuallyUnlockedDays.contains($0.dayNumber))
        }) ?? standardReadings.first(where: { !$0.completed }) else {
            return false
        }
        guard entry.dayNumber == firstUnfinished.dayNumber else {
            return false
        }

        if standardReadings.allSatisfy({ !$0.completed }) && entry.dayNumber == standardReadings.first?.dayNumber {
            return true
        }
        return entry.dateBJT <= effectiveDateBJT
    }

    public static func visibleReadings(
        allReadings: [ReadingEntryDTO],
        effectiveDateBJT: String,
        spoilerProtectionActive: Bool,
        requireCompletionBeforeAdvancing: Bool = true,
        manuallyUnlockedDays: [Int] = [],
        anchoredDayNumber: Int? = nil
    ) -> [ReadingEntryDTO] {
        guard spoilerProtectionActive else { return allReadings }
        let unlocked = allReadings.filter {
            isReadingUnlocked(
                $0,
                allReadings: allReadings,
                effectiveDateBJT: effectiveDateBJT,
                spoilerProtectionActive: true,
                requireCompletionBeforeAdvancing: requireCompletionBeforeAdvancing,
                manuallyUnlockedDays: manuallyUnlockedDays,
                anchoredDayNumber: anchoredDayNumber
            )
        }
        return unlocked.isEmpty ? Array(allReadings.prefix(1)) : unlocked
    }

    /// Returns the next locked standard reading day that the user can choose to unlock manually.
    public static func nextManuallyUnlockableDay(
        allReadings: [ReadingEntryDTO],
        effectiveDateBJT: String,
        spoilerProtectionActive: Bool,
        requireCompletionBeforeAdvancing: Bool = true,
        manuallyUnlockedDays: [Int] = [],
        anchoredDayNumber: Int? = nil
    ) -> Int? {
        guard spoilerProtectionActive else { return nil }
        let standard = allReadings
            .filter { !$0.unitTheme.hasPrefix("Special Edition") }
            .sorted { $0.dayNumber < $1.dayNumber }
        let nextLocked = standard.first { entry in
            !isReadingUnlocked(
                entry,
                allReadings: allReadings,
                effectiveDateBJT: effectiveDateBJT,
                spoilerProtectionActive: true,
                requireCompletionBeforeAdvancing: requireCompletionBeforeAdvancing,
                manuallyUnlockedDays: manuallyUnlockedDays,
                anchoredDayNumber: anchoredDayNumber
            )
        }
        return nextLocked?.dayNumber
    }

    public static func activeReadingForSchedule(
        readings: [ReadingEntryDTO],
        effectiveDateBJT: String,
        manuallyUnlockedDays: [Int] = [],
        anchoredDayNumber: Int? = nil
    ) -> ReadingEntryDTO? {
        let sorted = readings.scheduled.sorted { $0.dayNumber < $1.dayNumber }
        let skipLimit = anchoredDayNumber ?? 0
        if let firstUnfinishedDue = sorted.first(where: {
            !$0.completed && !($0.dayNumber < skipLimit && manuallyUnlockedDays.contains($0.dayNumber)) && $0.dateBJT <= effectiveDateBJT
        }) {
            return firstUnfinishedDue
        }
        return sorted.first(where: { $0.dateBJT == effectiveDateBJT })
            ?? sorted.first(where: { !$0.completed })
            ?? sorted.last
    }

    public static func lockNotice(
        allReadings: [ReadingEntryDTO],
        effectiveDateBJT: String,
        morningHour: Int,
        morningMinute: Int,
        requireCompletionBeforeAdvancing: Bool = true,
        manuallyUnlockedDays: [Int] = [],
        anchoredDayNumber: Int? = nil
    ) -> String {
        let standard = allReadings
            .filter { !$0.unitTheme.hasPrefix("Special Edition") }
            .sorted { $0.dayNumber < $1.dayNumber }
        let skipLimit = anchoredDayNumber ?? 0
        if requireCompletionBeforeAdvancing,
           let firstUnfinished = standard.first(where: {
               !$0.completed && !($0.dayNumber < skipLimit && manuallyUnlockedDays.contains($0.dayNumber))
           }),
           firstUnfinished.dateBJT <= effectiveDateBJT {
            return "Complete Day \(firstUnfinished.dayNumber) check-in to unlock Day \(firstUnfinished.dayNumber + 1)"
        }
        return "Next drop unlocks tomorrow \(String(format: "%02d:%02d", morningHour, morningMinute))"
    }
}

