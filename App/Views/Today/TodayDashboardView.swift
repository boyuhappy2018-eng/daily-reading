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
                morningReadingCard
                if store.preferences.minimalistMode {
                    quietDaySwitcher
                } else {
                    unitStripSelector
                    owlAccountabilityBanner
                    eveningModuleSection
                }
            }
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 18)
            #if os(macOS)
            .padding(.top, 12)
            .padding(.bottom, 24)
            #else
            .padding(.vertical, 20)
            #endif
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        #if os(iOS)
        .navigationTitle("Daily Reading")
        .navigationDestination(item: $pushedDayNumber) { dayNum in
            ReadingDetailView(dayNumber: dayNum, store: store, allowRightInspector: false)
        }
        #endif
        .sheet(isPresented: $showingSpecialEditionSheet) {
            SpecialEditionCommissionSheet(store: store) { newDay in
                if let onSelectReadingDay {
                    onSelectReadingDay(newDay)
                } else {
                    pushedDayNumber = newDay
                }
            }
        }
        #if os(iOS)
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
        #endif
    }

    private var streakHeroBanner: some View {
        let stats = store.summaryStats
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(store.effectiveDateBJT) · \(store.preferences.friendlyTimezoneLabel)")
                    .foregroundStyle(palette.secondaryInk)
                Spacer()
                Label("\(stats.currentStreakDays)-Day Streak", systemImage: "flame.fill")
                    .foregroundStyle(palette.accent)
                    .accessibilityIdentifier("today_streak_badge")
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            Divider()
            HStack {
                Text("\(stats.totalDaysCompleted) days completed")
                Spacer()
                Text("Quiz average  \(stats.averageQuizScore, specifier: "%.1f") / 3")
            }
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(palette.secondaryInk)
            HStack {
                Text("\(stats.perfectScoresCount) perfect scores")
                Spacer()
                Text("Craft deck  \(stats.craftNotesCompleted) / \(store.craftNotes.count)")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(palette.secondaryInk)
        }
    }

    private var currentUnitReadings: [ReadingEntryDTO] {
        let unitNum = activeReading.unitNumber
        let sameUnit = store.readings.filter { $0.unitNumber == unitNum }
        return sameUnit.isEmpty ? Array(store.readings.prefix(7)) : sameUnit
    }

    private var quietDaySwitcher: some View {
        let unlockedDays = store.visibleReadings
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(unlockedDays.enumerated()), id: \.element.id) { idx, item in
                    if idx > 0 {
                        Text("·")
                            .font(.caption)
                            .foregroundStyle(palette.mutedInk.opacity(0.6))
                    }
                    Button {
                        openReading(day: item.dayNumber)
                    } label: {
                        Text(item.completed ? "\(item.studyLabel) ✓" : item.studyLabel)
                            .font(.caption.weight(item.dayNumber == activeReading.dayNumber ? .semibold : .regular))
                            .foregroundStyle(item.dayNumber == activeReading.dayNumber ? palette.accent : palette.secondaryInk)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("unit_strip_day_\(item.dayNumber)")
                }
            }
            .padding(.horizontal, 2)
        }
    }

    @ViewBuilder
    private func unitPillView(for item: ReadingEntryDTO, expandEqually: Bool) -> some View {
        let unlocked = store.isReadingUnlocked(item)
        if unlocked {
            Button {
                openReading(day: item.dayNumber)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: item.completed ? "checkmark.circle.fill" : "circle.dotted")
                        .font(.caption)
                        .foregroundStyle(item.completed ? palette.success : palette.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Day \(item.dayNumber)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                            .lineLimit(1)
                        Text(item.author.components(separatedBy: " ").last ?? item.author)
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    if expandEqually {
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, expandEqually ? 8 : 12)
                .padding(.vertical, 8)
                .frame(maxWidth: expandEqually ? .infinity : nil, alignment: .leading)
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
                        .lineLimit(1)
                    Text(String(store.displayDateBJT(for: item.dateBJT).suffix(5)))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(palette.mutedInk.opacity(0.85))
                        .lineLimit(1)
                }
                if expandEqually {
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, expandEqually ? 8 : 12)
            .padding(.vertical, 8)
            .frame(maxWidth: expandEqually ? .infinity : nil, alignment: .leading)
            .background(palette.subtleSurface.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(palette.borderHairline.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            )
        }
    }

    private var unitStripSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(activeReading.unitTheme.uppercased())
                .font(.caption2.weight(.bold))
                .tracking(1.0)
                .foregroundStyle(palette.secondaryInk)

            if currentUnitReadings.count <= 7 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        ForEach(currentUnitReadings) { item in
                            unitPillView(for: item, expandEqually: true)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(currentUnitReadings) { item in
                                unitPillView(for: item, expandEqually: false)
                            }
                        }
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(currentUnitReadings) { item in
                            unitPillView(for: item, expandEqually: false)
                        }
                    }
                }
            }
        }
    }

    private var morningReadingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("DAY \(activeReading.dayNumber)  /  UNIT \(activeReading.unitNumber)")
                    .tracking(1.6)
                Spacer()
                Label(activeReading.estimatedMinutes, systemImage: "clock")
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(palette.accent)

            VStack(alignment: .leading, spacing: 6) {
                Text(activeReading.workTitle)
                    .font(LiteraryTypography.displayTitleFont(size: 38))
                    .foregroundStyle(palette.primaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(activeReading.author)
                    .font(.system(.title3, design: .serif).italic())
                    .foregroundStyle(palette.secondaryInk)
            }

            if !store.preferences.minimalistMode {
                GeometryReader { proxy in
                    HStack(spacing: 4) {
                        ForEach(currentUnitReadings) { reading in
                            Capsule().fill(reading.completed ? palette.accent : palette.borderHairline)
                        }
                    }
                    .frame(width: proxy.size.width)
                }
                .frame(height: 4)
                .accessibilityHidden(true)
            }

            Text(activeReading.excerptLabel)
                .font(.subheadline)
                .foregroundStyle(palette.secondaryInk)

            if !store.preferences.minimalistMode,
               PassageLayoutEngine.shouldDisplayExcerptContext(for: activeReading),
               let ctx = activeReading.excerptContext {
                Text(ctx)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryInk)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.subtleSurface.opacity(0.65))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 12) {
                if !store.preferences.minimalistMode {
                    Text("\(activeReading.vocabulary.count) words · \(activeReading.quiz.count) questions")
                        .font(.caption)
                        .foregroundStyle(palette.mutedInk)
                }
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
                .controlSize(.large)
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
