import SwiftUI
import DailyReadingCore

public struct StatsAndAnalyticsView: View {
    public let store: CurriculumStore
    public let onSelectReadingDay: ((Int) -> Void)?

    public init(store: CurriculumStore, onSelectReadingDay: ((Int) -> Void)? = nil) {
        self.store = store
        self.onSelectReadingDay = onSelectReadingDay
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        let stats = store.summaryStats
        let retro = StreakAndStatsEngine.buildQuarterlyRetrospective(readings: store.readings)

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                metricsGrid(stats: stats)
                catchUpLogSection
                mistakeNotebookSection
                heatmapSection
                genreAccuracySection
                unitProgressSection
                assessmentsSummarySection
                quarterlyRetrospectiveCard(retro)
            }
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(18)
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        #if os(iOS)
        .navigationTitle("Progress & Streaks")
        #endif
    }

    private func metricsGrid(stats: SummaryStatsDTO) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 12)], spacing: 12) {
            statTile(
                label: "Current Streak",
                value: "\(stats.currentStreakDays) Days",
                detail: "Longest: \(stats.longestStreakDays) days",
                icon: "flame.fill"
            )
            statTile(
                label: "Readings Completed",
                value: "\(stats.totalDaysCompleted)",
                detail: String(format: "%.0f%% of assigned", stats.completionRate * 100),
                icon: "book.closed.fill"
            )
            statTile(
                label: "Average Quiz Score",
                value: String(format: "%.2f / 3", stats.averageQuizScore),
                detail: "\(stats.perfectScoresCount) perfect 3/3 scores",
                icon: "target"
            )
            statTile(
                label: "Craft Notes Read",
                value: "\(stats.craftNotesCompleted) / \(store.craftNotes.count)",
                detail: "\(store.flattenedVocabulary.count) vocabulary words banked",
                icon: "rectangle.stack.fill"
            )
        }
    }

    private func statTile(label: String, value: String, detail: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(label, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(palette.primaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(palette.mutedInk)
                .lineLimit(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .literaryCard(palette: palette, cornerRadius: 14)
    }

    private var catchUpLogSection: some View {
        let debt = store.currentScheduleDebtDays
        let history = store.preferences.catchUpHistory
        let targetDay = store.recommendedAnchorDay
        let needsDayAnchorSync = store.completedTodayStandardDay != nil && store.currentAnchoredScheduleDay != store.completedTodayStandardDay
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Schedule Cadence & Catch-Up Log", systemImage: "clock.arrow.circlepath")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(debt == 0 ? "On Track · 0d Debt" : "\(debt)d Behind")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(debt == 0 ? palette.success.opacity(0.15) : palette.warning.opacity(0.16))
                    .foregroundStyle(debt == 0 ? palette.success : palette.warning)
                    .clipShape(Capsule())
            }

            HStack(spacing: 10) {
                Text(
                    history.isEmpty
                    ? "Catch-Up Anchor used: 0 times."
                    : "Catch-Up Anchor used: \(history.count) time\(history.count == 1 ? "" : "s")."
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.primaryInk)

                Spacer()

                if debt > 0 || needsDayAnchorSync {
                    Button("Clear Debt · Set Today = Day \(targetDay)") {
                        store.reanchorScheduleToDay(targetDay)
                    }
                    .font(.caption2.weight(.semibold))
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .accessibilityIdentifier("progress_clear_debt_button")
                }
            }

            if !history.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(history.reversed().prefix(8)) { event in
                        HStack(spacing: 8) {
                            Text(event.usedOnDateBJT)
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(palette.accent)
                            Text("Anchored Today = Day \(event.anchoredDayNumber)")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(palette.primaryInk)
                            Spacer()
                            Text(event.clearedDebtDays > 0 ? "Cleared \(event.clearedDebtDays)d debt" : "Re-anchored")
                                .font(.caption2)
                                .foregroundStyle(palette.secondaryInk)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.subtleSurface.opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }

            Text("Real completion timestamps and calendar streaks are strictly preserved and never altered.")
                .font(.caption2)
                .foregroundStyle(palette.mutedInk)
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
        .accessibilityIdentifier("catch_up_log_card")
    }

    private var mistakeNotebookSection: some View {
        let mistakes = store.mistakeBook
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Mistake Notebook", systemImage: "exclamationmark.bubble.fill")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(mistakes.isEmpty ? "Clean Slate · 0 Missed" : "\(mistakes.count) To Review")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(mistakes.isEmpty ? palette.success.opacity(0.15) : palette.warning.opacity(0.16))
                    .foregroundStyle(mistakes.isEmpty ? palette.success : palette.warning)
                    .clipShape(Capsule())
            }

            if mistakes.isEmpty {
                Text("Every completed question so far is spot-on. Any missed or skipped MCQ across Daily Readings, Weekly Craft Quizzes, or Monthly Exams will automatically collect here for rapid review and AI tutoring.")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(mistakes.prefix(12)) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.sourceTitle)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.accent)
                            Text("· \(item.authorOrDomain)")
                                .font(.caption2)
                                .foregroundStyle(palette.mutedInk)
                            Spacer()
                            Text(item.wasSkipped ? "Skipped" : "Picked \(item.chosenKey) → \(item.question.correctKey)")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(palette.warning.opacity(0.18))
                                .foregroundStyle(palette.warning)
                                .clipShape(Capsule())
                        }

                        Text(item.question.prompt)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("Explanation: \(item.question.explanation)")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)

                        if item.sourceKind == .dailyReading {
                            HStack(spacing: 8) {
                                Spacer()
                                if let onSelectReadingDay {
                                    Button("Revisit Day \(item.sourceNumber)") {
                                        onSelectReadingDay(item.sourceNumber)
                                    }
                                    .font(.caption2.weight(.semibold))
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                Button {
                                    onSelectReadingDay?(item.sourceNumber)
                                    Task {
                                        await store.requestQuizDeepDive(
                                            dayNumber: item.sourceNumber,
                                            question: item.question,
                                            chosenKey: item.chosenKey
                                        )
                                    }
                                } label: {
                                    Label("Ask AI Tutor Why", systemImage: "sparkles")
                                        .font(.caption2.weight(.semibold))
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(palette.accent)
                                .controlSize(.mini)
                            }
                        }
                    }
                    .padding(12)
                    .background(palette.subtleSurface.opacity(0.6))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
        .accessibilityIdentifier("mistake_notebook_card")
    }

    private var genreAccuracySection: some View {
        let stats = store.genreAccuracyStats
        return Group {
            if !stats.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Accuracy by Literary Form", systemImage: "chart.bar.doc.horizontal.fill")
                        .font(LiteraryTypography.sectionHeadingFont(size: 18))
                        .foregroundStyle(palette.primaryInk)

                    ForEach(stats) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(item.label)
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(palette.primaryInk)
                                Spacer()
                                Text("\(item.correctAnswers)/\(item.totalQuestions) (\(Int(item.accuracyFraction * 100))%) · \(item.readingsCompleted)d")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(palette.secondaryInk)
                            }
                            ProgressView(value: item.accuracyFraction)
                                .tint(item.accuracyFraction >= 0.85 ? palette.success : palette.accent)
                        }
                        .padding(10)
                        .background(palette.subtleSurface.opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .padding(18)
                .literaryCard(palette: palette, cornerRadius: 16)
            }
        }
    }

    private var heatmapSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("28-Day Seminar Consistency Heatmap", systemImage: "calendar")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text("28-Day Cycle")
                    .font(.caption)
                    .foregroundStyle(palette.mutedInk)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 8) {
                ForEach(store.streakHeatmap) { cell in
                    VStack(spacing: 2) {
                        Text(cell.dayNumber.map { "D\($0)" } ?? "·")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(cell.completed ? Color.white : palette.secondaryInk)
                        if let score = cell.score, cell.completed {
                            Text("\(score)/3")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.9))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(heatmapCellColor(cell))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
    }

    private func heatmapCellColor(_ cell: StreakHeatmapDay) -> Color {
        if cell.completed {
            return (cell.score == 3) ? palette.success : palette.accent
        }
        if cell.isFuture {
            return palette.subtleSurface.opacity(0.55)
        }
        return palette.warning.opacity(0.22)
    }

    private var unitProgressSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Thematic Unit Mastery", systemImage: "circle.hexagongrid.fill")
                .font(LiteraryTypography.sectionHeadingFont(size: 18))
                .foregroundStyle(palette.primaryInk)

            ForEach(store.unitProgressList) { unit in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(unit.unitTheme)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                        Spacer()
                        Text("\(unit.completedDays)/\(unit.totalDays) Days · Avg \(String(format: "%.1f/3", unit.averageScore))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(palette.secondaryInk)
                    }
                    ProgressView(value: unit.progressFraction)
                        .tint(palette.accent)
                }
                .padding(12)
                .background(palette.subtleSurface.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
    }

    private var assessmentsSummarySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Checkpoint & Milestone Archive", systemImage: "rosette")
                .font(LiteraryTypography.sectionHeadingFont(size: 18))
                .foregroundStyle(palette.primaryInk)

            ForEach(store.weeklyQuizzes) { wq in
                HStack {
                    Text("Week \(wq.weekNumber) Craft Check (\(wq.dateBJT))")
                        .font(.subheadline)
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Text(wq.status == .completed ? "\(wq.score ?? 0)/6" : "Pending (Day 7)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(wq.status == .completed ? palette.success : palette.secondaryInk)
                }
            }

            Divider()

            ForEach(store.monthlyExams) { me in
                HStack {
                    Text("Monthly Milestone Exam #\(me.examNumber) (\(me.dateBJT))")
                        .font(.subheadline)
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Text(me.status == .completed ? "\(me.score ?? 0)/12" : "Scheduled Day 28")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(me.status == .completed ? palette.success : palette.secondaryInk)
                }
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
    }

    private func quarterlyRetrospectiveCard(_ retro: QuarterlyRetrospectiveDTO) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Quarterly Term Canon Trajectory (84-Day Horizon)", systemImage: "compass.drawing")
                .font(LiteraryTypography.sectionHeadingFont(size: 18))
                .foregroundStyle(palette.primaryInk)

            Text(retro.narrativeSummary)
                .font(.footnote)
                .foregroundStyle(palette.secondaryInk)

            Text("Eras Engaged: \(retro.masteredEras.joined(separator: " · "))")
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.primaryInk)

            Text("Upcoming Spiral Horizons: \(retro.underrepresentedTraditions.prefix(4).joined(separator: ", "))")
                .font(.caption)
                .foregroundStyle(palette.mutedInk)

            Text(retro.complexityTierRecommendation)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.accent)
                .padding(.top, 2)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette, cornerRadius: 16)
    }
}
