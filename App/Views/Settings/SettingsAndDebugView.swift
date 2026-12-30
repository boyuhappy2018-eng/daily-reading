import SwiftUI
import DailyReadingCore

public enum SettingsCategory: String, CaseIterable, Identifiable {
    case reading = "Reading"
    case aiAndMemory = "AI & Memory"
    case schedule = "Schedule"
    case syncAndUpdates = "Sync & Updates"
    case lab = "Lab"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .reading: return "textformat"
        case .aiAndMemory: return "sparkles"
        case .schedule: return "bell"
        case .syncAndUpdates: return "arrow.triangle.2.circlepath"
        case .lab: return "wrench.and.screwdriver"
        }
    }
}

public struct SettingsAndDebugView: View {
    public let store: CurriculumStore
    public let onSelectReadingDay: ((Int) -> Void)?
    @ObservedObject private var notificationManager = NotificationManager.shared
    @State private var updater = AppUpdaterService.shared

    @State private var selectedCategory: SettingsCategory = .reading
    @State private var copiedStatusMessage: String? = nil
    @State private var cloudKitToggle: Bool = UserDefaults.standard.bool(forKey: "DailyReading.enableCloudKitSync")
    @State private var showScholarMemoryStudio: Bool = false
    @State private var showFullSyllabusSheet: Bool = false
    @State private var showNotificationDiagnostics: Bool = false
    @State private var showIndividualCSVs: Bool = false
    @State private var selectedAnchorDay: Int = 7

    public init(store: CurriculumStore, onSelectReadingDay: ((Int) -> Void)? = nil) {
        self.store = store
        self.onSelectReadingDay = onSelectReadingDay
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var owlTierPreviews: [OwlCheckInEvaluation] {
        let target = store.primaryTodayReading
        return LiteraryOwlEngine.previewAllTiers(
            dateBJT: store.effectiveDateBJT,
            author: target?.author ?? "William Shakespeare",
            workTitle: target?.workTitle ?? "Macbeth",
            estimatedMinutes: target?.estimatedMinutes ?? "7-9 min",
            streakDays: store.summaryStats.currentStreakDays,
            scoreText: "3/3"
        )
    }

    public var body: some View {
        VStack(spacing: 0) {
            categoryTabBar
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 10)

            Divider()
                .opacity(0.6)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch selectedCategory {
                    case .reading:
                        readingTabContent
                    case .aiAndMemory:
                        aiAndMemoryTabContent
                    case .schedule:
                        scheduleTabContent
                    case .syncAndUpdates:
                        syncAndUpdatesTabContent
                    case .lab:
                        labTabContent
                    }
                }
                .frame(maxWidth: 740, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(18)
            }
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        #if os(iOS)
        .navigationTitle("Settings")
        #endif
        .sheet(isPresented: $showScholarMemoryStudio) {
            ScholarMemoryStudioView(store: store)
        }
        .sheet(isPresented: $showFullSyllabusSheet) {
            fullSyllabusInspectorSheet
        }
        .onAppear {
            let standard = store.readings.scheduled.sorted { $0.dayNumber < $1.dayNumber }
            if let active = store.primaryTodayReading?.dayNumber,
               standard.contains(where: { $0.dayNumber == active }) {
                selectedAnchorDay = active
            } else if standard.contains(where: { $0.dayNumber == 7 }) {
                selectedAnchorDay = 7
            } else if let first = standard.first?.dayNumber {
                selectedAnchorDay = first
            }
        }
        .task {
            await notificationManager.refreshAuthorizationStatus()
            await notificationManager.syncSchedule(
                readings: store.readings,
                craftNotes: store.craftNotes,
                weeklyQuizzes: store.weeklyQuizzes,
                monthlyExams: store.monthlyExams,
                preferences: store.preferences
            )
        }
    }

    // MARK: - Top Category Bar

    private var categoryTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(SettingsCategory.allCases) { category in
                    let isSelected = (selectedCategory == category)
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            selectedCategory = category
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: category.sfSymbol)
                                .font(.caption.weight(.semibold))
                            Text(category.rawValue)
                                .font(.subheadline.weight(isSelected ? .semibold : .medium))
                            if category == .syncAndUpdates && updater.updateIsNewer {
                                Circle()
                                    .fill(isSelected ? Color.white : palette.accent)
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(isSelected ? palette.accent : palette.subtleSurface.opacity(0.75))
                        .foregroundStyle(isSelected ? Color.white : palette.primaryInk)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings_tab_\(category.rawValue.lowercased().replacingOccurrences(of: " ", with: "_"))")
                }
            }
            .frame(maxWidth: 740, alignment: .leading)
        }
        .frame(maxWidth: 740, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Reusable Hierarchical Section Chrome

    private func settingsSection<Content: View>(
        _ eyebrow: String,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow.uppercased())
                .font(.caption2.weight(.bold))
                .tracking(0.9)
                .foregroundStyle(palette.secondaryInk)
                .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .literaryCard(palette: palette, cornerRadius: 14)

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.caption2)
                    .foregroundStyle(palette.mutedInk)
                    .padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func settingsRow<Control: View>(
        _ title: String,
        subtitle: String? = nil,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.primaryInk)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control()
        }
        .padding(.vertical, 10)
    }

    private var rowDivider: some View {
        Divider().opacity(0.55)
    }

    // MARK: - Tab 1: Reading

    @ViewBuilder
    private var readingTabContent: some View {
        @Bindable var bindableStore = store

        settingsSection("Appearance") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Theme")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.primaryInk)
                HStack(spacing: 10) {
                    ForEach(ReaderTheme.allCases) { theme in
                        let selected = store.preferences.theme == theme
                        Button {
                            store.preferences.theme = theme
                        } label: {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(ThemePalette.resolve(for: theme).canvasBackground)
                                    .frame(width: 18, height: 18)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(selected ? palette.accent : palette.borderHairline, lineWidth: selected ? 2 : 1)
                                    )
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(theme.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.primaryInk)
                                    Text(theme.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(palette.mutedInk)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(selected ? palette.accentSoftFill : palette.subtleSurface.opacity(0.55))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(selected ? palette.accent : Color.clear, lineWidth: 1.2)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 10)

            rowDivider

            settingsRow("Typeface") {
                Picker("Typeface", selection: $bindableStore.preferences.fontFamily) {
                    Section("Gentle Humanist Sans") {
                        ForEach(ReaderFontFamily.allCases.filter { $0.isSans }) { family in
                            Text("\(family.rawValue) · \(family.blurb)").tag(family)
                        }
                    }
                    Section("Book Serifs") {
                        ForEach(ReaderFontFamily.allCases.filter { !$0.isSans }) { family in
                            Text("\(family.rawValue) · \(family.blurb)").tag(family)
                        }
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 260)
            }

            rowDivider

            settingsRow("Quiet Edition", subtitle: "Hides stats, owl prompts, and extra chrome.") {
                Toggle("Quiet Edition", isOn: $bindableStore.preferences.minimalistMode)
                    .labelsHidden()
                    .accessibilityIdentifier("minimalist_mode_toggle")
            }
        }

        settingsSection(
            "Reading Mode & Page Turning",
            footer: "Book Pages shows one page on iPhone and two-page spreads on Mac and landscape iPad. Slide and Page Curl are both preserved."
        ) {
            settingsRow("Layout Mode") {
                Picker("Reading Mode", selection: $bindableStore.preferences.layoutMode) {
                    ForEach(ReaderLayoutMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 230)
                .accessibilityIdentifier("reading_mode_picker")
            }

            rowDivider

            settingsRow("Page Density") {
                Picker("Page Density", selection: $bindableStore.preferences.pageDensity) {
                    ForEach(PageDensity.allCases) { density in
                        Text(density.rawValue).tag(density)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 240)
            }

            rowDivider

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Page Turn Style")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    if store.preferences.layoutMode != .bookPages {
                        Text("Used in Book Pages")
                            .font(.caption2)
                            .foregroundStyle(palette.mutedInk)
                    }
                }
                Picker("Page Turn", selection: $bindableStore.preferences.pageTurnStyle) {
                    ForEach(PageTurnStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("page_turn_style_picker")
            }
            .padding(.vertical, 10)

            rowDivider

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Page Flip Speed")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Text("\(String(format: "%.1f", store.preferences.clampedPageTurnSpeed))× · \(store.preferences.pageTurnSpeedLabel)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(palette.accent)
                }
                Slider(value: $bindableStore.preferences.pageTurnSpeed, in: 0.5...2.0, step: 0.1)
                    .tint(palette.accent)
                    .accessibilityIdentifier("page_turn_speed_slider")
                HStack(spacing: 8) {
                    ForEach([
                        (0.6, "Slow"),
                        (1.0, "Natural"),
                        (1.4, "Brisk"),
                        (1.8, "Snappy")
                    ], id: \.0) { speed, label in
                        let active = abs(store.preferences.clampedPageTurnSpeed - speed) < 0.12
                        Button(label) {
                            store.preferences.pageTurnSpeed = speed
                        }
                        .font(.caption2.weight(active ? .bold : .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(active ? palette.accent : palette.subtleSurface)
                        .foregroundStyle(active ? Color.white : palette.primaryInk)
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
            }
            .padding(.vertical, 10)

            rowDivider

            if store.preferences.layoutMode == .bookPages {
                settingsRow("Spread") {
                    Picker("Spread", selection: $bindableStore.preferences.bookSpread) {
                        ForEach(BookSpreadPreference.allCases) { pref in
                            Text(pref.rawValue).tag(pref)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 260)
                }
            } else {
                settingsRow("Column Width") {
                    Picker("Reading Width", selection: $bindableStore.preferences.readingColumnWidth) {
                        ForEach(ReadingColumnWidth.allCases) { width in
                            Text(width.rawValue).tag(width)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 300)
                }
            }
        }

        settingsSection("Typography") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Global App Font Scale")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Text("\(Int(round(store.preferences.globalFontScale * 100)))%")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(palette.accent)
                }
                Slider(value: $bindableStore.preferences.globalFontScale, in: 0.85...1.40, step: 0.05)
                    .tint(palette.accent)
                    .accessibilityIdentifier("global_font_scale_slider")
                Text("Sample interface & heading scale preview at \(Int(round(store.preferences.globalFontScale * 100)))%.")
                    .font(.system(size: round(12.5 * store.preferences.globalFontScale)))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.vertical, 10)

            rowDivider

            settingsRow("Passage Base Size") {
                HStack(spacing: 8) {
                    Text("\(Int(store.preferences.fontSizePoints)) pt")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                    Stepper("", value: $bindableStore.preferences.fontSizePoints, in: 14...28, step: 1)
                        .labelsHidden()
                }
            }

            rowDivider

            settingsRow("Line Spacing") {
                HStack(spacing: 8) {
                    Text("\(Int(store.preferences.lineSpacingPoints)) pt")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                    Stepper("", value: $bindableStore.preferences.lineSpacingPoints, in: 3...16, step: 1)
                        .labelsHidden()
                }
            }

            rowDivider

            settingsRow("Marginal Verse Line Numbers", subtitle: "Shows 1, 5, 10… beside poetry and drama.") {
                Toggle("Verse Line Numbers", isOn: $bindableStore.preferences.showLineNumbersForVerse)
                    .labelsHidden()
            }
        }

        settingsSection("Audio Narration") {
            settingsRow("Preferred Studio Voice", subtitle: "Used for AI narration across readings.") {
                Picker("Narration Voice", selection: $bindableStore.preferences.preferredNarrationVoice) {
                    ForEach(NarrationVoiceOption.studioPresets) { voice in
                        Text("\(voice.displayLabel) · \(voice.styleTag)").tag(voice.apiName)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 280)
            }
        }
    }

    // MARK: - Tab 2: AI & Memory

    private var aiAndMemoryTabContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsSection("Scholar Memory") {
                settingsRow(
                    "Continuous AI Memory",
                    subtitle: "\(store.scholarMemory.pinnedMemories.count) pinned notes · \(store.scholarMemory.critiqueTone.rawValue) tone · Safe across API switches."
                ) {
                    Button {
                        showScholarMemoryStudio = true
                    } label: {
                        Label("Open Studio", systemImage: "brain.head.profile")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .accessibilityIdentifier("open_scholar_memory_button")
                }
            }

            CurriculumExpansionView(store: store, onSelectReadingDay: onSelectReadingDay)
        }
    }

    // MARK: - Tab 3: Schedule

    @ViewBuilder
    private var scheduleTabContent: some View {
        @Bindable var bindableStore = store

        settingsSection("Daily Times") {
            settingsRow("Active Timezone") {
                Picker("Timezone", selection: $bindableStore.preferences.timezoneIdentifier) {
                    Text("Beijing Time (UTC+8)").tag("Asia/Shanghai")
                    Text("Hong Kong (UTC+8)").tag("Asia/Hong_Kong")
                    Text("London (GMT/BST)").tag("Europe/London")
                    Text("New York (EST/EDT)").tag("America/New_York")
                    Text("Device Local").tag(TimeZone.current.identifier)
                }
                .labelsHidden()
                .frame(maxWidth: 220)
            }

            rowDivider

            settingsRow("Morning Reading Drop") {
                Stepper(
                    String(format: "%02d:%02d", store.preferences.morningDropHour, store.preferences.morningDropMinute),
                    value: $bindableStore.preferences.morningDropHour,
                    in: 5...11
                )
                .font(.caption.weight(.semibold).monospacedDigit())
                .frame(maxWidth: 140)
            }

            rowDivider

            settingsRow("Literary Owl Check-In") {
                Stepper(
                    String(format: "%02d:%02d", store.preferences.nightlyCheckInHour, store.preferences.nightlyCheckInMinute),
                    value: $bindableStore.preferences.nightlyCheckInHour,
                    in: 19...23
                )
                .font(.caption.weight(.semibold).monospacedDigit())
                .frame(maxWidth: 140)
            }

            rowDivider

            settingsRow("Evening Craft Drop") {
                Stepper(
                    String(format: "%02d:%02d", store.preferences.eveningCraftHour, store.preferences.eveningCraftMinute),
                    value: $bindableStore.preferences.eveningCraftHour,
                    in: 20...23
                )
                .font(.caption.weight(.semibold).monospacedDigit())
                .frame(maxWidth: 140)
            }
        }

        settingsSection("Cadence & Spoiler Protection") {
            settingsRow("Spoiler-Free Daily Cadence", subtitle: "Hides future days and seals Craft Note until evening.") {
                Toggle("Spoiler-Free", isOn: $bindableStore.preferences.hideFutureSpoilers)
                    .labelsHidden()
            }

            if store.preferences.hideFutureSpoilers {
                rowDivider
                settingsRow("Pause Next Day Until Complete", subtitle: "Finish today's check-in before advancing.") {
                    Toggle("Wait Until Complete", isOn: $bindableStore.preferences.requireCompletionBeforeAdvancing)
                        .labelsHidden()
                }

                if let nextDay = store.nextManuallyUnlockableDay {
                    rowDivider
                    settingsRow("Unlock Ahead", subtitle: "Manually open Day \(nextDay) without waiting.") {
                        Button {
                            store.unlockNextDayAnyway()
                        } label: {
                            Label("Unlock Day \(nextDay)", systemImage: "lock.open.fill")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            rowDivider

            catchUpAnchorSectionRow

            rowDivider

            settingsRow("Full Syllabus Inspector", subtitle: "\(store.readings.count) days & \(store.craftNotes.count) Craft Notes preloaded.") {
                Button("Browse All") {
                    showFullSyllabusSheet = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }

        settingsSection("Notifications") {
            settingsRow("System Notifications") {
                Toggle("Notifications", isOn: $bindableStore.preferences.notificationsEnabled)
                    .labelsHidden()
            }

            rowDivider

            settingsRow("Upcoming Test Countdown", subtitle: "1 day before Weekly Quiz · 1–2 days before Exam.") {
                Toggle("Exam Alerts", isOn: $bindableStore.preferences.enableExamCountdownAlerts)
                    .labelsHidden()
            }

            rowDivider

            settingsRow("Mistake Clinic Refresher", subtitle: "Evening reminder when missed questions remain.") {
                Toggle("Mistake Alerts", isOn: $bindableStore.preferences.enableMistakeReviewAlerts)
                    .labelsHidden()
            }

            rowDivider

            settingsRow("Afternoon Quote Whisper", subtitle: "16:00 teaser if today's reading is unfinished.") {
                Toggle("Afternoon Spark", isOn: $bindableStore.preferences.enableAfternoonSparkAlert)
                    .labelsHidden()
            }

            rowDivider

            DisclosureGroup(isExpanded: $showNotificationDiagnostics) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(
                            notificationManager.authorizationStatus == .authorized
                                ? "Authorized · \(notificationManager.armedPendingSummaries.count) armed"
                                : (notificationManager.authorizationStatus == .denied ? "Denied in System Settings" : "Not Yet Authorized")
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(notificationManager.authorizationStatus == .authorized ? palette.success : palette.warning)
                        Spacer()
                        if notificationManager.authorizationStatus == .denied {
                            Button("System Settings") {
                                notificationManager.openSystemNotificationSettings()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                        Button("Refresh Alerts") {
                            Task {
                                _ = await notificationManager.requestAuthorizationIfNeeded()
                                await notificationManager.syncSchedule(
                                    readings: store.readings,
                                    craftNotes: store.craftNotes,
                                    weeklyQuizzes: store.weeklyQuizzes,
                                    monthlyExams: store.monthlyExams,
                                    preferences: store.preferences
                                )
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }

                    if !notificationManager.armedPendingSummaries.isEmpty {
                        ForEach(notificationManager.armedPendingSummaries, id: \.self) { line in
                            Text("• \(line)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(palette.secondaryInk)
                        }
                    }

                    if !store.smartContextualNotifications.isEmpty {
                        Divider().opacity(0.45)
                        ForEach(store.smartContextualNotifications) { spec in
                            HStack(alignment: .top, spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(spec.title) (\(String(format: "%02d:%02d", spec.hour, spec.minute)))")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(palette.primaryInk)
                                    Text(spec.body)
                                        .font(.caption2)
                                        .foregroundStyle(palette.mutedInk)
                                }
                                Spacer()
                                Button("Preview") {
                                    Task {
                                        await notificationManager.fireImmediateSpecPreview(spec)
                                    }
                                }
                                .font(.caption2.weight(.semibold))
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                        }
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 6)
            } label: {
                Text("Notification Status & Armed Alerts")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)
            }
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private var catchUpAnchorSectionRow: some View {
        let standardReadings = store.readings.scheduled.sorted { $0.dayNumber < $1.dayNumber }
        let activeAnchorDay = store.primaryTodayReading?.dayNumber ?? 1
        let day7Entry = standardReadings.first { $0.dayNumber == 7 }
        let isAlreadyDay7 = day7Entry?.dateBJT == store.scheduleEffectiveDateBJT
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Catch-Up Schedule Anchor")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.primaryInk)
                Text(
                    store.preferences.scheduleOffsetDays != 0
                    ? "Shifted by \(store.preferences.scheduleOffsetDays)d so today is Day \(activeAnchorDay) (0d debt; next drop tomorrow). Real streaks stay untouched; logged in Progress."
                    : "Fell behind? Clear schedule debt by anchoring today to your current day. Real streaks stay untouched and usage is logged in Progress."
                )
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            }

            HStack(spacing: 8) {
                Picker("Anchor Day", selection: $selectedAnchorDay) {
                    ForEach(standardReadings) { item in
                        Text("Day \(item.dayNumber) · \(item.author)").tag(item.dayNumber)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 220)

                Button("Set Today as Day \(selectedAnchorDay)") {
                    store.reanchorScheduleToDay(selectedAnchorDay)
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)
                .controlSize(.small)
                .accessibilityIdentifier("set_today_anchor_button")

                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                if day7Entry != nil && !isAlreadyDay7 {
                    Button("Quick: Set Today = Day 7") {
                        selectedAnchorDay = 7
                        store.reanchorScheduleToDay(7)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityIdentifier("quick_anchor_day7_button")
                }

                if store.preferences.scheduleOffsetDays != 0 {
                    Button("Reset Offset") {
                        store.resetScheduleOffset()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityIdentifier("reset_schedule_offset_button")
                }
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Tab 4: Sync & Updates

    private var syncAndUpdatesTabContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            AppUpdateCardView(store: store)
            CrossDeviceSyncCardView(store: store)
        }
    }

    // MARK: - Tab 5: Lab

    private var labTabContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            owlEscalationPreviewLabCard
            cadenceSimulatorCard
            googleSheetsExportCard

            settingsSection("Experimental Storage") {
                settingsRow("iCloud Private Database", subtitle: store.syncMode.rawValue) {
                    Toggle("Prefer iCloud Sync", isOn: $cloudKitToggle)
                        .labelsHidden()
                        .onChange(of: cloudKitToggle) { _, newValue in
                            UserDefaults.standard.set(newValue, forKey: "DailyReading.enableCloudKitSync")
                        }
                }
            }
        }
    }

    // MARK: - Sheets & Lab Cards

    private var fullSyllabusInspectorSheet: some View {
        NavigationStack {
            List {
                Section("All Preloaded Readings (\(store.readings.count) Days)") {
                    ForEach(store.readings) { entry in
                        Button {
                            showFullSyllabusSheet = false
                            onSelectReadingDay?(entry.dayNumber)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(entry.studyLabel) · \(entry.author) — \(entry.workTitle)")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(palette.primaryInk)
                                    Text("\(entry.dateBJT) · \(entry.unitTheme)")
                                        .font(.caption)
                                        .foregroundStyle(palette.secondaryInk)
                                }
                                Spacer()
                                Text(entry.completed ? "Done" : (store.isReadingUnlocked(entry) ? "Unlocked" : "Scheduled"))
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(entry.completed ? palette.success : palette.accent)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section("All Preloaded Craft Notes (\(store.craftNotes.count))") {
                    ForEach(store.craftNotes) { note in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Note #\(note.noteNumber) · \(note.title)")
                                .font(.footnote.weight(.semibold))
                            Text("\(note.dateBJT) · \(note.category.rawValue)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Full Syllabus Inspector")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showFullSyllabusSheet = false }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 580, minHeight: 520)
        #endif
    }

    private var owlEscalationPreviewLabCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Literary Owl Preview Lab", systemImage: "bird.fill")
                    .font(LiteraryTypography.sectionHeadingFont(size: 17))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text("Instant Test")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.accentSoftFill)
                    .foregroundStyle(palette.accent)
                    .clipShape(Capsule())
            }

            if let bannerStatus = notificationManager.lastDebugBannerSummary {
                Text(bannerStatus)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.success)
            }

            ForEach(owlTierPreviews) { item in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(item.state.displayTitle, systemImage: item.state.sfSymbolName)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(item.state == .celebrate ? palette.success : palette.accent)
                        Spacer()
                        Button("Send Test Alert") {
                            Task {
                                await notificationManager.fireImmediateDebugPreview(item)
                            }
                        }
                        .font(.caption2.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .accessibilityIdentifier("debug_fire_\(item.state.rawValue)")
                    }

                    Text(item.headline)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)

                    Text(item.message)
                        .font(.footnote)
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .background(palette.subtleSurface.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("owl_preview_card_\(item.state.rawValue)")
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 14)
        .accessibilityIdentifier("owl_debug_lab_section")
    }

    private var cadenceSimulatorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Date & Checkpoint Simulator", systemImage: "clock.badge.checkmark")
                .font(LiteraryTypography.sectionHeadingFont(size: 17))
                .foregroundStyle(palette.primaryInk)

            Text("Active date: \(store.effectiveDateBJT).")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    simButton("Live Clock", date: nil)
                    simButton("Seed (Dec 2)", date: "2026-12-02")
                    simButton("Day 3 (Dec 3)", date: "2026-12-03")
                    simButton("Tier 1 (Dec 5)", date: "2026-12-05")
                    simButton("Tier 2 (Dec 6)", date: "2026-12-06")
                    simButton("Day 7 (Dec 7)", date: "2026-12-07")
                }
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 14)
    }

    private func simButton(_ label: String, date: String?) -> some View {
        let active = (store.simulatedDateOverrideBJT == date)
        return Button(label) {
            store.simulatedDateOverrideBJT = date
        }
        .font(.caption.weight(active ? .bold : .medium))
        .buttonStyle(.borderedProminent)
        .tint(active ? palette.accent : palette.secondaryInk)
        .controlSize(.small)
    }

    private var googleSheetsExportCard: some View {
        let exportBundle = try? store.makeExportBundle()
        return VStack(alignment: .leading, spacing: 12) {
            Label("Google Sheets & JSON Export", systemImage: "square.and.arrow.up")
                .font(LiteraryTypography.sectionHeadingFont(size: 17))
                .foregroundStyle(palette.primaryInk)

            if let copiedStatusMessage {
                Text(copiedStatusMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.success)
            }

            if let bundle = exportBundle {
                HStack(spacing: 10) {
                    ShareLink(
                        item: bundle.jsonPayload,
                        preview: SharePreview("DailyReading_Full_Backup.json")
                    ) {
                        Label("Full JSON", systemImage: "curlybraces")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)

                    ShareLink(
                        item: bundle.combinedCSVReport,
                        preview: SharePreview("DailyReading_5Tabs_Export.csv")
                    ) {
                        Label("All 5 CSV Tabs", systemImage: "tablecells")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)

                    Button("Copy JSON") {
                        ClipboardHelper.copyText(bundle.jsonPayload)
                        copiedStatusMessage = "Copied full JSON backup (\(bundle.jsonPayload.count) chars)."
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.bordered)
                }

                DisclosureGroup("Individual Tab CSVs", isExpanded: $showIndividualCSVs) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 8)], spacing: 8) {
                        ForEach(GoogleSheetTab.allCases) { tab in
                            if let csv = bundle.csvByTab[tab] {
                                ShareLink(item: csv, preview: SharePreview(tab.suggestedFileName)) {
                                    HStack {
                                        Image(systemName: "doc.text")
                                        Text(tab.rawValue)
                                        Spacer()
                                    }
                                    .font(.caption.weight(.medium))
                                    .padding(8)
                                    .background(palette.subtleSurface)
                                    .foregroundStyle(palette.primaryInk)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 8)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 14)
    }
}
