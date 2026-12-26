import Foundation
import SwiftData
import Testing
import DailyReadingCore
#if os(macOS)
import AppKit
import WebKit
#endif
@testable import DailyReading

#if os(macOS)
@MainActor
private final class BookBridgeTestSpy: NSObject, WKScriptMessageHandler {
    var didReceiveReady: Bool = false
    var layoutPayload: [String: Any]? = nil
    var flips: [(spread: Int, isManual: Bool)] = []

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "bookBridge", let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }
        switch type {
        case "ready":
            didReceiveReady = true
        case "layout":
            layoutPayload = body
        case "flip":
            let spread = (body["spread"] as? NSNumber)?.intValue ?? 0
            let isManual = (body["isManual"] as? NSNumber)?.boolValue ?? true
            flips.append((spread, isManual))
        default:
            break
        }
    }
}
#endif

@Suite("SwiftData Persistence, CloudKit Model Mapping & Store Integration")
@MainActor
struct SwiftDataIntegrationTests {
    @Test("First-launch bootstrap populates all 5 SwiftData @Model entities and preserves Day 1-2 stats")
    func verifySwiftDataSeedAndUnit1Bootstrap() throws {
        let outcome = try ModelContainerFactory.makeProductionContainer(inMemory: true)
        let store = CurriculumStore(containerOutcome: outcome)
        store.simulatedDateOverrideBJT = "2026-12-02"

        #expect(store.readings.count == 28)
        #expect(store.craftNotes.count == 24)
        #expect(store.weeklyQuizzes.count == 4)
        #expect(store.monthlyExams.count == 1)
        #expect(store.flattenedVocabulary.count == 140)
        #expect(store.horizonSnapshot.loadedDaysCount == 28)
        #expect(store.horizonSnapshot.nextUnitBlueprint.unitNumber == 5)

        let stats = store.summaryStats
        #expect(stats.totalDaysAssigned == 2)
        #expect(stats.totalDaysCompleted == 2)
        #expect(stats.currentStreakDays == 2)
        #expect(stats.averageQuizScore == 3.0)
        #expect(stats.craftNotesCompleted == 2)
    }

    @Test("Submitting Day 3 quiz updates SwiftData ReadingEntry, increments streak to 3, and exports cleanly")
    func verifySwiftDataMutationAndExport() throws {
        let outcome = try ModelContainerFactory.makeProductionContainer(inMemory: true)
        let store = CurriculumStore(containerOutcome: outcome)
        store.simulatedDateOverrideBJT = "2026-12-03"

        let result = try #require(
            store.submitDailyQuiz(
                dayNumber: 3,
                answers: ["Q1": "A", "Q2": "B", "Q3": "B"]
            )
        )
        #expect(result.correctCount == 3)
        #expect(result.isPerfect == true)
        #expect(store.summaryStats.totalDaysCompleted == 3)
        #expect(store.summaryStats.currentStreakDays == 3)
        #expect(store.summaryStats.averageQuizScore == 3.0)

        store.savePersonalReflection(dayNumber: 3, reflection: "Vaulting ambition catches itself in the mirror.")
        #expect(store.readings[2].personalReflection == "Vaulting ambition catches itself in the mirror.")

        let exportBundle = try store.makeExportBundle()
        #expect(exportBundle.csvByTab.count == 5)
        #expect(exportBundle.csvByTab[.readingLog]?.contains("Vaulting ambition") == true)
    }

    @Test("CurriculumStore persists disk snapshots, recovers wiped SwiftData (including VocabWord mastery), and cleanly resets without resurrection")
    func verifyDiskSnapshotAutoRecoveryAndReset() throws {
        let vaultDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DailyReadingStoreVault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: vaultDir) }

        // Session 1: Complete Day 3, save reflection, master Day 3's first vocab word
        do {
            let outcome1 = try ModelContainerFactory.makeProductionContainer(inMemory: true)
            let store1 = CurriculumStore(containerOutcome: outcome1, snapshotDirectoryURL: vaultDir)
            store1.simulatedDateOverrideBJT = "2026-12-03"
            _ = store1.submitDailyQuiz(dayNumber: 3, answers: ["Q1": "A", "Q2": "B", "Q3": "B"])
            store1.savePersonalReflection(dayNumber: 3, reflection: "Recovered across SQLite rebuild.")
            let day3FirstWord = try #require(store1.readings.first { $0.dayNumber == 3 }?.vocabulary.first?.word)
            store1.gradeVocabReview(dayNumber: 3, word: day3FirstWord, grade: .mastered)
        }

        // Session 2: Simulate wiped/fresh SwiftData database pointing at same snapshot vault
        let outcome2 = try ModelContainerFactory.makeProductionContainer(inMemory: true)
        let store2 = CurriculumStore(containerOutcome: outcome2, snapshotDirectoryURL: vaultDir)
        let recoveredDay3 = try #require(store2.readings.first { $0.dayNumber == 3 })
        #expect(recoveredDay3.completed == true)
        #expect(recoveredDay3.score == 3)
        #expect(recoveredDay3.personalReflection == "Recovered across SQLite rebuild.")
        #expect(recoveredDay3.vocabulary.first?.mastered == true)

        // Reset -> clears SwiftData, VocabWord rows, and overwrites state.json + state.bak.json
        store2.resetProgressToFreshDayOne()
        store2.reloadFromSwiftData()
        let resetDay3 = try #require(store2.readings.first { $0.dayNumber == 3 })
        #expect(resetDay3.completed == false)
        #expect(resetDay3.personalReflection == nil)
        #expect(resetDay3.vocabulary.first?.mastered == false)

        // Session 3: Relaunching from same snapshot directory must stay reset to clean Day 1
        let outcome3 = try ModelContainerFactory.makeProductionContainer(inMemory: true)
        let store3 = CurriculumStore(containerOutcome: outcome3, snapshotDirectoryURL: vaultDir)
        let cleanDay3 = try #require(store3.readings.first { $0.dayNumber == 3 })
        #expect(cleanDay3.completed == false)
        #expect(cleanDay3.vocabulary.first?.mastered == false)
    }

    @Test("One-time V37 migration upgrades legacy Slide default to Page Curl and preserves later user choices")
    func verifyOneTimeV37PageCurlMigration() throws {
        let suiteName = "DailyReading.MigrationTest.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var prefs = ReaderPreferences()
        prefs.pageTurnStyle = .slide
        let didMigrate = CurriculumStore.applyOneTimePageCurlMigration(to: &prefs, defaults: defaults)
        #expect(didMigrate == true)
        #expect(prefs.pageTurnStyle == .curl)

        // Subsequent launch must preserve an explicit user choice (e.g., .fade or .slide)
        prefs.pageTurnStyle = .fade
        let didMigrateAgain = CurriculumStore.applyOneTimePageCurlMigration(to: &prefs, defaults: defaults)
        #expect(didMigrateAgain == false)
        #expect(prefs.pageTurnStyle == .fade)
    }

    #if os(macOS)
    @Test("macOS WKWebView book stage mounts StPageFlip, fills pages cleanly, and flips via API, wheel swipe, and mouse click")
    func verifyMacBookStageMountsStPageFlipAndAnimatesFlips() async throws {
        #expect(BookFlipAssetLoader.stPageFlipScript() != nil)
        let day4 = try #require(CurriculumBundleLoader.loadBootstrappedCurriculum().readings.first { $0.dayNumber == 4 })
        let spy = BookBridgeTestSpy()
        let rect = CGRect(x: 0, y: 0, width: 1120, height: 740)
        let webView = MacBookStageHTMLBuilder.makeConfiguredWebView(frame: rect, messageHandler: spy)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = webView
        window.orderBack(nil)
        webView.layoutSubtreeIfNeeded()
        defer {
            webView.configuration.userContentController.removeScriptMessageHandler(forName: "bookBridge")
            window.close()
        }

        webView.loadHTMLString(MacBookStageHTMLBuilder.buildShellHTML(), baseURL: nil)

        // Wait for bridge ready
        for _ in 0..<80 {
            if spy.didReceiveReady { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        try #require(spy.didReceiveReady == true)

        var prefs = ReaderPreferences()
        prefs.layoutMode = .bookPages
        prefs.pageTurnStyle = .curl
        prefs.pageDensity = .balanced
        prefs.fontFamily = .georgia
        prefs.fontSizePoints = 18

        let payload = MacBookStagePayload.make(
            entry: day4,
            cols: 2,
            pageW: 480,
            pageH: 680,
            padX: 38,
            padY: 46,
            bottomPad: 56,
            innerPad: 32,
            outerPad: 40,
            preferences: prefs,
            effectiveStyle: .curl,
            initialSpread: 0
        )
        let json = try #require(payload.jsonString())
        _ = try await webView.evaluateJavaScript("window.bookUpdate(\(json));")

        for _ in 0..<50 {
            if spy.layoutPayload != nil { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let layout = try #require(spy.layoutPayload)
        let totalPages = (layout["totalPages"] as? NSNumber)?.intValue ?? 0
        let spreadCount = (layout["spreadCount"] as? NSNumber)?.intValue ?? 0
        let minFill = (layout["minFillRatio"] as? NSNumber)?.doubleValue ?? 0
        #expect(totalPages >= 4)
        #expect(spreadCount >= 2)
        #expect(minFill >= 0.78)

        let debugRaw = try await webView.evaluateJavaScript("window.__bookDebug()")
        let debug = try #require(debugRaw as? [String: Any])
        #expect((debug["hasStPageFlip"] as? Bool) == true)

        // Programmatic animated flip 0 -> 1
        _ = try await webView.evaluateJavaScript("window.bookFlipToSpread(1, true, true);")
        let midFlipRaw = try await webView.evaluateJavaScript("window.__bookDebug()")
        let midFlip = try #require(midFlipRaw as? [String: Any])
        #expect((midFlip["flipState"] as? String) == "flipping")
        try await Task.sleep(nanoseconds: 850_000_000)
        let afterApiRaw = try await webView.evaluateJavaScript("window.__bookDebug()")
        let afterApi = try #require(afterApiRaw as? [String: Any])
        #expect((afterApi["currentSpread"] as? NSNumber)?.intValue == 1)

        // Trackpad horizontal wheel swipe back to spread 0
        _ = try await webView.evaluateJavaScript("window.dispatchEvent(new WheelEvent('wheel', { deltaX: -90, deltaY: 0, bubbles: true, cancelable: true }));")
        try await Task.sleep(nanoseconds: 850_000_000)
        let afterWheelRaw = try await webView.evaluateJavaScript("window.__bookDebug()")
        let afterWheel = try #require(afterWheelRaw as? [String: Any])
        #expect((afterWheel["currentSpread"] as? NSNumber)?.intValue == 0)

        // Mouse click on the right page inside StPageFlip advances spread 0 -> 1
        _ = try await webView.evaluateJavaScript("""
        (function() {
          const blk = document.querySelector('#stFlipHost .stf__block');
          if (!blk) return false;
          const r = blk.getBoundingClientRect();
          const cx = r.left + r.width - 40;
          const cy = r.top + r.height - 40;
          blk.dispatchEvent(new MouseEvent('mousedown', { clientX: cx, clientY: cy, bubbles: true, cancelable: true }));
          window.dispatchEvent(new MouseEvent('mouseup', { clientX: cx, clientY: cy, bubbles: true, cancelable: true }));
          return true;
        })()
        """)
        for _ in 0..<25 {
            let dbg = try? await webView.evaluateJavaScript("window.__bookDebug()") as? [String: Any]
            if (dbg?["currentSpread"] as? NSNumber)?.intValue == 1 { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let afterClickRaw = try await webView.evaluateJavaScript("window.__bookDebug()")
        let afterClick = try #require(afterClickRaw as? [String: Any])
        #expect((afterClick["currentSpread"] as? NSNumber)?.intValue == 1)
    }
    #endif
}
