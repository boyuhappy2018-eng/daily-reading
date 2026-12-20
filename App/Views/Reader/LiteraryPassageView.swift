import SwiftUI
#if os(iOS)
import UIKit
#endif
import DailyReadingCore

public struct LiteraryPassageView: View {
    public let entry: ReadingEntryDTO
    public let store: CurriculumStore
    public var isFocusMode: Bool
    public var useTwoColumnSpread: Bool

    @State private var seminarLine: String?
    @State private var narration = PassageNarrationService.shared
    @State private var scrubPreview: Double? = nil
    @State private var availableReadingWidth: CGFloat = 1000

    public init(
        entry: ReadingEntryDTO,
        store: CurriculumStore,
        isFocusMode: Bool = false,
        useTwoColumnSpread: Bool = false
    ) {
        self.entry = entry
        self.store = store
        self.isFocusMode = isFocusMode
        self.useTwoColumnSpread = useTwoColumnSpread
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var layout: PassageRenderLayout {
        PassageLayoutEngine.buildLayout(for: entry, preferences: store.preferences)
    }

    private var isPrimarilyVerse: Bool {
        layout.blocks.contains { $0.type != .proseParagraph }
    }

    private var shouldRenderTwoColumns: Bool {
        guard isFocusMode && useTwoColumnSpread && availableReadingWidth >= 760 else { return false }
        let totalLines = layout.blocks.reduce(0) { $0 + $1.lines.count }
        if isPrimarilyVerse {
            return totalLines >= 14
        }
        return layout.totalWordCount >= 140
    }

    private var webDensityLineFactor: Double {
        switch store.preferences.pageDensity {
        case .airy: return 1.2
        case .balanced: return 1.0
        case .compact: return 0.82
        }
    }

    private var webCardPadding: CGFloat {
        if borderless { return 4 }
        switch store.preferences.pageDensity {
        case .airy: return 32
        case .balanced: return 24
        case .compact: return 16
        }
    }

    private var maxColumnWidth: CGFloat {
        if shouldRenderTwoColumns {
            return 1180
        }
        if isFocusMode && !isPrimarilyVerse && store.preferences.readingColumnWidth == .standard {
            return 760
        }
        let base = isFocusMode
            ? store.preferences.readingColumnWidth.focusMaxWidth
            : store.preferences.readingColumnWidth.normalMaxWidth
        return CGFloat(base)
    }

    private var effectivePassageFontSize: Double {
        let focusBonus = isFocusMode ? 2.0 : 0.0
        return (store.preferences.fontSizePoints + focusBonus) * store.preferences.globalFontScale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: isFocusMode ? 28 : 22) {
            metadataHeader
            if !isFocusMode && !store.preferences.minimalistMode {
                narrationPlayerBar
            }
            if !store.preferences.minimalistMode && !isFocusMode {
                readerTypographyToolbar
            }

            // Strict Section 3 Rule 5: Show ONLY when `isExcerpt == true`; omit completely when `false`
            if layout.shouldShowExcerptContext, let contextText = layout.excerptContextText {
                excerptContextCallout(contextText)
                    .accessibilityIdentifier("excerpt_context_banner")
            }

            verbatimPassageCard
                .sheet(isPresented: Binding(get: { seminarLine != nil }, set: { if !$0 { seminarLine = nil } })) {
                    NavigationStack {
                        ScrollView {
                            GeminiSeminarTutorView(entry: entry, store: store, initialQuestion: "How does this wording shape the passage? “" + (seminarLine ?? "") + "”")
                                .padding()
                        }
                        .toolbar { Button("Done") { seminarLine = nil } }
                    }
                    .frame(minWidth: 300, minHeight: 380)
                }

            if !isFocusMode, !store.preferences.minimalistMode, let surrounding = entry.surroundingSummary, !surrounding.isEmpty {
                surroundingSummaryCard(surrounding)
            }
        }
        .frame(maxWidth: maxColumnWidth, alignment: .leading)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear {
                        availableReadingWidth = proxy.size.width
                    }
                    .onChange(of: proxy.size.width) { _, newWidth in
                        availableReadingWidth = newWidth
                    }
            }
        )
    }

    private var narrationPlayerBar: some View {
        let isActive = narration.isSessionActive(forDay: entry.dayNumber)
        let saved = narration.savedPosition(forDay: entry.dayNumber)
        let displayedTime = scrubPreview ?? narration.currentTime
        let effectiveDuration = max(narration.duration, 0.1)
        let trailingText: String = {
            if narration.showRemainingTime && narration.duration > 0 {
                return "-\(PassageNarrationService.formatTimestamp(max(0, narration.duration - displayedTime)))"
            }
            return PassageNarrationService.formatTimestamp(narration.duration)
        }()

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if isActive && !narration.isLoadingAudio {
                    Button {
                        narration.skip(by: -10)
                    } label: {
                        Image(systemName: "gobackward.10")
                            .font(.subheadline.weight(.medium))
                            .padding(7)
                            .background(palette.subtleSurface)
                            .foregroundStyle(palette.primaryInk)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Skip back 10 seconds")
                }

                Button {
                    Task {
                        await narration.togglePlayPause(
                            entry: entry,
                            config: store.aiConfiguration,
                            voiceName: store.preferences.preferredNarrationVoice
                        )
                    }
                } label: {
                    HStack(spacing: 6) {
                        if narration.isLoadingAudio && isActive {
                            ProgressView()
                                .controlSize(.small)
                            Text("Cancel")
                                .font(.caption.weight(.semibold))
                        } else if isActive && narration.isPlaying {
                            Image(systemName: "pause.fill")
                            Text("Pause")
                                .font(.caption.weight(.semibold))
                        } else if isActive && narration.isPaused {
                            Image(systemName: "play.fill")
                            Text("Resume")
                                .font(.caption.weight(.semibold))
                        } else if let saved {
                            Image(systemName: "play.fill")
                            Text("Resume \(PassageNarrationService.formatTimestamp(saved.currentTime))")
                                .font(.caption.weight(.semibold).monospacedDigit())
                        } else {
                            Image(systemName: "play.fill")
                            Text("Listen · AI Studio Voice")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(palette.accent)
                    .foregroundStyle(Color.white)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("passage_narration_play_button")

                if isActive && !narration.isLoadingAudio {
                    Button {
                        narration.skip(by: 10)
                    } label: {
                        Image(systemName: "goforward.10")
                            .font(.subheadline.weight(.medium))
                            .padding(7)
                            .background(palette.subtleSurface)
                            .foregroundStyle(palette.primaryInk)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Skip forward 10 seconds")
                }

                if (isActive && !narration.isLoadingAudio) || (!isActive && saved != nil) {
                    Button {
                        Task {
                            await narration.restart(
                                entry: entry,
                                config: store.aiConfiguration,
                                voiceName: store.preferences.preferredNarrationVoice
                            )
                        }
                    } label: {
                        Image(systemName: "backward.end.fill")
                            .font(.caption)
                            .padding(7)
                            .background(palette.subtleSurface)
                            .foregroundStyle(palette.primaryInk)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Restart from beginning")
                }

                Menu {
                    if !narration.britishLibraryVoices.isEmpty {
                        Section("British Library (en-GB)") {
                            ForEach(narration.britishLibraryVoices) { voice in
                                Button {
                                    store.preferences.preferredNarrationVoice = voice.apiName
                                    if isActive {
                                        Task {
                                            await narration.changeVoice(
                                                to: voice.apiName,
                                                entry: entry,
                                                config: store.aiConfiguration
                                            )
                                        }
                                    }
                                } label: {
                                    HStack {
                                        Text("\(voice.displayLabel) — \(voice.styleTag)")
                                        if store.preferences.preferredNarrationVoice == voice.apiName {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                    } else if store.aiConfiguration.provider == .googleGemini && !store.aiConfiguration.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Section("British Library (en-GB)") {
                            Button(narration.isLoadingBritishVoices ? "Loading British Voices…" : "Load Authentic British Voices (en-GB)") {
                                Task {
                                    await narration.loadBritishVoicesIfNeeded(config: store.aiConfiguration, force: true)
                                }
                            }
                            .disabled(narration.isLoadingBritishVoices)
                        }
                    }

                    Section("Studio Cast (Literary Direction)") {
                        ForEach(NarrationVoiceOption.studioPresets) { voice in
                            Button {
                                store.preferences.preferredNarrationVoice = voice.apiName
                                if isActive {
                                    Task {
                                        await narration.changeVoice(
                                            to: voice.apiName,
                                            entry: entry,
                                            config: store.aiConfiguration
                                        )
                                    }
                                }
                            } label: {
                                HStack {
                                    Text("\(voice.displayLabel) — \(voice.styleTag)")
                                    if store.preferences.preferredNarrationVoice == voice.apiName {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    if !narration.britishLibraryVoices.isEmpty {
                        Divider()
                        Button("Refresh British Library (en-GB)") {
                            Task {
                                await narration.loadBritishVoicesIfNeeded(config: store.aiConfiguration, force: true)
                            }
                        }
                    }
                } label: {
                    Label(narration.displayLabel(for: store.preferences.preferredNarrationVoice), systemImage: "waveform")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.subtleSurface)
                        .foregroundStyle(palette.primaryInk)
                        .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .task(id: store.aiConfiguration.apiKey) {
                    await narration.loadBritishVoicesIfNeeded(config: store.aiConfiguration)
                }

                Menu {
                    ForEach(PassageNarrationService.supportedRates, id: \.self) { speed in
                        Button {
                            narration.playbackRate = speed
                        } label: {
                            HStack {
                                Text(Self.formatRateLabel(speed))
                                if abs(narration.playbackRate - speed) < 0.01 {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Text(Self.formatRateLabel(narration.playbackRate))
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(palette.subtleSurface)
                        .foregroundStyle(palette.secondaryInk)
                        .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)

                Spacer(minLength: 4)

                if isActive {
                    Button {
                        scrubPreview = nil
                        narration.dismissAndSave()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2.weight(.bold))
                            .padding(6)
                            .background(palette.subtleSurface)
                            .foregroundStyle(palette.secondaryInk)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Close player and save your listening position")
                } else if let saved, saved.duration > 0 {
                    Text("\(PassageNarrationService.formatTimestamp(saved.currentTime)) / \(PassageNarrationService.formatTimestamp(saved.duration))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                }
            }

            if isActive && !narration.isLoadingAudio && narration.duration > 0 {
                HStack(spacing: 10) {
                    Text(PassageNarrationService.formatTimestamp(displayedTime))
                        .font(.caption2.weight(.medium).monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minWidth: 36, alignment: .trailing)

                    Slider(
                        value: Binding(
                            get: { min(effectiveDuration, max(0, scrubPreview ?? narration.currentTime)) },
                            set: { newValue in
                                scrubPreview = newValue
                            }
                        ),
                        in: 0...effectiveDuration,
                        onEditingChanged: { editing in
                            narration.isScrubbing = editing
                            if !editing, let target = scrubPreview {
                                narration.seek(to: target)
                                scrubPreview = nil
                            }
                        }
                    )
                    .tint(palette.accent)
                    .accessibilityIdentifier("narration_scrubber_slider")

                    Button {
                        narration.showRemainingTime.toggle()
                    } label: {
                        Text(trailingText)
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(palette.secondaryInk)
                            .frame(minWidth: 42, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .help("Toggle total / remaining time")
                }
            }

            if isActive, (narration.statusMessage != nil || narration.usingFallbackSpeech) {
                HStack(spacing: 8) {
                    Text(narration.engineBadge)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(palette.accentSoftFill)
                        .foregroundStyle(palette.accent)
                        .clipShape(Capsule())

                    if let msg = narration.statusMessage {
                        Text(msg)
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 4)

                    if narration.usingFallbackSpeech && narration.lastFallbackReason != nil {
                        Button("Retry Studio") {
                            Task {
                                await narration.retryStudioVoice(
                                    entry: entry,
                                    config: store.aiConfiguration,
                                    voiceName: store.preferences.preferredNarrationVoice
                                )
                            }
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(isActive ? 12 : 0)
        .background(isActive ? palette.elevatedCard : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isActive ? palette.borderHairline : Color.clear, lineWidth: 1)
        )
    }

    static func formatRateLabel(_ rate: Float) -> String {
        if abs(rate - Float(Int(rate))) < 0.01 {
            return String(format: "%.0fx", rate)
        }
        let twoDec = String(format: "%.2f", rate)
        let trimmed = twoDec.hasSuffix("0") ? String(twoDec.dropLast()) : twoDec
        return "\(trimmed)x"
    }

    private var translatorAlreadyCredited: Bool {
        guard let tr = entry.translator?.trimmingCharacters(in: .whitespacesAndNewlines), !tr.isEmpty else { return true }
        let name = (tr.split(separator: "(").first.map(String.init) ?? tr)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let haystack = (entry.excerptLabel + " " + entry.year).lowercased()
        return name.isEmpty || haystack.contains(name)
    }

    private var compactHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.workTitle)
                .font(LiteraryTypography.displayTitleFont(size: 26))
                .foregroundStyle(palette.primaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(entry.author) · \(entry.year)")
                .font(.subheadline)
                .foregroundStyle(palette.secondaryInk)
            Text(entry.excerptLabel)
                .font(.caption)
                .foregroundStyle(palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
            if !translatorAlreadyCredited, let tr = entry.translator {
                Text("Translated by \(tr)")
                    .font(.caption)
                    .foregroundStyle(palette.mutedInk)
            }
        }
    }

    @ViewBuilder
    private var metadataHeader: some View {
        if isFocusMode || store.preferences.minimalistMode {
            compactHeader
        } else {
            fullMetadataHeader
        }
    }

    private var fullMetadataHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(entry.studyLabel.uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(1.2)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(palette.accentSoftFill)
                    .foregroundStyle(palette.accent)
                    .clipShape(Capsule())

                Text(entry.unitTheme)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)

                Spacer(minLength: 4)

                Label(entry.estimatedMinutes, systemImage: "clock")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)

                if entry.completed {
                    Label(entry.score.map { "\($0)/3" } ?? "Done", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.success)
                        .accessibilityIdentifier("reading_completed_badge")
                }
            }

            Text(entry.workTitle)
                .font(LiteraryTypography.displayTitleFont(size: 30))
                .foregroundStyle(palette.primaryInk)
                .fixedSize(horizontal: false, vertical: true)

            Text(entry.excerptLabel)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.secondaryInk)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.author)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Text("·")
                        .foregroundStyle(palette.mutedInk)
                    Text(entry.year)
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                }

                if let translator = entry.translator, !translator.isEmpty, !translatorAlreadyCredited {
                    Text("Translated by \(translator)")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }

                if let url = URL(string: entry.sourceURL) {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Image(systemName: "book.closed")
                            Text("Edition Source: \(entry.sourceLabel)")
                            Image(systemName: "arrow.up.right.square")
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.accent)
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    private var readerTypographyToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                // Theme Switcher: Paper / Sepia / Dark
                HStack(spacing: 4) {
                    ForEach(ReaderTheme.allCases) { theme in
                        let isSelected = (store.preferences.theme == theme)
                        Button {
                            store.preferences.theme = theme
                        } label: {
                            Text(theme.rawValue)
                                .font(.caption.weight(isSelected ? .bold : .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(isSelected ? palette.accent : palette.subtleSurface)
                                .foregroundStyle(isSelected ? Color.white : palette.primaryInk)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("theme_button_\(theme.rawValue.lowercased())")
                    }
                }

                Divider().frame(height: 18)

                // Serif Font Picker
                Menu {
                    ForEach(ReaderFontFamily.allCases) { family in
                        Button {
                            store.preferences.fontFamily = family
                        } label: {
                            HStack {
                                Text(family.rawValue)
                                if store.preferences.fontFamily == family {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label(store.preferences.fontFamily.rawValue, systemImage: "textformat")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.subtleSurface)
                        .foregroundStyle(palette.primaryInk)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                // Font Size Controls
                HStack(spacing: 6) {
                    Button {
                        store.preferences.fontSizePoints = max(14, store.preferences.fontSizePoints - 1)
                    } label: {
                        Text("A−")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(palette.subtleSurface)
                            .foregroundStyle(palette.primaryInk)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.preferences.fontSizePoints = min(28, store.preferences.fontSizePoints + 1)
                    } label: {
                        Text("A+")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(palette.subtleSurface)
                            .foregroundStyle(palette.primaryInk)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func excerptContextCallout(_ contextText: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 3)
                .clipShape(Capsule())

            VStack(alignment: .leading, spacing: 4) {
                Text("CONTEXT IN THE WORK")
                    .font(.caption2.weight(.bold))
                    .tracking(1.0)
                    .foregroundStyle(palette.accent)

                Text(contextText)
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.subtleSurface.opacity(0.75))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var borderless: Bool { isFocusMode || store.preferences.minimalistMode }

    private var verbatimPassageCard: some View {
        Group {
            if shouldRenderTwoColumns {
                twoColumnBookSpread
            } else {
                singleColumnBlocksView(layout.blocks)
            }
        }
        .padding(webCardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(borderless ? Color.clear : palette.elevatedCard)
        .clipShape(RoundedRectangle(cornerRadius: borderless ? 0 : 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: borderless ? 0 : 16, style: .continuous)
                .strokeBorder(borderless ? Color.clear : palette.borderHairline, lineWidth: borderless ? 0 : 1)
        )
        .accessibilityIdentifier("literary_passage_container")
    }

    private var twoColumnBookSpread: some View {
        let split = splitBlocksIntoBalancedSpread(layout.blocks)
        return HStack(alignment: .top, spacing: 52) {
            singleColumnBlocksView(split.left)
                .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(palette.borderHairline.opacity(0.45))
                .frame(width: 1)
                .padding(.vertical, 6)

            singleColumnBlocksView(split.right)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func splitProseTextNearMidpoint(_ text: String) -> (String, String)? {
        let words = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard words.count >= 24 else { return nil }
        let targetWord = words.count / 2
        var bestIdx: Int? = nil
        var bestDist = Int.max
        for i in 6..<(words.count - 6) {
            let w = words[i]
            if w.hasSuffix(".") || w.hasSuffix("?") || w.hasSuffix("!") || w.hasSuffix(".\"") || w.hasSuffix(".”") || w.hasSuffix("?”") || w.hasSuffix(";") {
                let d = abs(i + 1 - targetWord)
                if d < bestDist {
                    bestDist = d
                    bestIdx = i + 1
                }
            }
        }
        let cut = bestIdx ?? targetWord
        let left = words.prefix(cut).joined(separator: " ")
        let right = words.dropFirst(cut).joined(separator: " ")
        guard !left.isEmpty && !right.isEmpty else { return nil }
        return (left, right)
    }

    private func splitBlocksIntoBalancedSpread(_ blocks: [RenderedBlockDescriptor]) -> (left: [RenderedBlockDescriptor], right: [RenderedBlockDescriptor]) {
        if !isPrimarilyVerse {
            let totalWords = blocks.reduce(0) { sum, b in
                sum + b.lines.reduce(0) { $0 + $1.text.split(whereSeparator: { $0.isWhitespace }).count }
            }
            let targetHalf = max(1, totalWords / 2)
            var leftBlocks: [RenderedBlockDescriptor] = []
            var rightBlocks: [RenderedBlockDescriptor] = []
            var running = 0
            for block in blocks {
                let blockWords = block.lines.reduce(0) { $0 + $1.text.split(whereSeparator: { $0.isWhitespace }).count }
                if running >= targetHalf {
                    rightBlocks.append(block)
                    continue
                }
                if running + blockWords <= targetHalf + max(20, totalWords / 10), !leftBlocks.isEmpty || blocks.count > 1 {
                    leftBlocks.append(block)
                    running += blockWords
                    continue
                }
                if block.lines.count == 1, let (firstHalf, secondHalf) = splitProseTextNearMidpoint(block.lines[0].text) {
                    let orig = block.lines[0]
                    leftBlocks.append(RenderedBlockDescriptor(
                        blockIndex: block.blockIndex,
                        type: block.type,
                        speaker: block.speaker,
                        lines: [RenderedLineDescriptor(blockIndex: orig.blockIndex, lineIndex: orig.lineIndex, globalVerseLineNumber: nil, text: firstHalf, indentPoints: orig.indentPoints)],
                        bottomStanzaSpacingPoints: 0,
                        showsVerseAccentBar: block.showsVerseAccentBar
                    ))
                    rightBlocks.append(RenderedBlockDescriptor(
                        blockIndex: block.blockIndex + 1000,
                        type: block.type,
                        speaker: nil,
                        lines: [RenderedLineDescriptor(blockIndex: orig.blockIndex + 1000, lineIndex: 0, globalVerseLineNumber: nil, text: secondHalf, indentPoints: orig.indentPoints)],
                        bottomStanzaSpacingPoints: block.bottomStanzaSpacingPoints,
                        showsVerseAccentBar: block.showsVerseAccentBar
                    ))
                    running = totalWords
                } else {
                    leftBlocks.append(block)
                    running += blockWords
                }
            }
            if rightBlocks.isEmpty && leftBlocks.count > 1 {
                rightBlocks.append(leftBlocks.removeLast())
            }
            return (leftBlocks, rightBlocks)
        }

        let totalLines = blocks.reduce(0) { $0 + $1.lines.count }
        let targetHalf = max(1, (totalLines + 1) / 2)

        var leftBlocks: [RenderedBlockDescriptor] = []
        var rightBlocks: [RenderedBlockDescriptor] = []
        var runningCount = 0

        for block in blocks {
            if runningCount < targetHalf {
                if runningCount + block.lines.count <= targetHalf + 3 {
                    leftBlocks.append(block)
                    runningCount += block.lines.count
                } else {
                    // Split a long soliloquy/stanza cleanly across the left & right pages of the spread
                    let cut = max(1, targetHalf - runningCount)
                    let leftLines = Array(block.lines.prefix(cut))
                    let rightLines = Array(block.lines.dropFirst(cut))
                    if !leftLines.isEmpty {
                        leftBlocks.append(RenderedBlockDescriptor(
                            blockIndex: block.blockIndex,
                            type: block.type,
                            speaker: block.speaker,
                            lines: leftLines,
                            bottomStanzaSpacingPoints: 0,
                            showsVerseAccentBar: block.showsVerseAccentBar
                        ))
                    }
                    if !rightLines.isEmpty {
                        rightBlocks.append(RenderedBlockDescriptor(
                            blockIndex: block.blockIndex + 1000,
                            type: block.type,
                            speaker: nil,
                            lines: rightLines,
                            bottomStanzaSpacingPoints: block.bottomStanzaSpacingPoints,
                            showsVerseAccentBar: block.showsVerseAccentBar
                        ))
                    }
                    runningCount = totalLines
                }
            } else {
                rightBlocks.append(block)
            }
        }
        return (leftBlocks, rightBlocks)
    }

    private func singleColumnBlocksView(_ blocks: [RenderedBlockDescriptor]) -> some View {
        let effectiveLineGap = max(2.0, store.preferences.lineSpacingPoints * webDensityLineFactor)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks) { block in
                VStack(alignment: .leading, spacing: 0) {
                    if let speaker = block.speaker, !speaker.isEmpty {
                        Text(speaker.uppercased())
                            .font(.caption.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(palette.accent)
                            .padding(.bottom, 6)
                    }

                    VStack(alignment: .leading, spacing: effectiveLineGap) {
                        ForEach(block.lines) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                if store.preferences.showLineNumbersForVerse && block.type != .proseParagraph {
                                    Text(line.globalVerseLineNumber.map(String.init) ?? "")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(palette.mutedInk)
                                        .frame(width: 22, alignment: .trailing)
                                }

                                Text(line.text)
                                    .font(
                                        LiteraryTypography.passageFont(
                                            family: store.preferences.fontFamily,
                                            size: effectivePassageFontSize
                                        )
                                    )
                                    .foregroundStyle(palette.primaryInk)
                                    .lineSpacing(block.type == .proseParagraph ? effectiveLineGap : max(1.0, 2.0 * webDensityLineFactor))
                                    .padding(.leading, line.indentPoints)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .textSelection(.enabled)
                                    .contextMenu {
                                        Button("Ask about this line") { seminarLine = line.text }
                                    }
                            }
                        }
                    }
                    .padding(.leading, block.showsVerseAccentBar ? 12 : 0)
                    .overlay(alignment: .leading) {
                        if block.showsVerseAccentBar {
                            Rectangle()
                                .fill(palette.borderHairline.opacity(isFocusMode ? 0.5 : 1.0))
                                .frame(width: 2)
                        }
                    }
                }
                // Explicit blank-line stanza separation: NEVER collapses stanzas into one block!
                .padding(.bottom, block.bottomStanzaSpacingPoints)
                .accessibilityIdentifier("passage_block_\(block.blockIndex)")
            }
        }
    }

    private func surroundingSummaryCard(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Surrounding Argument in the Edition", systemImage: "text.book.closed")
                .font(.caption.weight(.bold))
                .tracking(0.6)
                .foregroundStyle(palette.secondaryInk)

            ForEach(Array(items.enumerated()), id: \.offset) { _, bullet in
                HStack(alignment: .top, spacing: 8) {
                    Text("•")
                        .foregroundStyle(palette.accent)
                    Text(bullet)
                        .font(.footnote)
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .literaryCard(palette: palette, cornerRadius: 12)
    }
}

// MARK: - Book Pages Reader (Apple Books style paginated mode)

struct PageCurlEffect: ViewModifier {
    var angle: Double

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.5)
            .opacity(angle == 0 ? 1 : 0.35)
            .shadow(color: Color.black.opacity(angle == 0 ? 0 : 0.35), radius: 14, x: 6, y: 0)
    }
}

public struct BookPagedReaderView: View {
    public let entry: ReadingEntryDTO
    public let store: CurriculumStore
    public let palette: ThemePalette
    public var isFocusMode: Bool
    public var isOuterLandscape: Bool?
    public var onFinish: () -> Void

    @State private var spreadIndex: Int = 0
    @State private var movedForward: Bool = true
    @State private var seminarLine: String? = nil
    @State private var narration = PassageNarrationService.shared
    @FocusState private var hasFocus: Bool
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        entry: ReadingEntryDTO,
        store: CurriculumStore,
        palette: ThemePalette,
        isFocusMode: Bool = false,
        isOuterLandscape: Bool? = nil,
        onFinish: @escaping () -> Void
    ) {
        self.entry = entry
        self.store = store
        self.palette = palette
        self.isFocusMode = isFocusMode
        self.isOuterLandscape = isOuterLandscape
        self.onFinish = onFinish
    }

    private var effectiveStyle: PageTurnStyle {
        let style = store.preferences.pageTurnStyle
        return (reduceMotion && style == .curl) ? .fade : style
    }

    private var isPhoneDevice: Bool {
        #if os(iOS)
        return UIDevice.current.userInterfaceIdiom == .phone
        #else
        return false
        #endif
    }

    private var isDesktopPlatform: Bool {
        #if os(macOS)
        return true
        #else
        return false
        #endif
    }

    private func pageTransition() -> AnyTransition {
        switch effectiveStyle {
        case .instant:
            return .identity
        case .fade:
            return .opacity
        case .slide:
            return movedForward
                ? .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))
                : .asymmetric(insertion: .move(edge: .leading), removal: .move(edge: .trailing))
        case .curl:
            let curl = AnyTransition.modifier(active: PageCurlEffect(angle: -80), identity: PageCurlEffect(angle: 0))
            return movedForward
                ? .asymmetric(insertion: .opacity, removal: curl)
                : .asymmetric(insertion: curl, removal: .opacity)
        }
    }

    private func jump(to target: Int, count: Int) {
        let clamped = min(max(0, target), count - 1)
        guard clamped != spreadIndex else { return }
        movedForward = clamped > spreadIndex
        let style = effectiveStyle
        // Let the new transition direction render once before the index changes.
        DispatchQueue.main.async {
            if style == .instant {
                spreadIndex = clamped
            } else {
                withAnimation(.easeInOut(duration: style == .curl ? 0.55 : 0.3)) {
                    spreadIndex = clamped
                }
            }
        }
    }

    public var body: some View {
        GeometryReader { geo in
            let prefs = store.preferences
            let showDock = narration.isSessionActive(forDay: entry.dayNumber)
            let dockH: CGFloat = showDock ? 60 : 0
            let footerH: CGFloat = 54
            let headerH: CGFloat = isFocusMode ? 28 : 42
            let availW = max(160, geo.size.width - 32)
            let availH = max(240, geo.size.height - footerH - headerH - dockH - 8)
            let isPhone = isPhoneDevice || (sizeClass == .compact && !isDesktopPlatform && geo.size.width < 700)
            let cols = BookPaginationEngine.spreadColumns(
                width: Double(geo.size.width),
                height: Double(geo.size.height),
                isPhone: isPhone,
                isDesktop: isDesktopPlatform,
                isLandscapeViewport: isOuterLandscape,
                preference: prefs.bookSpread
            )
            let pageW = min(availW / CGFloat(cols) - (cols == 2 ? 5 : 0), cols == 2 ? 560 : 660)
            let fontSize = prefs.fontSizePoints * prefs.globalFontScale
            let hasExcerpt = PassageLayoutEngine.shouldDisplayExcerptContext(for: entry)
            let metrics = BookPageMetrics(
                pageWidth: Double(pageW),
                pageHeight: Double(availH),
                fontSize: fontSize,
                density: prefs.pageDensity,
                isSans: prefs.fontFamily.isSans
            )
            let pages = BookPaginationEngine.paginate(
                entry: entry,
                metrics: metrics,
                showLineNumbers: prefs.showLineNumbersForVerse,
                firstPageHeaderLines: hasExcerpt ? 6 : 3
            )
            let spreadCount = max(1, Int((Double(pages.count) / Double(cols)).rounded(.up)))
            let idx = min(max(0, spreadIndex), spreadCount - 1)

            VStack(spacing: 0) {
                topBar
                    .frame(height: headerH)
                    .padding(.horizontal, 16)

                ZStack {
                    spreadView(pages: pages, idx: idx, cols: cols, pageW: pageW, pageH: availH, metrics: metrics)
                        .id(idx)
                        .transition(pageTransition())
                }
                .frame(maxWidth: .infinity)
                .frame(height: availH)
                .clipped()
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 24).onEnded { value in
                        if value.translation.width < -40 {
                            jump(to: idx + 1, count: spreadCount)
                        } else if value.translation.width > 40 {
                            jump(to: idx - 1, count: spreadCount)
                        }
                    }
                )
                .overlay {
                    HStack(spacing: 0) {
                        Color.clear
                            .contentShape(Rectangle())
                            .frame(width: geo.size.width * 0.16)
                            .onTapGesture { jump(to: idx - 1, count: spreadCount) }
                        Spacer(minLength: 0)
                        Color.clear
                            .contentShape(Rectangle())
                            .frame(width: geo.size.width * 0.16)
                            .onTapGesture { jump(to: idx + 1, count: spreadCount) }
                    }
                }

                if showDock {
                    CompactNarrationDockView(entry: entry, store: store, palette: palette)
                        .padding(.horizontal, 16)
                        .frame(height: dockH)
                }

                footer(idx: idx, spreadCount: spreadCount, cols: cols, totalPages: pages.count)
                    .frame(height: footerH)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .focusable()
            .focused($hasFocus)
            .focusEffectDisabled()
            .onKeyPress(.leftArrow) { jump(to: idx - 1, count: spreadCount); return .handled }
            .onKeyPress(.rightArrow) { jump(to: idx + 1, count: spreadCount); return .handled }
            .onKeyPress(.space) { jump(to: idx + 1, count: spreadCount); return .handled }
            .onAppear { hasFocus = true }
            .onChange(of: entry.dayNumber) { _, _ in spreadIndex = 0 }
        }
        .sheet(isPresented: Binding(get: { seminarLine != nil }, set: { if !$0 { seminarLine = nil } })) {
            NavigationStack {
                ScrollView {
                    GeminiSeminarTutorView(entry: entry, store: store, initialQuestion: "How does this wording shape the passage? “" + (seminarLine ?? "") + "”")
                        .padding()
                }
                .toolbar { Button("Done") { seminarLine = nil } }
            }
            .frame(minWidth: 320, minHeight: 400)
        }
        .accessibilityIdentifier("book_reader")
    }

    private var topBar: some View {
        let isPlayingThis = (narration.activeDayNumber == entry.dayNumber && narration.isPlaying)
        return HStack(spacing: 8) {
            Text("\(entry.studyLabel) · \(entry.author)")
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            Spacer(minLength: 8)

            if !isFocusMode {
                if !store.preferences.minimalistMode {
                    HStack(spacing: 4) {
                        ForEach(ReaderTheme.allCases) { theme in
                            let selected = store.preferences.theme == theme
                            Button {
                                store.preferences.theme = theme
                            } label: {
                                Text(theme.rawValue)
                                    .font(.caption2.weight(selected ? .bold : .medium))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(selected ? palette.accent : palette.subtleSurface)
                                    .foregroundStyle(selected ? Color.white : palette.primaryInk)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("theme_button_\(theme.rawValue.lowercased())")
                        }
                    }
                }

                Menu {
                    Section("Typeface") {
                        ForEach(ReaderFontFamily.allCases) { family in
                            Button {
                                store.preferences.fontFamily = family
                            } label: {
                                HStack {
                                    Text("\(family.rawValue) · \(family.blurb)")
                                    if store.preferences.fontFamily == family { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    }
                    Section("Size") {
                        Button("Larger Text (A+)") {
                            store.preferences.fontSizePoints = min(28, store.preferences.fontSizePoints + 1)
                        }
                        Button("Smaller Text (A−)") {
                            store.preferences.fontSizePoints = max(14, store.preferences.fontSizePoints - 1)
                        }
                    }
                    Section("Page Density") {
                        ForEach(PageDensity.allCases) { d in
                            Button {
                                store.preferences.pageDensity = d
                            } label: {
                                HStack {
                                    Text(d.rawValue)
                                    if store.preferences.pageDensity == d { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    }
                    Section("Page Turn") {
                        ForEach(PageTurnStyle.allCases) { st in
                            Button {
                                store.preferences.pageTurnStyle = st
                            } label: {
                                HStack {
                                    Text(st.rawValue)
                                    if store.preferences.pageTurnStyle == st { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    }
                    Section("Spread") {
                        ForEach(BookSpreadPreference.allCases) { sp in
                            Button {
                                store.preferences.bookSpread = sp
                            } label: {
                                HStack {
                                    Text(sp.rawValue)
                                    if store.preferences.bookSpread == sp { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    }
                } label: {
                    Text("Aa")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(palette.subtleSurface)
                        .foregroundStyle(palette.primaryInk)
                        .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .accessibilityIdentifier("book_aa_menu_button")

                Button {
                    Task {
                        await narration.togglePlayPause(
                            entry: entry,
                            config: store.aiConfiguration,
                            voiceName: store.preferences.preferredNarrationVoice
                        )
                    }
                } label: {
                    Image(systemName: isPlayingThis ? "pause.fill" : "speaker.wave.2.fill")
                        .font(.caption.weight(.semibold))
                        .padding(6)
                        .background(palette.subtleSurface)
                        .foregroundStyle(palette.primaryInk)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Listen with AI Studio Voice")
            }
        }
    }

    private func footer(idx: Int, spreadCount: Int, cols: Int, totalPages: Int) -> some View {
        let first = idx * cols + 1
        let last = min(first + cols - 1, totalPages)
        let label = (cols == 2 && last > first) ? "Pages \(first)–\(last) of \(totalPages)" : "Page \(first) of \(totalPages)"
        let isLast = idx >= spreadCount - 1
        return HStack(spacing: 12) {
            Button { jump(to: idx - 1, count: spreadCount) } label: {
                Image(systemName: "chevron.left").font(.body.weight(.semibold))
            }
            .buttonStyle(.plain)
            .disabled(idx == 0)
            .foregroundStyle(idx == 0 ? palette.mutedInk.opacity(0.4) : palette.primaryInk)
            .accessibilityIdentifier("book_prev_button")

            if spreadCount > 1 {
                Slider(
                    value: Binding(
                        get: { Double(idx) },
                        set: { jump(to: Int($0.rounded()), count: spreadCount) }
                    ),
                    in: 0...Double(spreadCount - 1),
                    step: 1
                )
                .tint(palette.accent)
            } else {
                Spacer()
            }

            Text(label)
                .font(.caption.monospacedDigit())
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            if isLast {
                Button(action: onFinish) {
                    Text("Quiz & Notes")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.accent)
                        .foregroundStyle(Color.white)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("book_finish_button")
            } else {
                Button { jump(to: idx + 1, count: spreadCount) } label: {
                    Image(systemName: "chevron.right").font(.body.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.primaryInk)
                .accessibilityIdentifier("book_next_button")
            }
        }
        .padding(.horizontal, 18)
    }

    private func spreadView(pages: [BookPage], idx: Int, cols: Int, pageW: CGFloat, pageH: CGFloat, metrics: BookPageMetrics) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<cols, id: \.self) { c in
                let pageIndex = idx * cols + c
                pageView(
                    page: pageIndex < pages.count ? pages[pageIndex] : nil,
                    pageNumber: pageIndex + 1,
                    pageW: pageW,
                    pageH: pageH,
                    metrics: metrics
                )
                if cols == 2 && c == 0 {
                    LinearGradient(
                        colors: [Color.black.opacity(0.0), Color.black.opacity(0.16), Color.black.opacity(0.0)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 10, height: pageH)
                }
            }
        }
        .shadow(color: Color.black.opacity(0.10), radius: 10, x: 0, y: 4)
    }

    private func pageView(page: BookPage?, pageNumber: Int, pageW: CGFloat, pageH: CGFloat, metrics: BookPageMetrics) -> some View {
        let margin = metrics.density.marginFraction
        let hPad = pageW * margin
        let vPad = pageH * margin
        return ZStack(alignment: .top) {
            Rectangle().fill(palette.elevatedCard)
            if let page {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        if pageNumber == 1 {
                            firstPageHeader
                        }
                        ForEach(page.items) { item in
                            itemView(item, metrics: metrics)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, hPad)
                .padding(.top, vPad)
                .padding(.bottom, max(26, vPad))
                .frame(width: pageW, height: pageH, alignment: .topLeading)

                VStack {
                    Spacer()
                    Text("\(pageNumber)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                        .padding(.bottom, 8)
                }
            }
        }
        .frame(width: pageW, height: pageH)
        .clipped()
        .overlay(Rectangle().strokeBorder(palette.borderHairline.opacity(0.6), lineWidth: 0.5))
    }

    private var firstPageHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.workTitle)
                .font(LiteraryTypography.displayTitleFont(size: 20))
                .foregroundStyle(palette.primaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(entry.author) · \(entry.year)")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            if PassageLayoutEngine.shouldDisplayExcerptContext(for: entry), let ctx = entry.excerptContext {
                Text(ctx)
                    .font(.caption2.italic())
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
                    .accessibilityIdentifier("excerpt_context_banner")
            }
            Divider()
                .padding(.vertical, 6)
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func itemView(_ item: BookPageItem, metrics: BookPageMetrics) -> some View {
        let family = store.preferences.fontFamily
        let font = LiteraryTypography.passageFont(family: family, size: metrics.fontSize)
        let spacing = max(0, metrics.lineHeight - metrics.fontSize * 1.2)
        let flat = item.text.replacingOccurrences(of: "\n", with: " ")
        switch item.kind {
        case .gap:
            Color.clear.frame(height: metrics.lineHeight)
        case .speaker:
            Text(item.text)
                .font(.caption.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(palette.accent)
                .frame(maxWidth: .infinity, minHeight: metrics.lineHeight, alignment: .leading)
        case .prose:
            Text((item.isContinuation ? "" : "\u{2003}") + flat)
                .font(font)
                .foregroundStyle(palette.primaryInk)
                .lineSpacing(spacing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .contextMenu {
                    Button("Ask about this passage") { seminarLine = flat }
                }
        case .verse:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if store.preferences.showLineNumbersForVerse {
                    Text(item.verseLineNumber.map(String.init) ?? "")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                        .frame(width: 22, alignment: .trailing)
                }
                Text(flat)
                    .font(font)
                    .foregroundStyle(palette.primaryInk)
                    .lineSpacing(spacing)
                    .padding(.leading, item.indentPoints)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .contextMenu {
                        Button("Ask about this line") { seminarLine = flat }
                    }
            }
        }
    }
}

public struct CompactNarrationDockView: View {
    public let entry: ReadingEntryDTO
    public let store: CurriculumStore
    public let palette: ThemePalette

    @State private var narration = PassageNarrationService.shared
    @State private var scrubPreview: Double? = nil

    public init(entry: ReadingEntryDTO, store: CurriculumStore, palette: ThemePalette) {
        self.entry = entry
        self.store = store
        self.palette = palette
    }

    public var body: some View {
        let displayedTime = scrubPreview ?? narration.currentTime
        let effectiveDuration = max(narration.duration, 0.1)
        let trailingText: String = {
            if narration.showRemainingTime && narration.duration > 0 {
                return "-\(PassageNarrationService.formatTimestamp(max(0, narration.duration - displayedTime)))"
            }
            return PassageNarrationService.formatTimestamp(narration.duration)
        }()

        HStack(spacing: 8) {
            if narration.isLoadingAudio {
                ProgressView()
                    .controlSize(.small)
                Text("Loading studio voice (\(narration.displayLabel(for: store.preferences.preferredNarrationVoice)))…")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    narration.cancelLoading()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .padding(6)
                        .background(palette.subtleSurface)
                        .foregroundStyle(palette.secondaryInk)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Cancel loading")
            } else {
                Button {
                    narration.skip(by: -10)
                } label: {
                    Image(systemName: "gobackward.10")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                }
                .buttonStyle(.plain)
                .help("Back 10 seconds")

                Button {
                    Task {
                        await narration.togglePlayPause(
                            entry: entry,
                            config: store.aiConfiguration,
                            voiceName: store.preferences.preferredNarrationVoice
                        )
                    }
                } label: {
                    Image(systemName: narration.isPlaying ? "pause.fill" : "play.fill")
                        .font(.caption.weight(.bold))
                        .frame(width: 28, height: 28)
                        .background(palette.accent)
                        .foregroundStyle(Color.white)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("compact_narration_play_pause_button")

                Button {
                    narration.skip(by: 10)
                } label: {
                    Image(systemName: "goforward.10")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                }
                .buttonStyle(.plain)
                .help("Forward 10 seconds")

                Text(PassageNarrationService.formatTimestamp(displayedTime))
                    .font(.caption2.weight(.medium).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                    .frame(minWidth: 32, alignment: .trailing)

                Slider(
                    value: Binding(
                        get: { min(effectiveDuration, max(0, scrubPreview ?? narration.currentTime)) },
                        set: { scrubPreview = $0 }
                    ),
                    in: 0...effectiveDuration,
                    onEditingChanged: { editing in
                        narration.isScrubbing = editing
                        if !editing, let target = scrubPreview {
                            narration.seek(to: target)
                            scrubPreview = nil
                        }
                    }
                )
                .tint(palette.accent)
                .frame(minWidth: 70)

                Button {
                    narration.showRemainingTime.toggle()
                } label: {
                    Text(trailingText)
                        .font(.caption2.weight(.medium).monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minWidth: 36, alignment: .leading)
                }
                .buttonStyle(.plain)
                .help("Toggle total / remaining time")

                Menu {
                    ForEach(PassageNarrationService.supportedRates, id: \.self) { speed in
                        Button {
                            narration.playbackRate = speed
                        } label: {
                            HStack {
                                Text(LiteraryPassageView.formatRateLabel(speed))
                                if abs(narration.playbackRate - speed) < 0.01 {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Text(LiteraryPassageView.formatRateLabel(narration.playbackRate))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(palette.subtleSurface)
                        .foregroundStyle(palette.primaryInk)
                        .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)

                Button {
                    scrubPreview = nil
                    narration.dismissAndSave()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .padding(6)
                        .background(palette.subtleSurface)
                        .foregroundStyle(palette.secondaryInk)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Close and save listening position")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(maxWidth: 680)
        .background(palette.elevatedCard.opacity(0.96))
        .clipShape(Capsule())
        .overlay(
            Capsule().stroke(palette.borderHairline, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 4)
        .accessibilityIdentifier("compact_narration_dock")
    }
}

