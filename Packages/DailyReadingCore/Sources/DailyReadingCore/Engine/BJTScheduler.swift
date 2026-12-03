import Foundation

public enum DailyNotificationSlot: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case morningReadingDrop = "daily_reading_morning_0630"
    case nightlyOwlCheckIn = "daily_reading_owl_2200"
    case eveningCraftModule = "daily_reading_craft_2230"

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
        let todayBJT = dateStringBJT(from: now, timezoneIdentifier: tz)
        let sorted = readings.sorted { $0.dayNumber < $1.dayNumber }

        let activeReading = sorted.first(where: { $0.dateBJT == todayBJT })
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
        let morningTitle = "Day \(dayNumber) Reading Drop · \(activeReading?.author ?? "Canonical Voice")"
        let morningSubtitle = activeReading?.workTitle ?? "Daily Reading"
        let morningBody = "Spend \(activeReading?.estimatedMinutes ?? "6-8 min") with \(activeReading?.author ?? "today's text") (\(activeReading?.excerptLabel ?? "Full Passage")) and lock in your \(streaks.current + 1)-day seminar streak."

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
                    "2 minutes before lights-out: master \(note?.title ?? "tonight's literary device") and add it to your Craft Deck."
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
}
