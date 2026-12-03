import SwiftUI
import DailyReadingCore

public enum SidebarDestination: String, CaseIterable, Hashable, Identifiable {
    case today = "Today"
    case readingArchive = "Reading Archive"
    case craftDeck = "Craft Deck"
    case assessments = "Quizzes & Exams"
    case vocabularyBank = "Vocabulary Bank"
    case progressAndStreaks = "Progress & Streaks"
    case settings = "Settings"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .today: return "sun.max.fill"
        case .readingArchive: return "books.vertical.fill"
        case .craftDeck: return "rectangle.stack.fill"
        case .assessments: return "checklist.checked"
        case .vocabularyBank: return "character.book.closed.fill"
        case .progressAndStreaks: return "chart.xyaxis.line"
        case .settings: return "slider.horizontal.3"
        }
    }
}

public enum CompactPhoneTab: Int, CaseIterable, Hashable, Identifiable {
    case today = 0
    case library = 1
    case vocabAndCraft = 2
    case stats = 3

    public var id: Int { rawValue }
}

public struct RootAdaptiveView: View {
    public let store: CurriculumStore
    @Binding public var selectedSidebar: SidebarDestination
    @Binding public var selectedReadingDay: Int?

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    @State private var selectedPhoneTab: CompactPhoneTab = .today
    @State private var showingPhoneSettingsSheet: Bool = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var isFocusMode: Bool = false

    public init(
        store: CurriculumStore,
        selectedSidebar: Binding<SidebarDestination>,
        selectedReadingDay: Binding<Int?>
    ) {
        self.store = store
        self._selectedSidebar = selectedSidebar
        self._selectedReadingDay = selectedReadingDay
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var resolvedDynamicTypeSize: DynamicTypeSize {
        switch store.preferences.globalFontScale {
        case ..<0.90: return .small
        case ..<0.97: return .medium
        case ..<1.06: return .large
        case ..<1.16: return .xLarge
        case ..<1.26: return .xxLarge
        default: return .xxxLarge
        }
    }

    public var body: some View {
        Group {
            #if os(macOS)
            splitWorkspaceLayout(allowRightInspector: true)
            #else
            if horizontalSizeClass == .compact {
                iPhoneFourTabLayout
            } else {
                splitWorkspaceLayout(allowRightInspector: true)
            }
            #endif
        }
        .preferredColorScheme(palette.preferredColorScheme(for: store.preferences.theme))
        .dynamicTypeSize(resolvedDynamicTypeSize)
        .tint(palette.accent)
        .onChange(of: isFocusMode) { _, focused in
            withAnimation(.easeInOut(duration: 0.2)) {
                columnVisibility = focused ? .detailOnly : .all
            }
        }
        .onChange(of: selectedReadingDay) { _, newDay in
            if newDay == nil && isFocusMode {
                isFocusMode = false
            }
        }
    }

    // MARK: - macOS & iPadOS Adaptive Split View

    private func splitWorkspaceLayout(allowRightInspector: Bool) -> some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List {
                Section("Seminar Workspace") {
                    ForEach(SidebarDestination.allCases) { item in
                        Button {
                            selectedReadingDay = nil
                            selectedSidebar = item
                        } label: {
                            HStack {
                                Label(item.rawValue, systemImage: item.sfSymbol)
                                    .foregroundStyle(
                                        (selectedReadingDay == nil && selectedSidebar == item)
                                            ? palette.accent
                                            : palette.primaryInk
                                    )
                                Spacer()
                                if item == .today && !store.preferences.minimalistMode {
                                    Text("\(store.summaryStats.currentStreakDays)d")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(palette.accentSoftFill)
                                        .foregroundStyle(palette.accent)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("sidebar_\(item.rawValue.lowercased().replacingOccurrences(of: " ", with: "_"))")
                    }
                }

                Section("Curriculum · \(store.readings.count) Days") {
                    ForEach(store.readings) { entry in
                        Button {
                            selectedReadingDay = entry.dayNumber
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: entry.completed ? "checkmark.circle.fill" : "book")
                                    .font(.caption)
                                    .foregroundStyle(entry.completed ? palette.success : palette.secondaryInk)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Day \(entry.dayNumber) · \(entry.author)")
                                        .font(.caption.weight(selectedReadingDay == entry.dayNumber ? .bold : .medium))
                                        .foregroundStyle(palette.primaryInk)
                                    Text(entry.workTitle)
                                        .font(.caption2)
                                        .foregroundStyle(palette.mutedInk)
                                }
                                Spacer()
                                if let score = entry.score, entry.completed {
                                    Text("\(score)/3")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(palette.success)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("sidebar_day_\(entry.dayNumber)")
                    }
                }
            }
            .navigationTitle("Daily Reading")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 225, ideal: 255, max: 310)
            #endif
        } detail: {
            NavigationStack {
                if let activeDay = selectedReadingDay {
                    ReadingDetailView(
                        dayNumber: activeDay,
                        store: store,
                        allowRightInspector: allowRightInspector,
                        isFocusMode: $isFocusMode
                    )
                } else {
                    switch selectedSidebar {
                    case .today:
                        TodayDashboardView(
                            store: store,
                            onSelectReadingDay: { day in selectedReadingDay = day },
                            onOpenSettings: { selectedSidebar = .settings }
                        )
                    case .readingArchive:
                        LibraryBrowserView(
                            store: store,
                            onSelectReadingDay: { day in selectedReadingDay = day }
                        )
                    case .craftDeck:
                        CraftDeckView(store: store)
                    case .assessments:
                        AssessmentsHubView(store: store)
                    case .vocabularyBank:
                        VocabBankView(store: store)
                    case .progressAndStreaks:
                        StatsAndAnalyticsView(store: store) { day in
                            selectedReadingDay = day
                        }
                    case .settings:
                        SettingsAndDebugView(store: store) { day in
                            selectedReadingDay = day
                        }
                    }
                }
            }
        }
        // Keyboard shortcuts for iPadOS / macOS (`Cmd+1..5` + `Cmd+Shift+F` Focus Mode)
        .background {
            Group {
                Button("") { selectedReadingDay = nil; selectedSidebar = .today }
                    .keyboardShortcut("1", modifiers: .command)
                Button("") { selectedReadingDay = nil; selectedSidebar = .readingArchive }
                    .keyboardShortcut("2", modifiers: .command)
                Button("") { selectedReadingDay = nil; selectedSidebar = .craftDeck }
                    .keyboardShortcut("3", modifiers: .command)
                Button("") { selectedReadingDay = nil; selectedSidebar = .vocabularyBank }
                    .keyboardShortcut("4", modifiers: .command)
                Button("") { selectedReadingDay = nil; selectedSidebar = .progressAndStreaks }
                    .keyboardShortcut("5", modifiers: .command)
                Button("") {
                    if selectedReadingDay != nil {
                        isFocusMode.toggle()
                    }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
            }
            .opacity(0)
            .allowsHitTesting(false)
        }
    }

    // MARK: - iPhone Clean 4-Tab Bar Layout

    private var iPhoneFourTabLayout: some View {
        TabView(selection: $selectedPhoneTab) {
            NavigationStack {
                TodayDashboardView(
                    store: store,
                    onSelectReadingDay: nil,
                    onOpenSettings: { showingPhoneSettingsSheet = true }
                )
            }
            .tabItem {
                Label("Today", systemImage: "sun.max.fill")
            }
            .tag(CompactPhoneTab.today)

            NavigationStack {
                LibraryBrowserView(store: store, onSelectReadingDay: nil)
            }
            .tabItem {
                Label("Library", systemImage: "books.vertical.fill")
            }
            .tag(CompactPhoneTab.library)

            NavigationStack {
                VocabAndCraftHubView(store: store)
            }
            .tabItem {
                Label("Vocab & Craft", systemImage: "character.book.closed.fill")
            }
            .tag(CompactPhoneTab.vocabAndCraft)

            NavigationStack {
                StatsAndAnalyticsView(store: store)
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                showingPhoneSettingsSheet = true
                            } label: {
                                Label("Settings", systemImage: "gearshape")
                            }
                        }
                    }
            }
            .tabItem {
                Label("Stats", systemImage: "chart.bar.fill")
            }
            .tag(CompactPhoneTab.stats)
        }
        .sheet(isPresented: $showingPhoneSettingsSheet) {
            NavigationStack {
                SettingsAndDebugView(store: store)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingPhoneSettingsSheet = false }
                        }
                    }
            }
        }
    }
}
