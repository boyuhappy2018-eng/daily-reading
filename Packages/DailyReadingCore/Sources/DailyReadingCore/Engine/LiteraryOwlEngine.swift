import Foundation

public enum OwlAccountabilityState: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case celebrate = "CELEBRATE"
    case nudgeTier0 = "NUDGE_TIER_0"
    case nudgeTier1 = "NUDGE_TIER_1"
    case nudgeTier2 = "NUDGE_TIER_2"

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .celebrate: return "Completed · Literary Praise"
        case .nudgeTier0: return "Tier 0 · Cheeky Evening Nudge (0 Prior Missed Days)"
        case .nudgeTier1: return "Tier 1 · Dramatic Literary Guilt-Trip (1–2 Missed Days)"
        case .nudgeTier2: return "Tier 2 · Peak Philosophical Melodrama (3+ Missed Days)"
        }
    }

    public var sfSymbolName: String {
        switch self {
        case .celebrate: return "laurel.leading"
        case .nudgeTier0: return "sparkles"
        case .nudgeTier1: return "theatermasks.fill"
        case .nudgeTier2: return "flame.fill"
        }
    }
}

public struct OwlCheckInEvaluation: Hashable, Sendable, Identifiable {
    public var id: String { "\(state.rawValue)-\(dateBJT)" }
    public let dateBJT: String
    public let state: OwlAccountabilityState
    public let priorConsecutiveMissedDays: Int
    public let activeStreakDays: Int
    public let badgeLabel: String
    public let headline: String
    public let message: String
}

public enum LiteraryOwlEngine {
    /// Implements Section 5.3 Duolingo-Style Accountability Engine (22:00 BJT State Machine):
    /// - IF `todayReading.completed == true` -> `CELEBRATE`
    /// - ELSE count consecutive incomplete assigned days strictly prior to `forDateBJT`:
    ///   - `0` -> `NUDGE_TIER_0`
    ///   - `1...2` -> `NUDGE_TIER_1`
    ///   - `>= 3` -> `NUDGE_TIER_2`
    public static func evaluate(
        forDateBJT dateBJT: String,
        readings: [ReadingEntryDTO],
        targetReading: ReadingEntryDTO? = nil
    ) -> OwlCheckInEvaluation {
        let sorted = readings.sorted { $0.dateBJT < $1.dateBJT }
        let activeEntry = targetReading
            ?? sorted.first(where: { $0.dateBJT == dateBJT })
            ?? sorted.first(where: { !$0.completed && $0.dateBJT > dateBJT })
            ?? sorted.last

        let author = activeEntry?.author ?? "Shakespeare"
        let workTitle = activeEntry?.workTitle ?? "the canon"
        let minutes = activeEntry?.estimatedMinutes ?? "6 min"
        let streaks = StreakAndStatsEngine.computeStreaks(readings: sorted, asOfDateBJT: dateBJT)

        let celebratedEntry: ReadingEntryDTO? = {
            if let target = targetReading {
                return target.completed ? target : nil
            }
            if let today = sorted.first(where: { $0.dateBJT == dateBJT }), today.completed {
                return today
            }
            return nil
        }()

        if let today = celebratedEntry {
            let scoreVal = today.score ?? 3
            let totalQ = max(1, today.quiz.count)
            return makeEvaluation(
                dateBJT: dateBJT,
                state: .celebrate,
                missedDays: 0,
                streakDays: streaks.current,
                author: today.author,
                workTitle: today.workTitle,
                estimatedMinutes: today.estimatedMinutes,
                scoreText: "\(scoreVal)/\(totalQ)"
            )
        }

        let missedPrior = countConsecutiveIncompleteDaysPrior(toDateBJT: dateBJT, readings: sorted)
        let state: OwlAccountabilityState
        if missedPrior == 0 {
            state = .nudgeTier0
        } else if (1...2).contains(missedPrior) {
            state = .nudgeTier1
        } else {
            state = .nudgeTier2
        }

        return makeEvaluation(
            dateBJT: dateBJT,
            state: state,
            missedDays: missedPrior,
            streakDays: streaks.current,
            author: author,
            workTitle: workTitle,
            estimatedMinutes: minutes,
            scoreText: nil
        )
    }

    public static func countConsecutiveIncompleteDaysPrior(
        toDateBJT dateBJT: String,
        readings: [ReadingEntryDTO]
    ) -> Int {
        let priorAssigned = readings
            .filter { $0.dateBJT < dateBJT }
            .sorted { $0.dateBJT > $1.dateBJT } // Most recent prior day first

        var consecutiveMissed = 0
        var expectedDate = BJTScheduler.addingDays(-1, toDateBJT: dateBJT)

        for entry in priorAssigned {
            if let exp = expectedDate, entry.dateBJT != exp {
                break
            }
            if entry.completed {
                break
            } else {
                consecutiveMissed += 1
                expectedDate = BJTScheduler.addingDays(-1, toDateBJT: entry.dateBJT)
            }
        }
        return consecutiveMissed
    }

    /// Generates all 4 states (`CELEBRATE`, `NUDGE_TIER_0`, `NUDGE_TIER_1`, `NUDGE_TIER_2`) immediately
    /// for the Settings Debug/Preview panel and unit tests.
    public static func previewAllTiers(
        dateBJT: String = "2026-12-03",
        author: String = "William Shakespeare",
        workTitle: String = "Macbeth",
        estimatedMinutes: String = "6-8 min",
        streakDays: Int = 2,
        scoreText: String = "3/3"
    ) -> [OwlCheckInEvaluation] {
        [
            makeEvaluation(
                dateBJT: dateBJT,
                state: .celebrate,
                missedDays: 0,
                streakDays: max(1, streakDays + 1),
                author: author,
                workTitle: workTitle,
                estimatedMinutes: estimatedMinutes,
                scoreText: scoreText
            ),
            makeEvaluation(
                dateBJT: dateBJT,
                state: .nudgeTier0,
                missedDays: 0,
                streakDays: streakDays,
                author: author,
                workTitle: workTitle,
                estimatedMinutes: estimatedMinutes,
                scoreText: nil
            ),
            makeEvaluation(
                dateBJT: dateBJT,
                state: .nudgeTier1,
                missedDays: 2,
                streakDays: 0,
                author: author,
                workTitle: workTitle,
                estimatedMinutes: estimatedMinutes,
                scoreText: nil
            ),
            makeEvaluation(
                dateBJT: dateBJT,
                state: .nudgeTier2,
                missedDays: 3,
                streakDays: 0,
                author: author,
                workTitle: workTitle,
                estimatedMinutes: estimatedMinutes,
                scoreText: nil
            )
        ]
    }

    private static func makeEvaluation(
        dateBJT: String,
        state: OwlAccountabilityState,
        missedDays: Int,
        streakDays: Int,
        author: String,
        workTitle: String,
        estimatedMinutes: String,
        scoreText: String?
    ) -> OwlCheckInEvaluation {
        switch state {
        case .celebrate:
            let scoreDisplay = scoreText ?? "3/3"
            return OwlCheckInEvaluation(
                dateBJT: dateBJT,
                state: .celebrate,
                priorConsecutiveMissedDays: 0,
                activeStreakDays: streakDays,
                badgeLabel: "\(streakDays)-Day Streak Locked",
                headline: "Athena's Owl Salutes Your Precision",
                message: "Bravo—\(scoreDisplay) on \(author)'s \(workTitle) and a gleaming \(streakDays)-day seminar streak. Rest easy; tonight's guilt-trip has been officially adjourned."
            )
        case .nudgeTier0:
            return OwlCheckInEvaluation(
                dateBJT: dateBJT,
                state: .nudgeTier0,
                priorConsecutiveMissedDays: 0,
                activeStreakDays: streakDays,
                badgeLabel: "22:00 BJT Check-In · Streak at Stake",
                headline: "Don't Leave \(author) Hanging Tonight",
                message: "\(estimatedMinutes) with \(author) won't bite—open \(workTitle) and protect your \(max(1, streakDays))-day streak before midnight BJT!"
            )
        case .nudgeTier1:
            let dayWord = missedDays == 1 ? "One day" : "Two days"
            return OwlCheckInEvaluation(
                dateBJT: dateBJT,
                state: .nudgeTier1,
                priorConsecutiveMissedDays: missedDays,
                activeStreakDays: 0,
                badgeLabel: "22:00 BJT · Literary Owl Sighing",
                headline: "The Owl Is Sighing in Iambic Pentameter",
                message: "The literary owl is sighing in iambic pentameter. \(dayWord) missed—\(author) is waiting in the dark with \(workTitle). Spend \(estimatedMinutes) now to turn the page."
            )
        case .nudgeTier2:
            return OwlCheckInEvaluation(
                dateBJT: dateBJT,
                state: .nudgeTier2,
                priorConsecutiveMissedDays: missedDays,
                activeStreakDays: 0,
                badgeLabel: "22:00 BJT · Emergency Canon Intervention",
                headline: "Plato Is Reconsidering Letting You Out of the Cave",
                message: "\(missedDays) days?! Plato is reconsidering letting you out of the Cave, and \(author) has begun soliloquizing without an audience. Tap once—just \(estimatedMinutes) with \(workTitle) to revive your streak."
            )
        }
    }
}
