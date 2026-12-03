import SwiftUI
import DailyReadingCore

public struct StatsAndAnalyticsView: View {
    public let store: CurriculumStore

    public init(store: CurriculumStore) {
        self.store = store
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
                heatmapSection
                unitProgressSection
                assessmentsSummarySection
                quarterlyRetrospectiveCard(retro)
            }
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(18)
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        .navigationTitle("Progress & Streaks")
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
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(palette.primaryInk)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(palette.mutedInk)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette, cornerRadius: 14)
    }

    private var heatmapSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("28-Day Seminar Consistency Heatmap (BJT)", systemImage: "calendar")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text("Dec 2026 Cycle")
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
