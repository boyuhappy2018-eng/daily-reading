import SwiftUI
import DailyReadingCore

public struct GeminiSeminarTutorView: View {
    public let entry: ReadingEntryDTO
    public let store: CurriculumStore

    @State private var draftMessage: String = ""
    @State private var quickAPIKey: String = ""
    @State private var showQuickKeyEntry: Bool = false
    @State private var showMemoryStudio: Bool = false

    public init(entry: ReadingEntryDTO, store: CurriculumStore) {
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

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection

            if !hasConfiguredKey {
                setupCalloutCard
            }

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
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(.vertical, 4)
            }

            if let errorMessage = store.tutorErrorByDay[entry.dayNumber], !errorMessage.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(palette.warning)
                        Text(errorMessage)
                            .font(.caption)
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
                                    .font(.caption2.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .disabled(isThinking)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.warning.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            composerBar
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette)
        .sheet(isPresented: $showMemoryStudio) {
            ScholarMemoryStudioView(store: store)
        }
        .accessibilityIdentifier("gemini_seminar_tutor_card")
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Label("Gemini Socratic Seminar", systemImage: "sparkles.rectangle.stack.fill")
                    .font(LiteraryTypography.sectionHeadingFont(size: 17))
                    .foregroundStyle(palette.primaryInk)

                Spacer()

                Button {
                    showMemoryStudio = true
                } label: {
                    Label("Memory", systemImage: "brain.head.profile")
                        .font(.caption2.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Open Long-Term Scholar Memory & Preferences (preserved across all API providers)")

                if !turns.isEmpty {
                    Button {
                        store.clearSeminarHistory(dayNumber: entry.dayNumber)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                    .help("Clear seminar thread for Day \(entry.dayNumber)")
                }
            }

            HStack(spacing: 6) {
                Text(activeModelLabel)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.accent.opacity(0.14))
                    .foregroundStyle(palette.accent)
                    .clipShape(Capsule())

                if store.aiConfiguration.provider == .googleGemini && store.aiConfiguration.enableGoogleSearchGrounding {
                    Label("Live Google Search", systemImage: "globe")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.success.opacity(0.14))
                        .foregroundStyle(palette.success)
                        .clipShape(Capsule())
                }
            }
        }
    }

    private var setupCalloutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Connect your free Google Gemini API key once to unlock live Google Search grounding, Oxford-style Socratic dialogue, and reflection critique.")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                if let studioURL = URL(string: "https://aistudio.google.com/apikey") {
                    Link(destination: studioURL) {
                        Label("Get Gemini API Key", systemImage: "arrow.up.right.square")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                }

                Button(showQuickKeyEntry ? "Hide Key Box" : "Paste Key Here") {
                    showQuickKeyEntry.toggle()
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)
            }

            if showQuickKeyEntry {
                HStack(spacing: 8) {
                    SecureField("AIza... (Saved locally)", text: $quickAPIKey)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)

                    Button("Save") {
                        let cleaned = quickAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleaned.isEmpty else { return }
                        store.aiConfiguration.provider = .googleGemini
                        if store.aiConfiguration.endpointURL.isEmpty {
                            store.aiConfiguration.endpointURL = AICompanionConfiguration.defaultGeminiBaseURL
                        }
                        if store.aiConfiguration.modelName.isEmpty || store.aiConfiguration.modelName == "gpt-4o-mini" {
                            store.aiConfiguration.modelName = AICompanionConfiguration.defaultGeminiModel
                        }
                        store.aiConfiguration.enableGoogleSearchGrounding = true
                        store.aiConfiguration.apiKey = cleaned
                        quickAPIKey = ""
                        showQuickKeyEntry = false
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.subtleSurface.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var starterChipsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(GeminiSeminarEngine.starterPrompts, id: \.label) { item in
                    Button {
                        sendMessage(item.prompt)
                    } label: {
                        Text(item.label)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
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
        Text("Ask anything about \(entry.author)'s rhetoric, historical debates, phrasing nuances, or how Day \(entry.dayNumber) connects across earlier units.")
            .font(.caption)
            .foregroundStyle(palette.mutedInk)
            .fixedSize(horizontal: false, vertical: true)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.subtleSurface.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var conversationFeed: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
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
            VStack(alignment: .leading, spacing: 10) {
                RichMarkdownView(
                    markdown: turn.text,
                    palette: palette,
                    baseFontSize: 13.5
                )

                if !turn.searchQueries.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .font(.caption2)
                                .foregroundStyle(palette.mutedInk)
                            ForEach(turn.searchQueries, id: \.self) { query in
                                Text(query)
                                    .font(.caption2)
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
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(palette.mutedInk)

                        ForEach(turn.citations.prefix(4)) { source in
                            if let url = URL(string: source.uri) {
                                Link(destination: url) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "link")
                                            .font(.caption2)
                                        Text(source.title)
                                            .font(.caption2)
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
                        .font(.caption2)
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)

                    Spacer()

                    CopyMarkdownButton(text: turn.text, palette: palette)
                }
            }
            .padding(14)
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
            TextField("Ask Gemini about this reading...", text: $draftMessage, axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.roundedBorder)
                .font(.footnote)
                .onSubmit {
                    sendMessage(draftMessage)
                }

            Button {
                sendMessage(draftMessage)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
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
