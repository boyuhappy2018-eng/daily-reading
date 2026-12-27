import SwiftUI
import SwiftData
import DailyReadingCore

@main
struct DailyReadingApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @State private var store: CurriculumStore
    @State private var selectedSidebar: SidebarDestination = .today
    @State private var selectedReadingDay: Int? = nil

    init() {
        let isUITestInMemory = ProcessInfo.processInfo.arguments.contains("--uitesting-in-memory")
        #if os(macOS)
        if !isUITestInMemory {
            LegacySandboxMigrator.migrateIfNeeded()
        }
        #endif
        let outcome: ContainerCreationOutcome
        do {
            outcome = try ModelContainerFactory.makeProductionContainer(
                preferCloudKit: false,
                inMemory: isUITestInMemory
            )
        } catch {
            let fallback = try! ModelContainerFactory.makeProductionContainer(inMemory: true)
            outcome = fallback
        }

        let createdStore = CurriculumStore(containerOutcome: outcome)
        if isUITestInMemory {
            createdStore.bypassSpoilersForTesting = true
        }
        if ProcessInfo.processInfo.arguments.contains("--seed-date-2026-12-02") {
            createdStore.simulatedDateOverrideBJT = "2026-12-02"
        }
        _store = State(initialValue: createdStore)
    }

    var body: some Scene {
        WindowGroup {
            RootAdaptiveView(
                store: store,
                selectedSidebar: $selectedSidebar,
                selectedReadingDay: $selectedReadingDay
            )
            .modelContainer(store.modelContainer)
            .task {
                if !ProcessInfo.processInfo.arguments.contains("--uitesting-in-memory") {
                    _ = await NotificationManager.shared.requestAuthorizationIfNeeded()
                    CloudGistSyncService.shared.attach(store: store)
                    MagicCloudSyncService.shared.attach(store: store)
                    #if os(macOS)
                    Task {
                        await AppUpdaterService.shared.checkForUpdates(silent: true)
                    }
                    #endif
                }
                await NotificationManager.shared.syncSchedule(
                    readings: store.readings,
                    craftNotes: store.craftNotes,
                    weeklyQuizzes: store.weeklyQuizzes,
                    monthlyExams: store.monthlyExams,
                    preferences: store.preferences
                )
                NotificationManager.shared.startForegroundScheduleWatcher(store: store)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    store.reloadFromSwiftData()
                    Task {
                        if !ProcessInfo.processInfo.arguments.contains("--uitesting-in-memory") {
                            await MagicCloudSyncService.shared.syncNow(reason: "foreground")
                            await CloudGistSyncService.shared.syncNow(reason: "foreground")
                        }
                        await NotificationManager.shared.syncSchedule(
                            readings: store.readings,
                            craftNotes: store.craftNotes,
                            weeklyQuizzes: store.weeklyQuizzes,
                            monthlyExams: store.monthlyExams,
                            preferences: store.preferences
                        )
                    }
                }
            }
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1220, height: 840)
        #endif
        .commands {
            CommandMenu("Seminar") {
                Button("Today's Reading Drop") {
                    selectedReadingDay = nil
                    selectedSidebar = .today
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("Reading Archive") {
                    selectedReadingDay = nil
                    selectedSidebar = .readingArchive
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("Literary Craft Deck") {
                    selectedReadingDay = nil
                    selectedSidebar = .craftDeck
                }
                .keyboardShortcut("3", modifiers: .command)

                Button("Vocabulary Bank") {
                    selectedReadingDay = nil
                    selectedSidebar = .vocabularyBank
                }
                .keyboardShortcut("4", modifiers: .command)

                Button("Progress & Streaks") {
                    selectedReadingDay = nil
                    selectedSidebar = .progressAndStreaks
                }
                .keyboardShortcut("5", modifiers: .command)

                Divider()

                Menu("Reader Theme") {
                    ForEach(ReaderTheme.allCases) { theme in
                        Button(theme.rawValue) {
                            store.preferences.theme = theme
                        }
                    }
                }
            }
        }
    }
}
