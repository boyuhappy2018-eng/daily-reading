import SwiftUI
import DailyReadingCore

public struct LiteraryPassageView: View {
    public let entry: ReadingEntryDTO
    public let store: CurriculumStore
    public var isFocusMode: Bool

    public init(entry: ReadingEntryDTO, store: CurriculumStore, isFocusMode: Bool = false) {
        self.entry = entry
        self.store = store
        self.isFocusMode = isFocusMode
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var layout: PassageRenderLayout {
        PassageLayoutEngine.buildLayout(for: entry, preferences: store.preferences)
    }

    private var maxColumnWidth: CGFloat {
        let base = isFocusMode
            ? store.preferences.readingColumnWidth.focusMaxWidth
            : store.preferences.readingColumnWidth.normalMaxWidth
        return CGFloat(base)
    }

    private var effectivePassageFontSize: Double {
        let focusBonus = isFocusMode ? 2.0 : 0.0
        return (store.preferences.fontSizePoints + focusBonus) * store.preferences.globalFontScale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: isFocusMode ? 28 : 24) {
            metadataHeader
            if !store.preferences.minimalistMode && !isFocusMode {
                readerTypographyToolbar
            }

            // Strict Section 3 Rule 5: Show ONLY when `isExcerpt == true`; omit completely when `false`
            if layout.shouldShowExcerptContext, let contextText = layout.excerptContextText {
                excerptContextCallout(contextText)
                    .accessibilityIdentifier("excerpt_context_banner")
            }

            verbatimPassageCard

            if !isFocusMode, let surrounding = entry.surroundingSummary, !surrounding.isEmpty {
                surroundingSummaryCard(surrounding)
            }
        }
        .frame(maxWidth: maxColumnWidth, alignment: .leading)
    }

    private var metadataHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("DAY \(entry.dayNumber)")
                    .font(.caption.weight(.bold))
                    .tracking(1.2)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(palette.accentSoftFill)
                    .foregroundStyle(palette.accent)
                    .clipShape(Capsule())

                Text(entry.unitTheme)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)

                Spacer(minLength: 4)

                Label(entry.estimatedMinutes, systemImage: "clock")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)

                if entry.completed {
                    Label(entry.score.map { "\($0)/3" } ?? "Done", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.success)
                        .accessibilityIdentifier("reading_completed_badge")
                }
            }

            Text(entry.workTitle)
                .font(LiteraryTypography.displayTitleFont(size: 30))
                .foregroundStyle(palette.primaryInk)
                .fixedSize(horizontal: false, vertical: true)

            Text(entry.excerptLabel)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.secondaryInk)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.author)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Text("·")
                        .foregroundStyle(palette.mutedInk)
                    Text(entry.year)
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                }

                if let translator = entry.translator, !translator.isEmpty {
                    Text("Translated by \(translator)")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }

                if let url = URL(string: entry.sourceURL) {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Image(systemName: "book.closed")
                            Text("Edition Source: \(entry.sourceLabel)")
                            Image(systemName: "arrow.up.right.square")
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.accent)
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    private var readerTypographyToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                // Theme Switcher: Paper / Sepia / Dark
                HStack(spacing: 4) {
                    ForEach(ReaderTheme.allCases) { theme in
                        let isSelected = (store.preferences.theme == theme)
                        Button {
                            store.preferences.theme = theme
                        } label: {
                            Text(theme.rawValue)
                                .font(.caption.weight(isSelected ? .bold : .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(isSelected ? palette.accent : palette.subtleSurface)
                                .foregroundStyle(isSelected ? Color.white : palette.primaryInk)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("theme_button_\(theme.rawValue.lowercased())")
                    }
                }

                Divider().frame(height: 18)

                // Serif Font Picker
                Menu {
                    ForEach(ReaderFontFamily.allCases) { family in
                        Button {
                            store.preferences.fontFamily = family
                        } label: {
                            HStack {
                                Text(family.rawValue)
                                if store.preferences.fontFamily == family {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label(store.preferences.fontFamily.rawValue, systemImage: "textformat")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.subtleSurface)
                        .foregroundStyle(palette.primaryInk)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                // Font Size Controls
                HStack(spacing: 6) {
                    Button {
                        store.preferences.fontSizePoints = max(14, store.preferences.fontSizePoints - 1)
                    } label: {
                        Text("A−")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(palette.subtleSurface)
                            .foregroundStyle(palette.primaryInk)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.preferences.fontSizePoints = min(26, store.preferences.fontSizePoints + 1)
                    } label: {
                        Text("A+")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(palette.subtleSurface)
                            .foregroundStyle(palette.primaryInk)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func excerptContextCallout(_ contextText: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 3)
                .clipShape(Capsule())

            VStack(alignment: .leading, spacing: 4) {
                Text("CONTEXT IN THE WORK")
                    .font(.caption2.weight(.bold))
                    .tracking(1.0)
                    .foregroundStyle(palette.accent)

                Text(contextText)
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.subtleSurface.opacity(0.75))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var verbatimPassageCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(layout.blocks) { block in
                VStack(alignment: .leading, spacing: 0) {
                    if let speaker = block.speaker, !speaker.isEmpty {
                        Text(speaker.uppercased())
                            .font(.caption.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(palette.accent)
                            .padding(.bottom, 6)
                    }

                    VStack(alignment: .leading, spacing: store.preferences.lineSpacingPoints) {
                        ForEach(block.lines) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                if store.preferences.showLineNumbersForVerse && block.type != .proseParagraph {
                                    Text(line.globalVerseLineNumber.map(String.init) ?? "")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(palette.mutedInk)
                                        .frame(width: 22, alignment: .trailing)
                                }

                                Text(line.text)
                                    .font(
                                        LiteraryTypography.passageFont(
                                            family: store.preferences.fontFamily,
                                            size: effectivePassageFontSize
                                        )
                                    )
                                    .foregroundStyle(palette.primaryInk)
                                    .lineSpacing(block.type == .proseParagraph ? store.preferences.lineSpacingPoints : 2)
                                    .padding(.leading, line.indentPoints)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .padding(.leading, block.showsVerseAccentBar ? 12 : 0)
                    .overlay(alignment: .leading) {
                        if block.showsVerseAccentBar {
                            Rectangle()
                                .fill(palette.borderHairline)
                                .frame(width: 2)
                        }
                    }
                }
                // Explicit blank-line stanza separation: NEVER collapses stanzas into one block!
                .padding(.bottom, block.bottomStanzaSpacingPoints)
                .accessibilityIdentifier("passage_block_\(block.blockIndex)")
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette, cornerRadius: 16)
        .accessibilityIdentifier("literary_passage_container")
    }

    private func surroundingSummaryCard(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Surrounding Argument in the Edition", systemImage: "text.book.closed")
                .font(.caption.weight(.bold))
                .tracking(0.6)
                .foregroundStyle(palette.secondaryInk)

            ForEach(Array(items.enumerated()), id: \.offset) { _, bullet in
                HStack(alignment: .top, spacing: 8) {
                    Text("•")
                        .foregroundStyle(palette.accent)
                    Text(bullet)
                        .font(.footnote)
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette, cornerRadius: 12)
    }
}
