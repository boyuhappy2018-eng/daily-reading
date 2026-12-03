import SwiftUI
import DailyReadingCore

private enum InspectorStudyTab: String, CaseIterable, Identifiable {
    case quiz = "Quiz"
    case vocabulary = "5 Words"
    case tutor = "Gemini"
    case context = "Context"

    var id: String { rawValue }
}

public struct ReadingDetailView: View {
    public let dayNumber: Int
    public let store: CurriculumStore
    public var allowRightInspector: Bool

    @State private var showInspector: Bool = true
    @State private var inspectorTab: InspectorStudyTab = .quiz

    public init(dayNumber: Int, store: CurriculumStore, allowRightInspector: Bool = false) {
        self.dayNumber = dayNumber
        self.store = store
        self.allowRightInspector = allowRightInspector
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var resolvedEntry: ReadingEntryDTO? {
        store.readings.first { $0.dayNumber == dayNumber } ?? store.primaryTodayReading
    }

    public var body: some View {
        Group {
            if let entry = resolvedEntry {
                readerBody(for: entry)
            } else {
                ContentUnavailableView(
                    "Select a Canonical Reading",
                    systemImage: "book.pages",
                    description: Text("Choose any day from Unit 1 in the sidebar or Today feed.")
                )
            }
        }
        .background(palette.canvasBackground.ignoresSafeArea())
    }

    @ViewBuilder
    private func readerBody(for entry: ReadingEntryDTO) -> some View {
        let contentScroll = ScrollView {
            VStack(alignment: .center, spacing: 26) {
                LiteraryPassageView(entry: entry, store: store)

                if let synthesis = entry.unitSynthesis {
                    UnitSynthesisCardView(
                        synthesis: synthesis,
                        stats: store.summaryStats,
                        palette: palette
                    )
                    .frame(maxWidth: 680)
                }

                // When not using the macOS/wide-screen right inspector (or when inspector is hidden),
                // render all study modules cleanly beneath the passage so nothing is ever hidden.
                if !allowRightInspector || !showInspector {
                    VStack(alignment: .leading, spacing: 22) {
                        VocabularyFiveCardView(entry: entry, store: store)
                        AuthorBackgroundCardView(entry: entry, palette: palette)
                        OpenQuestionReflectionCardView(entry: entry, store: store)
                        QuickCheckQuizView(entry: entry, store: store)
                        GeminiSeminarTutorView(entry: entry, store: store)
                    }
                    .frame(maxWidth: 680)
                } else {
                    OpenQuestionReflectionCardView(entry: entry, store: store)
                        .frame(maxWidth: 680)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
        .navigationTitle("Day \(entry.dayNumber) · \(entry.author)")
        .inlineNavigationBarIfIOS()
        .toolbar {
            if allowRightInspector {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showInspector.toggle()
                    } label: {
                        Label(
                            showInspector ? "Hide Study Inspector" : "Show Study Inspector",
                            systemImage: "sidebar.right"
                        )
                    }
                    .help("Toggle Right Study Inspector (Quiz, 5 Words, Gemini, Context)")
                }
            }
        }

        if allowRightInspector {
            contentScroll
                .inspector(isPresented: $showInspector) {
                    inspectorColumn(for: entry)
                        .inspectorColumnWidth(min: 310, ideal: 360, max: 430)
                }
        } else {
            contentScroll
        }
    }

    private func inspectorColumn(for entry: ReadingEntryDTO) -> some View {
        VStack(spacing: 0) {
            Picker("Study Module", selection: $inspectorTab) {
                ForEach(InspectorStudyTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(14)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch inspectorTab {
                    case .quiz:
                        QuickCheckQuizView(entry: entry, store: store) {
                            inspectorTab = .tutor
                        }
                    case .vocabulary:
                        VocabularyFiveCardView(entry: entry, store: store)
                    case .tutor:
                        GeminiSeminarTutorView(entry: entry, store: store)
                    case .context:
                        AuthorBackgroundCardView(entry: entry, palette: palette)
                        OpenQuestionReflectionCardView(entry: entry, store: store)
                    }
                }
                .padding(14)
            }
        }
        .background(palette.canvasBackground)
    }
}
