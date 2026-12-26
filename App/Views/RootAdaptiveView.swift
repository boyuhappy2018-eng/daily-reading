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
    @State private var showLeftSidebar: Bool = true
    @State private var showRightInspector: Bool = true
    @State private var showingSpecialEditionSheet: Bool = false
    @State private var isFocusMode: Bool = false
    @State private var updater = AppUpdaterService.shared
    @AppStorage("DailyReading.leftSidebarWidth.v1") private var storedLeftSidebarWidth: Double = 265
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

    private var leftSidebarWidthBinding: Binding<CGFloat> {
        Binding(
            get: { min(540, max(185, CGFloat(storedLeftSidebarWidth))) },
            set: { storedLeftSidebarWidth = Double(min(540, max(185, $0))) }
        )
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
                    .background(MacWindowChromeAccessor(backgroundColor: palette.canvasBackground))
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
            .environment(\.uiFontScale, store.preferences.globalFontScale)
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
        .sheet(isPresented: $showingSpecialEditionSheet) {
            SpecialEditionCommissionSheet(store: store) { newDay in
                selectedReadingDay = newDay
            }
        }
    }

    private func inAppNotificationToast(_ banner: InAppNotificationBanner) -> some View {
        let scale = store.preferences.globalFontScale
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: banner.sfSymbol)
                .font(LiteraryTypography.uiFont(17, weight: .semibold, scale: scale))
                .foregroundStyle(.white)
                .frame(width: LiteraryTypography.scaled(34, by: scale), height: LiteraryTypography.scaled(34, by: scale))
                .background(palette.accent)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("DAILY READING")
                        .font(LiteraryTypography.uiFont(10.5, weight: .bold, scale: scale))
                        .foregroundStyle(palette.accent)
                    Spacer()
                    Button {
                        notificationManager.dismissInAppBanner()
                    } label: {
                        Image(systemName: "xmark")
                            .font(LiteraryTypography.uiFont(10.5, weight: .bold, scale: scale))
                            .foregroundStyle(palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                }
                Text(banner.title)
                    .font(LiteraryTypography.uiFont(13.5, weight: .bold, scale: scale))
                    .foregroundStyle(palette.primaryInk)
                Text(banner.subtitle)
                    .font(LiteraryTypography.uiFont(12, weight: .medium, scale: scale))
                    .foregroundStyle(palette.secondaryInk)
                Text(banner.body)
                    .font(LiteraryTypography.uiFont(12, scale: scale))
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 1)
            }
        }
        .padding(LiteraryTypography.scaled(14, by: scale))
        .frame(maxWidth: LiteraryTypography.scaled(380, by: max(1.0, scale)), alignment: .leading)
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

    private var sidebarItems: [SidebarDestination] {
        if store.preferences.minimalistMode {
            return [.today, .readingArchive, .craftDeck, .settings]
        }
        return Array(SidebarDestination.allCases)
    }

    @ViewBuilder
    private var sidebarMenuList: some View {
        let scale = store.preferences.globalFontScale
        List {
            Section {
                ForEach(sidebarItems) { item in
                    let isSelected = (selectedReadingDay == nil && selectedSidebar == item)
                    Button {
                        selectedReadingDay = nil
                        selectedSidebar = item
                    } label: {
                        HStack(spacing: LiteraryTypography.scaled(9, by: scale)) {
                            Image(systemName: item.sfSymbol)
                                .font(LiteraryTypography.uiFont(13.5, weight: .medium, scale: scale))
                                .frame(width: LiteraryTypography.scaled(20, by: scale), alignment: .center)
                                .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)

                            Text(item.rawValue)
                                .font(LiteraryTypography.uiFont(13.5, weight: isSelected ? .semibold : .regular, scale: scale))
                                .foregroundStyle(isSelected ? palette.accent : palette.primaryInk)
                                .lineLimit(2)

                            Spacer(minLength: 4)

                            if item == .today && !store.preferences.minimalistMode {
                                Text("\(store.summaryStats.currentStreakDays)d")
                                    .font(LiteraryTypography.uiFont(10.5, weight: .bold, scale: scale).monospacedDigit())
                                    .padding(.horizontal, LiteraryTypography.scaled(7, by: scale))
                                    .padding(.vertical, LiteraryTypography.scaled(2, by: scale))
                                    .background(palette.accentSoftFill)
                                    .foregroundStyle(palette.accent)
                                    .clipShape(Capsule())
                            } else if item == .settings && updater.updateIsNewer {
                                Circle()
                                    .fill(palette.accent)
                                    .frame(width: 7, height: 7)
                                    .accessibilityLabel("Update available")
                            }
                        }
                        .padding(.vertical, LiteraryTypography.scaled(3, by: scale))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("sidebar_\(item.rawValue.lowercased().replacingOccurrences(of: " ", with: "_"))")
                }
            } header: {
                Text("Seminar Workspace")
                    .font(LiteraryTypography.uiFont(11.5, weight: .semibold, scale: scale))
            }

            Section {
                ForEach(store.visibleReadings) { entry in
                    let isSelectedDay = (selectedReadingDay == entry.dayNumber)
                    Button {
                        selectedReadingDay = entry.dayNumber
                    } label: {
                        HStack(spacing: LiteraryTypography.scaled(8, by: scale)) {
                            Image(systemName: entry.completed ? "checkmark.circle.fill" : "book")
                                .font(LiteraryTypography.uiFont(12.5, scale: scale))
                                .foregroundStyle(entry.completed ? palette.success : palette.secondaryInk)
                            VStack(alignment: .leading, spacing: LiteraryTypography.scaled(2, by: scale)) {
                                Text("\(entry.studyLabel) · \(entry.author)")
                                    .font(LiteraryTypography.uiFont(12.5, weight: isSelectedDay ? .bold : .medium, scale: scale))
                                    .foregroundStyle(isSelectedDay ? palette.accent : palette.primaryInk)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                if !store.preferences.minimalistMode {
                                    Text(entry.workTitle)
                                        .font(LiteraryTypography.uiFont(11, scale: scale))
                                        .foregroundStyle(palette.mutedInk)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                            }
                            Spacer(minLength: 4)
                            if let score = entry.score, entry.completed {
                                Text("\(score)/3")
                                    .font(LiteraryTypography.uiFont(11, weight: .medium, scale: scale).monospacedDigit())
                                    .foregroundStyle(palette.success)
                            }
                        }
                        .padding(.vertical, LiteraryTypography.scaled(3, by: scale))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("sidebar_day_\(entry.dayNumber)")
                }

                if store.isSpoilerProtectionActive && store.visibleReadings.count < store.readings.count {
                    VStack(alignment: .leading, spacing: LiteraryTypography.scaled(6, by: scale)) {
                        HStack(alignment: .top, spacing: LiteraryTypography.scaled(6, by: scale)) {
                            Image(systemName: "lock.fill")
                                .font(LiteraryTypography.uiFont(10.5, scale: scale))
                                .foregroundStyle(palette.mutedInk)
                                .padding(.top, 2)
                            Text(store.sidebarLockNotice)
                                .font(LiteraryTypography.uiFont(11, scale: scale))
                                .foregroundStyle(palette.mutedInk)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if let nextDay = store.nextManuallyUnlockableDay {
                            Button {
                                store.unlockNextDayAnyway()
                                selectedReadingDay = nextDay
                            } label: {
                                Label("Unlock Day \(nextDay) Anyway", systemImage: "lock.open.fill")
                                    .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                                    .foregroundStyle(palette.accent)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }
                    .padding(.vertical, LiteraryTypography.scaled(4, by: scale))
                }
            } header: {
                Text(store.isSpoilerProtectionActive ? "Unlocked Readings · \(store.visibleReadings.count)" : "Curriculum · \(store.readings.count) Days")
                    .font(LiteraryTypography.uiFont(11.5, weight: .semibold, scale: scale))
            }
        }
    }

    #if os(macOS)
    private var macActiveHeaderTitle: String {
        if let activeDay = selectedReadingDay,
           let entry = store.readings.first(where: { $0.dayNumber == activeDay }) {
            return "\(entry.studyLabel) · \(entry.author)"
        }
        return selectedSidebar == .today ? "Daily Reading" : selectedSidebar.rawValue
    }

    private var macSidebarTopStrip: some View {
        HStack(spacing: 8) {
            // Leave comfortable clearance for macOS traffic-light buttons
            Spacer()
                .frame(width: 72)
            Spacer(minLength: 4)
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    showLeftSidebar = false
                }
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.secondaryInk)
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Hide Seminar Sidebar")
        }
        .padding(.horizontal, 8)
        .frame(height: 38)
        .background(MacWindowDragStrip())
    }

    private var macDetailTopStrip: some View {
        HStack(spacing: 10) {
            if !showLeftSidebar {
                Spacer()
                    .frame(width: 68)
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        showLeftSidebar = true
                    }
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(width: 26, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Show Seminar Sidebar")
            }

            Text(macActiveHeaderTitle)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 8)

            if selectedReadingDay != nil {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.preferences.layoutMode = store.preferences.layoutMode == .bookPages ? .webScroll : .bookPages
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: store.preferences.layoutMode == .bookPages ? "scroll" : "book")
                            .font(.system(size: 12, weight: .medium))
                        Text(store.preferences.layoutMode == .bookPages ? "Scroll" : "Book")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(palette.subtleSurface.opacity(0.7))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Switch between continuous web scrolling and Book Pages")
                .accessibilityIdentifier("toggle_layout_mode_button")

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isFocusMode.toggle()
                    }
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(width: 26, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Immersive Focus Reader (Cmd+Shift+F)")
                .accessibilityIdentifier("toggle_focus_mode_button")

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        showRightInspector.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(showRightInspector ? palette.accent : palette.secondaryInk)
                        .frame(width: 26, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Toggle Right Study Inspector")
            } else if selectedSidebar == .today {
                Button {
                    showingSpecialEditionSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 12, weight: .medium))
                        Text("Special Reading")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.subtleSurface.opacity(0.65))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Commission a custom AI bonus reading anytime")
                .accessibilityIdentifier("commission_special_reading_button")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
        .background {
            ZStack {
                palette.canvasBackground
                MacWindowDragStrip()
            }
        }
    }
    #endif

    @ViewBuilder
    private func activeDetailView(allowRightInspector: Bool) -> some View {
        if let activeDay = selectedReadingDay {
            ReadingDetailView(
                dayNumber: activeDay,
                store: store,
                allowRightInspector: allowRightInspector,
                isFocusMode: $isFocusMode,
                showInspector: {
                    #if os(macOS)
                    return $showRightInspector
                    #else
                    return nil
                    #endif
                }()
            )
        } else {
            switch selectedSidebar {
            case .today:
                TodayDashboardView(
                    store: store,
                    onSelectReadingDay: { day in selectedReadingDay = day },
                    onOpenSettings: {
                        #if os(macOS)
                        return nil
                        #else
                        return { selectedSidebar = .settings }
                        #endif
                    }()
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

    @ViewBuilder
    private func detailWorkspaceContent(allowRightInspector: Bool) -> some View {
        #if os(macOS)
        VStack(spacing: 0) {
            if !isFocusMode {
                macDetailTopStrip
            }
            activeDetailView(allowRightInspector: allowRightInspector)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.canvasBackground)
        #else
        NavigationStack {
            activeDetailView(allowRightInspector: allowRightInspector)
        }
        #endif
    }

    @ViewBuilder
    private func splitWorkspaceLayout(allowRightInspector: Bool) -> some View {
        let scale = store.preferences.globalFontScale
        let widthFactor = max(0.92, scale)

        #if os(macOS)
        HStack(spacing: 0) {
            if !isFocusMode && showLeftSidebar {
                let leftWidth = leftSidebarWidthBinding.wrappedValue
                VStack(spacing: 0) {
                    macSidebarTopStrip
                    sidebarMenuList
                        .listStyle(.sidebar)
                        .scrollContentBackground(.hidden)
                }
                .background(palette.subtleSurface.opacity(0.45))
                .frame(width: leftWidth)
                .frame(maxHeight: .infinity)

                ResizableSplitDivider(
                    width: leftSidebarWidthBinding,
                    minWidth: 185,
                    maxWidth: 540,
                    defaultWidth: LiteraryTypography.scaled(265, by: widthFactor),
                    growsFromTrailingEdge: false,
                    palette: palette
                )
            }

            detailWorkspaceContent(allowRightInspector: allowRightInspector)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(palette.canvasBackground.ignoresSafeArea())
        .background {
            keyboardShortcutsOverlay
        }
        #else
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebarMenuList
                .navigationTitle("Daily Reading")
                .navigationSplitViewColumnWidth(
                    min: 185,
                    ideal: LiteraryTypography.scaled(265, by: widthFactor),
                    max: 540
                )
        } detail: {
            detailWorkspaceContent(allowRightInspector: allowRightInspector)
        }
        .background {
            keyboardShortcutsOverlay
        }
        #endif
    }

    @ViewBuilder
    private var keyboardShortcutsOverlay: some View {
        // Keyboard shortcuts for iPadOS / macOS (`Cmd+1..5` + `Cmd+Shift+F` Focus Mode)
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
