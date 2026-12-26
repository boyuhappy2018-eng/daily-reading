import SwiftUI
import UniformTypeIdentifiers
import DailyReadingCore

/// Presents the 4-Pillar Long-Term Sustainability & Curriculum Expansion Hub:
/// 1. 3-Year / 1,095-Day Spiral Canon Roadmap (Units 1-12+ from Grade 10 to IB Year 2)
/// 2. In-App AI Companion Generator (OpenAI / DeepSeek / Claude-compatible JSON endpoint)
/// 3. Live Remote JSON Feed Subscription
/// 4. Zero-Cost Manual Prompt Copy + Local File / Pasted JSON Pack Importer
public struct CurriculumExpansionView: View {
    public let store: CurriculumStore
    public let onSelectReadingDay: ((Int) -> Void)?

    @State private var pastedJSONText: String = ""
    @State private var showJSONImporterSheet: Bool = false
    @State private var showFileImporter: Bool = false
    @State private var showUnitCuratorSheet: Bool = false
    @State private var showSpecialEditionSheet: Bool = false
    @State private var showImportTools: Bool = false
    @State private var localMessage: String? = nil

    public init(store: CurriculumStore, onSelectReadingDay: ((Int) -> Void)? = nil) {
        self.store = store
        self.onSelectReadingDay = onSelectReadingDay
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        @Bindable var bindableStore = store
        let horizon = store.horizonSnapshot

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("3-Year Curriculum Horizon & AI Expansion", systemImage: "infinity.circle.fill")
                        .font(LiteraryTypography.sectionHeadingFont(size: 18))
                        .foregroundStyle(palette.primaryInk)

                    Text("\(horizon.loadedDaysCount) days unlocked out of \(horizon.threeYearTargetDays)-day Grade 10–12 runway. Next: \(horizon.nextUnitBlueprint.title) (Days \(horizon.nextUnitBlueprint.dayRange.lowerBound)–\(horizon.nextUnitBlueprint.dayRange.upperBound)).")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                Spacer()
                Text("UNIT \(horizon.nextUnitBlueprint.unitNumber) NEXT")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(palette.accent.opacity(0.14))
                    .foregroundStyle(palette.accent)
                    .clipShape(Capsule())
            }

            ProgressView(
                value: Double(min(horizon.loadedDaysCount, horizon.threeYearTargetDays)),
                total: Double(horizon.threeYearTargetDays)
            )
            .tint(palette.accent)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(horizon.upcomingBlueprints) { blueprint in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Unit \(blueprint.unitNumber) · Days \(blueprint.dayRange.lowerBound)–\(blueprint.dayRange.upperBound)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(palette.accent)
                            Text(blueprint.title.replacingOccurrences(of: "Unit \(blueprint.unitNumber): ", with: ""))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.primaryInk)
                                .lineLimit(2)
                            Text(blueprint.suggestedAuthors.prefix(3).joined(separator: ", "))
                                .font(.caption2)
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(2)
                        }
                        .frame(width: 210, alignment: .leading)
                        .padding(10)
                        .background(palette.subtleSurface.opacity(0.7))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }

            Divider()

            // Pillar 2: Native Google Gemini AI + Live Search Grounding
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Google Gemini Native AI & Live Search Grounding")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    if let studioURL = URL(string: "https://aistudio.google.com/apikey") {
                        Link(destination: studioURL) {
                            Label("Get Free Gemini Key", systemImage: "arrow.up.right.square")
                                .font(.caption2.weight(.semibold))
                        }
                    }
                }

                Picker("AI Provider", selection: $bindableStore.aiConfiguration.provider) {
                    ForEach(AIProviderKind.allCases, id: \.self) { provider in
                        Text(provider.displayName).tag(provider)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!store.aiConfiguration.apiKey.isEmpty)
                .onChange(of: store.aiConfiguration.provider) { _, newProvider in
                    if newProvider == .googleGemini {
                        store.aiConfiguration.endpointURL = AICompanionConfiguration.defaultGeminiBaseURL
                        store.aiConfiguration.modelName = AICompanionConfiguration.defaultGeminiModel
                    } else {
                        store.aiConfiguration.endpointURL = "https://api.openai.com/v1/chat/completions"
                        store.aiConfiguration.modelName = "gpt-4.1-mini"
                    }
                }

                if !store.aiConfiguration.apiKey.isEmpty {
                    Text("Clear the API key below to change providers.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                if store.aiConfiguration.provider == .googleGemini {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(AICompanionConfiguration.recommendedGeminiModels, id: \.self) { preset in
                                Button {
                                    store.aiConfiguration.modelName = preset
                                } label: {
                                    Text(preset)
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            store.aiConfiguration.modelName == preset
                                                ? palette.accent
                                                : palette.subtleSurface
                                        )
                                        .foregroundStyle(
                                            store.aiConfiguration.modelName == preset
                                                ? .white
                                                : palette.primaryInk
                                        )
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Toggle(isOn: $bindableStore.aiConfiguration.enableGoogleSearchGrounding) {
                        Label("Live Google Search Grounding (Citations & Fact-Checking)", systemImage: "globe")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.primaryInk)
                    }
                } else {
                    Text("OpenAI API usage is billed separately from ChatGPT Plus. Clear the current key before changing services, then enter the new provider’s key.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    TextField("OpenAI-Compatible Endpoint URL (e.g. https://api.groq.com/openai/v1/chat/completions)", text: $bindableStore.aiConfiguration.endpointURL)
                        .disabled(!store.aiConfiguration.apiKey.isEmpty)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Button("OpenAI · GPT-4.1 mini") {
                                store.aiConfiguration.endpointURL = "https://api.openai.com/v1/chat/completions"
                                store.aiConfiguration.modelName = "gpt-4.1-mini"
                            }
                            .disabled(!store.aiConfiguration.apiKey.isEmpty &&
                                URL(string: store.aiConfiguration.endpointURL)?.host != "api.openai.com")
                            .font(.caption2.weight(.semibold))
                            .buttonStyle(.bordered)
                            .controlSize(.mini)

                            Button("Preset: Groq (gpt-oss-120b)") {
                                store.aiConfiguration.endpointURL = "https://api.groq.com/openai/v1/chat/completions"
                                store.aiConfiguration.modelName = "openai/gpt-oss-120b"
                            }
                            .disabled(!store.aiConfiguration.apiKey.isEmpty && URL(string: store.aiConfiguration.endpointURL)?.host != "api.groq.com")
                            .font(.caption2.weight(.semibold))
                            .buttonStyle(.bordered)
                            .controlSize(.mini)

                            Button("Preset: Groq (llama-3.3-70b)") {
                                store.aiConfiguration.endpointURL = "https://api.groq.com/openai/v1/chat/completions"
                                store.aiConfiguration.modelName = "llama-3.3-70b-versatile"
                            }
                            .disabled(!store.aiConfiguration.apiKey.isEmpty && URL(string: store.aiConfiguration.endpointURL)?.host != "api.groq.com")
                            .font(.caption2.weight(.semibold))
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }
                }

                HStack(spacing: 8) {
                    TextField("Model (e.g. gemini-4-hydrogen)", text: $bindableStore.aiConfiguration.modelName)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)

                    SecureField(
                        store.aiConfiguration.provider == .googleGemini
                            ? "Gemini API Key (AIza..., stored locally)"
                            : "API Key (Stored locally on device)",
                        text: $bindableStore.aiConfiguration.apiKey
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                }

                HStack(spacing: 10) {
                    Button {
                        Task {
                            await store.testGeminiConnection()
                        }
                    } label: {
                        if store.isTestingConnection {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Test Gemini Connection", systemImage: "antenna.radiowaves.left.and.right")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.isTestingConnection)

                    Button {
                        showUnitCuratorSheet = true
                    } label: {
                        if store.isExpandingCurriculum {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Curate & Generate Unit \(horizon.nextUnitBlueprint.unitNumber)", systemImage: "sparkles")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .disabled(store.isExpandingCurriculum)

                    Button {
                        showSpecialEditionSheet = true
                    } label: {
                        Label("Commission Special Reading", systemImage: "wand.and.stars")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.isCommissioningSpecialEdition)

                    Button("Copy Zero-Key Prompt") {
                        ClipboardHelper.copyText(store.nextUnitPromptPreview)
                        localMessage = "Copied Unit \(horizon.nextUnitBlueprint.unitNumber) prompt! Paste it into Gemini Web, then import the JSON reply below."
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.bordered)
                }

                if let testMsg = store.connectionTestMessage {
                    Text(testMsg)
                        .font(.caption)
                        .foregroundStyle(testMsg.hasPrefix("Connected") ? palette.success : palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            // Pillar 3 & 4: Remote JSON Feed + File/Paste Importer (Collapsible)
            DisclosureGroup("Import Pack or Remote Feed", isExpanded: $showImportTools) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        TextField("https://... curriculum_pack.json", text: $bindableStore.aiConfiguration.remoteFeedURL)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)

                        Button("Fetch Feed") {
                            Task {
                                await store.syncRemoteFeed()
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .disabled(store.isExpandingCurriculum)
                    }

                    HStack(spacing: 10) {
                        Button {
                            showFileImporter = true
                        } label: {
                            Label("Import .json File", systemImage: "doc.badge.plus")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)

                        Button {
                            showJSONImporterSheet = true
                        } label: {
                            Label("Paste JSON Pack", systemImage: "clipboard")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.top, 8)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(palette.secondaryInk)

            if let msg = store.expansionStatusMessage ?? localMessage {
                Text(msg)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.accent)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.subtleSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 14)
        .accessibilityIdentifier("curriculum_expansion_section")
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [UTType.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let didStart = url.startAccessingSecurityScopedResource()
                defer {
                    if didStart { url.stopAccessingSecurityScopedResource() }
                }
                do {
                    let data = try Data(contentsOf: url)
                    let text = String(decoding: data, as: UTF8.self)
                    localMessage = try store.importCurriculumJSONString(text)
                } catch {
                    localMessage = error.localizedDescription
                }
            case .failure(let error):
                localMessage = error.localizedDescription
            }
        }
        .sheet(isPresented: $showJSONImporterSheet) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Paste Validated Daily Reading JSON Pack")
                    .font(.headline)
                Text("Paste JSON produced by your prompt or shared from another device. Every reading, 5 vocabulary words, conditional excerpt context, and 3 MCQs is checked automatically before saving.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $pastedJSONText)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 220)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                HStack {
                    Button("Cancel") { showJSONImporterSheet = false }
                    Spacer()
                    Button("Validate & Import") {
                        do {
                            localMessage = try store.importCurriculumJSONString(pastedJSONText)
                            pastedJSONText = ""
                            showJSONImporterSheet = false
                        } catch {
                            localMessage = error.localizedDescription
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(20)
            .frame(minWidth: 420, minHeight: 360)
        }
        .sheet(isPresented: $showUnitCuratorSheet) {
            NextUnitCuratorSheet(store: store)
        }
        .sheet(isPresented: $showSpecialEditionSheet) {
            SpecialEditionCommissionSheet(store: store) { newDay in
                onSelectReadingDay?(newDay)
            }
        }
    }
}
