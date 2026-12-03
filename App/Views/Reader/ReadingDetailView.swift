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
    @State private var useTwoColumnInFocus: Bool = true
    @State private var isHoveringFocusPill: Bool = false
    @State private var narration = PassageNarrationService.shared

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
        if isFocusMode && useTwoColumnInFocus {
            return 1180
        }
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
        let contentScroll = ZStack(alignment: .topTrailing) {
            ScrollView {
                VStack(alignment: .center, spacing: isFocusMode ? 32 : 26) {
                    LiteraryPassageView(
                        entry: entry,
                        store: store,
                        isFocusMode: isFocusMode,
                        useTwoColumnSpread: useTwoColumnInFocus
                    )

                    if !isFocusMode, let synthesis = entry.unitSynthesis {
                        UnitSynthesisCardView(
                            synthesis: synthesis,
                            stats: store.summaryStats,
                            palette: palette
                        )
                        .frame(maxWidth: activeColumnMaxWidth)
                    }

                    // In Focus Mode, show ONLY the pure borderless passage (plus optional quiet reflection at bottom)
                    if isFocusMode {
                        OpenQuestionReflectionCardView(entry: entry, store: store)
                            .frame(maxWidth: 760)
                            .padding(.top, 16)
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
                .padding(.horizontal, isFocusMode ? 52 : 20)
                .padding(.top, isFocusMode ? 44 : 24)
                .padding(.bottom, 40)
            }

            if isFocusMode {
                floatingFocusControlsPill(for: entry)
                    .padding(.top, 14)
                    .padding(.trailing, 20)
            }
        }
        .navigationTitle(isFocusMode ? "" : "Day \(entry.dayNumber) · \(entry.author)")
        .inlineNavigationBarIfIOS()
        #if os(macOS)
        .toolbar(isFocusMode ? .hidden : .visible, for: .windowToolbar)
        #else
        .toolbar(isFocusMode ? .hidden : .visible, for: .navigationBar)
        #endif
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
                .help("Immersive Focus Reader (Cmd+Shift+F) — Borderless full-screen canvas with 2-column verse spread")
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
            let scale = store.preferences.globalFontScale
            let widthFactor = max(0.95, scale)
            contentScroll
                .inspector(isPresented: $showInspector) {
                    inspectorColumn(for: entry)
                        .inspectorColumnWidth(
                            min: LiteraryTypography.scaled(320, by: widthFactor),
                            ideal: LiteraryTypography.scaled(380, by: widthFactor),
                            max: LiteraryTypography.scaled(520, by: widthFactor)
                        )
                }
        } else {
            contentScroll
        }
    }

    private func floatingFocusControlsPill(for entry: ReadingEntryDTO) -> some View {
        let isPlayingThis = (narration.activeDayNumber == entry.dayNumber && narration.isPlaying)
        return HStack(spacing: 8) {
            Button {
                Task {
                    await narration.togglePlayPause(
                        entry: entry,
                        config: store.aiConfiguration,
                        voiceName: store.preferences.preferredNarrationVoice
                    )
                }
            } label: {
                Image(systemName: isPlayingThis ? "pause.fill" : "speaker.wave.2.fill")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.plain)
            .help("Listen with AI Studio Voice")

            Divider().frame(height: 12)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    useTwoColumnInFocus.toggle()
                }
            } label: {
                Image(systemName: useTwoColumnInFocus ? "rectangle.split.2x1" : "rectangle")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.plain)
            .help(useTwoColumnInFocus ? "Switch to Single Column" : "Switch to Two-Column Book Spread")

            Button("A-") {
                store.preferences.fontSizePoints = max(14, store.preferences.fontSizePoints - 1)
            }
            .font(.caption2.weight(.bold))
            .buttonStyle(.plain)

            Button("A+") {
                store.preferences.fontSizePoints = min(28, store.preferences.fontSizePoints + 1)
            }
            .font(.caption2.weight(.bold))
            .buttonStyle(.plain)

            Divider().frame(height: 12)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isFocusMode = false
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.caption2.weight(.bold))
                    Text("Exit")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(palette.accent)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.escape, modifiers: [])
        }
        .foregroundStyle(palette.primaryInk)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(palette.elevatedCard.opacity(isHoveringFocusPill ? 0.96 : 0.65))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(palette.borderHairline.opacity(0.6), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 3)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHoveringFocusPill = hovering
            }
        }
    }

    private func inspectorColumn(for entry: ReadingEntryDTO) -> some View {
        let scale = store.preferences.globalFontScale
        return VStack(spacing: 0) {
            HStack(spacing: LiteraryTypography.scaled(4, by: scale)) {
                ForEach(InspectorStudyTab.allCases) { tab in
                    let isSelected = (inspectorTab == tab)
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            inspectorTab = tab
                        }
                    } label: {
                        Text(tab.rawValue)
                            .font(LiteraryTypography.uiFont(12.5, weight: isSelected ? .semibold : .medium, scale: scale))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, LiteraryTypography.scaled(7, by: scale))
                            .padding(.horizontal, LiteraryTypography.scaled(6, by: scale))
                            .background(isSelected ? palette.elevatedCard : Color.clear)
                            .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .shadow(color: isSelected ? Color.black.opacity(0.06) : .clear, radius: 2, y: 1)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(LiteraryTypography.scaled(4, by: scale))
            .background(palette.subtleSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(LiteraryTypography.scaled(12, by: scale))

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: LiteraryTypography.scaled(18, by: scale)) {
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
                .padding(LiteraryTypography.scaled(14, by: scale))
            }
        }
        .background(palette.canvasBackground)
    }
}
