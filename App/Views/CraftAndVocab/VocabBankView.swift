import SwiftUI
import DailyReadingCore

public struct VocabBankView: View {
    public let store: CurriculumStore

    @State private var searchQuery: String = ""
    @State private var onlyUnmastered: Bool = false
    @State private var isFlashcardMode: Bool = false
    @State private var flashcardIndex: Int = 0
    @State private var isCardFlipped: Bool = false

    public init(store: CurriculumStore) {
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private func dayLabel(_ day: Int) -> String {
        store.readings.first { $0.dayNumber == day }?.studyLabel ?? "Day \(day)"
    }

    private var filteredItems: [EnrichedVocabItem] {
        VocabReviewEngine.filterVocabulary(
            items: store.flattenedVocabulary,
            query: searchQuery,
            onlyUnmastered: onlyUnmastered
        )
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                #if os(macOS)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(palette.mutedInk)
                    TextField("Search word, definition, or author", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(palette.mutedInk)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(palette.elevatedCard)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(palette.borderHairline, lineWidth: 1)
                )
                #endif

                controlsHeader

                if isFlashcardMode {
                    flashcardDeckSection
                } else {
                    vocabListSection
                }
            }
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(18)
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        #if os(iOS)
        .navigationTitle("Vocabulary Bank")
        .searchable(text: $searchQuery, prompt: "Search word, definition, or author")
        #endif
    }

    private var controlsHeader: some View {
        HStack(spacing: 12) {
            Picker("Display Mode", selection: $isFlashcardMode) {
                Text("Lexicon (\(filteredItems.count))").tag(false)
                Text("Flashcard Review").tag(true)
            }
            .pickerStyle(.segmented)

            Toggle("To Master Only", isOn: $onlyUnmastered)
                .font(.caption.weight(.medium))
                .toggleStyle(.button)
                .tint(palette.accent)
        }
    }

    @ViewBuilder
    private var flashcardDeckSection: some View {
        if filteredItems.isEmpty {
            ContentUnavailableView(
                "All Words Mastered!",
                systemImage: "laurel.leading",
                description: Text("Toggle off 'To Master Only' or clear search to review all 35+ words.")
            )
        } else {
            let safeIndex = min(max(0, flashcardIndex), filteredItems.count - 1)
            let current = filteredItems[safeIndex]

            VStack(spacing: 16) {
                Text("Card \(safeIndex + 1) of \(filteredItems.count) · \(dayLabel(current.dayNumber)) (\(current.author))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isCardFlipped.toggle()
                    }
                } label: {
                    VStack(spacing: 14) {
                        Text(current.word)
                            .font(LiteraryTypography.displayTitleFont(size: 32))
                            .foregroundStyle(palette.primaryInk)

                        Text(current.partOfSpeech)
                            .font(.subheadline.italic())
                            .foregroundStyle(palette.accent)

                        if isCardFlipped {
                            Divider().padding(.vertical, 4)
                            Text(current.definition)
                                .font(.body)
                                .foregroundStyle(palette.primaryInk)
                                .multilineTextAlignment(.center)
                            Text("From \(current.author), \(current.workTitle)")
                                .font(.caption)
                                .foregroundStyle(palette.mutedInk)
                        } else {
                            Text("Tap card to reveal concise definition")
                                .font(.caption)
                                .foregroundStyle(palette.mutedInk)
                                .padding(.top, 8)
                        }
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity, minHeight: 230)
                    .literaryCard(palette: palette, cornerRadius: 18)
                }
                .buttonStyle(.plain)

                HStack(spacing: 10) {
                    ForEach(VocabReviewGrade.allCases, id: \.self) { grade in
                        Button {
                            store.gradeVocabReview(dayNumber: current.dayNumber, word: current.word, grade: grade)
                            isCardFlipped = false
                            flashcardIndex = (safeIndex + 1) % max(1, filteredItems.count)
                        } label: {
                            Text(grade.rawValue)
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(grade == .mastered ? palette.success : (grade == .good ? palette.accent : palette.secondaryInk))
                    }
                }
            }
        }
    }

    private var vocabListSection: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(filteredItems) { item in
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(item.word)
                                .font(.headline)
                                .foregroundStyle(palette.primaryInk)
                            Text(item.partOfSpeech)
                                .font(.caption.italic())
                                .foregroundStyle(palette.accent)
                            Spacer()
                            Text("\(dayLabel(item.dayNumber)) · \(item.author)")
                                .font(.caption2)
                                .foregroundStyle(palette.mutedInk)
                        }
                        Text(item.definition)
                            .font(.subheadline)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)

                        if let nextRev = item.nextReviewDateBJT {
                            Text("Next spaced review: \(nextRev)")
                                .font(.caption2)
                                .foregroundStyle(palette.mutedInk)
                        }
                    }

                    Button {
                        let nextGrade: VocabReviewGrade = item.mastered ? .again : .mastered
                        store.gradeVocabReview(dayNumber: item.dayNumber, word: item.word, grade: nextGrade)
                    } label: {
                        Image(systemName: item.mastered ? "checkmark.seal.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(item.mastered ? palette.success : palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .literaryCard(palette: palette, cornerRadius: 12)
            }
        }
    }
}

public struct VocabAndCraftHubView: View {
    public let store: CurriculumStore
    @State private var segment: Int = 0

    public init(store: CurriculumStore) {
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $segment) {
                Text("Vocabulary Bank").tag(0)
                Text("Craft Deck").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(palette.canvasBackground)

            if segment == 0 {
                VocabBankView(store: store)
            } else {
                CraftDeckView(store: store)
            }
        }
        .navigationTitle("Vocab & Craft")
    }
}
