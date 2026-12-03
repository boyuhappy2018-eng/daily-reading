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
    @Binding public var isFocusMode: Bool

    @State private var showInspector: Bool = true
    @State private var inspectorTab: InspectorStudyTab = .quiz
    @State private var savedInspectorBeforeFocus: Bool = true

    public init(
        dayNumber: Int,
        store: CurriculumStore,
        allowRightInspector: Bool = false,
        isFocusMode: Binding<Bool> = .constant(false)
    ) {
        self.dayNumber = dayNumber
        self.store = store
        self.allowRightInspector = allowRightInspector
        self._isFocusMode = isFocusMode
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var resolvedEntry: ReadingEntryDTO? {
        store.readings.first { $0.dayNumber == dayNumber } ?? store.primaryTodayReading
    }

    private var activeColumnMaxWidth: CGFloat {
        let base = isFocusMode
            ? store.preferences.readingColumnWidth.focusMaxWidth
            : store.preferences.readingColumnWidth.normalMaxWidth
        return CGFloat(base)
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
        .onChange(of: isFocusMode) { _, nowFocused in
            if nowFocused {
                savedInspectorBeforeFocus = showInspector
                showInspector = false
            } else {
                showInspector = savedInspectorBeforeFocus
            }
        }
    }

    @ViewBuilder
    private func readerBody(for entry: ReadingEntryDTO) -> some View {
        let contentScroll = ScrollView {
            VStack(alignment: .center, spacing: isFocusMode ? 30 : 26) {
                if isFocusMode {
                    HStack {
                        Label("Immersive Focus Reader", systemImage: "viewfinder")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                        Spacer()
                        HStack(spacing: 6) {
                            Button("A-") {
                                store.preferences.fontSizePoints = max(14, store.preferences.fontSizePoints - 1)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            Button("A+") {
                                store.preferences.fontSizePoints = min(28, store.preferences.fontSizePoints + 1)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    isFocusMode = false
                                }
                            } label: {
                                Label("Exit Focus", systemImage: "arrow.down.right.and.arrow.up.left")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(palette.accent)
                            .controlSize(.small)
                        }
                    }
                    .frame(maxWidth: activeColumnMaxWidth)
                }

                LiteraryPassageView(entry: entry, store: store, isFocusMode: isFocusMode)

                if !isFocusMode, let synthesis = entry.unitSynthesis {
                    UnitSynthesisCardView(
                        synthesis: synthesis,
                        stats: store.summaryStats,
                        palette: palette
                    )
                    .frame(maxWidth: activeColumnMaxWidth)
                }

                // When Focus Mode is active, keep only the pure reading passage & optional reflection card
                // so the reader enjoys a full-screen distraction-free book experience.
                if isFocusMode {
                    OpenQuestionReflectionCardView(entry: entry, store: store)
                        .frame(maxWidth: activeColumnMaxWidth)
                } else if !allowRightInspector || !showInspector {
                    VStack(alignment: .leading, spacing: 22) {
                        VocabularyFiveCardView(entry: entry, store: store)
                        AuthorBackgroundCardView(entry: entry, palette: palette)
                        OpenQuestionReflectionCardView(entry: entry, store: store)
                        QuickCheckQuizView(entry: entry, store: store)
                        GeminiSeminarTutorView(entry: entry, store: store)
                    }
                    .frame(maxWidth: activeColumnMaxWidth)
                } else {
                    OpenQuestionReflectionCardView(entry: entry, store: store)
                        .frame(maxWidth: activeColumnMaxWidth)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, isFocusMode ? 36 : 20)
            .padding(.vertical, isFocusMode ? 28 : 24)
        }
        .navigationTitle("Day \(entry.dayNumber) · \(entry.author)")
        .inlineNavigationBarIfIOS()
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isFocusMode.toggle()
                    }
                } label: {
                    Label(
                        isFocusMode ? "Exit Focus" : "Focus Mode",
                        systemImage: isFocusMode
                            ? "arrow.down.right.and.arrow.up.left"
                            : "arrow.up.left.and.arrow.down.right"
                    )
                }
                .help("Immersive Focus Reader (Cmd+Shift+F) — Hides both sidebars and expands the passage")
                .accessibilityIdentifier("toggle_focus_mode_button")

                if allowRightInspector && !isFocusMode {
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
