import SwiftUI
import DailyReadingCore

public struct VocabularyFiveCardView: View {
    public let entry: ReadingEntryDTO
    public let store: CurriculumStore

    public init(entry: ReadingEntryDTO, store: CurriculumStore) {
        self.entry = entry
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("5 Words to Keep", systemImage: "character.book.closed.fill")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text("\(entry.vocabulary.filter { $0.mastered == true }.count)/5 Mastered")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.mutedInk)
            }

            ForEach(entry.vocabulary) { item in
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(item.word)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(palette.primaryInk)
                            Text(item.partOfSpeech)
                                .font(.caption.italic())
                                .foregroundStyle(palette.accent)
                        }
                        Text(item.definition)
                            .font(.footnote)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 6)

                    Button {
                        let nextGrade: VocabReviewGrade = (item.mastered == true) ? .again : .mastered
                        store.gradeVocabReview(dayNumber: entry.dayNumber, word: item.word, grade: nextGrade)
                    } label: {
                        Image(systemName: (item.mastered == true) ? "checkmark.circle.fill" : "circle")
                            .font(.body)
                            .foregroundStyle((item.mastered == true) ? palette.success : palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                    .help((item.mastered == true) ? "Marked mastered in Vocabulary Bank" : "Mark as mastered")
                }
                .padding(12)
                .background(palette.subtleSurface.opacity(0.65))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(18)
        .literaryCard(palette: palette)
        .accessibilityIdentifier("five_words_card")
    }
}

public struct AuthorBackgroundCardView: View {
    public let entry: ReadingEntryDTO
    public let palette: ThemePalette

    public init(entry: ReadingEntryDTO, palette: ThemePalette) {
        self.entry = entry
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Author & Seminar Context", systemImage: "graduationcap.fill")
                .font(LiteraryTypography.sectionHeadingFont(size: 18))
                .foregroundStyle(palette.primaryInk)

            ForEach(entry.authorBackground) { section in
                VStack(alignment: .leading, spacing: 4) {
                    Text(section.heading)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text(section.body)
                        .font(.footnote)
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette)
    }
}

public struct OpenQuestionReflectionCardView: View {
    public let entry: ReadingEntryDTO
    public let store: CurriculumStore

    @State private var isExpanded: Bool = false
    @State private var draftReflection: String = ""
    @State private var savedConfirmation: Bool = false

    public init(entry: ReadingEntryDTO, store: CurriculumStore) {
        self.entry = entry
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Open Question to Sit With", systemImage: "sparkles")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text("No reply needed.")
                    .font(.caption.italic())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.subtleSurface)
                    .foregroundStyle(palette.secondaryInk)
                    .clipShape(Capsule())
            }

            Text("“\(entry.openQuestion)”")
                .font(LiteraryTypography.passageFont(family: store.preferences.fontFamily, size: 17, italic: true))
                .foregroundStyle(palette.primaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)

            DisclosureGroup(isExpanded: $isExpanded) {
                VStack(alignment: .leading, spacing: 10) {
                    TextEditor(text: $draftReflection)
                        .font(.footnote)
                        .frame(minHeight: 84)
                        .padding(8)
                        .scrollContentBackground(.hidden)
                        .background(palette.subtleSurface.opacity(0.75))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    HStack(spacing: 8) {
                        if savedConfirmation {
                            Label("Reflection archived", systemImage: "checkmark")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(palette.success)
                        }
                        Spacer()
                        Button {
                            Task {
                                await store.requestReflectionCritique(
                                    dayNumber: entry.dayNumber,
                                    reflectionText: draftReflection
                                )
                            }
                        } label: {
                            if store.isCritiquingReflectionByDay[entry.dayNumber] == true {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Label("Ask Gemini Feedback", systemImage: "sparkles")
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(
                            draftReflection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                            (store.isCritiquingReflectionByDay[entry.dayNumber] ?? false)
                        )
                        .accessibilityIdentifier("ask_gemini_reflection_button")

                        Button("Save Note") {
                            store.savePersonalReflection(dayNumber: entry.dayNumber, reflection: draftReflection)
                            savedConfirmation = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.accent)
                        .controlSize(.small)
                    }

                    if let critique = store.reflectionCritiqueByDay[entry.dayNumber] {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Label("Gemini Seminar Critique", systemImage: "sparkles")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.accent)
                                Spacer()
                                Text(critique.modelUsed)
                                    .font(.caption2)
                                    .foregroundStyle(palette.mutedInk)
                                CopyMarkdownButton(text: critique.text, palette: palette)
                            }
                            RichMarkdownView(
                                markdown: critique.text,
                                palette: palette,
                                baseFontSize: 13
                            )

                            if !critique.citations.isEmpty {
                                ForEach(critique.citations.prefix(3)) { source in
                                    if let url = URL(string: source.uri) {
                                        Link(destination: url) {
                                            Label(source.title, systemImage: "link")
                                                .font(.caption2)
                                                .lineLimit(1)
                                        }
                                        .foregroundStyle(palette.accent)
                                    }
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.subtleSurface.opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else if let error = store.tutorErrorByDay[entry.dayNumber], !error.isEmpty {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(palette.warning)
                    }
                }
                .padding(.top, 8)
            } label: {
                Text(
                    (entry.personalReflection?.isEmpty == false)
                        ? "View or Edit Private Margin Note"
                        : "Jot an Optional Private Thought (Never Required)"
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.accent)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette)
        .onAppear {
            draftReflection = entry.personalReflection ?? ""
            isExpanded = !(entry.personalReflection ?? "").isEmpty
        }
        .onChange(of: entry.dayNumber) { _, _ in
            draftReflection = entry.personalReflection ?? ""
            savedConfirmation = false
            isExpanded = !(entry.personalReflection ?? "").isEmpty
        }
        .accessibilityIdentifier("open_question_card")
    }
}
