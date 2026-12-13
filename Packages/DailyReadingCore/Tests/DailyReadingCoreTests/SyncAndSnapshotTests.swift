import Foundation
import Testing
@testable import DailyReadingCore

@Suite("Cross-Device Sync Tombstones & Dual-File Disk Snapshot Vault")
struct SyncAndSnapshotTests {
    @Test("Reset tombstone prevents pre-reset progress resurrection while preserving post-reset study")
    func verifyResetTombstonePreventsZombieProgress() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")

        // Device A (Phone) completed Day 3 and had chat turns BEFORE the reset
        var phoneReadings = curriculum.readings
        if let idx = phoneReadings.firstIndex(where: { $0.dayNumber == 3 }) {
            phoneReadings[idx].completed = true
            phoneReadings[idx].score = 3
            phoneReadings[idx].completedAtISO = "2026-12-10T10:00:00Z"
            phoneReadings[idx].personalReflection = "Old reflection before reset"
            phoneReadings[idx].vocabulary[0].mastered = true
        }
        var phoneCraft = curriculum.craftNotes
        phoneCraft[0].readCompleted = true
        let staleTurn = SeminarDialogueTurn(role: .user, text: "Old turn", createdAt: Date(timeIntervalSince1970: 1000))

        let stalePhone = DailyReadingSyncEnvelope(
            updatedAtISO: "2026-12-10T10:00:00Z",
            deviceLabel: "iPhone",
            readings: phoneReadings,
            craftNotes: phoneCraft,
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams,
            scholarMemory: ScholarMemoryProfile(updatedAt: Date(timeIntervalSince1970: 1000)),
            seminarHistoryByDay: ["3": [staleTurn]],
            preferences: ReaderPreferences(manuallyUnlockedDays: [4, 5])
        )

        // Device B (Mac) executed Clean-Slate Reset on Dec 12 at 08:00, then studied Day 1 cleanly at 09:00
        var resetMacReadings = curriculum.readings.map { r in
            var nr = r
            nr.completed = false
            nr.score = nil
            nr.personalReflection = nil
            return nr
        }
        if let day1Idx = resetMacReadings.firstIndex(where: { $0.dayNumber == 1 }) {
            resetMacReadings[day1Idx].completed = true
            resetMacReadings[day1Idx].score = 2
            resetMacReadings[day1Idx].completedAtISO = "2026-12-12T09:00:00Z"
        }
        let freshTurn = SeminarDialogueTurn(role: .user, text: "Fresh start turn", createdAt: Date(timeIntervalSince1970: 5000))

        let resetThenStudiedMac = DailyReadingSyncEnvelope(
            updatedAtISO: "2026-12-12T09:00:00Z",
            deviceLabel: "MacBook",
            readings: resetMacReadings,
            craftNotes: curriculum.craftNotes.map { var c = $0; c.readCompleted = false; return c },
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams,
            scholarMemory: ScholarMemoryProfile(updatedAt: Date(timeIntervalSince1970: 5000)),
            seminarHistoryByDay: ["1": [freshTurn]],
            preferences: ReaderPreferences(theme: .dark, manuallyUnlockedDays: []),
            lastResetAtISO: "2026-12-12T08:00:00Z"
        )

        let merged = DailyReadingSyncMerger.merge(
            local: resetThenStudiedMac,
            remote: stalePhone,
            deviceLabel: "MacBook"
        )

        // Stale Day 3, craft note 0, seminar turns on Day 3, and old manual unlocks must NOT resurrect
        let mergedDay3 = try #require(merged.readings.first { $0.dayNumber == 3 })
        #expect(mergedDay3.completed == false)
        #expect(mergedDay3.personalReflection == nil)
        #expect(mergedDay3.vocabulary[0].mastered != true)
        #expect(merged.craftNotes[0].readCompleted == false)
        #expect(merged.seminarHistoryByDay["3"]?.isEmpty ?? true)
        #expect(merged.preferences.manuallyUnlockedDays.isEmpty)

        // Fresh post-reset Day 1 study and dark theme must be preserved
        let mergedDay1 = try #require(merged.readings.first { $0.dayNumber == 1 })
        #expect(mergedDay1.completed == true)
        #expect(mergedDay1.score == 2)
        #expect(merged.seminarHistoryByDay["1"]?.count == 1)
        #expect(merged.preferences.theme == .dark)
        #expect(merged.lastResetAtISO != nil)
    }

    @Test("Legacy sync JSON without lastResetAtISO decodes cleanly")
    func verifyLegacyEnvelopeBackwardCompatibility() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")
        let modern = DailyReadingSyncEnvelope(
            updatedAtISO: "2026-12-05T10:00:00Z",
            deviceLabel: "Mac",
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams,
            scholarMemory: ScholarMemoryProfile(updatedAt: Date(timeIntervalSince1970: 1000)),
            seminarHistoryByDay: [:],
            preferences: ReaderPreferences()
        )
        let encoded = try DailyReadingSyncCoder.makeEncoder().encode(modern)
        var obj = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        obj.removeValue(forKey: "lastResetAtISO")
        let legacyData = try JSONSerialization.data(withJSONObject: obj)

        let decoded = try DailyReadingSyncCoder.makeDecoder().decode(DailyReadingSyncEnvelope.self, from: legacyData)
        #expect(decoded.lastResetAtISO == nil)
        #expect(decoded.readings.count == curriculum.readings.count)
    }

    @Test("DiskSnapshotVault writes state.json atomically, rotates valid state.bak.json, and recovers on corruption")
    func verifyDiskSnapshotVaultRotationAndRecovery() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DailyReadingVaultTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")

        // Save snapshot #1 (seed baseline)
        let env1 = DailyReadingSyncEnvelope(
            updatedAtISO: "2026-12-02T00:00:00.000Z",
            deviceLabel: "Mac",
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams,
            scholarMemory: ScholarMemoryProfile(updatedAt: Date(timeIntervalSince1970: 1000)),
            seminarHistoryByDay: [:],
            preferences: ReaderPreferences()
        )
        try DiskSnapshotVault.saveSnapshot(env1, to: tempDir)
        #expect(FileManager.default.fileExists(atPath: DiskSnapshotVault.stateFileURL(in: tempDir).path))

        // Save snapshot #2 (with Day 3 completed) -> snapshot #1 rotates into state.bak.json
        var readings2 = curriculum.readings
        if let idx = readings2.firstIndex(where: { $0.dayNumber == 3 }) {
            readings2[idx].completed = true
            readings2[idx].score = 3
            readings2[idx].personalReflection = "Saved to state.json"
        }
        let env2 = DailyReadingSyncEnvelope(
            updatedAtISO: "2026-12-03T12:00:00.000Z",
            deviceLabel: "Mac",
            readings: readings2,
            craftNotes: curriculum.craftNotes,
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams,
            scholarMemory: ScholarMemoryProfile(updatedAt: Date(timeIntervalSince1970: 2000)),
            seminarHistoryByDay: [:],
            preferences: ReaderPreferences()
        )
        try DiskSnapshotVault.saveSnapshot(env2, to: tempDir)
        #expect(FileManager.default.fileExists(atPath: DiskSnapshotVault.backupFileURL(in: tempDir).path))

        // Save snapshot #3 -> env2 rotates into state.bak.json!
        var readings3 = readings2
        if let idx = readings3.firstIndex(where: { $0.dayNumber == 4 }) {
            readings3[idx].completed = true
            readings3[idx].score = 2
        }
        let env3 = DailyReadingSyncEnvelope(
            updatedAtISO: "2026-12-04T12:00:00.000Z",
            deviceLabel: "Mac",
            readings: readings3,
            craftNotes: curriculum.craftNotes,
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams,
            scholarMemory: ScholarMemoryProfile(updatedAt: Date(timeIntervalSince1970: 3000)),
            seminarHistoryByDay: [:],
            preferences: ReaderPreferences()
        )
        try DiskSnapshotVault.saveSnapshot(env3, to: tempDir)

        // Verify unmerged change detection vs fresh seed
        #expect(DiskSnapshotVault.snapshotBringsUnmergedChanges(current: env1, snapshot: env3) == true)
        #expect(DiskSnapshotVault.snapshotBringsUnmergedChanges(current: env3, snapshot: env3) == false)

        // Corrupt state.json -> must fall back seamlessly to valid state.bak.json (env2)
        try Data("{corrupted-json".utf8).write(to: DiskSnapshotVault.stateFileURL(in: tempDir), options: .atomic)
        let recovered = try #require(DiskSnapshotVault.loadLatestValidSnapshot(from: tempDir))
        #expect(recovered.sourceFilename == DiskSnapshotVault.backupFilename)
        let recoveredDay3 = try #require(recovered.envelope.readings.first { $0.dayNumber == 3 })
        #expect(recoveredDay3.completed == true)
        #expect(recoveredDay3.personalReflection == "Saved to state.json")

        // Reset snapshot overwrite clears BOTH primary and backup files so old progress never returns
        try DiskSnapshotVault.saveSnapshot(env1, to: tempDir, overwriteBackupToo: true)
        let afterReset = try #require(DiskSnapshotVault.loadLatestValidSnapshot(from: tempDir))
        #expect(afterReset.sourceFilename == DiskSnapshotVault.primaryFilename)
        let resetDay3 = try #require(afterReset.envelope.readings.first { $0.dayNumber == 3 })
        #expect(resetDay3.completed == false)
    }
}
