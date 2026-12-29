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
    @State private var showAISetupWizard: Bool = false
    @State private var showAdvancedAI: Bool = false
    @State private var showImportTools: Bool = false
    @State private var localMessage: String? = nil

    public init(store: CurriculumStore, onSelectReadingDay: ((Int) -> Void)? = nil) {
        self.store = store
        self.onSelectReadingDay = onSelectReadingDay
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var hasConfiguredKey: Bool {
        !store.aiConfiguration.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func applyDetectedKeyIfValid(_ raw: String) -> DetectedAIConfig? {
        guard let detected = AIKeyAutoDetector.detect(from: raw) else { return nil }
        store.aiConfiguration = AICompanionConfiguration(
            provider: detected.provider,
            endpointURL: detected.endpointURL,
            modelName: detected.modelName,
            apiKey: detected.apiKey,
            enableGoogleSearchGrounding: detected.enableGoogleSearchGrounding,
            remoteFeedURL: store.aiConfiguration.remoteFeedURL
        )
        return detected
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

                    Text("\(horizon.loadedDaysCount) days loaded · Year \(horizon.currentYearNumber) (\(horizon.completedInCurrentYear)/\(horizon.readingsPerYear) this year) · \(horizon.threeYearTargetDays)-day 3-year canon (224/yr · 32 Units/yr; finish early to roll straight into Year \(horizon.currentYearNumber + 1)). Next: \(horizon.nextUnitBlueprint.title) (Days \(horizon.nextUnitBlueprint.dayRange.lowerBound)–\(horizon.nextUnitBlueprint.dayRange.upperBound)).")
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

            // Pillar 2: 1-Minute Illustrated AI Setup + Smart Auto-Detect Key
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(hasConfiguredKey ? palette.success : palette.warning)
                        .frame(width: 8, height: 8)
                    Text(hasConfiguredKey ? "AI Ready · \(store.aiConfiguration.modelName)" : "AI Not Connected Yet")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Button {
                        showAISetupWizard = true
                    } label: {
                        Label("1-Minute Visual Setup Guide", systemImage: "sparkles.rectangle.stack")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .accessibilityIdentifier("open_ai_setup_wizard_button")
                }

                if MagicCloudSyncService.shared.isEnabled && MagicCloudSyncService.shared.syncAIConfig {
                    Label("Encrypted AI key sync is ON — configure once here and paired iPhone/iPad connects automatically.", systemImage: "lock.icloud.fill")
                        .font(.caption2)
                        .foregroundStyle(palette.success)
                }

                HStack(spacing: 8) {
                    SecureField("Paste any API key (AIza…, gsk_…, or sk-…) — auto-detects provider", text: Binding(
                        get: { store.aiConfiguration.apiKey },
                        set: { newValue in
                            if let detected = applyDetectedKeyIfValid(newValue) {
                                localMessage = "Auto-detected \(detected.badgeSummary)."
                            } else {
                                store.aiConfiguration.apiKey = newValue
                            }
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)

                    Button {
                        if let clip = ClipboardHelper.readText(), let detected = applyDetectedKeyIfValid(clip) {
                            localMessage = "Detected \(detected.badgeSummary) — testing connection…"
                            Task { await store.testGeminiConnection() }
                        } else {
                            localMessage = "Copy your AIza…, gsk_…, or sk-… key first, or open the Visual Setup Guide."
                        }
                    } label: {
                        Label("Paste & Connect", systemImage: "doc.on.clipboard")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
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
                            Label("Test Connection", systemImage: "antenna.radiowaves.left.and.right")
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
                }

                if let testMsg = store.connectionTestMessage {
                    Text(testMsg)
                        .font(.caption)
                        .foregroundStyle(testMsg.hasPrefix("Connected") ? palette.success : palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }

                DisclosureGroup("Advanced AI Settings (Provider, Model & Grounding)", isExpanded: $showAdvancedAI) {
                    VStack(alignment: .leading, spacing: 10) {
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
                            Text("Clear the API key above (or paste a different provider's key) to switch providers.")
                                .font(.caption2)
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
                            Text("OpenAI API usage is billed separately from ChatGPT Plus. Clear the current key before switching endpoints.")
                                .font(.caption2)
                                .foregroundStyle(palette.secondaryInk)
                            TextField("OpenAI-Compatible Endpoint URL", text: $bindableStore.aiConfiguration.endpointURL)
                                .disabled(!store.aiConfiguration.apiKey.isEmpty)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    Button("OpenAI · GPT-4.1 mini") {
                                        store.aiConfiguration.endpointURL = "https://api.openai.com/v1/chat/completions"
                                        store.aiConfiguration.modelName = "gpt-4.1-mini"
                                    }
                                    .font(.caption2.weight(.semibold))
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)

                                    Button("Groq · gpt-oss-120b") {
                                        store.aiConfiguration.endpointURL = "https://api.groq.com/openai/v1/chat/completions"
                                        store.aiConfiguration.modelName = "openai/gpt-oss-120b"
                                    }
                                    .font(.caption2.weight(.semibold))
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)

                                    Button("Groq · llama-3.3-70b") {
                                        store.aiConfiguration.endpointURL = "https://api.groq.com/openai/v1/chat/completions"
                                        store.aiConfiguration.modelName = "llama-3.3-70b-versatile"
                                    }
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

                            Button("Copy Zero-Key Prompt") {
                                ClipboardHelper.copyText(store.nextUnitPromptPreview)
                                localMessage = "Copied Unit \(horizon.nextUnitBlueprint.unitNumber) prompt! Paste it into Gemini Web, then import the JSON reply below."
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.top, 8)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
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
        .sheet(isPresented: $showAISetupWizard) {
            AISetupWizardSheet(store: store)
        }
    }
}

// MARK: - 1-Minute Illustrated AI Setup Wizard

public enum AIWizardChoice: String, CaseIterable, Identifiable {
    case gemini = "gemini"
    case groq = "groq"
    case openai = "openai"

    public var id: String { rawValue }

    var title: String {
        switch self {
        case .gemini: return "Google Gemini"
        case .groq: return "Groq Cloud"
        case .openai: return "OpenAI"
        }
    }

    var badge: String {
        switch self {
        case .gemini: return "RECOMMENDED · FREE"
        case .groq: return "FREE · ULTRA-FAST"
        case .openai: return "PAID API"
        }
    }

    var subtitle: String {
        switch self {
        case .gemini: return "Literary close-reading, live Google Search citations, and royal British voices."
        case .groq: return "Instant seminar chat replies on a generous free tier (gpt-oss-120b)."
        case .openai: return "Optional: billed separately from ChatGPT Plus (GPT-4.1 mini)."
        }
    }

    var keyPageURL: URL {
        switch self {
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")!
        case .groq: return URL(string: "https://console.groq.com/keys")!
        case .openai: return URL(string: "https://platform.openai.com/api-keys")!
        }
    }

    var displayURL: String {
        switch self {
        case .gemini: return "aistudio.google.com/apikey"
        case .groq: return "console.groq.com/keys"
        case .openai: return "platform.openai.com/api-keys"
        }
    }

    var buttonLabel: String {
        switch self {
        case .gemini: return "+ Create API key"
        case .groq: return "+ Create API Key"
        case .openai: return "+ Create new secret key"
        }
    }

    var samplePrefix: String {
        switch self {
        case .gemini: return "AIzaSyD••••••••••••••••••"
        case .groq: return "gsk_•••••••••••••••••••••"
        case .openai: return "sk-proj-•••••••••••••••••"
        }
    }

    var stepOneHint: String {
        switch self {
        case .gemini: return "Sign in with your regular Google account"
        case .groq: return "Sign in free with Google or email"
        case .openai: return "Sign in to your OpenAI developer account"
        }
    }

    var accentColor: Color {
        switch self {
        case .gemini: return Color(red: 0.17, green: 0.44, blue: 0.85)
        case .groq: return Color(red: 0.90, green: 0.36, blue: 0.14)
        case .openai: return Color(red: 0.12, green: 0.56, blue: 0.45)
        }
    }
}

public struct AISetupWizardSheet: View {
    public let store: CurriculumStore

    @Environment(\.dismiss) private var dismiss
    @State private var step: Int = 0
    @State private var choice: AIWizardChoice = .gemini
    @State private var manualKey: String = ""
    @State private var statusMessage: String? = nil
    @State private var connectedSuccess: Bool = false
    @State private var showTroubleshooting: Bool = false

    public init(store: CurriculumStore) {
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var detectedManual: DetectedAIConfig? {
        AIKeyAutoDetector.detect(from: manualKey)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Header + Step Indicator
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("1-Minute AI Setup Guide")
                        .font(LiteraryTypography.sectionHeadingFont(size: 21))
                        .foregroundStyle(palette.primaryInk)
                    Text("Step \(step + 1) of 3 · No coding needed")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(palette.mutedInk)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { idx in
                    Capsule()
                        .fill(idx <= step ? choice.accentColor : palette.borderHairline)
                        .frame(height: 5)
                }
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if step == 0 {
                        chooseProviderStep
                    } else if step == 1 {
                        illustratedGuideStep
                    } else {
                        pasteAndConnectStep
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            HStack {
                if step > 0 {
                    Button("← Back") {
                        withAnimation(.easeInOut(duration: 0.2)) { step -= 1 }
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button("Close") { dismiss() }
                        .buttonStyle(.plain)
                        .foregroundStyle(palette.secondaryInk)
                }

                Spacer()

                if step == 0 {
                    Button("Show Me Where to Click →") {
                        withAnimation(.easeInOut(duration: 0.2)) { step = 1 }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(choice.accentColor)
                } else if step == 1 {
                    Button("I Copied My Key →") {
                        withAnimation(.easeInOut(duration: 0.2)) { step = 2 }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(choice.accentColor)
                } else if connectedSuccess {
                    Button("Done — Start Reading!") {
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.success)
                }
            }
        }
        .padding(22)
        .frame(minWidth: 460, idealWidth: 520, maxWidth: 580, minHeight: 490, idealHeight: 540)
        .background(palette.canvasBackground)
        .accessibilityIdentifier("ai_setup_wizard_sheet")
    }

    private var chooseProviderStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pick an AI brain (you can switch anytime — your notes and memory stay safe):")
                .font(.subheadline)
                .foregroundStyle(palette.secondaryInk)

            ForEach(AIWizardChoice.allCases) { option in
                let isSelected = (choice == option)
                Button {
                    choice = option
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(option.accentColor.opacity(isSelected ? 0.18 : 0.08))
                                .frame(width: 36, height: 36)
                            Image(systemName: option == .gemini ? "sparkles" : (option == .groq ? "bolt.fill" : "cpu"))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(option.accentColor)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(option.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(palette.primaryInk)
                                Text(option.badge)
                                    .font(.system(size: 9.5, weight: .bold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(option.accentColor.opacity(0.14))
                                    .foregroundStyle(option.accentColor)
                                    .clipShape(Capsule())
                            }
                            Text(option.subtitle)
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isSelected ? option.accentColor : palette.mutedInk)
                    }
                    .padding(14)
                    .background(isSelected ? option.accentColor.opacity(0.06) : palette.elevatedCard)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isSelected ? option.accentColor : palette.borderHairline, lineWidth: isSelected ? 1.8 : 1)
                    )
                }
                .buttonStyle(.plain)
            }

            if MagicCloudSyncService.shared.isEnabled && MagicCloudSyncService.shared.syncAIConfig {
                Label("Bonus: Instant Sync is ON, so once you connect here, your paired iPhone & iPad automatically get AI too!", systemImage: "lock.icloud.fill")
                    .font(.caption)
                    .foregroundStyle(palette.success)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.success.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    private var illustratedGuideStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Here is exactly what to click on \(choice.title):")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.primaryInk)

            // Miniature Illustrated Browser Mockup
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Circle().fill(Color.red.opacity(0.8)).frame(width: 9, height: 9)
                    Circle().fill(Color.yellow.opacity(0.8)).frame(width: 9, height: 9)
                    Circle().fill(Color.green.opacity(0.8)).frame(width: 9, height: 9)
                    HStack(spacing: 5) {
                        Image(systemName: "lock.fill").font(.system(size: 8.5)).foregroundStyle(.secondary)
                        Text(choice.displayURL)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.primaryInk)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.canvasBackground)
                    .clipShape(Capsule())
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(palette.subtleSurface)

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("1")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 18, height: 18)
                            .background(choice.accentColor)
                            .clipShape(Circle())
                        Text(choice.stepOneHint)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }

                    HStack(spacing: 10) {
                        Text("2")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 18, height: 18)
                            .background(choice.accentColor)
                            .clipShape(Circle())
                        Text("Click this button:")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                        Text(choice.buttonLabel)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(choice.accentColor)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(choice.accentColor.opacity(0.4), lineWidth: 3)
                                    .padding(-3)
                            )
                    }

                    HStack(spacing: 10) {
                        Text("3")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 18, height: 18)
                            .background(choice.accentColor)
                            .clipShape(Circle())
                        HStack {
                            Text(choice.samplePrefix)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(palette.primaryInk)
                            Spacer()
                            Label("Copy", systemImage: "doc.on.doc.fill")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(choice.accentColor)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(choice.accentColor.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(palette.subtleSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .padding(14)
                .background(palette.elevatedCard)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(palette.borderHairline, lineWidth: 1)
            )

            Link(destination: choice.keyPageURL) {
                HStack(spacing: 8) {
                    Image(systemName: "safari.fill")
                    Text("Open \(choice.title) Key Page")
                    Image(systemName: "arrow.up.right")
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(choice.accentColor)

            Text("Your key looks like a random password. You never need to understand it — just click Copy, then come right back here!")
                .font(.caption)
                .foregroundStyle(palette.mutedInk)
        }
    }

    private var pasteAndConnectStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            if connectedSuccess {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.title2)
                            .foregroundStyle(palette.success)
                        Text("You're All Set!")
                            .font(.headline)
                            .foregroundStyle(palette.primaryInk)
                    }
                    Text(statusMessage ?? "AI connected successfully.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    if MagicCloudSyncService.shared.isEnabled && MagicCloudSyncService.shared.syncAIConfig {
                        Label("Automatically encrypting and syncing this AI setup to your paired iPhone / iPad!", systemImage: "icloud.and.arrow.up.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.success)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.success.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Text("Now let Daily Reading detect your key and connect automatically:")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)

                Button {
                    if let clip = ClipboardHelper.readText(), !clip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        manualKey = clip
                        connectWithKey(clip)
                    } else {
                        statusMessage = "Your clipboard is empty. Copy your key on the website first, or paste it in the box below."
                    }
                } label: {
                    HStack(spacing: 8) {
                        if store.isTestingConnection {
                            ProgressView().controlSize(.small).tint(.white)
                            Text("Connecting & Testing…")
                        } else {
                            Image(systemName: "doc.on.clipboard.fill")
                            Text("Paste Key from Clipboard & Connect")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                }
                .buttonStyle(.borderedProminent)
                .tint(choice.accentColor)
                .disabled(store.isTestingConnection)
                .accessibilityIdentifier("wizard_paste_and_connect_button")

                VStack(alignment: .leading, spacing: 6) {
                    Text("Or paste manually here:")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)
                    HStack(spacing: 8) {
                        SecureField("AIza…, gsk_…, or sk-…", text: $manualKey)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                        Button("Connect") {
                            connectWithKey(manualKey)
                        }
                        .buttonStyle(.bordered)
                        .disabled(manualKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isTestingConnection)
                    }
                    if let detected = detectedManual {
                        Label("Detected: \(detected.badgeSummary)", systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.success)
                    }
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(connectedSuccess ? palette.success : palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            DisclosureGroup("Having trouble? Common quick fixes", isExpanded: $showTroubleshooting) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("• Gemini says region unsupported: Turn on a supported VPN region or switch to free Groq Cloud in Step 1.")
                    Text("• Quota / rate-limit error: Free accounts share a daily request limit; try Groq Cloud as a free backup.")
                    Text("• Privacy guarantee: Your API key is stored in your device's encrypted Keychain and only shared E2E-encrypted if Instant Sync is enabled.")
                }
                .font(.caption2)
                .foregroundStyle(palette.secondaryInk)
                .padding(.top, 6)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(palette.mutedInk)
        }
    }

    private func connectWithKey(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            statusMessage = "Paste a key first."
            return
        }
        let summaryLabel: String
        if let detected = AIKeyAutoDetector.detect(from: trimmed) {
            store.aiConfiguration = AICompanionConfiguration(
                provider: detected.provider,
                endpointURL: detected.endpointURL,
                modelName: detected.modelName,
                apiKey: detected.apiKey,
                enableGoogleSearchGrounding: detected.enableGoogleSearchGrounding,
                remoteFeedURL: store.aiConfiguration.remoteFeedURL
            )
            summaryLabel = detected.badgeSummary
        } else {
            store.aiConfiguration.apiKey = trimmed
            summaryLabel = "Custom key saved"
        }
        statusMessage = "Detected \(summaryLabel) — running a quick connection test…"
        Task {
            await store.testGeminiConnection()
            if let testMsg = store.connectionTestMessage {
                statusMessage = testMsg
                if testMsg.hasPrefix("Connected") {
                    connectedSuccess = true
                    if MagicCloudSyncService.shared.isEnabled && MagicCloudSyncService.shared.syncAIConfig {
                        await MagicCloudSyncService.shared.syncNow(reason: "ai-setup")
                    }
                }
            } else {
                connectedSuccess = true
            }
        }
    }
}

