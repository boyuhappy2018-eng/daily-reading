import SwiftUI
import DailyReadingCore

public struct GeminiSeminarTutorView: View {
    public let entry: ReadingEntryDTO
    public let store: CurriculumStore

    @State private var draftMessage: String = ""
    @State private var copied = false
    public var initialQuestion = ""
    @State private var quickAPIKey: String = ""
    @State private var showQuickKeyEntry: Bool = false
    @State private var showMemoryStudio: Bool = false
    @State private var showAISetupWizard: Bool = false

    public init(entry: ReadingEntryDTO, store: CurriculumStore, initialQuestion: String = "") {
        self.initialQuestion = initialQuestion
        self.entry = entry
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var hasConfiguredKey: Bool {
        !store.aiConfiguration.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var turns: [SeminarDialogueTurn] {
        store.seminarTurns(for: entry.dayNumber)
    }

    private var isThinking: Bool {
        store.isTutorThinkingByDay[entry.dayNumber] ?? false
    }

    private var activeModelLabel: String {
        let model = store.aiConfiguration.modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.isEmpty ? AICompanionConfiguration.defaultGeminiModel : model
    }

    private var seminarGeminiPresets: [(id: String, title: String, subtitle: String)] {
        [
            ("gemini-helium", "Helium", "Fast Everyday"),
            ("gemini-4-neon", "Neon", "Deep Analysis"),
            ("gemini-4-carbon", "Carbon", "Flagship Reasoning"),
            ("gemini-4-hydrogen", "Hydrogen", "Classic")
        ]
    }

    private var friendlyModelPillLabel: String {
        switch activeModelLabel.lowercased() {
        case "gemini-helium": return "Helium"
        case "gemini-4-neon": return "Neon"
        case "gemini-4-carbon": return "Carbon"
        case "gemini-4-hydrogen": return "Hydrogen"
        default: return activeModelLabel
        }
    }

    private var scale: Double {
        store.preferences.globalFontScale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: LiteraryTypography.scaled(14, by: scale)) {
            headerSection

            if !hasConfiguredKey {
                setupCalloutCard
            }

            contextControls
            starterChipsStrip

            if !turns.isEmpty {
                conversationFeed
            } else if hasConfiguredKey {
                emptyConversationPlaceholder
            }

            if isThinking {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text((store.aiConfiguration.provider == .googleGemini && store.aiConfiguration.enableGoogleSearchGrounding)
                         ? "Gemini is close-reading and grounding with Google Search..."
                         : "Seminar tutor is close-reading the passage...")
                        .font(LiteraryTypography.uiFont(12, scale: scale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(.vertical, 4)
            }

            if let errorMessage = store.tutorErrorByDay[entry.dayNumber], !errorMessage.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(LiteraryTypography.uiFont(12, scale: scale))
                            .foregroundStyle(palette.warning)
                        Text(errorMessage)
                            .font(LiteraryTypography.uiFont(12, scale: scale))
                            .foregroundStyle(palette.warning)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let retryText = store.failedSeminarMessageByDay[entry.dayNumber], !retryText.isEmpty {
                        HStack {
                            Spacer()
                            Button {
                                sendMessage(retryText)
                            } label: {
                                Label("Retry Message", systemImage: "arrow.clockwise")
                                    .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .disabled(isThinking)
                        }
                    }
                }
                .padding(LiteraryTypography.scaled(10, by: scale))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.warning.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            composerBar
            HStack {
                Button(copied ? "Copied" : "Copy for ChatGPT") {
                    ClipboardHelper.copyText(GeminiSeminarEngine.handoff(entry: entry, question: draftMessage))
                    copied = true
                }
                if let url = URL(string: "https://chatgpt.com/") { Link("Open ChatGPT", destination: url) }
            }
            .font(.caption)
            Text("Copies only the passage and your question. Paste in ChatGPT to use your subscription.")
                .font(.caption).foregroundStyle(palette.secondaryInk)
        }
        .padding(LiteraryTypography.scaled(16, by: scale))
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette)
        .onChange(of: entry.dayNumber, initial: true) { _, _ in
            draftMessage = initialQuestion
            copied = false
        }
        .onChange(of: draftMessage) { _, _ in copied = false }
        .sheet(isPresented: $showMemoryStudio) {
            ScholarMemoryStudioView(store: store)
        }
        .sheet(isPresented: $showAISetupWizard) {
            AISetupWizardSheet(store: store)
        }
        .accessibilityIdentifier("gemini_seminar_tutor_card")
    }

    private var contextControls: some View {
        @Bindable var model = store
        return VStack(alignment: .leading, spacing: 6) {
            Picker("Tutor context", selection: $model.tutorMode) {
                ForEach(["Passage","Guided","Deep"], id: \.self) { Text($0).tag($0) }
            }.pickerStyle(.segmented)
            Text(store.tutorMode == "Passage" ? "This reading and question only. Chats still sync." :
                 store.tutorMode == "Guided" ? "Includes profile, mistakes, earlier texts and eight recent turns." :
                 "Adds reflections & cross-day seminar notes.")
                .font(.caption).foregroundStyle(palette.secondaryInk)
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Label("Socratic Seminar", systemImage: "sparkles.rectangle.stack.fill")
                    .font(LiteraryTypography.uiFont(16.5, weight: .semibold, design: .serif, scale: scale))
                    .foregroundStyle(palette.primaryInk)

                Spacer()

                Button {
                    showMemoryStudio = true
                } label: {
                    Label("Memory", systemImage: "brain.head.profile")
                        .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Open Long-Term Scholar Memory & Preferences (preserved across all API providers)")

                if !turns.isEmpty {
                    Button {
                        store.clearSeminarHistory(dayNumber: entry.dayNumber)
                    } label: {
                        Image(systemName: "trash")
                            .font(LiteraryTypography.uiFont(12, scale: scale))
                            .foregroundStyle(palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                    .help("Clear seminar thread for \(entry.studyLabel)")
                }
            }

            HStack(spacing: 6) {
                if store.aiConfiguration.provider == .googleGemini {
                    Menu {
                        ForEach(seminarGeminiPresets, id: \.id) { preset in
                            Button {
                                store.aiConfiguration.modelName = preset.id
                            } label: {
                                if activeModelLabel == preset.id {
                                    Label("\(preset.title) — \(preset.subtitle)", systemImage: "checkmark")
                                } else {
                                    Text("\(preset.title) — \(preset.subtitle)")
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(friendlyModelPillLabel)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                        .padding(.horizontal, LiteraryTypography.scaled(8, by: scale))
                        .padding(.vertical, LiteraryTypography.scaled(3, by: scale))
                        .background(palette.accent.opacity(0.14))
                        .foregroundStyle(palette.accent)
                        .clipShape(Capsule())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Switch Gemini model for the next reply (Helium, Neon, Carbon, Hydrogen)")
                    .accessibilityIdentifier("seminar_model_picker_menu")

                    Button {
                        store.aiConfiguration.enableGoogleSearchGrounding.toggle()
                    } label: {
                        Label(
                            store.aiConfiguration.enableGoogleSearchGrounding ? "Live Search ON" : "Search OFF",
                            systemImage: "globe"
                        )
                        .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                        .padding(.horizontal, LiteraryTypography.scaled(8, by: scale))
                        .padding(.vertical, LiteraryTypography.scaled(3, by: scale))
                        .background(store.aiConfiguration.enableGoogleSearchGrounding ? palette.success.opacity(0.14) : palette.subtleSurface)
                        .foregroundStyle(store.aiConfiguration.enableGoogleSearchGrounding ? palette.success : palette.mutedInk)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Toggle Live Google Search grounding for Gemini Seminar turns")
                } else {
                    Text(activeModelLabel)
                        .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                        .padding(.horizontal, LiteraryTypography.scaled(8, by: scale))
                        .padding(.vertical, LiteraryTypography.scaled(3, by: scale))
                        .background(palette.accent.opacity(0.14))
                        .foregroundStyle(palette.accent)
                        .clipShape(Capsule())
                }
            }
        }
    }

    private var setupCalloutCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Connect a free AI key once to chat with your reading tutor, get live literary context, and unlock royal voices. Paired devices receive it automatically.")
                .font(LiteraryTypography.uiFont(12, scale: scale))
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    showAISetupWizard = true
                } label: {
                    Label("1-Minute Free AI Setup Guide", systemImage: "sparkles.rectangle.stack")
                        .font(LiteraryTypography.uiFont(12, weight: .semibold, scale: scale))
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)

                Button(showQuickKeyEntry ? "Hide Key Box" : "Paste Key Here") {
                    showQuickKeyEntry.toggle()
                }
                .font(LiteraryTypography.uiFont(12, weight: .semibold, scale: scale))
                .buttonStyle(.bordered)
            }

            if showQuickKeyEntry {
                HStack(spacing: 8) {
                    SecureField("Paste AIza…, gsk_…, or sk-… key", text: $quickAPIKey)
                        .textFieldStyle(.roundedBorder)
                        .font(LiteraryTypography.uiFont(12, scale: scale))

                    Button("Save") {
                        let cleaned = quickAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleaned.isEmpty else { return }
                        if let detected = AIKeyAutoDetector.detect(from: cleaned) {
                            store.aiConfiguration = AICompanionConfiguration(
                                provider: detected.provider,
                                endpointURL: detected.endpointURL,
                                modelName: detected.modelName,
                                apiKey: detected.apiKey,
                                enableGoogleSearchGrounding: detected.enableGoogleSearchGrounding,
                                remoteFeedURL: store.aiConfiguration.remoteFeedURL
                            )
                        } else {
                            store.aiConfiguration.apiKey = cleaned
                        }
                        quickAPIKey = ""
                        showQuickKeyEntry = false
                    }
                    .font(LiteraryTypography.uiFont(12, weight: .semibold, scale: scale))
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                }
            }
        }
        .padding(LiteraryTypography.scaled(12, by: scale))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.subtleSurface.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var starterChipsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LiteraryTypography.scaled(8, by: scale)) {
                ForEach(GeminiSeminarEngine.starterPrompts, id: \.label) { item in
                    Button {
                        sendMessage(item.prompt)
                    } label: {
                        Text(item.label)
                            .font(LiteraryTypography.uiFont(12, weight: .medium, scale: scale))
                            .padding(.horizontal, LiteraryTypography.scaled(10, by: scale))
                            .padding(.vertical, LiteraryTypography.scaled(6, by: scale))
                            .background(palette.subtleSurface)
                            .foregroundStyle(palette.primaryInk)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isThinking)
                }
            }
        }
    }

    private var emptyConversationPlaceholder: some View {
        Text("Ask anything about \(entry.author)'s rhetoric, historical debates, phrasing nuances, or how \(entry.studyLabel) connects across earlier units.")
            .font(LiteraryTypography.uiFont(12, scale: scale))
            .foregroundStyle(palette.mutedInk)
            .fixedSize(horizontal: false, vertical: true)
            .padding(LiteraryTypography.scaled(10, by: scale))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.subtleSurface.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var conversationFeed: some View {
        VStack(alignment: .leading, spacing: LiteraryTypography.scaled(12, by: scale)) {
            ForEach(turns) { turn in
                turnBubble(turn)
            }
        }
    }

    @ViewBuilder
    private func turnBubble(_ turn: SeminarDialogueTurn) -> some View {
        if turn.role == .user {
            HStack {
                Spacer(minLength: 28)
                Text(turn.text)
                    .font(LiteraryTypography.uiFont(13, scale: scale))
                    .foregroundStyle(.white)
                    .textSelection(.enabled)
                    .padding(.horizontal, LiteraryTypography.scaled(12, by: scale))
                    .padding(.vertical, LiteraryTypography.scaled(9, by: scale))
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contextMenu {
                        Button {
                            ClipboardHelper.copyText(turn.text)
                        } label: {
                            Label("Copy Message", systemImage: "doc.on.doc")
                        }
                    }
            }
        } else {
            VStack(alignment: .leading, spacing: LiteraryTypography.scaled(10, by: scale)) {
                RichMarkdownView(
                    markdown: turn.text,
                    palette: palette,
                    baseFontSize: 13.5
                )

                if !turn.searchQueries.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .font(LiteraryTypography.uiFont(10.5, scale: scale))
                                .foregroundStyle(palette.mutedInk)
                            ForEach(turn.searchQueries, id: \.self) { query in
                                Text(query)
                                    .font(LiteraryTypography.uiFont(10.5, scale: scale))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(palette.elevatedCard)
                                    .foregroundStyle(palette.secondaryInk)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }

                if !turn.citations.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Grounded Sources")
                            .font(LiteraryTypography.uiFont(10.5, weight: .bold, scale: scale))
                            .foregroundStyle(palette.mutedInk)

                        ForEach(turn.citations.prefix(4)) { source in
                            if let url = URL(string: source.uri) {
                                Link(destination: url) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "link")
                                            .font(LiteraryTypography.uiFont(10.5, scale: scale))
                                        Text(source.title)
                                            .font(LiteraryTypography.uiFont(11, scale: scale))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(palette.accent)
                                }
                            }
                        }
                    }
                    .padding(.top, 2)
                }

                Divider()
                    .overlay(palette.borderHairline.opacity(0.6))

                HStack(spacing: 8) {
                    Text(turn.modelUsed)
                        .font(LiteraryTypography.uiFont(10.5, scale: scale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)

                    Spacer()

                    CopyMarkdownButton(text: turn.text, palette: palette)
                }
            }
            .padding(LiteraryTypography.scaled(14, by: scale))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.subtleSurface.opacity(0.68))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(palette.borderHairline.opacity(0.55), lineWidth: 0.75)
            )
        }
    }

    private var composerBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask about this reading...", text: $draftMessage, axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.roundedBorder)
                .font(LiteraryTypography.uiFont(13, scale: scale))
                .onSubmit {
                    sendMessage(draftMessage)
                }

            Button {
                sendMessage(draftMessage)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(LiteraryTypography.uiFont(22, scale: scale))
                    .foregroundStyle(canSend ? palette.accent : palette.mutedInk.opacity(0.5))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityIdentifier("gemini_send_button")
        }
    }

    private var canSend: Bool {
        !isThinking && !draftMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func sendMessage(_ message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking else { return }
        if trimmed == draftMessage.trimmingCharacters(in: .whitespacesAndNewlines) {
            draftMessage = ""
        }
        Task {
            await store.sendSeminarMessage(dayNumber: entry.dayNumber, message: trimmed)
        }
    }
}
