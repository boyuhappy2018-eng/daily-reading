import SwiftUI
import DailyReadingCore

public struct CraftNoteCardView: View {
    public let note: CraftNoteDTO
    public let store: CurriculumStore

    public init(note: CraftNoteDTO, store: CurriculumStore) {
        self.note = note
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("CRAFT NOTE #\(note.noteNumber)")
                            .font(.caption2.weight(.bold))
                            .tracking(1.0)
                            .foregroundStyle(palette.accent)
                        Text("·")
                            .foregroundStyle(palette.mutedInk)
                        Text(note.category.rawValue)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.secondaryInk)
                    }

                    Text(note.title)
                        .font(LiteraryTypography.sectionHeadingFont(size: 20))
                        .foregroundStyle(palette.primaryInk)

                    if let linked = note.linkedReadingLabel {
                        Text("Anchored in \(linked)")
                            .font(.caption)
                            .foregroundStyle(palette.mutedInk)
                    }
                }

                Spacer()

                Button {
                    store.toggleCraftNoteCompleted(noteNumber: note.noteNumber)
                } label: {
                    Label(
                        note.readCompleted ? "Archived" : "Mark Read",
                        systemImage: note.readCompleted ? "checkmark.circle.fill" : "circle"
                    )
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(note.readCompleted ? palette.success.opacity(0.15) : palette.subtleSurface)
                    .foregroundStyle(note.readCompleted ? palette.success : palette.primaryInk)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if let legend = note.notationLegend, !legend.isEmpty {
                Text(legend)
                    .font(.caption.monospaced())
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(palette.accentSoftFill)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            ForEach(note.items) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.term)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)

                    Text(item.definition)
                        .font(.footnote)
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)

                    if let effect = item.effect, !effect.isEmpty {
                        Text("Seminar Effect: \(effect)")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .italic()
                    }

                    ForEach(item.examples) { ex in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(ex.quote)
                                .font(LiteraryTypography.passageFont(family: store.preferences.fontFamily, size: 14, italic: true))
                                .foregroundStyle(palette.primaryInk)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("— \(ex.citation)")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(palette.mutedInk)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.elevatedCard)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .padding(12)
                .background(palette.subtleSurface.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Key Seminar Takeaways")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                ForEach(Array(note.keyTakeaways.enumerated()), id: \.offset) { _, takeaway in
                    HStack(alignment: .top, spacing: 6) {
                        Text("•")
                            .foregroundStyle(palette.accent)
                        Text(takeaway)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette, cornerRadius: 16)
    }
}

public struct CraftDeckView: View {
    public let store: CurriculumStore
    @State private var selectedCategory: CraftCategory? = nil

    public init(store: CurriculumStore) {
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var filteredNotes: [CraftNoteDTO] {
        let base = store.visibleCraftNotes
        guard let selectedCategory else { return base }
        return base.filter { $0.category == selectedCategory }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                domainFilterStrip

                ForEach(filteredNotes) { note in
                    CraftNoteCardView(note: note, store: store)
                }
            }
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(18)
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        #if os(iOS)
        .navigationTitle("Literary Craft Deck")
        #endif
    }

    private var domainFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterPill(title: "All 5 Domains (\(store.visibleCraftNotes.count))", isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(CraftCategory.allCases, id: \.self) { category in
                    filterPill(title: category.shortLabel, isSelected: selectedCategory == category) {
                        selectedCategory = category
                    }
                }
            }
        }
    }

    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(isSelected ? .bold : .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isSelected ? palette.accent : palette.elevatedCard)
                .foregroundStyle(isSelected ? Color.white : palette.primaryInk)
                .clipShape(Capsule())
                .overlay(
                    Capsule().strokeBorder(isSelected ? Color.clear : palette.borderHairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
