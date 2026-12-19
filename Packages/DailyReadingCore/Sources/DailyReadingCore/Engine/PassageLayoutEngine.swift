import Foundation

public struct RenderedLineDescriptor: Hashable, Sendable, Identifiable {
    public var id: String { "\(blockIndex)-\(lineIndex)" }
    public let blockIndex: Int
    public let lineIndex: Int
    public let globalVerseLineNumber: Int?
    public let text: String
    public let indentPoints: Double

    public init(
        blockIndex: Int,
        lineIndex: Int,
        globalVerseLineNumber: Int?,
        text: String,
        indentPoints: Double
    ) {
        self.blockIndex = blockIndex
        self.lineIndex = lineIndex
        self.globalVerseLineNumber = globalVerseLineNumber
        self.text = text
        self.indentPoints = indentPoints
    }
}

public struct RenderedBlockDescriptor: Hashable, Sendable, Identifiable {
    public var id: Int { blockIndex }
    public let blockIndex: Int
    public let type: ReadingTextBlockType
    public let speaker: String?
    public let lines: [RenderedLineDescriptor]
    public let bottomStanzaSpacingPoints: Double
    public let showsVerseAccentBar: Bool

    public init(
        blockIndex: Int,
        type: ReadingTextBlockType,
        speaker: String?,
        lines: [RenderedLineDescriptor],
        bottomStanzaSpacingPoints: Double,
        showsVerseAccentBar: Bool
    ) {
        self.blockIndex = blockIndex
        self.type = type
        self.speaker = speaker
        self.lines = lines
        self.bottomStanzaSpacingPoints = bottomStanzaSpacingPoints
        self.showsVerseAccentBar = showsVerseAccentBar
    }
}

public struct PassageRenderLayout: Hashable, Sendable {
    public let shouldShowExcerptContext: Bool
    public let excerptContextText: String?
    public let blocks: [RenderedBlockDescriptor]
    public let totalLineCount: Int
    public let totalWordCount: Int
}

public enum PassageLayoutEngine {
    /// Strict enforcement of Section 3 Rule 5:
    /// Show the 1-sentence excerpt context ONLY when `isExcerpt == true` and non-empty.
    /// Hide completely when `isExcerpt == false`.
    public static func shouldDisplayExcerptContext(for entry: ReadingEntryDTO) -> Bool {
        guard entry.isExcerpt else { return false }
        guard let context = entry.excerptContext?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return !context.isEmpty
    }

    /// Builds structured block descriptors that preserve every stanza break and line break verbatim.
    public static func buildLayout(
        for entry: ReadingEntryDTO,
        preferences: ReaderPreferences = ReaderPreferences()
    ) -> PassageRenderLayout {
        let showContext = shouldDisplayExcerptContext(for: entry)
        let contextText = showContext ? entry.excerptContext?.trimmingCharacters(in: .whitespacesAndNewlines) : nil

        var runningVerseLine = 0
        var totalWords = 0
        var renderedBlocks: [RenderedBlockDescriptor] = []

        for (bIdx, block) in entry.textBlocks.enumerated() {
            let isVerseLike = (block.type == .stanza || block.type == .verseQuote || block.type == .dialogue)
            let baseIndent = Double(block.indentLevel ?? 0) * 18.0 + (block.type == .verseQuote ? 14.0 : 0.0)
            var renderedLines: [RenderedLineDescriptor] = []

            for (lIdx, rawLine) in block.lines.enumerated() {
                if isVerseLike {
                    runningVerseLine += 1
                }
                let wordsInLine = rawLine.split { $0.isWhitespace }.count
                totalWords += wordsInLine

                let shouldNumberLine: Int? = {
                    guard preferences.showLineNumbersForVerse, isVerseLike else { return nil }
                    if runningVerseLine == 1 || runningVerseLine % 5 == 0 {
                        return runningVerseLine
                    }
                    return nil
                }()

                renderedLines.append(
                    RenderedLineDescriptor(
                        blockIndex: bIdx,
                        lineIndex: lIdx,
                        globalVerseLineNumber: shouldNumberLine,
                        text: rawLine,
                        indentPoints: baseIndent
                    )
                )
            }

            let isLastBlock = (bIdx == entry.textBlocks.count - 1)
            let bottomSpacing: Double = isLastBlock ? 0.0 : max(18.0, preferences.fontSizePoints * 1.15)

            renderedBlocks.append(
                RenderedBlockDescriptor(
                    blockIndex: bIdx,
                    type: block.type,
                    speaker: block.speaker,
                    lines: renderedLines,
                    bottomStanzaSpacingPoints: bottomSpacing,
                    showsVerseAccentBar: block.type == .verseQuote
                )
            )
        }

        let totalLines = renderedBlocks.reduce(0) { $0 + $1.lines.count }
        return PassageRenderLayout(
            shouldShowExcerptContext: showContext,
            excerptContextText: contextText,
            blocks: renderedBlocks,
            totalLineCount: totalLines,
            totalWordCount: totalWords
        )
    }

    /// Renders verbatim plain text with explicit `\n\n` blank lines separating stanzas/blocks,
    /// ensuring stanza boundaries are never collapsed into a single block.
    public static func renderVerbatimPlainText(for blocks: [ReadingTextBlock]) -> String {
        blocks.map { block in
            let indentPrefix = String(repeating: "    ", count: max(0, block.indentLevel ?? 0))
            let body = block.lines.map { indentPrefix + $0 }.joined(separator: "\n")
            if let speaker = block.speaker, !speaker.isEmpty {
                return "\(speaker.uppercased())\n\(body)"
            }
            return body
        }
        .joined(separator: "\n\n")
    }
}
