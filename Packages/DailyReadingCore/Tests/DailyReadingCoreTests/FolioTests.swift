import Foundation
import Testing
@testable import DailyReadingCore

@Suite("Folio cross-device compatibility")
struct FolioTests {
    private func fixture() throws -> DailyReadingSyncEnvelope {
        let c = try CurriculumBundleLoader.loadBootstrappedCurriculum()
        return DailyReadingSyncEnvelope(deviceLabel: "Test", readings: c.readings, craftNotes: c.craftNotes,
            weeklyQuizzes: c.weeklyCraftQuizzes, monthlyExams: c.monthlyExams,
            scholarMemory: ScholarMemoryProfile(), seminarHistoryByDay: [:], preferences: ReaderPreferences())
    }

    @Test func sameDateBonusDoesNotMoveCourse() throws {
        var days = try fixture().readings
        var extra = days[0]
        extra.dayNumber = 567890
        extra.unitTheme = "Special Edition"
        days.append(extra)
        #expect(StreakAndStatsEngine.computeStreaks(readings: days, asOfDateBJT: "2026-12-02").current == 2)
        #expect(StreakAndStatsEngine.buildHeatmap(readings: days, asOfDateBJT: "2026-12-02")[0].dayNumber == 1)
        #expect(CurriculumHorizonPlanner.inspectHorizon(readings: days).highestLoadedDay == 28)
        days[days.count-1].unitTheme = "Duplicate date"
        #expect(StreakAndStatsEngine.computeStreaks(readings: days, asOfDateBJT: "2026-12-02").current == 2)
    }

    @Test func independentDeletionsAndEditsSurviveBothMergeOrders() throws {
        var a = try fixture()
        let word = a.readings[2].vocabulary[0].word.lowercased()
        a.readings[2].personalReflection = "Earlier"
        a.readings[2].vocabulary[0].mastered = true
        a.seminarHistoryByDay["3"] = [.init(role: .user, text: "Before", createdAt: Date(timeIntervalSince1970: 10))]
        var b = a
        b.readings[2].personalReflection = nil
        b.readings[2].vocabulary[0].mastered = false
        b.seminarHistoryByDay["3"] = [.init(role: .user, text: "After", createdAt: Date(timeIntervalSince1970: 30))]
        b.edits = ["clear:3":20000, "reflection:3":20000, "word:3:\(word)":20000]
        a.readings[3].personalReflection = "Keep"
        a.edits["reflection:4"] = 30000
        for (x,y) in [(a,b),(b,a)] {
            let z = DailyReadingSyncMerger.merge(local:x, remote:y)
            #expect(z.readings[2].personalReflection == nil)
            #expect(z.readings[2].vocabulary[0].mastered == false)
            #expect(z.readings[3].personalReflection == "Keep")
            #expect(z.seminarHistoryByDay["3"]?.map(\.text) == ["After"])
            let data = try DailyReadingSyncCoder.makeEncoder().encode(z)
            let restored = try DailyReadingSyncCoder.makeDecoder().decode(DailyReadingSyncEnvelope.self, from: data)
            #expect(restored.edits == z.edits)
        }
    }

    @Test func webTimestampsAndUnsupportedVersions() throws {
        for stamp in ["2026-01-01T01:02:03Z","2026-01-01T01:02:03.456Z"] {
            _ = try DailyReadingSyncCoder.makeDecoder().decode(Date.self, from: Data("\"\(stamp)\"".utf8))
        }
        let local = try fixture()
        var remote = local
        remote.schemaVersion = 77
        #expect(throws: (any Error).self) { try DailyReadingSyncCoder.validate(remote, against: local) }
        remote = local
        remote.readings[0].workTitle = "Different book"
        #expect(throws: (any Error).self) { try DailyReadingSyncCoder.validate(remote, against: local) }
    }

    @Test func tutorEvidenceAndChoiceIdentity() throws {
        let days = try fixture().readings
        let entry = days[2]
        let text = try #require(entry.textBlocks.flatMap(\.lines).first { $0.count > 12 })
        let checks = GeminiSeminarEngine.quoteChecks("“\(text)” and “An invented quotation”", entry: entry)
        #expect(checks.first?.hasPrefix("Block") == true)
        #expect(checks.last?.contains("No exact match") == true)
        let positions = days.flatMap { day in day.quiz.compactMap { q in
            q.displayOptions(day: day.dayNumber).firstIndex { $0.key == q.correctKey }
        }}
        #expect(positions.count == days.count * 3)
        #expect(Set(positions).count == 4)
    }
}
