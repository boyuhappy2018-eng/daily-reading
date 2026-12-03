import Foundation

public enum MarkdownTableAlignment: String, Sendable, Equatable {
    case leading
    case center
    case trailing
}

public enum MarkdownBlock: Sendable, Equatable, Identifiable {
    case heading(id: Int, level: Int, text: String)
    case paragraph(id: Int, text: String)
    case bulletList(id: Int, items: [MarkdownListItem])
    case orderedList(id: Int, items: [MarkdownListItem])
    case blockquote(id: Int, text: String)
    case horizontalRule(id: Int)
    case codeBlock(id: Int, language: String?, code: String)
    case table(id: Int, headers: [String], alignments: [MarkdownTableAlignment], rows: [[String]])

    public var id: Int {
        switch self {
        case .heading(let id, _, _),
             .paragraph(let id, _),
             .bulletList(let id, _),
             .orderedList(let id, _),
             .blockquote(let id, _),
             .horizontalRule(let id),
             .codeBlock(let id, _, _),
             .table(let id, _, _, _):
            return id
        }
    }
}

public struct MarkdownListItem: Sendable, Equatable, Identifiable {
    public let id: Int
    public let indent: Int
    public let marker: String
    public let text: String

    public init(id: Int, indent: Int, marker: String, text: String) {
        self.id = id
        self.indent = indent
        self.marker = marker
        self.text = text
    }
}

public enum MarkdownDocumentParser {
    public static func parse(_ rawMarkdown: String) -> [MarkdownBlock] {
        let normalized = rawMarkdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var index = 0
        var nextId = 0

        func makeId() -> Int {
            defer { nextId += 1 }
            return nextId
        }

        while index < lines.count {
            let rawLine = lines[index]
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                index += 1
                continue
            }

            // 1. Fenced code block (``` or ~~~)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                let fence = trimmed.hasPrefix("```") ? "```" : "~~~"
                let langRaw = String(trimmed.dropFirst(fence.count)).trimmingCharacters(in: .whitespaces)
                let language = langRaw.isEmpty ? nil : langRaw
                index += 1
                var codeLines: [String] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    if candidate.hasPrefix(fence) {
                        index += 1
                        break
                    }
                    codeLines.append(lines[index])
                    index += 1
                }
                blocks.append(.codeBlock(id: makeId(), language: language, code: codeLines.joined(separator: "\n")))
                continue
            }

            // 2. Horizontal rule (---, ***, ___)
            if isHorizontalRule(trimmed) {
                blocks.append(.horizontalRule(id: makeId()))
                index += 1
                continue
            }

            // 3. ATX Heading (#, ##, ###, ####)
            if let heading = parseHeading(trimmed) {
                blocks.append(.heading(id: makeId(), level: heading.level, text: heading.text))
                index += 1
                continue
            }

            // 4. Pipe Table (header + separator row)
            if index + 1 < lines.count,
               let alignments = parseTableSeparatorRow(lines[index + 1]),
               let headerCells = parseTableRow(rawLine),
               !headerCells.isEmpty {
                let columnCount = max(headerCells.count, alignments.count)
                let paddedHeaders = padCells(headerCells, to: columnCount)
                let paddedAlignments = padAlignments(alignments, to: columnCount)
                index += 2
                var rows: [[String]] = []
                while index < lines.count {
                    let rowTrimmed = lines[index].trimmingCharacters(in: .whitespaces)
                    if rowTrimmed.isEmpty || !rowTrimmed.contains("|") {
                        break
                    }
                    guard let cells = parseTableRow(lines[index]), !cells.isEmpty else {
                        break
                    }
                    rows.append(padCells(cells, to: columnCount))
                    index += 1
                }
                blocks.append(.table(id: makeId(), headers: paddedHeaders, alignments: paddedAlignments, rows: rows))
                continue
            }

            // 5. Blockquote (> ...)
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    if candidate.hasPrefix(">") {
                        var stripped = String(candidate.dropFirst())
                        if stripped.hasPrefix(" ") {
                            stripped = String(stripped.dropFirst())
                        }
                        quoteLines.append(stripped)
                        index += 1
                    } else {
                        break
                    }
                }
                blocks.append(.blockquote(id: makeId(), text: quoteLines.joined(separator: "\n")))
                continue
            }

            // 6. Unordered bullet list (- , * , + , • )
            if parseBulletLine(rawLine) != nil {
                var items: [MarkdownListItem] = []
                var itemId = 0
                while index < lines.count {
                    if let parsed = parseBulletLine(lines[index]) {
                        items.append(MarkdownListItem(id: itemId, indent: parsed.indent, marker: "•", text: parsed.text))
                        itemId += 1
                        index += 1
                    } else if !lines[index].trimmingCharacters(in: .whitespaces).isEmpty,
                              lines[index].hasPrefix("  "),
                              !items.isEmpty,
                              parseOrderedLine(lines[index]) == nil {
                        let last = items.removeLast()
                        let continuation = lines[index].trimmingCharacters(in: .whitespaces)
                        items.append(MarkdownListItem(id: last.id, indent: last.indent, marker: last.marker, text: "\(last.text) \(continuation)"))
                        index += 1
                    } else {
                        break
                    }
                }
                blocks.append(.bulletList(id: makeId(), items: items))
                continue
            }

            // 7. Ordered list (1. , 2. , 1) )
            if parseOrderedLine(rawLine) != nil {
                var items: [MarkdownListItem] = []
                var itemId = 0
                while index < lines.count {
                    if let parsed = parseOrderedLine(lines[index]) {
                        items.append(MarkdownListItem(id: itemId, indent: parsed.indent, marker: parsed.marker, text: parsed.text))
                        itemId += 1
                        index += 1
                    } else if !lines[index].trimmingCharacters(in: .whitespaces).isEmpty,
                              lines[index].hasPrefix("  "),
                              !items.isEmpty,
                              parseBulletLine(lines[index]) == nil {
                        let last = items.removeLast()
                        let continuation = lines[index].trimmingCharacters(in: .whitespaces)
                        items.append(MarkdownListItem(id: last.id, indent: last.indent, marker: last.marker, text: "\(last.text) \(continuation)"))
                        index += 1
                    } else {
                        break
                    }
                }
                blocks.append(.orderedList(id: makeId(), items: items))
                continue
            }

            // 8. Paragraph (collect until blank line or next structural block)
            var paragraphLines: [String] = [trimmed]
            index += 1
            while index < lines.count {
                let nextRaw = lines[index]
                let nextTrimmed = nextRaw.trimmingCharacters(in: .whitespaces)
                if nextTrimmed.isEmpty {
                    break
                }
                if nextTrimmed.hasPrefix("```") ||
                    nextTrimmed.hasPrefix("~~~") ||
                    isHorizontalRule(nextTrimmed) ||
                    parseHeading(nextTrimmed) != nil ||
                    nextTrimmed.hasPrefix(">") ||
                    parseBulletLine(nextRaw) != nil ||
                    parseOrderedLine(nextRaw) != nil {
                    break
                }
                if index + 1 < lines.count,
                   parseTableSeparatorRow(lines[index + 1]) != nil,
                   parseTableRow(nextRaw) != nil {
                    break
                }
                paragraphLines.append(nextTrimmed)
                index += 1
            }
            blocks.append(.paragraph(id: makeId(), text: paragraphLines.joined(separator: "\n")))
        }

        return blocks
    }

    // MARK: - Line Helpers

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        let compact = trimmed.replacingOccurrences(of: " ", with: "")
        guard compact.count >= 3 else { return false }
        let chars = Set(compact)
        return chars.count == 1 && (chars.contains("-") || chars.contains("*") || chars.contains("_"))
    }

    private static func parseHeading(_ trimmed: String) -> (level: Int, text: String)? {
        var hashes = 0
        for ch in trimmed {
            if ch == "#" {
                hashes += 1
            } else {
                break
            }
        }
        guard (1...6).contains(hashes) else { return nil }
        let rest = trimmed.dropFirst(hashes)
        guard rest.first == " " else { return nil }
        let text = String(rest.dropFirst()).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (min(hashes, 4), text)
    }

    private static func leadingIndentLevel(for rawLine: String) -> (indent: Int, rest: Substring) {
        var spaces = 0
        var idx = rawLine.startIndex
        while idx < rawLine.endIndex {
            let ch = rawLine[idx]
            if ch == " " {
                spaces += 1
            } else if ch == "\t" {
                spaces += 2
            } else {
                break
            }
            idx = rawLine.index(after: idx)
        }
        return (min(spaces / 2, 3), rawLine[idx...])
    }

    private static func parseBulletLine(_ rawLine: String) -> (indent: Int, text: String)? {
        let (indent, rest) = leadingIndentLevel(for: rawLine)
        guard let first = rest.first,
              (first == "-" || first == "*" || first == "+" || first == "•") else {
            return nil
        }
        let afterMarker = rest.dropFirst()
        guard afterMarker.first == " " else { return nil }
        let text = String(afterMarker.dropFirst()).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (indent, text)
    }

    private static func parseOrderedLine(_ rawLine: String) -> (indent: Int, marker: String, text: String)? {
        let (indent, rest) = leadingIndentLevel(for: rawLine)
        var idx = rest.startIndex
        var digits = ""
        while idx < rest.endIndex, rest[idx].isNumber {
            digits.append(rest[idx])
            idx = rest.index(after: idx)
        }
        guard !digits.isEmpty, idx < rest.endIndex else { return nil }
        let delimiter = rest[idx]
        guard delimiter == "." || delimiter == ")" else { return nil }
        let afterDelim = rest.index(after: idx)
        guard afterDelim < rest.endIndex, rest[afterDelim] == " " else { return nil }
        let text = String(rest[rest.index(after: afterDelim)...]).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (indent, "\(digits).", text)
    }

    private static func parseTableRow(_ rawLine: String) -> [String]? {
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("|") else { return nil }
        var body = trimmed
        if body.hasPrefix("|") {
            body = String(body.dropFirst())
        }
        if body.hasSuffix("|") && !body.hasSuffix("\\|") {
            body = String(body.dropLast())
        }
        var cells: [String] = []
        var current = ""
        var escaped = false
        for ch in body {
            if escaped {
                current.append(ch)
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else if ch == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        guard cells.count >= 2 else { return nil }
        return cells
    }

    private static func parseTableSeparatorRow(_ rawLine: String) -> [MarkdownTableAlignment]? {
        guard let cells = parseTableRow(rawLine), !cells.isEmpty else { return nil }
        var alignments: [MarkdownTableAlignment] = []
        for cell in cells {
            let compact = cell.replacingOccurrences(of: " ", with: "")
            guard compact.count >= 3 else { return nil }
            let startsColon = compact.hasPrefix(":")
            let endsColon = compact.hasSuffix(":")
            var inner = compact
            if startsColon { inner = String(inner.dropFirst()) }
            if endsColon { inner = String(inner.dropLast()) }
            guard !inner.isEmpty, inner.allSatisfy({ $0 == "-" }) else { return nil }
            if startsColon && endsColon {
                alignments.append(.center)
            } else if endsColon {
                alignments.append(.trailing)
            } else {
                alignments.append(.leading)
            }
        }
        return alignments
    }

    private static func padCells(_ cells: [String], to count: Int) -> [String] {
        if cells.count >= count {
            return Array(cells.prefix(count))
        }
        return cells + Array(repeating: "", count: count - cells.count)
    }

    private static func padAlignments(_ alignments: [MarkdownTableAlignment], to count: Int) -> [MarkdownTableAlignment] {
        if alignments.count >= count {
            return Array(alignments.prefix(count))
        }
        return alignments + Array(repeating: .leading, count: count - alignments.count)
    }
}
