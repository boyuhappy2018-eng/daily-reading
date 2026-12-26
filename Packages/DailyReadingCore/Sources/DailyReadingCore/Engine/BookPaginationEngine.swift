import Foundation

public struct BookPageMetrics: Hashable, Sendable {
    public var pageWidth: Double
    public var pageHeight: Double
    public var fontSize: Double
    public var density: PageDensity
    public var isSans: Bool

    public init(pageWidth: Double, pageHeight: Double, fontSize: Double, density: PageDensity, isSans: Bool = false) {
        self.pageWidth = pageWidth
        self.pageHeight = pageHeight
        self.fontSize = fontSize
        self.density = density
        self.isSans = isSans
    }

    public var textWidth: Double { pageWidth * (1 - 2 * density.marginFraction) }
    public var textHeight: Double { max(120, pageHeight * (1 - 2 * density.marginFraction) - 18) }
    public var lineHeight: Double { fontSize * density.lineHeightMultiplier }

    /// Calibrated proportional glyph width for Latin book typography (Georgia, Charter, Avenir Next, Optima).
    public var charsPerLine: Int {
        let em = isSans ? 0.49 : 0.46
        return max(14, Int(textWidth / (fontSize * em)))
    }

    /// Lines per page calibrated to fill ~92-96% of the printable text frame like a printed hardcover book.
    public var linesPerPage: Int {
        max(4, Int((textHeight * 0.96) / lineHeight))
    }
}

public enum BookPageItemKind: String, Hashable, Sendable {
    case speaker
    case prose
    case verse
    case gap
}

public struct BookPageItem: Hashable, Sendable, Identifiable {
    public let id: String
    public let kind: BookPageItemKind
    public let text: String
    public let blockIndex: Int
    /// True when this prose chunk continues a paragraph from the previous page (no first-line indent).
    public let isContinuation: Bool
    public let indentPoints: Double
    public let verseLineNumber: Int?
    /// Estimated number of text lines this item occupies.
    public let lineCount: Int

    public init(
        id: String,
        kind: BookPageItemKind,
        text: String,
        blockIndex: Int,
        isContinuation: Bool,
        indentPoints: Double,
        verseLineNumber: Int?,
        lineCount: Int
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.blockIndex = blockIndex
        self.isContinuation = isContinuation
        self.indentPoints = indentPoints
        self.verseLineNumber = verseLineNumber
        self.lineCount = lineCount
    }
}

public struct BookPage: Hashable, Sendable, Identifiable {
    public let index: Int
    public let items: [BookPageItem]
    public let spokenCharStart: Int
    public let spokenCharEnd: Int
    public var id: Int { index }

    public init(index: Int, items: [BookPageItem], spokenCharStart: Int = 0, spokenCharEnd: Int = 0) {
        self.index = index
        self.items = items
        self.spokenCharStart = spokenCharStart
        self.spokenCharEnd = spokenCharEnd
    }
}

public enum BookPaginationEngine {
    public static func spreadColumns(
        width: Double,
        height: Double,
        isPhone: Bool,
        isDesktop: Bool = false,
        isLandscapeViewport: Bool? = nil,
        preference: BookSpreadPreference
    ) -> Int {
        if isPhone { return 1 }
        switch preference {
        case .single:
            return 1
        case .twoPage:
            return width >= 660 ? 2 : 1
        case .auto:
            if isDesktop {
                return width >= 720 ? 2 : 1
            }
            let landscape = isLandscapeViewport ?? (width > height)
            return (landscape && width >= 680) ? 2 : 1
        }
    }

    /// Wraps text greedily into chunks of at most `width` characters, never splitting words.
    static func wrap(_ text: String, width: Int) -> [String] {
        let words = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return [] }
        var lines: [String] = []
        var current = ""
        for w in words {
            if current.isEmpty {
                current = w
            } else if current.count + 1 + w.count <= width {
                current += " " + w
            } else {
                lines.append(current)
                current = w
            }
        }
        if !current.isEmpty { lines.append(current) }
        return lines
    }

    private struct Row {
        var item: BookPageItem
        var keepWithNext: Bool
    }

    public static func paginate(
        entry: ReadingEntryDTO,
        metrics: BookPageMetrics,
        showLineNumbers: Bool = true,
        firstPageHeaderLines: Int = 0
    ) -> [BookPage] {
        let cpl = metrics.charsPerLine
        let budget = metrics.linesPerPage
        var rows: [Row] = []
        var verseCounter = 0

        for (bIdx, block) in entry.textBlocks.enumerated() {
            if bIdx > 0 {
                rows.append(Row(item: BookPageItem(id: "gap-\(bIdx)", kind: .gap, text: "", blockIndex: bIdx, isContinuation: false, indentPoints: 0, verseLineNumber: nil, lineCount: 1), keepWithNext: false))
            }
            if let sp = block.speaker, !sp.isEmpty {
                rows.append(Row(item: BookPageItem(id: "sp-\(bIdx)", kind: .speaker, text: sp.uppercased(), blockIndex: bIdx, isContinuation: false, indentPoints: 0, verseLineNumber: nil, lineCount: 1), keepWithNext: true))
            }
            let isVerseLike = block.type == .stanza || block.type == .verseQuote || block.type == .dialogue
            let indent = Double(block.indentLevel ?? 0) * 18.0 + (block.type == .verseQuote ? 14.0 : 0.0)
            let verseWidth = max(10, cpl - Int(indent / (metrics.fontSize * 0.59)) - (showLineNumbers ? 4 : 0))
            for (lIdx, raw) in block.lines.enumerated() {
                if isVerseLike {
                    verseCounter += 1
                    let wrapped = wrap(raw, width: verseWidth)
                    let number: Int? = (showLineNumbers && (verseCounter == 1 || verseCounter % 5 == 0)) ? verseCounter : nil
                    let text = wrapped.isEmpty ? " " : wrapped.joined(separator: "\n")
                    rows.append(Row(item: BookPageItem(id: "v-\(bIdx)-\(lIdx)", kind: .verse, text: text, blockIndex: bIdx, isContinuation: false, indentPoints: indent, verseLineNumber: number, lineCount: max(1, wrapped.count)), keepWithNext: false))
                } else {
                    let lines = wrap(raw, width: cpl)
                    var i = 0
                    var chunk = 0
                    while i < lines.count {
                        // Placeholder: chunks are re-split by the page filler below, so keep the whole paragraph as one row of lines.
                        let remaining = Array(lines[i...])
                        rows.append(Row(item: BookPageItem(id: "p-\(bIdx)-\(lIdx)-\(chunk)", kind: .prose, text: remaining.joined(separator: "\n"), blockIndex: bIdx, isContinuation: false, indentPoints: 0, verseLineNumber: nil, lineCount: remaining.count), keepWithNext: false))
                        i = lines.count
                        chunk += 1
                    }
                }
            }
        }

        var pages: [[BookPageItem]] = []
        var current: [BookPageItem] = []
        var used = firstPageHeaderLines > 0 ? min(max(0, budget - 3), firstPageHeaderLines) : 0

        func flush() {
            while let last = current.last, last.kind == .gap { current.removeLast() }
            if !current.isEmpty { pages.append(current) }
            current = []
            used = 0
        }

        var queue = rows
        var qi = 0
        while qi < queue.count {
            let row = queue[qi]
            let item = row.item
            if item.kind == .gap {
                if used == 0 { qi += 1; continue }
                if used + 1 >= budget { flush(); qi += 1; continue }
                current.append(item); used += 1; qi += 1; continue
            }
            let free = budget - used
            // Keep speaker label with at least two lines of the speech that follows.
            if row.keepWithNext {
                let need = 1 + 2
                if free < need && used > 0 { flush(); continue }
            }
            if item.lineCount <= free {
                current.append(item); used += item.lineCount; qi += 1
                continue
            }
            if item.kind == .prose || item.kind == .verse {
                let lines = item.text.components(separatedBy: "\n")
                var take = free
                // Avoid widows and orphans: at least two lines on each side of the break.
                if take < 2 && used > 0 && lines.count >= 4 { flush(); continue }
                if take < 1 { flush(); continue }
                if lines.count >= 4 && lines.count - take < 2 { take = lines.count - 2 }
                if take < 1 { take = min(lines.count, budget) }
                take = min(take, lines.count)
                let head = Array(lines.prefix(take))
                let tail = Array(lines.dropFirst(take))
                current.append(BookPageItem(id: item.id, kind: item.kind, text: head.joined(separator: "\n"), blockIndex: item.blockIndex, isContinuation: item.isContinuation, indentPoints: item.indentPoints, verseLineNumber: item.isContinuation ? nil : item.verseLineNumber, lineCount: head.count))
                used += head.count
                flush()
                if !tail.isEmpty {
                    queue[qi] = Row(item: BookPageItem(id: item.id + "c", kind: item.kind, text: tail.joined(separator: "\n"), blockIndex: item.blockIndex, isContinuation: true, indentPoints: item.indentPoints, verseLineNumber: nil, lineCount: tail.count), keepWithNext: false)
                } else {
                    qi += 1
                }
                continue
            }
            // Verse line (or oversized item) does not fit: start a new page.
            if used > 0 { flush(); continue }
            current.append(item); used += item.lineCount; qi += 1
        }
        flush()
        return attachSpokenRanges(to: pages, entry: entry)
    }

    /// Computes exact spoken character ranges per page matching `PassageNarrationService.buildRecitationScript`,
    /// so Book Mode can turn pages automatically in lockstep with audio playback.
    public static func attachSpokenRanges(to rawPages: [[BookPageItem]], entry: ReadingEntryDTO) -> [BookPage] {
        let introLen = entry.workTitle.count + entry.author.count + 7
        var cursor = 0
        var result: [BookPage] = []
        result.reserveCapacity(rawPages.count)
        for (idx, items) in rawPages.enumerated() {
            let start = cursor
            if idx == 0 {
                cursor += introLen
            }
            for item in items {
                switch item.kind {
                case .speaker, .prose, .verse:
                    cursor += max(1, item.text.count) + 2
                case .gap:
                    cursor += 1
                }
            }
            let end = max(start + 1, cursor)
            result.append(BookPage(index: idx, items: items, spokenCharStart: start, spokenCharEnd: end))
        }
        return result
    }

    /// Resolves which page index is currently being spoken for a playback progress fraction in `0...1`.
    public static func pageIndex(
        forSpokenFraction fraction: Double,
        pages: [BookPage],
        lookahead: Double = 0.012
    ) -> Int {
        guard !pages.isEmpty else { return 0 }
        let total = max(1, pages.last?.spokenCharEnd ?? 1)
        let effective = min(1.0, max(0.0, fraction + (fraction > 0.01 && fraction < 0.99 ? lookahead : 0)))
        let targetChar = Int((effective * Double(total)).rounded())
        for page in pages where targetChar < page.spokenCharEnd {
            return page.index
        }
        return pages.count - 1
    }
}

public enum BookFlipAssetLoader {
    public static func stPageFlipScript() -> String? {
        guard let url = Bundle.module.url(forResource: "page-flip.browser", withExtension: "js") else {
            return nil
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}
