import SwiftUI
import DailyReadingCore

public enum LibraryGroupingMode: String, CaseIterable, Identifiable {
    case unit = "By Unit"
    case era = "By Era"
    case genre = "By Genre"
    case author = "By Author"

    public var id: String { rawValue }
}

public struct LibraryBrowserView: View {
    public let store: CurriculumStore
    public var onSelectReadingDay: ((Int) -> Void)?

    @State private var grouping: LibraryGroupingMode = .unit
    @State private var searchQuery: String = ""
    @State private var pushedDay: Int? = nil

    public init(store: CurriculumStore, onSelectReadingDay: ((Int) -> Void)? = nil) {
        self.store = store
        self.onSelectReadingDay = onSelectReadingDay
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var filteredReadings: [ReadingEntryDTO] {
        let base = store.visibleReadings
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return base }
        return base.filter { entry in
            entry.author.lowercased().contains(q)
                || entry.workTitle.lowercased().contains(q)
                || entry.unitTheme.lowercased().contains(q)
                || entry.resolvedEra.lowercased().contains(q)
                || entry.resolvedGenre.lowercased().contains(q)
        }
    }

    private var groupedSections: [(title: String, items: [ReadingEntryDTO])] {
        let dict: [String: [ReadingEntryDTO]]
        switch grouping {
        case .unit:
            dict = Dictionary(grouping: filteredReadings, by: \.unitTheme)
        case .era:
            dict = Dictionary(grouping: filteredReadings, by: \.resolvedEra)
        case .genre:
            dict = Dictionary(grouping: filteredReadings, by: \.resolvedGenre)
        case .author:
            dict = Dictionary(grouping: filteredReadings, by: \.author)
        }
        return dict.keys.sorted().map { key in
            (title: key, items: (dict[key] ?? []).sorted { $0.dayNumber < $1.dayNumber })
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                #if os(macOS)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(palette.mutedInk)
                    TextField("Search author, title, era, or genre", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(palette.mutedInk)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(palette.elevatedCard)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(palette.borderHairline, lineWidth: 1)
                )
                #endif

                Picker("Group By", selection: $grouping) {
                    ForEach(LibraryGroupingMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                ForEach(groupedSections, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(section.title.uppercased())
                            .font(.caption.weight(.bold))
                            .tracking(0.9)
                            .foregroundStyle(palette.accent)
                            .padding(.top, 4)

                        ForEach(section.items) { entry in
                            Button {
                                if let onSelectReadingDay {
                                    onSelectReadingDay(entry.dayNumber)
                                } else {
                                    pushedDay = entry.dayNumber
                                }
                            } label: {
                                readingRowCard(entry)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("library_row_day_\(entry.dayNumber)")
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Label(
                        "Year \(store.horizonSnapshot.currentYearNumber) (\(store.horizonSnapshot.completedInCurrentYear)/\(store.horizonSnapshot.readingsPerYear)) · \(store.horizonSnapshot.threeYearTargetDays)-Day 3-Year Canon",
                        systemImage: "infinity.circle"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)

                    Text("\(store.horizonSnapshot.loadedDaysCount) days loaded · \(store.horizonSnapshot.readingsPerYear) readings/year (\(store.horizonSnapshot.unitsPerYear) Units/yr); finish early to roll straight into Year \(store.horizonSnapshot.currentYearNumber + 1). Next unit: \(store.horizonSnapshot.nextUnitBlueprint.title) (Days \(store.horizonSnapshot.nextUnitBlueprint.dayRange.lowerBound)–\(store.horizonSnapshot.nextUnitBlueprint.dayRange.upperBound)).")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .literaryCard(palette: palette, cornerRadius: 13)
            }
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(18)
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        #if os(iOS)
        .navigationTitle("Reading Archive")
        .searchable(text: $searchQuery, prompt: "Search author, title, era, or genre")
        .navigationDestination(item: $pushedDay) { dayNum in
            ReadingDetailView(dayNumber: dayNum, store: store, allowRightInspector: false)
        }
        #endif
    }

    private func readingRowCard(_ entry: ReadingEntryDTO) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(spacing: 2) {
                Text(entry.isSpecialEdition ? "EXTRA" : "DAY")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.mutedInk)
                Text(entry.isSpecialEdition ? "✦" : "\(entry.dayNumber)")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(palette.accent)
            }
            .frame(width: 48, height: 48)
            .background(palette.accentSoftFill)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.workTitle)
                        .font(.headline)
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if !entry.isExcerpt {
                        Text("Complete Text")
                            .font(.caption2.weight(.semibold))
                            .fixedSize()
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(palette.subtleSurface)
                            .foregroundStyle(palette.secondaryInk)
                            .clipShape(Capsule())
                    }
                }

                Text("\(entry.author) · \(entry.excerptLabel)")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)

                Text("\(entry.resolvedEra) · \(entry.resolvedGenre) · \(entry.estimatedMinutes)")
                    .font(.caption2)
                    .foregroundStyle(palette.mutedInk)
            }

            Spacer()

            if entry.completed {
                VStack(alignment: .trailing, spacing: 2) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(palette.success)
                    if let s = entry.score {
                        Text("\(s)/3")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(palette.success)
                    }
                }
            } else {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .padding(14)
        .literaryCard(palette: palette, cornerRadius: 13)
    }
}
