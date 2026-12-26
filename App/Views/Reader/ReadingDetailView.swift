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

    @State private var internalShowInspector: Bool = true
    public var externalShowInspector: Binding<Bool>? = nil
    @State private var inspectorTab: InspectorStudyTab = .quiz
    @State private var showFocusAI: Bool = false
    @State private var showStudySheet: Bool = false
    @State private var isOuterLandscape: Bool = true
    @State private var useTwoColumnInFocus: Bool = true
    @State private var isHoveringFocusPill: Bool = false
    @State private var narration = PassageNarrationService.shared

    @AppStorage("DailyReading.rightInspectorWidth.v1") private var storedInspectorWidth: Double = 390
    @AppStorage("DailyReading.focusAIWidth.v1") private var storedFocusAIWidth: Double = 420

    private var showInspector: Bool {
        get { externalShowInspector?.wrappedValue ?? internalShowInspector }
        nonmutating set {
            if let ext = externalShowInspector {
                ext.wrappedValue = newValue
            } else {
                internalShowInspector = newValue
            }
        }
    }

    public init(
        dayNumber: Int,
        store: CurriculumStore,
        allowRightInspector: Bool = false,
        isFocusMode: Binding<Bool> = .constant(false),
        showInspector: Binding<Bool>? = nil
    ) {
        self.dayNumber = dayNumber
        self.store = store
        self.allowRightInspector = allowRightInspector
        self._isFocusMode = isFocusMode
        self.externalShowInspector = showInspector
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var resolvedEntry: ReadingEntryDTO? {
        store.readings.first { $0.dayNumber == dayNumber } ?? store.primaryTodayReading
    }

    private var activeColumnMaxWidth: CGFloat {
        if let entry = resolvedEntry, isFocusMode && useTwoColumnInFocus && canTwoColumnWeb(entry) {
            return 1180
        }
        if let entry = resolvedEntry,
           isFocusMode && !entry.textBlocks.contains(where: { $0.type != .proseParagraph }) && store.preferences.readingColumnWidth == .standard {
            return 760
        }
        let base = isFocusMode
            ? store.preferences.readingColumnWidth.focusMaxWidth
            : store.preferences.readingColumnWidth.normalMaxWidth
        return CGFloat(base)
    }

    private var inspectorWidthBinding: Binding<CGFloat> {
        Binding(
            get: { min(780, max(290, CGFloat(storedInspectorWidth))) },
            set: { storedInspectorWidth = Double(min(780, max(290, $0))) }
        )
    }

    private var focusAIWidthBinding: Binding<CGFloat> {
        Binding(
            get: { min(760, max(300, CGFloat(storedFocusAIWidth))) },
            set: { storedFocusAIWidth = Double(min(760, max(300, $0))) }
        )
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
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { isOuterLandscape = geo.size.width > geo.size.height }
                    .onChange(of: geo.size) { _, newSize in
                        isOuterLandscape = newSize.width > newSize.height
                    }
            }
        )
        .background(palette.canvasBackground.ignoresSafeArea())
        .onAppear {
            if store.preferences.minimalistMode { showInspector = false }
        }
        .onChange(of: store.preferences.minimalistMode) { _, minimal in
            withAnimation(.easeInOut(duration: 0.18)) {
                showInspector = !minimal
            }
        }
        .onChange(of: isFocusMode) { _, nowFocused in
            if !nowFocused {
                showFocusAI = false
            }
        }
    }

    @ViewBuilder
    private func readerBody(for entry: ReadingEntryDTO) -> some View {
        let scale = store.preferences.globalFontScale
        let defaultInspectorWidth = LiteraryTypography.scaled(390, by: max(0.95, scale))

        let contentScroll = ZStack(alignment: .topTrailing) {
            if store.preferences.layoutMode == .bookPages {
                bookBody(for: entry)
            } else {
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

                    if isFocusMode {
                        if !showFocusAI {
                            OpenQuestionReflectionCardView(entry: entry, store: store)
                                .frame(maxWidth: 760)
                                .padding(.top, 16)
                        }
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
                .padding(.horizontal, isFocusMode ? (showFocusAI ? 36 : 52) : 20)
                .padding(.top, isFocusMode ? 44 : 24)
                .padding(.bottom, (showFloatingNarrationDock(for: entry) ? 108 : 40))
            }
            }

            if isFocusMode {
                floatingFocusControlsPill(for: entry)
                    .padding(.top, 14)
                    .padding(.trailing, 20)
            }

            if showFloatingNarrationDock(for: entry) {
                VStack {
                    Spacer()
                    CompactNarrationDockView(entry: entry, store: store, palette: palette)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(true)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if os(iOS)
        .navigationTitle(isFocusMode ? "" : "\(entry.studyLabel) · \(entry.author)")
        .inlineNavigationBarIfIOS()
        .toolbar(isFocusMode ? .hidden : .visible, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    toggleLayoutMode()
                } label: {
                    Label(
                        store.preferences.layoutMode == .bookPages ? "Web Scroll" : "Book Pages",
                        systemImage: store.preferences.layoutMode == .bookPages ? "scroll" : "book"
                    )
                }
                .help("Switch between continuous web scrolling and Book Pages")
                .accessibilityIdentifier("toggle_layout_mode_button")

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
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showInspector.toggle()
                        }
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
        #endif

        if allowRightInspector {
            HStack(spacing: 0) {
                contentScroll

                if isFocusMode && showFocusAI {
                    let aiWidth = focusAIWidthBinding.wrappedValue
                    ResizableSplitDivider(
                        width: focusAIWidthBinding,
                        minWidth: 300,
                        maxWidth: 760,
                        defaultWidth: LiteraryTypography.scaled(420, by: max(0.95, scale)),
                        growsFromTrailingEdge: true,
                        palette: palette
                    )

                    focusAIColumn(for: entry, paneWidth: aiWidth)
                        .frame(width: aiWidth)
                        .frame(maxHeight: .infinity)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else if !isFocusMode && showInspector {
                    let paneWidth = inspectorWidthBinding.wrappedValue
                    ResizableSplitDivider(
                        width: inspectorWidthBinding,
                        minWidth: 290,
                        maxWidth: 780,
                        defaultWidth: defaultInspectorWidth,
                        growsFromTrailingEdge: true,
                        palette: palette
                    )

                    inspectorColumn(for: entry, paneWidth: paneWidth)
                        .frame(width: paneWidth)
                        .frame(maxHeight: .infinity)
                }
            }
        } else {
            contentScroll
                .sheet(isPresented: $showFocusAI) {
                    focusAIColumn(for: entry, paneWidth: 380)
                }
        }
    }

    private func showFloatingNarrationDock(for entry: ReadingEntryDTO) -> Bool {
        store.preferences.layoutMode != .bookPages
            && (isFocusMode || store.preferences.minimalistMode)
            && narration.isSessionActive(forDay: entry.dayNumber)
    }

    private func toggleLayoutMode() {
        withAnimation(.easeInOut(duration: 0.2)) {
            store.preferences.layoutMode = store.preferences.layoutMode == .bookPages ? .webScroll : .bookPages
        }
    }

    private func canTwoColumnWeb(_ entry: ReadingEntryDTO) -> Bool {
        let verse = entry.textBlocks.contains { $0.type != .proseParagraph }
        if verse {
            let lines = entry.textBlocks.reduce(0) { $0 + $1.lines.count }
            return lines >= 14
        }
        let words = entry.textBlocks.reduce(0) { sum, b in
            sum + b.lines.reduce(0) { $0 + $1.split(whereSeparator: { $0.isWhitespace }).count }
        }
        return words >= 140
    }

    @ViewBuilder
    private func studyCardsStack(for entry: ReadingEntryDTO) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            QuickCheckQuizView(entry: entry, store: store)
            VocabularyFiveCardView(entry: entry, store: store)
            AuthorBackgroundCardView(entry: entry, palette: palette)
            OpenQuestionReflectionCardView(entry: entry, store: store)
            GeminiSeminarTutorView(entry: entry, store: store)
        }
    }

    @ViewBuilder
    private func bookBody(for entry: ReadingEntryDTO) -> some View {
        BookPagedReaderView(
            entry: entry,
            store: store,
            palette: palette,
            isFocusMode: isFocusMode,
            isOuterLandscape: isOuterLandscape
        ) {
            if allowRightInspector && !isFocusMode {
                withAnimation(.easeInOut(duration: 0.18)) {
                    showInspector = true
                    inspectorTab = .quiz
                }
            } else {
                showStudySheet = true
            }
        }
        .padding(.top, isFocusMode ? 38 : 4)
        .sheet(isPresented: $showStudySheet) {
            NavigationStack {
                ScrollView {
                    studyCardsStack(for: entry)
                        .padding()
                }
                .background(palette.canvasBackground)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showStudySheet = false }
                    }
                }
            }
            .frame(minWidth: 420, minHeight: 520)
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
                withAnimation(.easeInOut(duration: 0.22)) {
                    showFocusAI.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: showFocusAI ? "sparkles.rectangle.stack.fill" : "sparkles")
                        .font(.caption.weight(.semibold))
                    Text("AI")
                        .font(.caption2.weight(.bold))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(showFocusAI ? palette.accentSoftFill : Color.clear)
                .foregroundStyle(showFocusAI ? palette.accent : palette.primaryInk)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("a", modifiers: [.command, .shift])
            .help("Toggle Socratic AI Companion alongside full-screen reading (Cmd+Shift+A)")
            .accessibilityIdentifier("focus_toggle_ai_button")

            Divider().frame(height: 12)

            Button {
                toggleLayoutMode()
            } label: {
                Image(systemName: store.preferences.layoutMode == .bookPages ? "scroll" : "book")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.plain)
            .help(store.preferences.layoutMode == .bookPages ? "Switch to Web Scroll" : "Switch to Book Pages")

            if store.preferences.layoutMode == .webScroll && canTwoColumnWeb(entry) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        useTwoColumnInFocus.toggle()
                    }
                } label: {
                    Image(systemName: useTwoColumnInFocus ? "rectangle.split.2x1" : "rectangle")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .help(useTwoColumnInFocus ? "Switch to Single Column" : "Switch to Two-Column Spread")
            }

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
                    showFocusAI = false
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
        .background(palette.elevatedCard.opacity(isHoveringFocusPill ? 0.96 : 0.72))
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

    private func focusAIColumn(for entry: ReadingEntryDTO, paneWidth: CGFloat) -> some View {
        let scale = store.preferences.globalFontScale
        let pad = LiteraryTypography.scaled(14, by: scale)
        let innerWidth = max(240, paneWidth - pad * 2)

        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Label("Focus AI Seminar", systemImage: "sparkles")
                    .font(LiteraryTypography.uiFont(14, weight: .semibold, design: .serif, scale: scale))
                    .foregroundStyle(palette.primaryInk)

                Spacer()

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showFocusAI = false
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(LiteraryTypography.uiFont(16, scale: scale))
                        .foregroundStyle(palette.mutedInk)
                }
                .buttonStyle(.plain)
                .help("Hide Focus AI Companion")
            }
            .padding(.horizontal, pad)
            .padding(.vertical, LiteraryTypography.scaled(11, by: scale))

            Divider()

            ScrollView {
                GeminiSeminarTutorView(entry: entry, store: store)
                    .frame(width: innerWidth, alignment: .leading)
                    .padding(pad)
            }
            .clipped()
        }
        .background(palette.canvasBackground)
    }

    private func inspectorColumn(for entry: ReadingEntryDTO, paneWidth: CGFloat) -> some View {
        let scale = store.preferences.globalFontScale
        let pad = LiteraryTypography.scaled(14, by: scale)
        let innerWidth = max(240, paneWidth - pad * 2)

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
                .frame(width: innerWidth, alignment: .leading)
                .padding(pad)
            }
            .clipped()
        }
        .background(palette.canvasBackground)
    }
}
