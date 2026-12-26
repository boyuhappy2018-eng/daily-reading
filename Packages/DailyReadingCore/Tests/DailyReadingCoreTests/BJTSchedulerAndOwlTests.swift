import Foundation
import Testing
@testable import DailyReadingCore

@Suite("BJT Timezone Scheduler & 3-Tier Duolingo Literary Owl Engine")
struct BJTSchedulerAndOwlTests {
    @Test("Asia/Shanghai (UTC+8) scheduler resolves exact 06:30, 22:00, and 22:30 BJT fire dates")
    func verifyBJTScheduleTriggers() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum()
        // 2026-12-03 05:00:00 BJT (which is 2026-12-02 21:00:00 UTC!)
        let morningRef = try #require(BJTScheduler.parseDateBJT("2026-12-03", hour: 5, minute: 0))
        #expect(BJTScheduler.dateStringBJT(from: morningRef) == "2026-12-03")

        let specs = BJTScheduler.buildDailySchedule(
            now: morningRef,
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes
        )
        #expect(specs.count == 3)
        #expect(specs[0].slot == .morningReadingDrop)
        #expect(specs[0].hour == 6 && specs[0].minute == 30)
        #expect(specs[1].slot == .nightlyOwlCheckIn)
        #expect(specs[1].hour == 22 && specs[1].minute == 0)
        #expect(specs[2].slot == .eveningCraftModule)
        #expect(specs[2].hour == 22 && specs[2].minute == 30)

        let cal = BJTScheduler.bjtCalendar()
        for spec in specs {
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: spec.nextFireDate)
            #expect(comps.year == 2026 && comps.month == 12 && comps.day == 3)
            #expect(comps.hour == spec.hour && comps.minute == spec.minute)
        }
    }

    @Test("Literary Owl state machine transitions cleanly across CELEBRATE and NUDGE_TIER_0, 1, 2")
    func verifyAllOwlEscalationTiers() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum()

        // 1. On 2026-12-02 (Day 2 completed with 3/3): CELEBRATE
        let celebrate = LiteraryOwlEngine.evaluate(forDateBJT: "2026-12-02", readings: curriculum.readings)
        #expect(celebrate.state == .celebrate)
        #expect(celebrate.activeStreakDays == 2)
        #expect(celebrate.message.contains("3/3"))

        // 2. On 2026-12-03 (Day 3 pending, 0 prior missed days because Day 1-2 completed): NUDGE_TIER_0
        let tier0 = LiteraryOwlEngine.evaluate(forDateBJT: "2026-12-03", readings: curriculum.readings)
        #expect(tier0.state == .nudgeTier0)
        #expect(tier0.priorConsecutiveMissedDays == 0)
        #expect(tier0.message.contains("William Shakespeare"))

        // 3. On 2026-12-04 (Day 3 missed -> 1 prior missed day): NUDGE_TIER_1
        let tier1OneDay = LiteraryOwlEngine.evaluate(forDateBJT: "2026-12-04", readings: curriculum.readings)
        #expect(tier1OneDay.state == .nudgeTier1)
        #expect(tier1OneDay.priorConsecutiveMissedDays == 1)

        // 4. On 2026-12-05 (Days 3 & 4 missed -> 2 prior missed days): NUDGE_TIER_1
        let tier1TwoDays = LiteraryOwlEngine.evaluate(forDateBJT: "2026-12-05", readings: curriculum.readings)
        #expect(tier1TwoDays.state == .nudgeTier1)
        #expect(tier1TwoDays.priorConsecutiveMissedDays == 2)

        // 5. On 2026-12-06 (Days 3, 4, 5 missed -> 3 prior missed days): NUDGE_TIER_2
        let tier2 = LiteraryOwlEngine.evaluate(forDateBJT: "2026-12-06", readings: curriculum.readings)
        #expect(tier2.state == .nudgeTier2)
        #expect(tier2.priorConsecutiveMissedDays == 3)
        #expect(tier2.message.contains("Plato"))

        // 6. Cross-device completion suppression check
        let checkTime = try #require(BJTScheduler.parseDateBJT("2026-12-02", hour: 19, minute: 0))
        let syncedSchedule = BJTScheduler.buildDailySchedule(
            now: checkTime,
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            suppressCelebratoryNightlyIfCompleted: true
        )
        #expect(syncedSchedule[1].isSuppressedDueToCrossDeviceCompletion == true)

        // 7. Settings Debug Preview returns all 4 distinct states immediately
        let previews = LiteraryOwlEngine.previewAllTiers()
        #expect(previews.map(\.state) == [.celebrate, .nudgeTier0, .nudgeTier1, .nudgeTier2])
    }

    @Test("Literary Owl uses targetReading instead of spoiling a future locked reading")
    func verifyOwlHonorsTargetReading() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum()
        let day5 = try #require(curriculum.readings.first { $0.dayNumber == 5 })
        let eval = LiteraryOwlEngine.evaluate(
            forDateBJT: "2026-12-26",
            readings: curriculum.readings,
            targetReading: day5
        )
        #expect(eval.state == .nudgeTier2)
        #expect(eval.message.contains(day5.workTitle))
        #expect(eval.message.contains(day5.author))
        #expect(!eval.message.contains("When I consider how my light is spent"))
    }
}
