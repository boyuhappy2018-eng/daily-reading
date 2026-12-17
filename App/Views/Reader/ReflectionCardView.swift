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

    private var scale: Double {
        store.preferences.globalFontScale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: LiteraryTypography.scaled(14, by: scale)) {
            HStack {
                Label("5 Words to Keep", systemImage: "character.book.closed.fill")
                    .font(LiteraryTypography.uiFont(17, weight: .semibold, design: .serif, scale: scale))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text("\(entry.vocabulary.filter { $0.mastered == true }.count)/5 Mastered")
                    .font(LiteraryTypography.uiFont(11.5, weight: .medium, scale: scale))
                    .foregroundStyle(palette.mutedInk)
            }

            ForEach(entry.vocabulary) { item in
                HStack(alignment: .top, spacing: LiteraryTypography.scaled(12, by: scale)) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(item.word)
                                .font(LiteraryTypography.uiFont(14, weight: .bold, scale: scale))
                                .foregroundStyle(palette.primaryInk)
                            Text(item.partOfSpeech)
                                .font(LiteraryTypography.uiFont(11.5, scale: scale).italic())
                                .foregroundStyle(palette.accent)
                        }
                        Text(item.definition)
                            .font(LiteraryTypography.uiFont(12.5, scale: scale))
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 6)

                    Button {
                        let nextGrade: VocabReviewGrade = (item.mastered == true) ? .again : .mastered
                        store.gradeVocabReview(dayNumber: entry.dayNumber, word: item.word, grade: nextGrade)
                    } label: {
                        Image(systemName: (item.mastered == true) ? "checkmark.circle.fill" : "circle")
                            .font(LiteraryTypography.uiFont(15, scale: scale))
                            .foregroundStyle((item.mastered == true) ? palette.success : palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                    .help((item.mastered == true) ? "Marked mastered in Vocabulary Bank" : "Mark as mastered")
                }
                .padding(LiteraryTypography.scaled(12, by: scale))
                .background(palette.subtleSurface.opacity(0.65))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(LiteraryTypography.scaled(16, by: scale))
        .literaryCard(palette: palette)
        .accessibilityIdentifier("five_words_card")
    }
}

public struct AuthorBackgroundCardView: View {
    public let entry: ReadingEntryDTO
    public let palette: ThemePalette

    @Environment(\.uiFontScale) private var scale

    public init(entry: ReadingEntryDTO, palette: ThemePalette) {
        self.entry = entry
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: LiteraryTypography.scaled(14, by: scale)) {
            Label("Author & Seminar Context", systemImage: "graduationcap.fill")
                .font(LiteraryTypography.uiFont(17, weight: .semibold, design: .serif, scale: scale))
                .foregroundStyle(palette.primaryInk)

            ForEach(entry.authorBackground) { section in
                VStack(alignment: .leading, spacing: 4) {
                    Text(section.heading)
                        .font(LiteraryTypography.uiFont(13.5, weight: .semibold, scale: scale))
                        .foregroundStyle(palette.accent)
                    Text(section.body)
                        .font(LiteraryTypography.uiFont(12.5, scale: scale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(LiteraryTypography.scaled(16, by: scale))
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette)
    }
}

public struct OpenQuestionReflectionCardView: View {
    public let entry: ReadingEntryDTO
    public let store: CurriculumStore

    @State private var isExpanded: Bool = false
    private var draftKey: String { store.reflectionDraftPrefix + String(entry.dayNumber) }
    private var draftReflection: String {
        (store.syncMode == .inMemoryTesting ? nil : UserDefaults.standard.string(forKey: draftKey)) ?? entry.personalReflection ?? ""
    }
    @State private var typed: String = ""
    @State private var savedConfirmation: Bool = false

    public init(entry: ReadingEntryDTO, store: CurriculumStore) {
        self.entry = entry
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var scale: Double {
        store.preferences.globalFontScale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: LiteraryTypography.scaled(12, by: scale)) {
            HStack {
                Label("Open Question to Sit With", systemImage: "sparkles")
                    .font(LiteraryTypography.uiFont(17, weight: .semibold, design: .serif, scale: scale))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text("No reply needed.")
                    .font(LiteraryTypography.uiFont(11, scale: scale).italic())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.subtleSurface)
                    .foregroundStyle(palette.secondaryInk)
                    .clipShape(Capsule())
            }

            Text("“\(entry.openQuestion)”")
                .font(LiteraryTypography.passageFont(family: store.preferences.fontFamily, size: 17 * scale, italic: true))
                .foregroundStyle(palette.primaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)

            DisclosureGroup(isExpanded: $isExpanded) {
                VStack(alignment: .leading, spacing: 10) {
                    TextEditor(text: Binding(get: { typed }, set: { text in
                        typed = text
                        savedConfirmation = false
                        if store.syncMode != .inMemoryTesting { UserDefaults.standard.set(text, forKey: draftKey) }
                    }))
                        .font(LiteraryTypography.uiFont(12.5, scale: scale))
                        .frame(minHeight: LiteraryTypography.scaled(84, by: scale))
                        .padding(8)
                        .scrollContentBackground(.hidden)
                        .background(palette.subtleSurface.opacity(0.75))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    HStack(spacing: 8) {
                        if savedConfirmation {
                            Label("Reflection archived", systemImage: "checkmark")
                                .font(LiteraryTypography.uiFont(11.5, weight: .medium, scale: scale))
                                .foregroundStyle(palette.success)
                        }
                        Spacer()
                        Button {
                            Task {
                                await store.requestReflectionCritique(
                                    dayNumber: entry.dayNumber,
                                    reflectionText: typed
                                )
                            }
                        } label: {
                            if store.isCritiquingReflectionByDay[entry.dayNumber] == true {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Label("Ask for feedback", systemImage: "sparkles")
                                    .font(LiteraryTypography.uiFont(12, weight: .medium, scale: scale))
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(
                            typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                            (store.isCritiquingReflectionByDay[entry.dayNumber] ?? false)
                        )
                        .accessibilityIdentifier("ask_gemini_reflection_button")

                        Button("Save Note") {
                            guard store.savePersonalReflection(dayNumber: entry.dayNumber, reflection: typed) else { return }
                            if store.syncMode != .inMemoryTesting { UserDefaults.standard.removeObject(forKey: draftKey) }
                            savedConfirmation = true
                        }
                        .font(LiteraryTypography.uiFont(12, weight: .semibold, scale: scale))
                        .buttonStyle(.borderedProminent)
                        .tint(palette.accent)
                        .controlSize(.small)
                    }

                    if let critique = store.reflectionCritiqueByDay[entry.dayNumber] {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Label("Seminar Critique", systemImage: "sparkles")
                                    .font(LiteraryTypography.uiFont(12, weight: .bold, scale: scale))
                                    .foregroundStyle(palette.accent)
                                Spacer()
                                Text(critique.modelUsed)
                                    .font(LiteraryTypography.uiFont(10.5, scale: scale))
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
                                                .font(LiteraryTypography.uiFont(11, scale: scale))
                                                .lineLimit(1)
                                        }
                                        .foregroundStyle(palette.accent)
                                    }
                                }
                            }
                        }
                        .padding(LiteraryTypography.scaled(12, by: scale))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.subtleSurface.opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else if let error = store.tutorErrorByDay[entry.dayNumber], !error.isEmpty {
                        Text(error)
                            .font(LiteraryTypography.uiFont(12, scale: scale))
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
                .font(LiteraryTypography.uiFont(12, weight: .medium, scale: scale))
                .foregroundStyle(palette.accent)
            }
        }
        .padding(LiteraryTypography.scaled(16, by: scale))
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette)
        .onAppear {
            typed = draftReflection
            isExpanded = !typed.isEmpty
        }
        .onChange(of: draftKey) { _, _ in
            typed = draftReflection
            savedConfirmation = false
            isExpanded = !typed.isEmpty
        }
        .accessibilityIdentifier("open_question_card")
    }
}
