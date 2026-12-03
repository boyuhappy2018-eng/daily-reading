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
    @ObservedObject private var notificationManager = NotificationManager.shared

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

    private var resolvedControlSize: ControlSize {
        if store.preferences.globalFontScale >= 1.15 { return .large }
        if store.preferences.globalFontScale <= 0.90 { return .small }
        return .regular
    }

    public var body: some View {
        let _ = { LiteraryTypography.globalScale = store.preferences.globalFontScale }()
        return ZStack(alignment: .topTrailing) {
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
            .font(.system(size: round(14.0 * store.preferences.globalFontScale)))
            .controlSize(resolvedControlSize)
            .tint(palette.accent)

            if let banner = notificationManager.activeInAppBanner {
                inAppNotificationToast(banner)
                    .padding(.top, 14)
                    .padding(.trailing, 18)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(999)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: notificationManager.activeInAppBanner?.id)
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

    private func inAppNotificationToast(_ banner: InAppNotificationBanner) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: banner.sfSymbol)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(palette.accent)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("DAILY READING")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.accent)
                    Spacer()
                    Button {
                        notificationManager.dismissInAppBanner()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                }
                Text(banner.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Text(banner.subtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)
                Text(banner.body)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 1)
            }
        }
        .padding(14)
        .frame(maxWidth: 380, alignment: .leading)
        .background(palette.elevatedCard)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.accent.opacity(0.35), lineWidth: 1.2)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 14, x: 0, y: 6)
        .accessibilityIdentifier("in_app_notification_toast")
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

                Section(store.isSpoilerProtectionActive ? "Unlocked Readings · \(store.visibleReadings.count)" : "Curriculum · \(store.readings.count) Days") {
                    ForEach(store.visibleReadings) { entry in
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

                    if store.isSpoilerProtectionActive && store.visibleReadings.count < store.readings.count {
                        HStack(spacing: 6) {
                            Image(systemName: "lock.fill")
                                .font(.caption2)
                                .foregroundStyle(palette.mutedInk)
                            Text("Next drop unlocks tomorrow \(String(format: "%02d:%02d", store.preferences.morningDropHour, store.preferences.morningDropMinute))")
                                .font(.caption2)
                                .foregroundStyle(palette.mutedInk)
                        }
                        .padding(.vertical, 2)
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
