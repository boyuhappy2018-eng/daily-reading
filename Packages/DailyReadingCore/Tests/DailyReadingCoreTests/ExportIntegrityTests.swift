import Foundation
import Testing
@testable import DailyReadingCore

@Suite("5-Tab Google Sheet CSV & Lossless JSON Export Integrity")
struct ExportIntegrityTests {
    @Test("Export bundle generates all 5 Google Sheet CSV tabs and lossless round-trip JSON")
    func verifyFiveTabCSVAndJSONExport() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")
        let bundle = try GoogleSheetsExporter.generateExportBundle(payload: curriculum)

        #expect(bundle.csvByTab.keys.count == 5)
        for tab in GoogleSheetTab.allCases {
            let csv = try #require(bundle.csvByTab[tab])
            #expect(!csv.isEmpty)
        }

        let readingCSV = try #require(bundle.csvByTab[.readingLog])
        #expect(readingCSV.contains("Homer"))
        #expect(readingCSV.contains("Niccolò Machiavelli"))
        #expect(readingCSV.contains("William Shakespeare"))
        #expect(readingCSV.contains("Percy Bysshe Shelley"))
        #expect(readingCSV.contains("3/3"))

        let summaryCSV = try #require(bundle.csvByTab[.summary])
        #expect(summaryCSV.contains("Total Days Completed,2"))
        #expect(summaryCSV.contains("Average Quiz Score (/3),3.00"))

        // Verify RFC-4180 quote and newline escaping
        let tricky = GoogleSheetsExporter.escapeCSVField("Line 1, \"quoted\"\nLine 2")
        #expect(tricky == "\"Line 1, \"\"quoted\"\"\nLine 2\"")

        // Verify JSON round-trip decoding fidelity
        let decoded = try JSONDecoder().decode(
            CurriculumPayloadDTO.self,
            from: Data(bundle.jsonPayload.utf8)
        )
        #expect(decoded.readings.count == curriculum.readings.count)
        #expect(decoded.readings.scheduled.count == 28)
        #expect(decoded.craftNotes.count == 24)
        #expect(decoded.weeklyCraftQuizzes.count == 4)
        #expect(decoded.monthlyExams.count == 1)
        #expect(decoded.summaryStats == curriculum.summaryStats)
    }
}
