import SwiftUI
import DailyReadingCore

public struct TodayDashboardView: View {
    public let store: CurriculumStore
    public var onSelectReadingDay: ((Int) -> Void)?
    public var onOpenSettings: (() -> Void)?

    @State private var pushedDayNumber: Int? = nil
    @State private var showingSpecialEditionSheet: Bool = false

    public init(
        store: CurriculumStore,
        onSelectReadingDay: ((Int) -> Void)? = nil,
        onOpenSettings: (() -> Void)? = nil
    ) {
        self.store = store
        self.onSelectReadingDay = onSelectReadingDay
        self.onOpenSettings = onOpenSettings
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var activeReading: ReadingEntryDTO {
        store.primaryTodayReading ?? store.readings.first ?? fallbackEmptyReading
    }

    private var cadencePlan: DayCadencePlan {
        CheckpointCadenceEngine.plan(forDay: activeReading.dayNumber)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if !store.preferences.minimalistMode {
                    streakHeroBanner
                }
                unitStripSelector
                morningReadingCard
                if !store.preferences.minimalistMode {
                    owlAccountabilityBanner
                }
                eveningModuleSection
            }
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 18)
            .padding(.vertical, 20)
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        .navigationTitle("Daily Reading")
        .navigationDestination(item: $pushedDayNumber) { dayNum in
            ReadingDetailView(dayNumber: dayNum, store: store, allowRightInspector: false)
        }
        .sheet(isPresented: $showingSpecialEditionSheet) {
            SpecialEditionCommissionSheet(store: store) { newDay in
                if let onSelectReadingDay {
                    onSelectReadingDay(newDay)
                } else {
                    pushedDayNumber = newDay
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingSpecialEditionSheet = true
                } label: {
                    Label("Special Reading", systemImage: "wand.and.stars")
                }
                .help("Commission a custom AI bonus reading anytime")
                .accessibilityIdentifier("commission_special_reading_button")

                if let onOpenSettings {
                    Button(action: onOpenSettings) {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("open_settings_toolbar_button")
                }
            }
        }
    }

    private var streakHeroBanner: some View {
        let stats = store.summaryStats
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("BEIJING TIME (\(store.preferences.timezoneIdentifier)) · \(store.effectiveDateBJT)")
                        .font(.caption2.weight(.bold))
                        .tracking(1.1)
                        .foregroundStyle(palette.accent)

                    Text("5–15 minutes a day of the world's literary & philosophical canon.")
                        .font(LiteraryTypography.sectionHeadingFont(size: 20))
                        .foregroundStyle(palette.primaryInk)
                }
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(palette.accent)
                    Text("\(stats.currentStreakDays)-Day Streak")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(palette.primaryInk)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(palette.accentSoftFill)
                .clipShape(Capsule())
                .accessibilityIdentifier("today_streak_badge")
            }

            HStack(spacing: 12) {
                compactMetric(title: "Completed", value: "\(stats.totalDaysCompleted) Days")
                compactMetric(title: "Quiz Avg", value: String(format: "%.1f / 3", stats.averageQuizScore))
                compactMetric(title: "Perfect Scores", value: "\(stats.perfectScoresCount)")
                compactMetric(title: "Craft Deck", value: "\(stats.craftNotesCompleted)/\(store.craftNotes.count)")
            }
        }
        .padding(20)
        .literaryCard(palette: palette, cornerRadius: 16)
    }

    private func compactMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(palette.mutedInk)
            Text(value)
                .font(.footnote.weight(.bold).monospacedDigit())
                .foregroundStyle(palette.primaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(palette.subtleSurface.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var currentUnitReadings: [ReadingEntryDTO] {
        let unitNum = activeReading.unitNumber
        let sameUnit = store.readings.filter { $0.unitNumber == unitNum }
        return sameUnit.isEmpty ? Array(store.readings.prefix(7)) : sameUnit
    }

    private var unitStripSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(activeReading.unitTheme.uppercased())
                .font(.caption2.weight(.bold))
                .tracking(1.0)
                .foregroundStyle(palette.secondaryInk)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(currentUnitReadings) { item in
                        let unlocked = store.isReadingUnlocked(item)
                        if unlocked {
                            Button {
                                openReading(day: item.dayNumber)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: item.completed ? "checkmark.circle.fill" : "circle.dotted")
                                        .foregroundStyle(item.completed ? palette.success : palette.accent)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("Day \(item.dayNumber)")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(palette.primaryInk)
                                        Text(item.author.components(separatedBy: " ").last ?? item.author)
                                            .font(.caption2)
                                            .foregroundStyle(palette.secondaryInk)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(item.dayNumber == activeReading.dayNumber ? palette.accentSoftFill : palette.elevatedCard)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(
                                            item.dayNumber == activeReading.dayNumber ? palette.accent : palette.borderHairline,
                                            lineWidth: 1
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("unit_strip_day_\(item.dayNumber)")
                        } else {
                            HStack(spacing: 6) {
                                Image(systemName: "lock.fill")
                                    .font(.caption2)
                                    .foregroundStyle(palette.mutedInk)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Day \(item.dayNumber)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.mutedInk)
                                    Text(String(item.dateBJT.suffix(5)))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(palette.mutedInk.opacity(0.85))
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(palette.subtleSurface.opacity(0.55))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(palette.borderHairline.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            )
                        }
                    }
                }
            }
        }
    }

    private var morningReadingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("06:30 BJT · Daily Reading Drop", systemImage: "sunrise.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.accent)
                Spacer()
                Text("Day \(activeReading.dayNumber) · \(activeReading.estimatedMinutes)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)
            }

            Text("\(activeReading.author) — \(activeReading.workTitle)")
                .font(LiteraryTypography.displayTitleFont(size: 24))
                .foregroundStyle(palette.primaryInk)

            Text(activeReading.excerptLabel)
                .font(.subheadline)
                .foregroundStyle(palette.secondaryInk)

            if PassageLayoutEngine.shouldDisplayExcerptContext(for: activeReading),
               let ctx = activeReading.excerptContext {
                Text(ctx)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryInk)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.subtleSurface.opacity(0.65))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack {
                Text("\(activeReading.vocabulary.count) Words to Keep · 3 Quick Check MCQs")
                    .font(.caption)
                    .foregroundStyle(palette.mutedInk)
                Spacer()
                Button {
                    openReading(day: activeReading.dayNumber)
                } label: {
                    Label(
                        activeReading.completed ? "Review Passage & Score" : "Begin Reading",
                        systemImage: "book.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)
                .accessibilityIdentifier("begin_reading_button")
            }
        }
        .padding(20)
        .literaryCard(palette: palette, cornerRadius: 16)
    }

    private var owlAccountabilityBanner: some View {
        let owl = store.activeOwlEvaluation
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: owl.state.sfSymbolName)
                .font(.title2)
                .foregroundStyle(owl.state == .celebrate ? palette.success : palette.accent)
                .frame(width: 40, height: 40)
                .background(owl.state == .celebrate ? palette.success.opacity(0.14) : palette.accentSoftFill)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(owl.badgeLabel.uppercased())
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(owl.state == .celebrate ? palette.success : palette.accent)
                    Spacer()
                    Text(owl.state.rawValue)
                        .font(.caption2.monospaced())
                        .foregroundStyle(palette.mutedInk)
                }

                Text(owl.headline)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)

                Text(owl.message)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .literaryCard(palette: palette, cornerRadius: 14)
        .accessibilityIdentifier("owl_checkin_banner")
    }

    @ViewBuilder
    private var eveningModuleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    "\(String(format: "%02d:%02d", store.preferences.eveningCraftHour, store.preferences.eveningCraftMinute)) BJT · Evening Literary Craft Slot",
                    systemImage: "moon.stars.fill"
                )
                .font(.caption.weight(.bold))
                .foregroundStyle(palette.accent)
                Spacer()
                if !store.isEveningCraftUnlockedNow {
                    Text(store.eveningCraftCountdownText)
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.subtleSurface)
                        .foregroundStyle(palette.secondaryInk)
                        .clipShape(Capsule())
                }
            }

            if !store.isEveningCraftUnlockedNow {
                HStack(spacing: 14) {
                    Image(systemName: "envelope.badge.shield.half.filled")
                        .font(.title2)
                        .foregroundStyle(palette.accent)
                        .frame(width: 42, height: 42)
                        .background(palette.accentSoftFill)
                        .clipShape(Circle())

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Tonight's Literary Craft Note Is Sealed")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text("Reveals automatically at \(String(format: "%02d:%02d", store.preferences.eveningCraftHour, store.preferences.eveningCraftMinute)) BJT so your morning reading stays spoiler-free. You can inspect the full 28-day syllabus anytime in Settings.")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                }
                .padding(18)
                .literaryCard(palette: palette, cornerRadius: 16)
            } else {
                switch cadencePlan.eveningModule {
                case .dailyCraftNote:
                    if let noteNum = cadencePlan.expectedCraftNoteNumber,
                       let note = store.craftNotes.first(where: { $0.noteNumber == noteNum }) {
                        CraftNoteCardView(note: note, store: store)
                    }
                case .weeklyCraftQuiz:
                    if let weekQuiz = store.weeklyQuizzes.first(where: { $0.weekNumber == cadencePlan.expectedWeekQuizNumber }) ?? store.weeklyQuizzes.first {
                        WeeklyCraftQuizView(quiz: weekQuiz, store: store)
                    }
                case .monthlyMilestoneExam:
                    if let exam = store.monthlyExams.first(where: { $0.examNumber == cadencePlan.expectedMonthlyExamNumber }) ?? store.monthlyExams.first {
                        MonthlyExamView(exam: exam, store: store)
                    }
                }
            }
        }
    }

    private func openReading(day: Int) {
        if let onSelectReadingDay {
            onSelectReadingDay(day)
        } else {
            pushedDayNumber = day
        }
    }

    private var fallbackEmptyReading: ReadingEntryDTO {
        ReadingEntryDTO(
            dayNumber: 1,
            dateBJT: "2026-12-01",
            unitNumber: 1,
            unitTheme: "Unit 1",
            author: "Homer",
            workTitle: "The Iliad",
            excerptLabel: "Book I",
            year: "c. 8th c. BCE",
            sourceLabel: "Public Domain",
            sourceURL: "https://monadnock.net/homer/iliad-1.html",
            estimatedMinutes: "6-8 min",
            isExcerpt: false,
            textBlocks: [],
            authorBackground: [],
            vocabulary: [],
            openQuestion: "",
            quiz: []
        )
    }
}
