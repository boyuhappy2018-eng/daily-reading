import SwiftUI
import DailyReadingCore

public struct SettingsAndDebugView: View {
    public let store: CurriculumStore
    public let onSelectReadingDay: ((Int) -> Void)?
    @ObservedObject private var notificationManager = NotificationManager.shared

    @State private var copiedStatusMessage: String? = nil
    @State private var cloudKitToggle: Bool = UserDefaults.standard.bool(forKey: "DailyReading.enableCloudKitSync")
    @State private var showScholarMemoryStudio: Bool = false
    @State private var showFullSyllabusSheet: Bool = false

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
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                CrossDeviceSyncCardView(store: store)
                readerAppearanceCard
                scholarMemoryCard
                bjtScheduleAndSyncCard
                owlEscalationPreviewLabCard
                cadenceSimulatorCard
                CurriculumExpansionView(store: store, onSelectReadingDay: onSelectReadingDay)
                AppUpdateCardView(store: store)
                googleSheetsExportCard
            }
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(18)
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        .navigationTitle("Settings, Sync & Owl Lab")
        .sheet(isPresented: $showScholarMemoryStudio) {
            ScholarMemoryStudioView(store: store)
        }
        .sheet(isPresented: $showFullSyllabusSheet) {
            fullSyllabusInspectorSheet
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

    private var readerAppearanceCard: some View {
        @Bindable var bindableStore = store
        return VStack(alignment: .leading, spacing: 14) {
            Label("Typography, Global Scaling & Clean Mode", systemImage: "textformat.alt")
                .font(LiteraryTypography.sectionHeadingFont(size: 18))
                .foregroundStyle(palette.primaryInk)

            Picker("Reader Theme", selection: $bindableStore.preferences.theme) {
                ForEach(ReaderTheme.allCases) { theme in
                    Text("\(theme.rawValue) (\(theme.subtitle))").tag(theme)
                }
            }
            .pickerStyle(.segmented)

            Picker("Reading Typeface", selection: $bindableStore.preferences.fontFamily) {
                Section("Gentle humanist sans") {
                    ForEach(ReaderFontFamily.allCases.filter { $0.isSans }) { family in
                        Text("\(family.rawValue) · \(family.blurb)").tag(family)
                    }
                }
                Section("Book serifs") {
                    ForEach(ReaderFontFamily.allCases.filter { !$0.isSans }) { family in
                        Text("\(family.rawValue) · \(family.blurb)").tag(family)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Reading Mode")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                Picker("Reading Mode", selection: $bindableStore.preferences.layoutMode) {
                    ForEach(ReaderLayoutMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("reading_mode_picker")
                Text("Web Scroll is one continuous page. Book Pages turns the passage into real pages: one page on iPhone, two-page spreads on Mac and landscape iPad.")
                    .font(.caption)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Picker("Page Density", selection: $bindableStore.preferences.pageDensity) {
                ForEach(PageDensity.allCases) { density in
                    Text(density.rawValue).tag(density)
                }
            }
            .pickerStyle(.segmented)

            if store.preferences.layoutMode == .bookPages {
                Picker("Page Turn", selection: $bindableStore.preferences.pageTurnStyle) {
                    ForEach(PageTurnStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                Picker("Spread", selection: $bindableStore.preferences.bookSpread) {
                    ForEach(BookSpreadPreference.allCases) { pref in
                        Text(pref.rawValue).tag(pref)
                    }
                }
                .pickerStyle(.segmented)
            }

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
                Text("Live Preview: Headings, passages, and interface labels are now scaled to \(Int(round(store.preferences.globalFontScale * 100)))%.")
                    .font(.system(size: round(13.0 * store.preferences.globalFontScale)))
                    .foregroundStyle(palette.secondaryInk)
            }

            HStack {
                Text("Passage Base Size: \(Int(store.preferences.fontSizePoints)) pt")
                    .font(.subheadline)
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Stepper("", value: $bindableStore.preferences.fontSizePoints, in: 14...28, step: 1)
                    .labelsHidden()
            }

            HStack {
                Text("Line Spacing: \(Int(store.preferences.lineSpacingPoints)) pt")
                    .font(.subheadline)
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Stepper("", value: $bindableStore.preferences.lineSpacingPoints, in: 3...16, step: 1)
                    .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Reading Column Width (Normal & Focus Mode)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                Picker("Reading Width", selection: $bindableStore.preferences.readingColumnWidth) {
                    ForEach(ReadingColumnWidth.allCases) { width in
                        Text(width.rawValue).tag(width)
                    }
                }
                .pickerStyle(.segmented)
            }

            Toggle("Quiet Edition (text first: hides stats, owl, evening cards, extra bars and borders)", isOn: $bindableStore.preferences.minimalistMode)
                .font(.subheadline)
                .foregroundStyle(palette.primaryInk)
                .accessibilityIdentifier("minimalist_mode_toggle")

            Toggle("Display Marginal Verse Line Numbers (1, 5, 10…)", isOn: $bindableStore.preferences.showLineNumbersForVerse)
                .font(.subheadline)
                .foregroundStyle(palette.primaryInk)
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
    }

    private var scholarMemoryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Continuous AI Memory & Reader Profile", systemImage: "brain.head.profile")
                        .font(LiteraryTypography.sectionHeadingFont(size: 18))
                        .foregroundStyle(palette.primaryInk)
                    Text("Provider-independent long-term memory (\(store.scholarMemory.pinnedMemories.count) pinned notes · \(store.scholarMemory.critiqueTone.rawValue)). Switching between Gemini, Groq, or OpenAI preserves all chat history and preferences.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button {
                    showScholarMemoryStudio = true
                } label: {
                    Label("Open Memory Studio", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)
                .accessibilityIdentifier("open_scholar_memory_button")
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
    }

    private var bjtScheduleAndSyncCard: some View {
        @Bindable var bindableStore = store
        return VStack(alignment: .leading, spacing: 14) {
            Label("Smart Notifications, BJT Cadence & iCloud Sync", systemImage: "bell.badge.fill")
                .font(LiteraryTypography.sectionHeadingFont(size: 18))
                .foregroundStyle(palette.primaryInk)

            Toggle("Enable Daily Reading System Notifications", isOn: $bindableStore.preferences.notificationsEnabled)
                .font(.subheadline.weight(.medium))

            HStack {
                Text("Active Timezone")
                    .font(.subheadline)
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Picker("Timezone", selection: $bindableStore.preferences.timezoneIdentifier) {
                    Text("Beijing Time (Asia/Shanghai · UTC+8)").tag("Asia/Shanghai")
                    Text("Hong Kong (Asia/Hong_Kong · UTC+8)").tag("Asia/Hong_Kong")
                    Text("London (Europe/London)").tag("Europe/London")
                    Text("New York (America/New_York)").tag("America/New_York")
                    Text("Device Local (\(TimeZone.current.identifier))").tag(TimeZone.current.identifier)
                }
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Core Daily Schedule (\(store.preferences.timezoneIdentifier)):")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.secondaryInk)

                HStack {
                    Text("Morning Reading Drop")
                        .font(.caption)
                    Spacer()
                    Stepper(
                        String(format: "%02d:%02d", store.preferences.morningDropHour, store.preferences.morningDropMinute),
                        value: $bindableStore.preferences.morningDropHour,
                        in: 5...11
                    )
                    .font(.caption.monospacedDigit())
                }

                HStack {
                    Text("Duolingo Literary Owl Check-In")
                        .font(.caption)
                    Spacer()
                    Stepper(
                        String(format: "%02d:%02d", store.preferences.nightlyCheckInHour, store.preferences.nightlyCheckInMinute),
                        value: $bindableStore.preferences.nightlyCheckInHour,
                        in: 19...23
                    )
                    .font(.caption.monospacedDigit())
                }

                HStack {
                    Text("Evening Craft / Quiz / Exam Drop")
                        .font(.caption)
                    Spacer()
                    Stepper(
                        String(format: "%02d:%02d", store.preferences.eveningCraftHour, store.preferences.eveningCraftMinute),
                        value: $bindableStore.preferences.eveningCraftHour,
                        in: 20...23
                    )
                    .font(.caption.monospacedDigit())
                }
            }
            .padding(12)
            .background(palette.subtleSurface.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                Text("Smart Contextual Triggers")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.secondaryInk)

                Toggle("Upcoming Test Countdown (1 day before Weekly Quiz · 1–2 days before Monthly Exam)", isOn: $bindableStore.preferences.enableExamCountdownAlerts)
                    .font(.caption)
                Toggle("Mistake Clinic Refresher (Evening reminder when missed questions await review)", isOn: $bindableStore.preferences.enableMistakeReviewAlerts)
                    .font(.caption)
                Toggle("Afternoon Literary Whisper (16:00 quote teaser if today's reading is unfinished)", isOn: $bindableStore.preferences.enableAfternoonSparkAlert)
                    .font(.caption)

                if !store.smartContextualNotifications.isEmpty {
                    ForEach(store.smartContextualNotifications) { spec in
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(spec.title) (\(String(format: "%02d:%02d", spec.hour, spec.minute)))")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.primaryInk)
                                Text(spec.body)
                                    .font(.caption2)
                                    .foregroundStyle(palette.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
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
                        .padding(8)
                        .background(palette.subtleSurface.opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }

            Toggle("Spoiler-Free Daily Cadence (Hide tomorrow's reading & seal Craft Note until 22:30)", isOn: $bindableStore.preferences.hideFutureSpoilers)
                .font(.caption.weight(.medium))

            if store.preferences.hideFutureSpoilers {
                Toggle("Pause Next Day Until Previous Check-In Is Completed (Recommended)", isOn: $bindableStore.preferences.requireCompletionBeforeAdvancing)
                    .font(.caption)

                if let nextDay = store.nextManuallyUnlockableDay {
                    HStack {
                        Text("Need to read ahead or skip ahead today?")
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                        Spacer()
                        Button {
                            store.unlockNextDayAnyway()
                        } label: {
                            Label("Unlock Day \(nextDay) Now", systemImage: "lock.open.fill")
                                .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Preloaded Full Syllabus Inspector")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text("Browse all \(store.readings.count) preloaded days & \(store.craftNotes.count) Craft Notes privately here without spoiling the main workspace.")
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                }
                Spacer()
                Button("Browse Full Syllabus") {
                    showFullSyllabusSheet = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("System Notification Center Status:")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text(
                        notificationManager.authorizationStatus == .authorized
                            ? "Authorized (\(notificationManager.armedPendingSummaries.count) Armed)"
                            : (notificationManager.authorizationStatus == .denied ? "Denied (Enable in System Settings)" : "Not Yet Authorized")
                    )
                    .font(.caption.weight(.bold))
                    .foregroundStyle(notificationManager.authorizationStatus == .authorized ? palette.success : palette.warning)
                }

                if !notificationManager.armedPendingSummaries.isEmpty {
                    ForEach(notificationManager.armedPendingSummaries, id: \.self) { line in
                        Text("🔔 \(line)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(palette.secondaryInk)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.subtleSurface.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Persistence & CloudKit Status")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text(store.syncMode.rawValue)
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                Spacer()
                HStack(spacing: 8) {
                    if notificationManager.authorizationStatus == .denied {
                        Button("Open System Settings") {
                            notificationManager.openSystemNotificationSettings()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    Button("Authorize & Refresh Alerts") {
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
                    .controlSize(.small)
                }
            }

            Toggle("Prefer iCloud Private Database Sync on Launch", isOn: $cloudKitToggle)
                .font(.caption)
                .onChange(of: cloudKitToggle) { _, newValue in
                    UserDefaults.standard.set(newValue, forKey: "DailyReading.enableCloudKitSync")
                }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
    }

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
                Label("Duolingo-Style Literary Owl · 3-Tier Debug & Preview Lab", systemImage: "bird.fill")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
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

            Text("Inspect all 3 escalating nudge tiers + the completed celebratory banner below, or fire an immediate 1-second local notification to verify system banner delivery.")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)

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
        .literaryCard(palette: palette, cornerRadius: 16)
        .accessibilityIdentifier("owl_debug_lab_section")
    }

    private var cadenceSimulatorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("BJT Date & Checkpoint Simulator (Debug)", systemImage: "clock.badge.checkmark")
                .font(LiteraryTypography.sectionHeadingFont(size: 18))
                .foregroundStyle(palette.primaryInk)

            Text("Active BJT Date: \(store.effectiveDateBJT). Jump between synced seed date (Dec 2), Day 3, Day 6 (3+ missed days Tier 2), or Day 7 Weekly Checkpoint.")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    simButton("Live Wall Clock", date: nil)
                    simButton("Seed Synced (2026-12-02)", date: "2026-12-02")
                    simButton("Day 3 Drop (2026-12-03)", date: "2026-12-03")
                    simButton("Tier 1 Nudge (2026-12-05)", date: "2026-12-05")
                    simButton("Tier 2 Nudge (2026-12-06)", date: "2026-12-06")
                    simButton("Day 7 Synthesis (2026-12-07)", date: "2026-12-07")
                }
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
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
        return VStack(alignment: .leading, spacing: 14) {
            Label("5-Tab Google Sheet CSV & JSON Export", systemImage: "square.and.arrow.up")
                .font(LiteraryTypography.sectionHeadingFont(size: 18))
                .foregroundStyle(palette.primaryInk)

            Text("Exports exact schema matching Google Sheet ID \(store.metadata.googleSheetReferenceId ?? "Reference") across all 5 tabs: Reading Log, Summary, Craft Notes, Weekly Craft Quiz, and Monthly Exams.")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)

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
                        Label("Share Full JSON", systemImage: "curlybraces")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)

                    ShareLink(
                        item: bundle.combinedCSVReport,
                        preview: SharePreview("DailyReading_5Tabs_Export.csv")
                    ) {
                        Label("Share All 5 CSV Tabs", systemImage: "tablecells")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)

                    Button("Copy JSON") {
                        ClipboardHelper.copyText(bundle.jsonPayload)
                        copiedStatusMessage = "Copied full JSON backup (\(bundle.jsonPayload.count) chars) to clipboard."
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.bordered)
                }

                Divider()

                Text("Individual Google Sheet Tab CSVs:")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.secondaryInk)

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
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
    }
}
