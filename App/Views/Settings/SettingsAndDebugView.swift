import SwiftUI
import DailyReadingCore

public struct SettingsAndDebugView: View {
    public let store: CurriculumStore
    @ObservedObject private var notificationManager = NotificationManager.shared

    @State private var copiedStatusMessage: String? = nil
    @State private var cloudKitToggle: Bool = UserDefaults.standard.bool(forKey: "DailyReading.enableCloudKitSync")

    public init(store: CurriculumStore) {
        self.store = store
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
                readerAppearanceCard
                bjtScheduleAndSyncCard
                owlEscalationPreviewLabCard
                cadenceSimulatorCard
                CurriculumExpansionView(store: store)
                AppUpdateCardView(store: store)
                googleSheetsExportCard
            }
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(18)
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        .navigationTitle("Settings, Sync & Owl Lab")
        .task {
            await notificationManager.refreshAuthorizationStatus()
            await notificationManager.syncSchedule(
                readings: store.readings,
                craftNotes: store.craftNotes,
                preferences: store.preferences
            )
        }
    }

    private var readerAppearanceCard: some View {
        @Bindable var bindableStore = store
        return VStack(alignment: .leading, spacing: 14) {
            Label("Book Typography & Theme", systemImage: "textformat.alt")
                .font(LiteraryTypography.sectionHeadingFont(size: 18))
                .foregroundStyle(palette.primaryInk)

            Picker("Reader Theme", selection: $bindableStore.preferences.theme) {
                ForEach(ReaderTheme.allCases) { theme in
                    Text("\(theme.rawValue) (\(theme.subtitle))").tag(theme)
                }
            }
            .pickerStyle(.segmented)

            Picker("Serif Font Family", selection: $bindableStore.preferences.fontFamily) {
                ForEach(ReaderFontFamily.allCases) { family in
                    Text(family.rawValue).tag(family)
                }
            }

            HStack {
                Text("Passage Font Size: \(Int(store.preferences.fontSizePoints)) pt")
                    .font(.subheadline)
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Stepper("", value: $bindableStore.preferences.fontSizePoints, in: 14...26, step: 1)
                    .labelsHidden()
            }

            Toggle("Display Marginal Verse Line Numbers (1, 5, 10…)", isOn: $bindableStore.preferences.showLineNumbersForVerse)
                .font(.subheadline)
                .foregroundStyle(palette.primaryInk)
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
    }

    private var bjtScheduleAndSyncCard: some View {
        @Bindable var bindableStore = store
        return VStack(alignment: .leading, spacing: 14) {
            Label("Beijing Time (BJT) Cadence & iCloud Sync", systemImage: "icloud.and.arrow.up.fill")
                .font(LiteraryTypography.sectionHeadingFont(size: 18))
                .foregroundStyle(palette.primaryInk)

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

            VStack(alignment: .leading, spacing: 6) {
                Text("Daily Scheduled Triggers (\(store.preferences.timezoneIdentifier)):")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.secondaryInk)
                Text("• 06:30 AM — Morning Canonical Reading Drop")
                Text("• 10:00 PM — Duolingo-Style Literary Owl Check-In (Smart Cross-Device Auto-Cancel)")
                Text("• 10:30 PM — Evening Craft Note (Days 1–6) / Weekly Quiz (Day 7) / Monthly Exam (Day 28)")
            }
            .font(.caption)
            .foregroundStyle(palette.secondaryInk)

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
                Button("Authorize Alerts") {
                    Task {
                        _ = await notificationManager.requestAuthorizationIfNeeded()
                        await notificationManager.syncSchedule(
                            readings: store.readings,
                            craftNotes: store.craftNotes,
                            preferences: store.preferences
                        )
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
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
