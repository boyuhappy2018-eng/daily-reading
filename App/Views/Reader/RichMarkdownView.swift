import SwiftUI
import DailyReadingCore

public struct RichMarkdownView: View {
    public let markdown: String
    public let palette: ThemePalette
    public let baseFontSize: Double

    @Environment(\.uiFontScale) private var uiFontScale
    @State private var measuredWidth: CGFloat = 0

    public init(
        markdown: String,
        palette: ThemePalette,
        baseFontSize: Double = 13.5
    ) {
        self.markdown = markdown
        self.palette = palette
        self.baseFontSize = baseFontSize
    }

    private var blocks: [MarkdownBlock] {
        MarkdownDocumentParser.parse(markdown)
    }

    private var scaledBaseSize: CGFloat {
        CGFloat(baseFontSize * uiFontScale)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: LiteraryTypography.scaled(10, by: uiFontScale)) {
            ForEach(blocks) { block in
                renderBlock(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear {
                        measuredWidth = proxy.size.width
                    }
                    .onChange(of: proxy.size.width) { _, newWidth in
                        measuredWidth = newWidth
                    }
            }
        )
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func renderBlock(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(_, let level, let text):
            inlineMarkdownText(text)
                .font(headingFont(for: level))
                .foregroundStyle(level <= 2 ? palette.primaryInk : palette.accent)
                .padding(.top, level <= 2 ? 6 : 4)
                .fixedSize(horizontal: false, vertical: true)

        case .paragraph(_, let text):
            inlineMarkdownText(text)
                .font(.system(size: scaledBaseSize, weight: .regular))
                .foregroundStyle(palette.primaryInk)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

        case .bulletList(_, let items):
            VStack(alignment: .leading, spacing: LiteraryTypography.scaled(6, by: uiFontScale)) {
                ForEach(items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(item.indent == 0 ? "•" : (item.indent == 1 ? "◦" : "▪"))
                            .font(.system(size: scaledBaseSize, weight: .bold))
                            .foregroundStyle(palette.accent)
                            .frame(width: LiteraryTypography.scaled(12, by: uiFontScale), alignment: .center)

                        inlineMarkdownText(item.text)
                            .font(.system(size: scaledBaseSize, weight: .regular))
                            .foregroundStyle(palette.primaryInk)
                            .lineSpacing(3.5)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, CGFloat(item.indent) * LiteraryTypography.scaled(16, by: uiFontScale))
                }
            }

        case .orderedList(_, let items):
            VStack(alignment: .leading, spacing: LiteraryTypography.scaled(6, by: uiFontScale)) {
                ForEach(items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(item.marker)
                            .font(.system(size: scaledBaseSize * 0.94, weight: .semibold).monospacedDigit())
                            .foregroundStyle(palette.accent)
                            .frame(minWidth: LiteraryTypography.scaled(20, by: uiFontScale), alignment: .trailing)

                        inlineMarkdownText(item.text)
                            .font(.system(size: scaledBaseSize, weight: .regular))
                            .foregroundStyle(palette.primaryInk)
                            .lineSpacing(3.5)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, CGFloat(item.indent) * LiteraryTypography.scaled(16, by: uiFontScale))
                }
            }

        case .blockquote(_, let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(palette.accent.opacity(0.75))
                    .frame(width: 3)

                inlineMarkdownText(text)
                    .font(.system(size: scaledBaseSize, weight: .regular, design: .serif).italic())
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, LiteraryTypography.scaled(10, by: uiFontScale))
            .padding(.vertical, LiteraryTypography.scaled(8, by: uiFontScale))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.accentSoftFill.opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

        case .horizontalRule:
            Divider()
                .overlay(palette.borderHairline.opacity(0.85))
                .padding(.vertical, 4)

        case .codeBlock(_, let language, let code):
            MarkdownCodeBlockCard(
                language: language,
                code: code,
                palette: palette,
                fontSize: scaledBaseSize * 0.9,
                maxWidth: measuredWidth > 0 ? measuredWidth : nil
            )

        case .table(_, let headers, let alignments, let rows):
            renderTable(headers: headers, alignments: alignments, rows: rows)
        }
    }

    @ViewBuilder
    private func renderTable(
        headers: [String],
        alignments: [MarkdownTableAlignment],
        rows: [[String]]
    ) -> some View {
        let colCount = max(1, headers.count)
        let canWrapInline = (colCount <= 3) || (measuredWidth > 0 && measuredWidth >= CGFloat(colCount) * 95)

        if canWrapInline {
            tableGrid(
                headers: headers,
                alignments: alignments,
                rows: rows,
                fixedCellMinWidth: nil
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 2)
        } else {
            let boundedWidth = measuredWidth > 0 ? measuredWidth : 280
            ScrollView(.horizontal, showsIndicators: true) {
                tableGrid(
                    headers: headers,
                    alignments: alignments,
                    rows: rows,
                    fixedCellMinWidth: 112
                )
            }
            .frame(width: boundedWidth, alignment: .leading)
            .clipped()
            .padding(.vertical, 2)
        }
    }

    private func tableGrid(
        headers: [String],
        alignments: [MarkdownTableAlignment],
        rows: [[String]],
        fixedCellMinWidth: CGFloat?
    ) -> some View {
        let hPad = LiteraryTypography.scaled(8, by: uiFontScale)
        let vPad = LiteraryTypography.scaled(7, by: uiFontScale)
        return Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(headers.enumerated()), id: \.offset) { colIndex, header in
                    let colAlign = colIndex < alignments.count ? alignments[colIndex] : .leading
                    inlineMarkdownText(header)
                        .font(.system(size: scaledBaseSize * 0.89, weight: .semibold))
                        .foregroundStyle(palette.primaryInk)
                        .multilineTextAlignment(textAlignment(for: colAlign))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(
                            minWidth: fixedCellMinWidth,
                            maxWidth: fixedCellMinWidth == nil ? .infinity : 190,
                            alignment: frameAlignment(for: colAlign)
                        )
                        .padding(.horizontal, hPad)
                        .padding(.vertical, vPad)
                        .background(palette.accentSoftFill)
                        .overlay(alignment: .trailing) {
                            if colIndex < headers.count - 1 {
                                Rectangle()
                                    .fill(palette.borderHairline.opacity(0.7))
                                    .frame(width: 1)
                            }
                        }
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(palette.borderHairline)
                    .frame(height: 1)
            }

            ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { colIndex, cell in
                        let colAlign = colIndex < alignments.count ? alignments[colIndex] : .leading
                        inlineMarkdownText(cell)
                            .font(.system(size: scaledBaseSize * 0.88, weight: .regular))
                            .foregroundStyle(palette.primaryInk)
                            .multilineTextAlignment(textAlignment(for: colAlign))
                            .lineSpacing(2.5)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(
                                minWidth: fixedCellMinWidth,
                                maxWidth: fixedCellMinWidth == nil ? .infinity : 190,
                                alignment: frameAlignment(for: colAlign)
                            )
                            .padding(.horizontal, hPad)
                            .padding(.vertical, vPad)
                            .background(rowIndex.isMultiple(of: 2) ? palette.elevatedCard.opacity(0.75) : palette.subtleSurface.opacity(0.45))
                            .overlay(alignment: .trailing) {
                                if colIndex < row.count - 1 {
                                    Rectangle()
                                        .fill(palette.borderHairline.opacity(0.55))
                                        .frame(width: 1)
                                }
                            }
                    }
                }
                .overlay(alignment: .bottom) {
                    if rowIndex < rows.count - 1 {
                        Rectangle()
                            .fill(palette.borderHairline.opacity(0.55))
                            .frame(height: 1)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(palette.borderHairline, lineWidth: 1)
        )
    }

    private func headingFont(for level: Int) -> Font {
        switch level {
        case 1:
            return .system(size: scaledBaseSize * 1.38, weight: .bold, design: .serif)
        case 2:
            return .system(size: scaledBaseSize * 1.22, weight: .bold, design: .serif)
        case 3:
            return .system(size: scaledBaseSize * 1.10, weight: .semibold, design: .serif)
        default:
            return .system(size: scaledBaseSize * 1.02, weight: .semibold)
        }
    }

    private func inlineMarkdownText(_ source: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let attributed = try? AttributedString(markdown: source, options: options) {
            return Text(attributed)
        }
        return Text(source)
    }

    private func frameAlignment(for alignment: MarkdownTableAlignment) -> Alignment {
        switch alignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    private func textAlignment(for alignment: MarkdownTableAlignment) -> TextAlignment {
        switch alignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }
}

private struct MarkdownCodeBlockCard: View {
    let language: String?
    let code: String
    let palette: ThemePalette
    let fontSize: CGFloat
    let maxWidth: CGFloat?

    @Environment(\.uiFontScale) private var uiFontScale
    @State private var copied: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text((language?.isEmpty == false ? language! : "Code").uppercased())
                    .font(LiteraryTypography.uiFont(10.5, weight: .semibold, scale: uiFontScale))
                    .foregroundStyle(palette.mutedInk)
                Spacer()
                Button {
                    ClipboardHelper.copyText(code)
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.6))
                        copied = false
                    }
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(LiteraryTypography.uiFont(11, weight: .medium, scale: uiFontScale))
                        .foregroundStyle(copied ? palette.success : palette.secondaryInk)
                }
                .buttonStyle(.plain)
            }

            let innerCodeWidth = maxWidth.map { max(160, $0 - LiteraryTypography.scaled(20, by: uiFontScale)) }
            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(.system(size: fontSize, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.primaryInk)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: true)
            }
            .frame(maxWidth: innerCodeWidth ?? .infinity, alignment: .leading)
            .clipped()
        }
        .padding(LiteraryTypography.scaled(10, by: uiFontScale))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.elevatedCard)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(palette.borderHairline, lineWidth: 1)
        )
    }
}

public struct CopyMarkdownButton: View {
    public let text: String
    public let palette: ThemePalette

    @Environment(\.uiFontScale) private var uiFontScale
    @State private var copied: Bool = false

    public init(text: String, palette: ThemePalette) {
        self.text = text
        self.palette = palette
    }

    public var body: some View {
        Button {
            ClipboardHelper.copyText(text)
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.8))
                copied = false
            }
        } label: {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: uiFontScale))
                .padding(.horizontal, LiteraryTypography.scaled(8, by: uiFontScale))
                .padding(.vertical, LiteraryTypography.scaled(3.5, by: uiFontScale))
                .background(copied ? palette.success.opacity(0.14) : palette.elevatedCard)
                .foregroundStyle(copied ? palette.success : palette.secondaryInk)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.borderHairline.opacity(0.8), lineWidth: 0.75)
                )
        }
        .buttonStyle(.plain)
        .help("Copy full response")
    }
}
