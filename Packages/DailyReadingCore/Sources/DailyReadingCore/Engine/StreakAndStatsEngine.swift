import Foundation

public struct StreakHeatmapDay: Hashable, Sendable, Identifiable {
    public var id: String { dateBJT }
    public let dateBJT: String
    public let dayNumber: Int?
    public let completed: Bool
    public let score: Int?
    public let isFuture: Bool
}

public struct UnitProgressSummary: Hashable, Sendable, Identifiable {
    public var id: Int { unitNumber }
    public let unitNumber: Int
    public let unitTheme: String
    public let completedDays: Int
    public let totalDays: Int
    public let averageScore: Double

    public var progressFraction: Double {
        guard totalDays > 0 else { return 0 }
        return Double(completedDays) / Double(totalDays)
    }
}

public struct QuarterlyRetrospectiveDTO: Hashable, Sendable {
    public let quarterNumber: Int
    public let throughDayNumber: Int
    public let masteredEras: [String]
    public let masteredGenres: [String]
    public let underrepresentedTraditions: [String]
    public let complexityTierRecommendation: String
    public let narrativeSummary: String
}

public enum StreakAndStatsEngine {
    /// Computes exact SummaryStatsDTO matching Section 7 (`totalDaysAssigned`, `totalDaysCompleted`,
    /// `completionRate`, `currentStreakDays`, `longestStreakDays`, `averageQuizScore`,
    /// `perfectScoresCount`, `craftNotesCompleted`).
    public static func computeSummaryStats(
        readings: [ReadingEntryDTO],
        craftNotes: [CraftNoteDTO],
        asOfDateBJT: String,
        streakAsOfDateBJT: String? = nil,
        useActualCompletionDatesForStreak: Bool = false,
        timezoneIdentifier: String = BJTScheduler.defaultTimezoneIdentifier
    ) -> SummaryStatsDTO {
        let sorted = readings.scheduled.sorted { $0.dayNumber < $1.dayNumber }

        // A day is assigned if its scheduled BJT date is on or before `asOfDateBJT`, or if the user already completed it ahead of schedule.
        let assignedReadings = sorted.filter { $0.dateBJT <= asOfDateBJT || $0.completed }
        let completedReadings = sorted.filter(\.completed)

        let totalAssigned = assignedReadings.count
        let totalCompleted = completedReadings.count
        let completionRate: Double = totalAssigned > 0
            ? min(1.0, Double(totalCompleted) / Double(totalAssigned))
            : 0.0

        let scoredReadings = completedReadings.compactMap(\.score)
        let averageScore: Double = scoredReadings.isEmpty
            ? 0.0
            : (Double(scoredReadings.reduce(0, +)) / Double(scoredReadings.count))
        let perfectCount = completedReadings.filter { ($0.score ?? 0) >= $0.quiz.count && !$0.quiz.isEmpty }.count

        let streaks = computeStreaks(
            readings: sorted,
            asOfDateBJT: streakAsOfDateBJT ?? asOfDateBJT,
            useActualCompletionDates: useActualCompletionDatesForStreak,
            timezoneIdentifier: timezoneIdentifier
        )
        let completedCraftNotes = craftNotes.filter(\.readCompleted).count

        return SummaryStatsDTO(
            totalDaysAssigned: totalAssigned,
            totalDaysCompleted: totalCompleted,
            completionRate: roundToThousandths(completionRate),
            currentStreakDays: streaks.current,
            longestStreakDays: streaks.longest,
            averageQuizScore: roundToThousandths(averageScore),
            perfectScoresCount: perfectCount,
            craftNotesCompleted: completedCraftNotes
        )
    }

    /// Computes how many scheduled readings strictly before `scheduleEffectiveDateBJT` remain unfinished (and not manually cleared).
    public static func computeScheduleDebtDays(
        readings: [ReadingEntryDTO],
        scheduleEffectiveDateBJT: String,
        manuallyUnlockedDays: [Int] = []
    ) -> Int {
        let manual = Set(manuallyUnlockedDays)
        return readings.scheduled.filter { entry in
            entry.dateBJT < scheduleEffectiveDateBJT && !entry.completed && !manual.contains(entry.dayNumber)
        }.count
    }

    public static func computeStreaks(
        readings: [ReadingEntryDTO],
        asOfDateBJT: String,
        useActualCompletionDates: Bool = false,
        timezoneIdentifier: String = BJTScheduler.defaultTimezoneIdentifier
    ) -> (current: Int, longest: Int) {
        if useActualCompletionDates {
            var completedDates = Set<String>()
            for entry in readings.scheduled where entry.completed {
                if let iso = entry.completedAtISO, let parsed = DailyReadingSyncCoder.parseISO(iso) {
                    completedDates.insert(BJTScheduler.dateStringBJT(from: parsed, timezoneIdentifier: timezoneIdentifier))
                } else {
                    completedDates.insert(entry.dateBJT)
                }
            }
            guard !completedDates.isEmpty else { return (0, 0) }
            let sortedDates = completedDates.sorted()
            var longest = 0
            var running = 0
            var prevDate: String?
            for d in sortedDates {
                if let p = prevDate, let diff = BJTScheduler.daysBetween(startBJT: p, endBJT: d, timezoneIdentifier: timezoneIdentifier) {
                    running = (diff == 1) ? (running + 1) : 1
                } else {
                    running = 1
                }
                prevDate = d
                longest = max(longest, running)
            }
            var cursor: String?
            if completedDates.contains(asOfDateBJT) {
                cursor = asOfDateBJT
            } else if let yesterday = BJTScheduler.addingDays(-1, toDateBJT: asOfDateBJT, timezoneIdentifier: timezoneIdentifier),
                      completedDates.contains(yesterday) {
                cursor = yesterday
            }
            var current = 0
            while let key = cursor, completedDates.contains(key) {
                current += 1
                cursor = BJTScheduler.addingDays(-1, toDateBJT: key, timezoneIdentifier: timezoneIdentifier)
            }
            return (current, max(longest, current))
        }

        let sorted = readings.scheduled.sorted { $0.dateBJT < $1.dateBJT }
        guard !sorted.isEmpty else { return (0, 0) }

        var longest = 0
        var running = 0
        var previousCompletedDate: String?

        for entry in sorted {
            if entry.completed {
                if let prev = previousCompletedDate,
                   let daysDiff = BJTScheduler.daysBetween(startBJT: prev, endBJT: entry.dateBJT) {
                    if daysDiff == 1 {
                        running += 1
                    } else if daysDiff == 0 {
                        // Same BJT day
                    } else {
                        running = 1
                    }
                } else {
                    running = 1
                }
                previousCompletedDate = entry.dateBJT
                longest = max(longest, running)
            } else if entry.dateBJT < asOfDateBJT {
                // Missed a past assigned day breaks running streak
                running = 0
                previousCompletedDate = nil
            }
        }

        // Current active streak: count backward from `asOfDateBJT` (if today isn't completed yet, a streak completed yesterday is still alive until midnight BJT!)
        let byDate = Dictionary(sorted.map { ($0.dateBJT, $0) }, uniquingKeysWith: { $0.completed ? $0 : $1 })
        var current = 0

        // Include any ahead-of-schedule contiguous completions starting tomorrow? No, anchor at today/yesterday BJT, plus if today is completed, count contiguous completed days!
        var cursorDate: String? = asOfDateBJT
        if let todayEntry = byDate[asOfDateBJT], todayEntry.completed {
            // Start at today (and if user read ahead continuously, include contiguous completed days? Keep standard daily streak anchored through latest contiguous completed day <= max completed)
            cursorDate = asOfDateBJT
            // Also check if user completed tomorrow ahead of schedule so immediate completion increments streak!
            var forwardCursor = BJTScheduler.addingDays(1, toDateBJT: asOfDateBJT)
            while let fDate = forwardCursor, let nextEntry = byDate[fDate], nextEntry.completed {
                cursorDate = fDate
                forwardCursor = BJTScheduler.addingDays(1, toDateBJT: fDate)
            }
        } else if let yesterday = BJTScheduler.addingDays(-1, toDateBJT: asOfDateBJT),
                  let yesterdayEntry = byDate[yesterday],
                  yesterdayEntry.completed {
            cursorDate = yesterday
        } else {
            // Check if there are NO entries on today/yesterday because user completed Day N ahead or seed date
            cursorDate = nil
        }

        while let dateKey = cursorDate, let entry = byDate[dateKey], entry.completed {
            current += 1
            cursorDate = BJTScheduler.addingDays(-1, toDateBJT: dateKey)
        }

        longest = max(longest, current)
        return (current, longest)
    }

    public static func buildHeatmap(
        readings: [ReadingEntryDTO],
        asOfDateBJT: String,
        windowDays: Int = 28
    ) -> [StreakHeatmapDay] {
        let byDate = Dictionary(readings.scheduled.map { ($0.dateBJT, $0) }, uniquingKeysWith: { $0.completed ? $0 : $1 })
        let earliestDate = readings.map(\.dateBJT).min() ?? asOfDateBJT
        var cells: [StreakHeatmapDay] = []

        for offset in 0..<max(7, windowDays) {
            guard let dateKey = BJTScheduler.addingDays(offset, toDateBJT: earliestDate) else { continue }
            let entry = byDate[dateKey]
            cells.append(
                StreakHeatmapDay(
                    dateBJT: dateKey,
                    dayNumber: entry?.dayNumber,
                    completed: entry?.completed ?? false,
                    score: entry?.score,
                    isFuture: dateKey > asOfDateBJT && !(entry?.completed ?? false)
                )
            )
        }
        return cells
    }

    public static func buildUnitProgress(readings: [ReadingEntryDTO]) -> [UnitProgressSummary] {
        let grouped = Dictionary(grouping: readings.scheduled, by: \.unitNumber)
        return grouped.keys.sorted().compactMap { unitNum in
            guard let items = grouped[unitNum], let first = items.first else { return nil }
            let completed = items.filter(\.completed)
            let scores = completed.compactMap(\.score)
            let avg = scores.isEmpty ? 0.0 : Double(scores.reduce(0, +)) / Double(scores.count)
            return UnitProgressSummary(
                unitNumber: unitNum,
                unitTheme: first.unitTheme,
                completedDays: completed.count,
                totalDays: items.count,
                averageScore: roundToThousandths(avg)
            )
        }
    }

    public static func buildQuarterlyRetrospective(
        readings: [ReadingEntryDTO],
        throughDay: Int = 84
    ) -> QuarterlyRetrospectiveDTO {
        let completed = readings.filter { $0.completed && $0.dayNumber <= throughDay }
        let eras = Array(Set(completed.map(\.resolvedEra))).sorted()
        let genres = Array(Set(completed.map(\.resolvedGenre))).sorted()

        let canonicalTraditions = [
            "Antiquity",
            "Classical East Asian Thought",
            "Renaissance & Early Modern",
            "Romanticism",
            "19th-Century Philosophy",
            "Modernism & Existentialism",
            "Contemporary & Global Voices"
        ]
        let blindSpots = canonicalTraditions.filter { !eras.contains($0) }
        let quarter = max(1, (throughDay - 1) / 84 + 1)

        let tier: String
        switch quarter {
        case 1:
            tier = "Grade 10 Foundation -> Stepping into Seminar Close-Reading (Dense Syntax & Unreliable Irony)"
        case 2...4:
            tier = "Grade 11 Comparative Hermeneutics -> Pairing Primary Philosophical Treatises with Poetics"
        default:
            tier = "Grade 12 Oxford/Ivy Seminar Readiness -> Independent Critical Thesis & Theoretical Framing"
        }

        let summary = "Across \(completed.count) completed readings, you have engaged \(eras.count) historical periods and \(genres.count) literary/philosophical genres. Next term weaves deeper global and modernist counterpoints into your weekly spiral."

        return QuarterlyRetrospectiveDTO(
            quarterNumber: quarter,
            throughDayNumber: throughDay,
            masteredEras: eras,
            masteredGenres: genres,
            underrepresentedTraditions: blindSpots,
            complexityTierRecommendation: tier,
            narrativeSummary: summary
        )
    }

    private static func roundToThousandths(_ value: Double) -> Double {
        (value * 1000.0).rounded() / 1000.0
    }
}

public extension Array where Element == ReadingEntryDTO {
    var scheduled: Self { filter { !$0.unitTheme.hasPrefix("Special Edition") } }
}
