import Foundation
import Testing
@testable import DailyReadingCore

@Suite("Exact Typography, Stanza Preservation & Conditional Excerpt Context")
struct TypographyAndExcerptTests {
    @Test("Stanza blank lines and verse line breaks are strictly preserved across multi-stanza poems")
    func verifyStanzaBlankLineFidelity() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum()

        // Day 1: Homer's Iliad (6 stanzas, 72 lines total)
        let day1 = try #require(curriculum.readings.first { $0.dayNumber == 1 })
        let layout1 = PassageLayoutEngine.buildLayout(for: day1)
        #expect(layout1.blocks.count == 6)
        #expect(layout1.totalLineCount == 72)
        for idx in 0..<5 {
            #expect(layout1.blocks[idx].bottomStanzaSpacingPoints >= 18.0)
        }
        #expect(layout1.blocks[5].bottomStanzaSpacingPoints == 0.0)

        let plain1 = PassageLayoutEngine.renderVerbatimPlainText(for: day1.textBlocks)
        let separatedStanzas1 = plain1.components(separatedBy: "\n\n")
        #expect(separatedStanzas1.count == 6)

        // Day 6: Blake's A Poison Tree (4 quatrains = 16 lines)
        let day6 = try #require(curriculum.readings.first { $0.dayNumber == 6 })
        let layout6 = PassageLayoutEngine.buildLayout(for: day6)
        #expect(layout6.blocks.count == 4)
        #expect(layout6.totalLineCount == 16)

        let plain6 = PassageLayoutEngine.renderVerbatimPlainText(for: day6.textBlocks)
        #expect(plain6.components(separatedBy: "\n\n").count == 4)
    }

    @Test("Conditional 1-sentence excerptContext is shown only when isExcerpt == true and hidden when false")
    func verifyConditionalExcerptContextVisibility() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum()

        for day in 1...5 {
            let excerptEntry = try #require(curriculum.readings.first { $0.dayNumber == day })
            #expect(excerptEntry.isExcerpt == true)
            let layout = PassageLayoutEngine.buildLayout(for: excerptEntry)
            #expect(layout.shouldShowExcerptContext == true)
            #expect(layout.excerptContextText != nil)
        }

        for day in [6, 7] {
            let standaloneEntry = try #require(curriculum.readings.first { $0.dayNumber == day })
            #expect(standaloneEntry.isExcerpt == false)
            let layout = PassageLayoutEngine.buildLayout(for: standaloneEntry)
            #expect(layout.shouldShowExcerptContext == false)
            #expect(layout.excerptContextText == nil)
        }

        // Defensive check: even if a standalone work mistakenly carries residual excerptContext text,
        // `isExcerpt == false` MUST still hide it completely.
        var synthetic = try #require(curriculum.readings.first { $0.dayNumber == 7 })
        synthetic.isExcerpt = false
        synthetic.excerptContext = "Should never appear when isExcerpt is false."
        let syntheticLayout = PassageLayoutEngine.buildLayout(for: synthetic)
        #expect(syntheticLayout.shouldShowExcerptContext == false)
        #expect(syntheticLayout.excerptContextText == nil)
    }
}
