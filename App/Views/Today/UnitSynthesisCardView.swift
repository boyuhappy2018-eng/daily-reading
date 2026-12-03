import SwiftUI
import DailyReadingCore

public struct UnitSynthesisCardView: View {
    public let synthesis: UnitSynthesisDTO
    public let stats: SummaryStatsDTO
    public let palette: ThemePalette

    public init(synthesis: UnitSynthesisDTO, stats: SummaryStatsDTO, palette: ThemePalette) {
        self.synthesis = synthesis
        self.stats = stats
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("DAY 7 UNIT REVIEW & KNOWLEDGE SYNTHESIS", systemImage: "sparkles.rectangle.stack.fill")
                    .font(.caption.weight(.bold))
                    .tracking(1.0)
                    .foregroundStyle(palette.accent)
                Spacer()
                Text("Unit \(synthesis.unitNumber)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.accentSoftFill)
                    .foregroundStyle(palette.accent)
                    .clipShape(Capsule())
            }

            Text(synthesis.synthesisHeadline)
                .font(LiteraryTypography.sectionHeadingFont(size: 21))
                .foregroundStyle(palette.primaryInk)

            // Part A: Honest consistency, streak & accuracy feedback from user's actual log
            HStack(spacing: 14) {
                statPill(label: "Streak", value: "\(stats.currentStreakDays)d")
                statPill(label: "Completed", value: "\(stats.totalDaysCompleted) readings")
                statPill(label: "Quiz Avg", value: String(format: "%.1f/3", stats.averageQuizScore))
            }

            Divider()

            // Part B: Cross-era intellectual synthesis
            ForEach(Array(synthesis.intellectualSynthesis.enumerated()), id: \.offset) { _, paragraph in
                Text(paragraph)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Seminar Threads Across the Seven Texts")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.primaryInk)

                ForEach(Array(synthesis.crossEraConnections.enumerated()), id: \.offset) { _, thread in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.caption2)
                            .foregroundStyle(palette.accent)
                            .padding(.top, 3)
                        Text(thread)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(12)
            .background(palette.subtleSurface.opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette, cornerRadius: 16)
        .accessibilityIdentifier("unit_synthesis_card")
    }

    private func statPill(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.mutedInk)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(palette.primaryInk)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(palette.subtleSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
