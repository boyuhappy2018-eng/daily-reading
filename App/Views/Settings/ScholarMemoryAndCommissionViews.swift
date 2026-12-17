import SwiftUI
import DailyReadingCore

/// Dedicated Long-Term Scholar Memory & Continuous AI Preferences Window/Sheet.
/// Stored locally on device — switching between Gemini, Groq, OpenAI, or any provider
/// never loses your seminar continuity or preferences.
public struct ScholarMemoryStudioView: View {
    public let store: CurriculumStore
    @Environment(\.dismiss) private var dismiss

    @State private var newPinnedMemory: String = ""

    public init(store: CurriculumStore) {
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        @Bindable var bindableStore = store
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("Provider-Independent Memory", systemImage: "brain.head.profile")
                                .font(LiteraryTypography.sectionHeadingFont(size: 20))
                                .foregroundStyle(palette.primaryInk)
                            Spacer()
                            Text("SAFE ACROSS API SWITCHES")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(palette.success.opacity(0.15))
                                .foregroundStyle(palette.success)
                                .clipShape(Capsule())
                        }

                        Text("Passage mode omits your profile. Guided shares your profile and mistakes. Deep can also share recent reflections and questions. This setting applies to the tutor and course generation.")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .literaryCard(palette: palette)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Intellectual Profile & Seminar Style")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)

                        Picker("Tutor Critique Style", selection: $bindableStore.scholarMemory.critiqueTone) {
                            ForEach(ScholarMemoryProfile.CritiqueTone.allCases) { tone in
                                Text(tone.rawValue).tag(tone)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker("Preferred Rigor", selection: $bindableStore.scholarMemory.preferredDifficulty) {
                            ForEach(ScholarMemoryProfile.DifficultyLevel.allCases) { level in
                                Text(level.rawValue).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Reader Background & Goals")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.secondaryInk)
                            TextField("Your goals as a reader...", text: $bindableStore.scholarMemory.readerBioAndGoals, axis: .vertical)
                                .lineLimit(2...4)
                                .textFieldStyle(.roundedBorder)
                                .font(.footnote)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Favorite Themes, Eras & Authors")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.secondaryInk)
                            TextField("e.g. Greek tragedy, Stoicism, Tang poetry, Russian realism...", text: $bindableStore.scholarMemory.favoriteThemesAndAuthors, axis: .vertical)
                                .lineLimit(2...4)
                                .textFieldStyle(.roundedBorder)
                                .font(.footnote)
                        }
                    }
                    .padding(16)
                    .literaryCard(palette: palette)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Pinned Standing Memories")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)

                        HStack(spacing: 8) {
                            TextField("Add a standing rule (e.g. Always compare with Chinese classics when relevant)...", text: $newPinnedMemory)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)
                                .onSubmit(commitPin)

                            Button("Pin") {
                                commitPin()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(palette.accent)
                            .controlSize(.small)
                        }

                        if store.scholarMemory.pinnedMemories.isEmpty {
                            Text("No pinned memory items yet. Pin anything you want your AI tutor to remember across every future unit.")
                                .font(.caption)
                                .foregroundStyle(palette.mutedInk)
                        } else {
                            ForEach(store.scholarMemory.pinnedMemories, id: \.self) { item in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "pin.fill")
                                        .font(.caption2)
                                        .foregroundStyle(palette.accent)
                                        .padding(.top, 3)
                                    Text(item)
                                        .font(.footnote)
                                        .foregroundStyle(palette.primaryInk)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer()
                                    Button {
                                        store.removePinnedMemory(item)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(palette.mutedInk)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(10)
                                .background(palette.subtleSurface.opacity(0.65))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }
                    .padding(16)
                    .literaryCard(palette: palette)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Long-Form Preference Notes (Standing Instructions)")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)

                        TextEditor(text: $bindableStore.scholarMemory.longFormPreferenceNotes)
                            .font(.footnote)
                            .frame(minHeight: 120)
                            .padding(8)
                            .scrollContentBackground(.hidden)
                            .background(palette.subtleSurface.opacity(0.7))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .padding(16)
                    .literaryCard(palette: palette)

                    VStack(alignment: .leading, spacing: 8) {
                        Label("Live Auto-Captured Learning Context (Fed to AI)", systemImage: "waveform.path.ecg")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)

                        Text(store.adaptivePerformanceDigest)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.subtleSurface.opacity(0.6))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .padding(16)
                    .literaryCard(palette: palette)
                }
                .padding(20)
            }
            .background(palette.canvasBackground.ignoresSafeArea())
            .navigationTitle("Scholar Memory & AI Preferences")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 640, minHeight: 620)
        #endif
    }

    private func commitPin() {
        store.addPinnedMemory(newPinnedMemory)
        newPinnedMemory = ""
    }
}

/// Interactive pre-generation curator sheet giving the reader meaningful choices
/// BEFORE AI generates the next 7-day Unit.
public struct NextUnitCuratorSheet: View {
    public let store: CurriculumStore
    @Environment(\.dismiss) private var dismiss

    @State private var preview: GeneratedPreview?
    @State private var choices = UnitGenerationChoices()
    @State private var themeOptions: [String] = []

    public init(store: CurriculumStore) {
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var nextUnitNumber: Int {
        store.horizonSnapshot.nextUnitBlueprint.unitNumber
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Curate Unit \(nextUnitNumber) Before Generating")
                            .font(LiteraryTypography.sectionHeadingFont(size: 20))
                            .foregroundStyle(palette.primaryInk)
                        Text("Pick the thematic direction, intellectual rigor, and learning focus. Your tutor context setting controls which learning history is shared.")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("1. Choose Thematic Direction")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)

                        ForEach(themeOptions, id: \.self) { option in
                            let isSelected = (choices.selectedThemeOption == option)
                            Button {
                                choices.selectedThemeOption = option
                            } label: {
                                HStack {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                                    Text(option)
                                        .font(.footnote.weight(isSelected ? .semibold : .regular))
                                        .foregroundStyle(palette.primaryInk)
                                        .multilineTextAlignment(.leading)
                                    Spacer()
                                }
                                .padding(10)
                                .background(isSelected ? palette.accentSoftFill : palette.subtleSurface.opacity(0.6))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }

                        TextField("Or type a custom Unit theme...", text: $choices.selectedThemeOption)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                    }
                    .padding(14)
                    .literaryCard(palette: palette)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("2. Rigor & Pedagogical Priority")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)

                        Picker("Rigor", selection: $choices.difficulty) {
                            ForEach(ScholarMemoryProfile.DifficultyLevel.allCases) { level in
                                Text(level.rawValue).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker("Focus Priority", selection: $choices.focusPriority) {
                            ForEach(UnitGenerationChoices.FocusPriority.allCases) { focus in
                                Text(focus.rawValue).tag(focus)
                            }
                        }

                        TextField("Optional: specific authors, eras, or questions to include...", text: $choices.customAuthorOrTopicNote, axis: .vertical)
                            .lineLimit(2...3)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)

                        Toggle("Adapt to my Mistake Notebook, Reflections & Seminar Chats", isOn: $choices.incorporatePastPerformanceAndChat)
                            .font(.caption.weight(.medium))
                    }
                    .padding(14)
                    .literaryCard(palette: palette)

                    if let message = store.expansionStatusMessage, !store.isExpandingCurriculum {
                        Text(message).font(.caption).foregroundStyle(palette.secondaryInk)
                    }
                    HStack {
                        Button("Cancel") { dismiss() }
                            .buttonStyle(.bordered)
                        Spacer()
                        Button {
                            Task {
                                if let pack = await store.generateNextUnitWithAI(choices: choices) {
                                    preview = GeneratedPreview(pack: pack)
                                }

                            }
                        } label: {
                            if store.isExpandingCurriculum {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Label("Generate Curated Unit \(nextUnitNumber)", systemImage: "sparkles")
                                    .font(.subheadline.weight(.semibold))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.accent)
                        .disabled(store.isExpandingCurriculum)
                    }
                }
                .padding(20)
            }
            .background(palette.canvasBackground.ignoresSafeArea())
            .sheet(item: $preview) { draft in
                GeneratedReview(draft: draft, store: store) { dismiss() }
            }
            .navigationTitle("Unit \(nextUnitNumber) Choices")
            .onAppear {
                let opts = AICurriculumService.suggestedThemeChoices(forUnit: nextUnitNumber)
                themeOptions = opts
                if choices.selectedThemeOption.isEmpty {
                    choices.selectedThemeOption = opts.first ?? ""
                }
                choices.difficulty = store.scholarMemory.preferredDifficulty
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 540)
        #endif
    }
}

/// On-demand Special Edition Commission sheet: whenever the reader is in the mood,
/// commission a single bespoke bonus reading with any mood, author, genre, or constraints.
public struct SpecialEditionCommissionSheet: View {
    public let store: CurriculumStore
    public let onReadingCreated: ((Int) -> Void)?
    @Environment(\.dismiss) private var dismiss

    @State private var preview: GeneratedPreview?
    @State private var request = SpecialEditionRequest()
    @State private var localError: String? = nil

    private let genreSuggestions = [
        "Any Literary / Philosophical Form",
        "Lyric Poem or Sonnet",
        "Philosophical Essay or Letter",
        "Tragic or Dramatic Monologue",
        "Short Fiction or Fable",
        "Political / Historical Speech"
    ]

    public init(store: CurriculumStore, onReadingCreated: ((Int) -> Void)? = nil) {
        self.store = store
        self.onReadingCreated = onReadingCreated
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Commission a Special Edition Reading", systemImage: "wand.and.stars")
                            .font(LiteraryTypography.sectionHeadingFont(size: 20))
                            .foregroundStyle(palette.primaryInk)
                        Text("In the mood for something specific tonight? Describe any theme, mood, author, or intellectual question and your AI curator will assemble a draft bonus reading with vocabulary, context, and 3 MCQs.")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("What are you in the mood to read?")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.primaryInk)
                            TextField("e.g. A Stoic letter on overcoming anxiety, or a misty autumn poem contrasting nature with ambition...", text: $request.topicOrPrompt, axis: .vertical)
                                .lineLimit(2...4)
                                .textFieldStyle(.roundedBorder)
                                .font(.footnote)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Preferred Author, Culture, or Era (Optional)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.primaryInk)
                            TextField("e.g. Seneca, Emily Dickinson, Lu Xun, Montaigne, Romanticism...", text: $request.preferredAuthorOrEra)
                                .textFieldStyle(.roundedBorder)
                                .font(.footnote)
                        }

                        Picker("Literary Form", selection: $request.preferredGenre) {
                            ForEach(genreSuggestions, id: \.self) { genre in
                                Text(genre).tag(genre)
                            }
                        }

                        Picker("Reading Length", selection: $request.targetLength) {
                            ForEach(SpecialEditionRequest.TargetLength.allCases) { len in
                                Text(len.rawValue).tag(len)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Extra Requirements (Optional)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.primaryInk)
                            TextField("e.g. Make Q3 compare with Macbeth; focus on rhythmic irony...", text: $request.customConstraints, axis: .vertical)
                                .lineLimit(2...3)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)
                        }
                    }
                    .padding(16)
                    .literaryCard(palette: palette)

                    if let err = localError ?? store.expansionStatusMessage, !err.isEmpty {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack {
                        Button("Cancel") { dismiss() }
                            .buttonStyle(.bordered)
                        Spacer()
                        Button {
                            localError = nil
                            Task {
                                if let created = await store.commissionSpecialEdition(request: request) {
                                    preview = GeneratedPreview(pack: SupplementalCurriculumPackDTO(
                                        readings: [created], craftNotes: [], weeklyCraftQuizzes: [], monthlyExams: []
                                    ))
                                } else {
                                    localError = store.expansionStatusMessage
                                }
                            }
                        } label: {
                            if store.isCommissioningSpecialEdition {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Label("Commission Bonus Reading", systemImage: "sparkles")
                                    .font(.subheadline.weight(.semibold))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.accent)
                        .disabled(
                            store.isCommissioningSpecialEdition ||
                            request.topicOrPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                    }
                }
                .padding(20)
            }
            .background(palette.canvasBackground.ignoresSafeArea())
            .sheet(item: $preview) { draft in
                GeneratedReview(draft: draft, store: store) {
                    if let entry = draft.pack.readings.first { onReadingCreated?(entry.dayNumber) }
                    dismiss()
                }
            }
            .navigationTitle("Special Edition")
        }
        #if os(macOS)
        .frame(minWidth: 540, minHeight: 500)
        #endif
    }
}

private struct GeneratedPreview: Identifiable {
    let id = UUID()
    let pack: SupplementalCurriculumPackDTO
}

private struct GeneratedReview: View {
    let draft: GeneratedPreview
    let store: CurriculumStore
    let onAccepted: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Text("Check the wording against each linked edition. Structural checks cannot confirm that a quotation is authentic.")
                    .font(.callout)
                ForEach(draft.pack.readings.sorted { $0.dayNumber < $1.dayNumber }) { entry in
                    DisclosureGroup {
                        if let source = URL(string: entry.sourceURL) {
                            Link(entry.sourceLabel, destination: source)
                        }
                        Text(entry.textBlocks.map { block in
                            (block.speaker.map { $0 + "\n" } ?? "") + block.lines.joined(separator: "\n")
                        }.joined(separator: "\n\n"))
                        .font(.system(.body, design: .serif))
                        .textSelection(.enabled)
                        Text(entry.openQuestion).italic()
                        Text(entry.vocabulary.map(\.word).joined(separator: " · ")).font(.caption)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(entry.workTitle).font(.headline)
                            Text("\(entry.studyLabel) · \(entry.author) · \(entry.dateBJT)").font(.caption)
                        }
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Review generated readings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Discard") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add to library") {
                        if store.acceptGenerated(draft.pack) {
                            dismiss()
                            onAccepted()
                        } else {
                            error = store.expansionStatusMessage ?? "Could not save this draft."
                        }
                    }
                }
            }
        }
        .frame(minWidth: 300, minHeight: 400)
    }
}
