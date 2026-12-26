import Foundation
import Testing
@testable import DailyReadingCore

@Suite("Book pagination")
struct BookPaginationTests {
    private func readings() throws -> [ReadingEntryDTO] {
        try CurriculumBundleLoader.loadBootstrappedCurriculum().readings
    }

    private func words(_ s: String) -> [String] {
        s.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    private func sourceWords(_ e: ReadingEntryDTO) -> [String] {
        e.textBlocks.flatMap { b in b.lines.flatMap { words($0) } }
    }

    private func pagedWords(_ pages: [BookPage]) -> [String] {
        pages.flatMap { p in p.items.filter { $0.kind == .prose || $0.kind == .verse }.flatMap { words($0.text) } }
    }

    private let sizes: [(Double, Double)] = [(340, 560), (480, 640), (560, 700), (620, 760)]
    private let fonts: [Double] = [14, 18, 22, 28]

    @Test func noWordsLostOrReorderedAcrossAllReadingsAndSettings() throws {
        for e in try readings() {
            for (w, h) in sizes {
                for f in fonts {
                    for d in PageDensity.allCases {
                        let m = BookPageMetrics(pageWidth: w, pageHeight: h, fontSize: f, density: d)
                        let pages = BookPaginationEngine.paginate(entry: e, metrics: m)
                        #expect(!pages.isEmpty)
                        #expect(pagedWords(pages) == sourceWords(e), "Day \(e.dayNumber) \(w)x\(h) f\(f) \(d)")
                    }
                }
            }
        }
    }

    @Test func pagesNeverExceedLineBudget() throws {
        for e in try readings() {
            for (w, h) in sizes {
                for f in fonts {
                    for d in PageDensity.allCases {
                        let m = BookPageMetrics(pageWidth: w, pageHeight: h, fontSize: f, density: d)
                        for p in BookPaginationEngine.paginate(entry: e, metrics: m) {
                            let used = p.items.reduce(0) { $0 + $1.lineCount }
                            #expect(used <= max(m.linesPerPage, 1) + 0, "Day \(e.dayNumber) page \(p.index) used \(used) > \(m.linesPerPage)")
                        }
                    }
                }
            }
        }
    }

    @Test func speakerLabelNeverStrandedAtPageBottom() throws {
        for e in try readings() {
            let m = BookPageMetrics(pageWidth: 340, pageHeight: 560, fontSize: 20, density: .balanced)
            for p in BookPaginationEngine.paginate(entry: e, metrics: m) {
                #expect(p.items.last?.kind != .speaker, "Day \(e.dayNumber) page \(p.index)")
                #expect(p.items.first?.kind != .gap)
                #expect(p.items.last?.kind != .gap)
            }
        }
    }

    @Test func continuationChunksAreMarked() throws {
        let day4 = try #require(readings().first { $0.textBlocks.contains { $0.lines.contains { $0.count > 3000 } } })
        let m = BookPageMetrics(pageWidth: 340, pageHeight: 560, fontSize: 18, density: .balanced)
        let pages = BookPaginationEngine.paginate(entry: day4, metrics: m)
        #expect(pages.count > 2)
        #expect(pages[1].items.first?.isContinuation == true)
    }

    @Test func spreadColumnRules() {
        #expect(BookPaginationEngine.spreadColumns(width: 390, height: 844, isPhone: true, preference: .twoPage) == 1)
        #expect(BookPaginationEngine.spreadColumns(width: 844, height: 390, isPhone: true, preference: .auto) == 1)
        #expect(BookPaginationEngine.spreadColumns(width: 820, height: 1180, isPhone: false, isDesktop: false, preference: .auto) == 1)
        #expect(BookPaginationEngine.spreadColumns(width: 1024, height: 1366, isPhone: false, isDesktop: false, isLandscapeViewport: false, preference: .auto) == 1)
        #expect(BookPaginationEngine.spreadColumns(width: 1180, height: 820, isPhone: false, isDesktop: false, isLandscapeViewport: true, preference: .auto) == 2)
        #expect(BookPaginationEngine.spreadColumns(width: 769, height: 830, isPhone: false, isDesktop: true, preference: .auto) == 2)
        #expect(BookPaginationEngine.spreadColumns(width: 1440, height: 900, isPhone: false, isDesktop: true, preference: .auto) == 2)
        #expect(BookPaginationEngine.spreadColumns(width: 680, height: 800, isPhone: false, isDesktop: true, preference: .auto) == 1)
        #expect(BookPaginationEngine.spreadColumns(width: 1440, height: 900, isPhone: false, isDesktop: true, preference: .single) == 1)
    }

    @Test func firstPageHeaderLinesReserveSpaceWithoutDroppingWords() throws {
        let day4 = try #require(readings().first { $0.dayNumber == 4 })
        let m = BookPageMetrics(pageWidth: 420, pageHeight: 620, fontSize: 18, density: .balanced)
        let plain = BookPaginationEngine.paginate(entry: day4, metrics: m, firstPageHeaderLines: 0)
        let withHeader = BookPaginationEngine.paginate(entry: day4, metrics: m, firstPageHeaderLines: 6)
        #expect(pagedWords(withHeader) == sourceWords(day4))
        let firstUsed = withHeader[0].items.reduce(0) { $0 + $1.lineCount }
        #expect(firstUsed <= m.linesPerPage - min(m.linesPerPage - 3, 6))
        #expect(withHeader.count >= plain.count)
    }

    @Test func legacyPreferencesAndUnknownEnumsDecodeWithDefaults() throws {
        let json = #"{"theme":"Paper","fontFamily":"FutureFont","layoutMode":"ScrollV9","pageTurnStyle":"Spin","pageDensity":"Dense","bookSpread":"Triple","fontSizePoints":18}"#.data(using: .utf8)!
        let p = try JSONDecoder().decode(ReaderPreferences.self, from: json)
        #expect(p.layoutMode == .webScroll)
        #expect(p.pageTurnStyle == .curl)
        #expect(p.pageDensity == .balanced)
        #expect(p.bookSpread == .auto)
        #expect(p.fontFamily == .georgia)
    }

    @Test func audioSyncPageIndexTracksSpokenProgressMonotonically() throws {
        let day4 = try #require(readings().first { $0.dayNumber == 4 })
        let m = BookPageMetrics(pageWidth: 420, pageHeight: 620, fontSize: 18, density: .balanced)
        let pages = BookPaginationEngine.paginate(entry: day4, metrics: m, firstPageHeaderLines: 4)
        #expect(pages.count >= 3)
        #expect(pages[0].spokenCharStart == 0)
        #expect((pages.last?.spokenCharEnd ?? 0) > 1000)

        var prev = 0
        for step in 0...20 {
            let frac = Double(step) / 20.0
            let idx = BookPaginationEngine.pageIndex(forSpokenFraction: frac, pages: pages)
            #expect(idx >= prev)
            #expect(idx < pages.count)
            prev = idx
        }
        #expect(BookPaginationEngine.pageIndex(forSpokenFraction: 0.0, pages: pages) == 0)
        #expect(BookPaginationEngine.pageIndex(forSpokenFraction: 1.0, pages: pages) == pages.count - 1)
    }

    @Test func stPageFlipScriptResourceLoads() throws {
        let script = try #require(BookFlipAssetLoader.stPageFlipScript())
        #expect(script.count > 30_000)
        #expect(script.contains("PageFlip"))
    }

    @Test func pageTurnSpeedDefaultsClampingAndTimezoneLabel() throws {
        #expect(PageTurnStyle.allCases.contains(.slide))
        #expect(PageTurnStyle.allCases.contains(.curl))

        let def = ReaderPreferences()
        #expect(def.pageTurnSpeed == 1.0)
        #expect(def.curlFlippingTimeMs == 650)
        #expect(def.friendlyTimezoneLabel == "Beijing Time")

        let fast = ReaderPreferences(timezoneIdentifier: "Europe/London", pageTurnSpeed: 5.0)
        #expect(fast.pageTurnSpeed == 2.0)
        #expect(fast.curlFlippingTimeMs == 325)
        #expect(fast.friendlyTimezoneLabel == "London")

        let slow = ReaderPreferences(timezoneIdentifier: "America/Los_Angeles", pageTurnSpeed: 0.1)
        #expect(slow.pageTurnSpeed == 0.5)
        #expect(slow.curlFlippingTimeMs == 1300)
        #expect(slow.friendlyTimezoneLabel == "Los Angeles")

        let legacyJSON = #"{"theme":"Dark","pageTurnStyle":"Slide"}"#.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(ReaderPreferences.self, from: legacyJSON)
        #expect(decodedLegacy.pageTurnStyle == .slide)
        #expect(decodedLegacy.pageTurnSpeed == 1.0)

        let overJSON = #"{"pageTurnSpeed":9.0}"#.data(using: .utf8)!
        let decodedOver = try JSONDecoder().decode(ReaderPreferences.self, from: overJSON)
        #expect(decodedOver.pageTurnSpeed == 2.0)
    }
}
