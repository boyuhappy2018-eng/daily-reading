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

    @State private var pastedJSONText: String = ""
    @State private var showJSONImporterSheet: Bool = false
    @State private var showFileImporter: Bool = false
    @State private var localMessage: String? = nil

    public init(store: CurriculumStore) {
        self.store = store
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

            // Pillar 2: In-App AI Unit Generator
            VStack(alignment: .leading, spacing: 8) {
                Text("Generate Next 7-Day Unit (Days \(horizon.nextUnitBlueprint.dayRange.lowerBound)–\(horizon.nextUnitBlueprint.dayRange.upperBound)) via AI")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)

                TextField("API Endpoint (OpenAI-compatible / DeepSeek / Ollama)", text: $bindableStore.aiConfiguration.endpointURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)

                HStack(spacing: 8) {
                    TextField("Model (e.g. gpt-4o-mini)", text: $bindableStore.aiConfiguration.modelName)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)

                    SecureField("API Key (Stored locally on device)", text: $bindableStore.aiConfiguration.apiKey)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                }

                HStack(spacing: 10) {
                    Button {
                        Task {
                            await store.generateNextUnitWithAI()
                        }
                    } label: {
                        if store.isExpandingCurriculum {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Auto-Generate Unit \(horizon.nextUnitBlueprint.unitNumber)", systemImage: "sparkles")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .disabled(store.isExpandingCurriculum)

                    Button("Copy Zero-Key Prompt (ChatGPT / Claude)") {
                        ClipboardHelper.copyText(store.nextUnitPromptPreview)
                        localMessage = "Copied Unit \(horizon.nextUnitBlueprint.unitNumber) prompt! Paste it into any AI chat, then import the JSON reply below."
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.bordered)
                }
            }

            Divider()

            // Pillar 3 & 4: Remote JSON Feed + File/Paste Importer
            VStack(alignment: .leading, spacing: 8) {
                Text("Subscribe to Remote JSON Feed or Import Curriculum Pack")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)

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
        .literaryCard(palette: palette, cornerRadius: 16)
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
    }
}
