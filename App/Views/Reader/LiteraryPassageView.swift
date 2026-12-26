import SwiftUI
import CoreText
#if os(macOS)
import AppKit
import WebKit
#elseif os(iOS)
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

// MARK: - Real Book Typography & CoreText Pixel-Exact Paginator

struct BookPageLayoutGeometry: Hashable {
    let cols: Int
    let pageW: CGFloat
    let pageH: CGFloat
    let topPad: CGFloat
    let bottomPad: CGFloat
    let innerPad: CGFloat
    let outerPad: CGFloat
    let textW: CGFloat
    let textH: CGFloat
    let fontSize: Double
    let lineHeight: Double
    let lineSpacing: CGFloat
    let density: PageDensity

    static func resolve(
        availW: CGFloat,
        availH: CGFloat,
        cols: Int,
        fontSize: Double,
        density: PageDensity
    ) -> BookPageLayoutGeometry {
        let spineW: CGFloat = cols == 2 ? 12 : 0
        let maxAvailPerPage = max(180, (availW - spineW) / CGFloat(cols))
        // Keep authentic hardcover royal-octavo page proportions (~0.68-0.75 width:height)
        // instead of bloated wide boxes where text looks shallow.
        let idealMaxW: CGFloat = cols == 2
            ? min(520, max(320, availH * 0.72))
            : min(620, max(320, availH * 0.76))
        let pageW = min(maxAvailPerPage, idealMaxW)
        let pageH = max(280, availH)

        let margin = CGFloat(density.marginFraction)
        let topPad = max(26, (pageH * margin * 0.85).rounded())
        let bottomPad = max(34, (pageH * margin * 1.05).rounded())
        let outerPad = max(18, (pageW * margin * 1.06).rounded())
        let innerPad = cols == 2 ? max(16, (pageW * margin * 0.86).rounded()) : outerPad
        let textW = max(140, pageW - innerPad - outerPad)
        let textH = max(160, pageH - topPad - bottomPad)

        let lineHeight = fontSize * density.lineHeightMultiplier
        let lineSpacing = max(1.0, CGFloat(lineHeight - fontSize * 1.22))

        return BookPageLayoutGeometry(
            cols: cols,
            pageW: pageW,
            pageH: pageH,
            topPad: topPad,
            bottomPad: bottomPad,
            innerPad: innerPad,
            outerPad: outerPad,
            textW: textW,
            textH: textH,
            fontSize: fontSize,
            lineHeight: lineHeight,
            lineSpacing: lineSpacing,
            density: density
        )
    }

    func leadingPad(forColumn col: Int) -> CGFloat {
        if cols == 2 { return col == 0 ? outerPad : innerPad }
        return outerPad
    }

    func trailingPad(forColumn col: Int) -> CGFloat {
        if cols == 2 { return col == 0 ? innerPad : outerPad }
        return outerPad
    }
}

struct PaginatedBookDocument {
    let pages: [BookPage]
    let contentHeights: [CGFloat]
}

enum CoreTextBookPaginator {
    private static func resolvedCTFont(family: ReaderFontFamily, size: CGFloat) -> CTFont {
        #if os(macOS)
        let nsFont: NSFont = {
            switch family {
            case .newYork:
                if let desc = NSFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif),
                   let f = NSFont(descriptor: desc, size: size) { return f }
                return NSFont(name: "Georgia", size: size) ?? NSFont.systemFont(ofSize: size)
            case .sfRounded:
                if let desc = NSFont.systemFont(ofSize: size).fontDescriptor.withDesign(.rounded),
                   let f = NSFont(descriptor: desc, size: size) { return f }
                return NSFont.systemFont(ofSize: size)
            case .systemSans:
                return NSFont.systemFont(ofSize: size)
            default:
                return NSFont(name: family.rawValue, size: size) ?? NSFont.systemFont(ofSize: size)
            }
        }()
        return nsFont as CTFont
        #elseif os(iOS)
        let uiFont: UIFont = {
            switch family {
            case .newYork:
                if let desc = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif) {
                    return UIFont(descriptor: desc, size: size)
                }
                return UIFont(name: "Georgia", size: size) ?? UIFont.systemFont(ofSize: size)
            case .sfRounded:
                if let desc = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.rounded) {
                    return UIFont(descriptor: desc, size: size)
                }
                return UIFont.systemFont(ofSize: size)
            case .systemSans:
                return UIFont.systemFont(ofSize: size)
            default:
                return UIFont(name: family.rawValue, size: size) ?? UIFont.systemFont(ofSize: size)
            }
        }()
        return uiFont as CTFont
        #endif
    }

    private static func measureHeight(
        _ text: String,
        font: CTFont,
        width: CGFloat,
        lineSpacing: CGFloat
    ) -> CGFloat {
        guard !text.isEmpty, width > 10 else { return 0 }
        let pStyle = NSMutableParagraphStyle()
        pStyle.lineBreakMode = .byWordWrapping
        pStyle.lineSpacing = lineSpacing
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            .paragraphStyle: pStyle
        ]
        let attr = NSAttributedString(string: text, attributes: attrs)
        let framesetter = CTFramesetterCreateWithAttributedString(attr)
        let size = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            CFRange(location: 0, length: 0),
            nil,
            CGSize(width: width, height: .greatestFiniteMagnitude),
            nil
        )
        return ceil(size.height)
    }

    private static func measureFirstPageHeaderHeight(
        entry: ReadingEntryDTO,
        textWidth: CGFloat,
        globalScale: Double
    ) -> CGFloat {
        let titleFont = resolvedCTFont(family: .newYork, size: CGFloat(21.0 * globalScale))
        let metaFont = resolvedCTFont(family: .systemSans, size: CGFloat(12.0 * globalScale))
        var h = measureHeight(entry.workTitle, font: titleFont, width: textWidth, lineSpacing: 2)
        h += 5 + measureHeight("\(entry.author) · \(entry.year)", font: metaFont, width: textWidth, lineSpacing: 1)
        if PassageLayoutEngine.shouldDisplayExcerptContext(for: entry), let ctx = entry.excerptContext {
            let ctxFont = resolvedCTFont(family: .georgia, size: CGFloat(11.5 * globalScale))
            let ctxH = min(measureHeight(ctx, font: ctxFont, width: textWidth, lineSpacing: 2), CGFloat(48.0 * globalScale))
            h += 6 + ctxH
        }
        // Subtle divider + breathing room before first paragraph
        h += 18
        return ceil(h)
    }

    /// Paginates an entry using exact CoreText glyph & line metrics so every full page
    /// fills ~90-96% of the printable text frame like a real printed hardcover book.
    static func paginate(
        entry: ReadingEntryDTO,
        geom: BookPageLayoutGeometry,
        family: ReaderFontFamily,
        showLineNumbers: Bool,
        globalScale: Double
    ) -> PaginatedBookDocument {
        let bodyFont = resolvedCTFont(family: family, size: CGFloat(geom.fontSize))
        let speakerFont = resolvedCTFont(family: .systemSans, size: CGFloat(11.5 * globalScale))
        let singleLineH = max(CGFloat(geom.lineHeight), measureHeight("Ag", font: bodyFont, width: geom.textW, lineSpacing: geom.lineSpacing))
        let budget = max(singleLineH * 4, geom.textH * 0.965)
        let headerH = measureFirstPageHeaderHeight(entry: entry, textWidth: geom.textW, globalScale: globalScale)
        let stanzaGapH = max(8, ceil(singleLineH * 0.72))
        let proseParaGapH = max(3, ceil(CGFloat(geom.fontSize) * 0.24))

        var rawPages: [[BookPageItem]] = []
        var heights: [CGFloat] = []
        var current: [BookPageItem] = []
        var usedH: CGFloat = min(budget * 0.48, headerH)

        func flushPage() {
            while let last = current.last, last.kind == .gap {
                current.removeLast()
            }
            if !current.isEmpty {
                rawPages.append(current)
                heights.append(usedH)
            }
            current = []
            usedH = 0
        }

        var verseCounter = 0
        let blocks = entry.textBlocks

        for (bIdx, block) in blocks.enumerated() {
            let isVerseLike = block.type != .proseParagraph
            if bIdx > 0 {
                let prevIsVerse = blocks[bIdx - 1].type != .proseParagraph
                let needFullGap = isVerseLike || prevIsVerse || (block.speaker != nil)
                let gapH = needFullGap ? stanzaGapH : proseParaGapH
                if !current.isEmpty {
                    if usedH + gapH + singleLineH > budget {
                        flushPage()
                    } else if needFullGap {
                        current.append(BookPageItem(
                            id: "gap-\(bIdx)",
                            kind: .gap,
                            text: "",
                            blockIndex: bIdx,
                            isContinuation: false,
                            indentPoints: 0,
                            verseLineNumber: nil,
                            lineCount: 1
                        ))
                        usedH += gapH
                    } else {
                        usedH += gapH
                    }
                }
            }

            if let sp = block.speaker, !sp.isEmpty {
                let spText = sp.uppercased()
                let spH = max(18, measureHeight(spText, font: speakerFont, width: geom.textW, lineSpacing: 1) + 4)
                // Keep speaker label with at least two lines of dialogue below it
                if usedH + spH + singleLineH * 2.0 > budget && !current.isEmpty {
                    flushPage()
                }
                current.append(BookPageItem(
                    id: "sp-\(bIdx)",
                    kind: .speaker,
                    text: spText,
                    blockIndex: bIdx,
                    isContinuation: false,
                    indentPoints: 0,
                    verseLineNumber: nil,
                    lineCount: 1
                ))
                usedH += spH
            }

            let indent = CGFloat(block.indentLevel ?? 0) * 18.0 + (block.type == .verseQuote ? 14.0 : 0.0)
            let lineNumColW: CGFloat = (isVerseLike && showLineNumbers) ? 30.0 : 0.0

            for (lIdx, rawLine) in block.lines.enumerated() {
                if isVerseLike {
                    verseCounter += 1
                    let vNum: Int? = (showLineNumbers && (verseCounter == 1 || verseCounter % 5 == 0)) ? verseCounter : nil
                    let availLineW = max(100, geom.textW - lineNumColW - indent)
                    let lineH = max(singleLineH, measureHeight(rawLine, font: bodyFont, width: availLineW, lineSpacing: geom.lineSpacing)) + 2

                    if usedH + lineH <= budget {
                        current.append(BookPageItem(
                            id: "v-\(bIdx)-\(lIdx)",
                            kind: .verse,
                            text: rawLine,
                            blockIndex: bIdx,
                            isContinuation: false,
                            indentPoints: Double(indent),
                            verseLineNumber: vNum,
                            lineCount: max(1, Int((lineH / singleLineH).rounded()))
                        ))
                        usedH += lineH
                        continue
                    }

                    if !current.isEmpty && lineH <= budget {
                        flushPage()
                        current.append(BookPageItem(
                            id: "v-\(bIdx)-\(lIdx)",
                            kind: .verse,
                            text: rawLine,
                            blockIndex: bIdx,
                            isContinuation: false,
                            indentPoints: Double(indent),
                            verseLineNumber: vNum,
                            lineCount: max(1, Int((lineH / singleLineH).rounded()))
                        ))
                        usedH += lineH
                        continue
                    }

                    // Oversized dialogue/verse line: split by words via binary search
                    let words = rawLine.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                    var pos = 0
                    var chunkIdx = 0
                    while pos < words.count {
                        let remH = budget - usedH
                        var lo = 1
                        var hi = words.count - pos
                        var best = 0
                        while lo <= hi {
                            let mid = (lo + hi) >> 1
                            let candidate = words[pos..<(pos + mid)].joined(separator: " ")
                            let h = measureHeight(candidate, font: bodyFont, width: availLineW, lineSpacing: geom.lineSpacing) + 2
                            if h <= remH {
                                best = mid
                                lo = mid + 1
                            } else {
                                hi = mid - 1
                            }
                        }
                        if best == 0 && !current.isEmpty {
                            flushPage()
                            continue
                        }
                        let take = max(1, best)
                        let chunkText = words[pos..<(pos + take)].joined(separator: " ")
                        let chunkH = max(singleLineH, measureHeight(chunkText, font: bodyFont, width: availLineW, lineSpacing: geom.lineSpacing) + 2)
                        current.append(BookPageItem(
                            id: "v-\(bIdx)-\(lIdx)-\(chunkIdx)",
                            kind: .verse,
                            text: chunkText,
                            blockIndex: bIdx,
                            isContinuation: chunkIdx > 0,
                            indentPoints: Double(indent),
                            verseLineNumber: chunkIdx == 0 ? vNum : nil,
                            lineCount: max(1, Int((chunkH / singleLineH).rounded()))
                        ))
                        usedH += chunkH
                        pos += take
                        chunkIdx += 1
                        if pos < words.count { flushPage() }
                    }
                } else {
                    if lIdx > 0 && !current.isEmpty {
                        if usedH + proseParaGapH + singleLineH > budget {
                            flushPage()
                        } else {
                            usedH += proseParaGapH
                        }
                    }
                    let paraAvailW = max(110, geom.textW - indent)
                    let fullSample = "\u{2003}" + rawLine
                    let fullH = max(singleLineH, measureHeight(fullSample, font: bodyFont, width: paraAvailW, lineSpacing: geom.lineSpacing)) + proseParaGapH
                    if usedH + fullH <= budget {
                        current.append(BookPageItem(
                            id: "p-\(bIdx)-\(lIdx)-0",
                            kind: .prose,
                            text: rawLine,
                            blockIndex: bIdx,
                            isContinuation: false,
                            indentPoints: Double(indent),
                            verseLineNumber: nil,
                            lineCount: max(1, Int((fullH / singleLineH).rounded()))
                        ))
                        usedH += fullH
                        continue
                    }

                    // Binary-search exact word split so the page fills cleanly right down to bottom margin
                    let words = rawLine.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                    var pos = 0
                    var chunkIdx = 0
                    while pos < words.count {
                        let remH = budget - usedH
                        let isFirst = (chunkIdx == 0)
                        let prefix = isFirst ? "\u{2003}" : ""
                        var lo = 1
                        var hi = words.count - pos
                        var best = 0
                        while lo <= hi {
                            let mid = (lo + hi) >> 1
                            let candidate = prefix + words[pos..<(pos + mid)].joined(separator: " ")
                            let h = measureHeight(candidate, font: bodyFont, width: paraAvailW, lineSpacing: geom.lineSpacing) + 2
                            if h <= remH {
                                best = mid
                                lo = mid + 1
                            } else {
                                hi = mid - 1
                            }
                        }
                        if best == 0 && !current.isEmpty {
                            flushPage()
                            continue
                        }
                        var take = max(1, best)
                        // Avoid tiny 1-3 word orphan at page bottom when plenty of words remain
                        if take < 5 && !current.isEmpty && (words.count - pos) > 8 {
                            flushPage()
                            continue
                        }
                        // Avoid a 1-3 word widow stranded alone on the next page
                        if pos + take < words.count && (words.count - (pos + take)) <= 3 && take > 8 {
                            take -= 3
                        }
                        let chunkText = words[pos..<(pos + take)].joined(separator: " ")
                        let chunkH = max(singleLineH, measureHeight(prefix + chunkText, font: bodyFont, width: paraAvailW, lineSpacing: geom.lineSpacing) + 2)
                        current.append(BookPageItem(
                            id: "p-\(bIdx)-\(lIdx)-\(chunkIdx)",
                            kind: .prose,
                            text: chunkText,
                            blockIndex: bIdx,
                            isContinuation: !isFirst,
                            indentPoints: Double(indent),
                            verseLineNumber: nil,
                            lineCount: max(1, Int((chunkH / singleLineH).rounded()))
                        ))
                        usedH += chunkH
                        pos += take
                        chunkIdx += 1
                        if pos < words.count { flushPage() }
                    }
                }
            }
        }

        flushPage()
        if rawPages.isEmpty {
            rawPages = [[]]
            heights = [headerH]
        }
        let pages = BookPaginationEngine.attachSpokenRanges(to: rawPages, entry: entry)
        return PaginatedBookDocument(pages: pages, contentHeights: heights)
    }
}

// MARK: - Native Apple Books Page Curl Engines (macOS CoreImage Metal Curl + iOS UIPageViewController)

#if os(iOS)
private final class IndexedBookPageController: UIHostingController<AnyView> {
    let pageIndex: Int

    init(pageIndex: Int, rootView: AnyView) {
        self.pageIndex = pageIndex
        super.init(rootView: rootView)
        view.backgroundColor = .clear
    }

    @MainActor @objc required dynamic init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private struct UIKitPageCurlBookView: UIViewControllerRepresentable {
    let totalPages: Int
    let cols: Int
    @Binding var spreadIndex: Int
    let layoutSignature: Int
    let pageBuilder: (Int) -> AnyView
    let onManualTurn: (Int) -> Void

    private var paddedCount: Int {
        if cols == 2 {
            return max(2, totalPages + (totalPages % 2 == 0 ? 0 : 1))
        }
        return max(1, totalPages)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let spine: UIPageViewController.SpineLocation = (cols == 2) ? .mid : .min
        let pvc = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [.spineLocation: NSNumber(value: spine.rawValue)]
        )
        pvc.isDoubleSided = (cols == 2)
        pvc.dataSource = context.coordinator
        pvc.delegate = context.coordinator
        pvc.view.backgroundColor = .clear
        context.coordinator.applySpread(spreadIndex, on: pvc, animated: false)
        context.coordinator.lastLayoutSignature = layoutSignature
        return pvc
    }

    func updateUIViewController(_ pvc: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastLayoutSignature != layoutSignature {
            context.coordinator.lastLayoutSignature = layoutSignature
            pvc.isDoubleSided = (cols == 2)
            context.coordinator.applySpread(spreadIndex, on: pvc, animated: false)
            return
        }
        if context.coordinator.currentSpread != spreadIndex {
            let forward = spreadIndex > context.coordinator.currentSpread
            context.coordinator.applySpread(spreadIndex, on: pvc, animated: true, forward: forward)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: UIKitPageCurlBookView
        var currentSpread: Int = 0
        var lastLayoutSignature: Int = 0

        init(parent: UIKitPageCurlBookView) {
            self.parent = parent
            self.currentSpread = parent.spreadIndex
        }

        private func makeController(for pageIdx: Int) -> IndexedBookPageController {
            IndexedBookPageController(pageIndex: pageIdx, rootView: parent.pageBuilder(pageIdx))
        }

        func applySpread(_ targetSpread: Int, on pvc: UIPageViewController, animated: Bool, forward: Bool = true) {
            let maxSpread = max(0, (parent.paddedCount / parent.cols) - 1)
            let clamped = min(max(0, targetSpread), maxSpread)
            currentSpread = clamped
            let startIdx = clamped * parent.cols
            let controllers: [UIViewController] = (parent.cols == 2)
                ? [makeController(for: startIdx), makeController(for: startIdx + 1)]
                : [makeController(for: startIdx)]
            pvc.setViewControllers(
                controllers,
                direction: forward ? .forward : .reverse,
                animated: animated,
                completion: nil
            )
        }

        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerBefore viewController: UIViewController
        ) -> UIViewController? {
            guard let indexed = viewController as? IndexedBookPageController else { return nil }
            let prev = indexed.pageIndex - 1
            guard prev >= 0 else { return nil }
            return makeController(for: prev)
        }

        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerAfter viewController: UIViewController
        ) -> UIViewController? {
            guard let indexed = viewController as? IndexedBookPageController else { return nil }
            let next = indexed.pageIndex + 1
            guard next < parent.paddedCount else { return nil }
            return makeController(for: next)
        }

        func pageViewController(
            _ pageViewController: UIPageViewController,
            didFinishAnimating finished: Bool,
            previousViewControllers: [UIViewController],
            transitionCompleted completed: Bool
        ) {
            guard completed,
                  let leading = pageViewController.viewControllers?.first as? IndexedBookPageController else { return }
            let newSpread = leading.pageIndex / max(1, parent.cols)
            currentSpread = newSpread
            if parent.spreadIndex != newSpread {
                parent.spreadIndex = newSpread
                parent.onManualTurn(newSpread)
            }
        }
    }
}
#endif

#if os(macOS)
// MARK: - macOS Interactive Physical Book Stage (WKWebView + Vendored StPageFlip)

public struct MacBookLayoutMetrics: Equatable, Sendable {
    public let totalPages: Int
    public let spreadCount: Int
    public let cols: Int
    public let spokenRanges: [Range<Int>]
    public let minFillRatio: Double

    public init(totalPages: Int, spreadCount: Int, cols: Int, spokenRanges: [Range<Int>], minFillRatio: Double) {
        self.totalPages = totalPages
        self.spreadCount = spreadCount
        self.cols = cols
        self.spokenRanges = spokenRanges
        self.minFillRatio = minFillRatio
    }

    public func pageIndex(forSpokenFraction fraction: Double, lookahead: Double = 0.012) -> Int {
        guard !spokenRanges.isEmpty else { return 0 }
        let total = max(1, spokenRanges.last?.upperBound ?? 1)
        let effective = min(1.0, max(0.0, fraction + (fraction > 0.01 && fraction < 0.99 ? lookahead : 0)))
        let targetChar = Int((effective * Double(total)).rounded())
        for (idx, range) in spokenRanges.enumerated() where targetChar < range.upperBound {
            return idx
        }
        return spokenRanges.count - 1
    }
}

private struct MacBookFlipCommand: Equatable {
    let id: UUID = UUID()
    let spread: Int
    let animated: Bool
    let isManual: Bool
}

public struct MacBookStageBlock: Encodable, Equatable, Sendable {
    public let type: String
    public let lines: [String]
    public let indentLevel: Int
    public let speaker: String?

    public init(type: String, lines: [String], indentLevel: Int, speaker: String?) {
        self.type = type
        self.lines = lines
        self.indentLevel = indentLevel
        self.speaker = speaker
    }
}

public struct MacBookStagePayload: Encodable, Equatable, Sendable {
    public let dayNumber: Int
    public let workTitle: String
    public let author: String
    public let year: String
    public let translator: String?
    public let isExcerpt: Bool
    public let excerptContext: String?
    public let textBlocks: [MacBookStageBlock]

    public let cols: Int
    public let pageW: Double
    public let pageH: Double
    public let padX: Double
    public let padY: Double
    public let bottomPad: Double
    public let innerPad: Double
    public let outerPad: Double

    public let fontStack: String
    public let fontSize: Double
    public let lineHeightMultiplier: Double
    public let showLineNumbers: Bool
    public let showTranslator: Bool
    public let showExcerptContext: Bool

    public let isDark: Bool
    public let canvasHex: String
    public let cardHex: String
    public let borderHex: String
    public let inkHex: String
    public let secondaryInkHex: String
    public let mutedInkHex: String
    public let accentHex: String

    public let pageTurnStyle: String
    public let pageTurnSpeed: Double
    public let initialSpread: Int

    public static func fontStack(for family: ReaderFontFamily) -> String {
        switch family {
        case .newYork:
            return #"ui-serif, "New York", "Iowan Old Style", Georgia, serif"#
        case .georgia:
            return #"Georgia, "New York", serif"#
        case .palatino:
            return #"Palatino, "Palatino Linotype", Georgia, serif"#
        case .baskerville:
            return #"Baskerville, "Libre Baskerville", Georgia, serif"#
        case .charter:
            return #"Charter, "Bitstream Charter", Georgia, serif"#
        case .sfRounded:
            return #"ui-rounded, "SF Pro Rounded", -apple-system, BlinkMacSystemFont, sans-serif"#
        case .avenirNext:
            return #""Avenir Next", "Frutiger", -apple-system, sans-serif"#
        case .optima:
            return #"Optima, "Candara", sans-serif"#
        case .gillSans:
            return #""Gill Sans", "Gill Sans MT", sans-serif"#
        case .systemSans:
            return #"-apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif"#
        }
    }

    public static func borderAndMutedHex(for theme: ReaderTheme) -> (border: String, muted: String) {
        switch theme {
        case .paper: return ("#DDD8CE", "#867F75")
        case .sepia: return ("#D2C3AB", "#8D7A65")
        case .dark: return ("#3F3F47", "#837F77")
        }
    }

    public static func translatorAlreadyCredited(for entry: ReadingEntryDTO) -> Bool {
        guard let tr = entry.translator?.trimmingCharacters(in: .whitespacesAndNewlines), !tr.isEmpty else { return true }
        let name = (tr.split(separator: "(").first.map(String.init) ?? tr)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let haystack = (entry.excerptLabel + " " + entry.year).lowercased()
        return name.isEmpty || haystack.contains(name)
    }

    public static func make(
        entry: ReadingEntryDTO,
        cols: Int,
        pageW: Double,
        pageH: Double,
        padX: Double,
        padY: Double,
        bottomPad: Double,
        innerPad: Double,
        outerPad: Double,
        preferences: ReaderPreferences,
        effectiveStyle: PageTurnStyle,
        initialSpread: Int
    ) -> MacBookStagePayload {
        let theme = preferences.theme
        let extras = borderAndMutedHex(for: theme)
        let blocks = entry.textBlocks.map {
            MacBookStageBlock(
                type: $0.type.rawValue,
                lines: $0.lines,
                indentLevel: $0.indentLevel ?? 0,
                speaker: $0.speaker
            )
        }
        return MacBookStagePayload(
            dayNumber: entry.dayNumber,
            workTitle: entry.workTitle,
            author: entry.author,
            year: entry.year,
            translator: entry.translator,
            isExcerpt: entry.isExcerpt,
            excerptContext: entry.excerptContext,
            textBlocks: blocks,
            cols: cols,
            pageW: pageW,
            pageH: pageH,
            padX: padX,
            padY: padY,
            bottomPad: bottomPad,
            innerPad: innerPad,
            outerPad: outerPad,
            fontStack: fontStack(for: preferences.fontFamily),
            fontSize: preferences.fontSizePoints * preferences.globalFontScale,
            lineHeightMultiplier: preferences.pageDensity.lineHeightMultiplier,
            showLineNumbers: preferences.showLineNumbersForVerse,
            showTranslator: !translatorAlreadyCredited(for: entry),
            showExcerptContext: PassageLayoutEngine.shouldDisplayExcerptContext(for: entry),
            isDark: theme == .dark,
            canvasHex: theme.backgroundHex,
            cardHex: theme.elevatedSurfaceHex,
            borderHex: extras.border,
            inkHex: theme.primaryTextHex,
            secondaryInkHex: theme.secondaryTextHex,
            mutedInkHex: extras.muted,
            accentHex: theme.accentHex,
            pageTurnStyle: effectiveStyle.rawValue,
            pageTurnSpeed: preferences.clampedPageTurnSpeed,
            initialSpread: initialSpread
        )
    }

    public func hasSameLayout(as other: MacBookStagePayload) -> Bool {
        dayNumber == other.dayNumber
            && workTitle == other.workTitle
            && author == other.author
            && year == other.year
            && translator == other.translator
            && isExcerpt == other.isExcerpt
            && excerptContext == other.excerptContext
            && textBlocks == other.textBlocks
            && cols == other.cols
            && pageW == other.pageW
            && pageH == other.pageH
            && padX == other.padX
            && padY == other.padY
            && bottomPad == other.bottomPad
            && innerPad == other.innerPad
            && outerPad == other.outerPad
            && fontStack == other.fontStack
            && fontSize == other.fontSize
            && lineHeightMultiplier == other.lineHeightMultiplier
            && showLineNumbers == other.showLineNumbers
            && showTranslator == other.showTranslator
            && showExcerptContext == other.showExcerptContext
            && isDark == other.isDark
            && canvasHex == other.canvasHex
            && cardHex == other.cardHex
            && borderHex == other.borderHex
            && inkHex == other.inkHex
            && secondaryInkHex == other.secondaryInkHex
            && mutedInkHex == other.mutedInkHex
            && accentHex == other.accentHex
            && pageTurnStyle == other.pageTurnStyle
            && pageTurnSpeed == other.pageTurnSpeed
    }

    public func jsonString() -> String? {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

@MainActor
private final class WeakBookBridgeHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

public enum MacBookStageHTMLBuilder {
    @MainActor
    public static func makeConfiguredWebView(
        frame: CGRect,
        messageHandler: WKScriptMessageHandler
    ) -> WKWebView {
        let contentController = WKUserContentController()
        let weakProxy = WeakBookBridgeHandler(target: messageHandler)
        contentController.add(weakProxy, name: "bookBridge")

        let config = WKWebViewConfiguration()
        config.userContentController = contentController

        let webView = WKWebView(frame: frame, configuration: config)
        webView.allowsBackForwardNavigationGestures = false
        webView.setValue(false, forKey: "drawsBackground")
        return webView
    }

    public static func buildShellHTML() -> String {
        let stScript = (BookFlipAssetLoader.stPageFlipScript() ?? "")
            .replacingOccurrences(of: "</script", with: "<\\/script")
        return """
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
  :root {
    --canvas: #FAF8F3;
    --card: #FFFFFF;
    --border: #DDD8CE;
    --ink: #1C1A17;
    --ink2: #5C564E;
    --muted: #867F75;
    --accent: #7C2D26;
    --passage-font: Georgia, serif;
    --passage-size: 18px;
    --passage-lh: 1.48;
  }
  * { box-sizing: border-box; }
  html, body {
    margin: 0;
    padding: 0;
    width: 100%;
    height: 100%;
    overflow: hidden;
    background: transparent;
    color: var(--ink);
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
    -webkit-font-smoothing: antialiased;
  }
  #stageRoot {
    position: relative;
    width: 100%;
    height: 100%;
    display: flex;
    align-items: center;
    justify-content: center;
    overflow: hidden;
    user-select: none;
    -webkit-user-select: none;
  }
  .stage-nav-btn {
    position: absolute;
    top: 50%;
    transform: translateY(-50%);
    width: 36px;
    height: 64px;
    border: 1px solid var(--border);
    border-radius: 999px;
    background: color-mix(in srgb, var(--card) 86%, transparent);
    color: var(--ink2);
    font-size: 24px;
    line-height: 1;
    display: flex;
    align-items: center;
    justify-content: center;
    cursor: pointer;
    opacity: 0.16;
    transition: opacity 0.18s ease, background 0.18s ease, transform 0.18s ease;
    z-index: 60;
    padding: 0;
    box-shadow: 0 4px 12px rgba(0,0,0,0.08);
  }
  #stageRoot:hover .stage-nav-btn:not(:disabled) { opacity: 0.72; }
  .stage-nav-btn:hover:not(:disabled) {
    opacity: 1 !important;
    background: var(--card);
    color: var(--ink);
  }
  .stage-nav-btn:disabled { opacity: 0 !important; pointer-events: none; }
  .stage-nav-btn.prev { left: 10px; }
  .stage-nav-btn.next { right: 10px; }

  /* Official StPageFlip layout & clipping rules */
  .stf__parent {
    position: relative;
    display: block;
    box-sizing: border-box;
    transform: translateZ(0);
    -webkit-user-select: none;
    user-select: none;
  }
  .stf__wrapper {
    position: relative;
    width: 100%;
    height: 100%;
    box-sizing: border-box;
  }
  .stf__block {
    position: absolute;
    width: 100%;
    height: 100%;
    box-sizing: border-box;
    perspective: 2000px;
  }
  .stf__item {
    display: none;
    position: absolute !important;
    transform-style: preserve-3d;
  }
  .stf__outerShadow, .stf__innerShadow, .stf__hardShadow, .stf__hardInnerShadow {
    position: absolute;
    left: 0;
    top: 0;
    pointer-events: none;
  }

  .book-st-host {
    position: relative;
    margin: 0 auto;
    box-shadow: 0 14px 36px rgba(0,0,0,0.18);
    border-radius: 3px;
    background: transparent;
  }
  .book-spread {
    display: flex;
    align-items: stretch;
    justify-content: center;
    box-shadow: 0 14px 36px rgba(0,0,0,0.16);
    border-radius: 3px;
    overflow: hidden;
    background: var(--card);
    position: relative;
  }
  .book-spine {
    width: 12px;
    flex-shrink: 0;
    background: linear-gradient(90deg, rgba(0,0,0,0.06) 0%, rgba(0,0,0,0.24) 50%, rgba(0,0,0,0.06) 100%);
    pointer-events: none;
  }
  body.dark-theme .book-spine {
    background: linear-gradient(90deg, rgba(0,0,0,0.08) 0%, rgba(0,0,0,0.48) 50%, rgba(0,0,0,0.08) 100%);
  }
  .book-page {
    position: relative;
    background: var(--card);
    border: 1px solid var(--border);
    overflow: hidden;
    flex-shrink: 0;
    box-sizing: border-box;
  }
  .book-page.book-verso::after {
    content: "";
    position: absolute;
    top: 0; bottom: 0; right: 0; width: 22px;
    background: linear-gradient(90deg, rgba(0,0,0,0), rgba(0,0,0,0.11));
    pointer-events: none;
    z-index: 3;
  }
  .book-page.book-recto::before {
    content: "";
    position: absolute;
    top: 0; bottom: 0; left: 0; width: 22px;
    background: linear-gradient(90deg, rgba(0,0,0,0.11), rgba(0,0,0,0));
    pointer-events: none;
    z-index: 3;
  }
  body.dark-theme .book-page.book-verso::after {
    background: linear-gradient(90deg, rgba(0,0,0,0), rgba(0,0,0,0.34));
  }
  body.dark-theme .book-page.book-recto::before {
    background: linear-gradient(90deg, rgba(0,0,0,0.34), rgba(0,0,0,0));
  }
  .book-running-head {
    position: absolute;
    top: 10px;
    left: 0; right: 0;
    text-align: center;
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
    font-size: 9.5px;
    font-weight: 500;
    letter-spacing: 0.14em;
    text-transform: uppercase;
    color: var(--muted);
    opacity: 0.78;
    pointer-events: none;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
    padding: 0 22px;
    z-index: 2;
  }
  .book-page-num {
    position: absolute;
    bottom: 10px;
    left: 0; right: 0;
    text-align: center;
    font-size: 10.5px;
    font-variant-numeric: tabular-nums;
    color: var(--muted);
    pointer-events: none;
    z-index: 2;
  }
  .book-page-content {
    font-family: var(--passage-font);
    font-size: var(--passage-size);
    line-height: var(--passage-lh);
    color: var(--ink);
    width: 100%;
    height: 100%;
    box-sizing: border-box;
    overflow: hidden;
    word-break: break-word;
  }
  .book-page-header {
    margin-bottom: 10px;
  }
  .book-page-header h2 {
    margin: 0 0 4px 0;
    font-family: ui-serif, "New York", Georgia, serif;
    font-size: 1.28em;
    line-height: 1.2;
    font-weight: 600;
    color: var(--ink);
  }
  .book-page-header .meta {
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
    font-size: 0.66em;
    color: var(--ink2);
    margin-bottom: 6px;
  }
  .book-page-header .ctx {
    font-size: 0.68em;
    line-height: 1.38;
    font-style: italic;
    color: var(--muted);
    border-left: 2px solid var(--accent);
    padding-left: 8px;
    margin: 4px 0 8px 0;
  }
  .book-page-header hr {
    border: none;
    border-top: 1px solid var(--border);
    margin: 6px 0 8px 0;
  }
  .passage-block { margin: 0; }
  .passage-block p { margin: 0; }
  .passage-block.prose-block {
    text-indent: 1.35em;
    margin-bottom: 0.26em;
    text-align: justify;
    hyphens: auto;
    -webkit-hyphens: auto;
  }
  .passage-block.prose-block.is-continuation { text-indent: 0; }
  .passage-block.verse-block { margin-bottom: 2px; }
  .passage-block:last-child { margin-bottom: 0; }
  .book-stanza-gap { height: 0.72em; }
  .passage-speaker {
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
    font-size: 0.62em;
    font-weight: 700;
    letter-spacing: 0.13em;
    text-transform: uppercase;
    color: var(--accent);
    margin: 0 0 3px 0;
  }
  .verse-row {
    display: grid;
    grid-template-columns: 26px 1fr;
    column-gap: 6px;
    align-items: baseline;
  }
  .verse-row.no-nums { grid-template-columns: 1fr; }
  .verse-ln {
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
    font-size: 0.62em;
    font-variant-numeric: tabular-nums;
    color: var(--muted);
    text-align: right;
  }
  .fallback-tap-zone {
    position: absolute;
    top: 0; bottom: 0;
    width: 16%;
    max-width: 76px;
    z-index: 20;
    cursor: pointer;
  }
  .fallback-tap-zone.left { left: 0; }
  .fallback-tap-zone.right { right: 0; }

  @keyframes slideNext { from { transform: translateX(34px); opacity: 0.35; } to { transform: translateX(0); opacity: 1; } }
  @keyframes slidePrev { from { transform: translateX(-34px); opacity: 0.35; } to { transform: translateX(0); opacity: 1; } }
  @keyframes fadeInPage { from { opacity: 0.25; } to { opacity: 1; } }
  .turn-slide-next { animation: slideNext var(--turn-dur, 0.26s) ease-out; }
  .turn-slide-prev { animation: slidePrev var(--turn-dur, 0.26s) ease-out; }
  .turn-fade { animation: fadeInPage var(--turn-dur, 0.24s) ease-out; }

  #bookMeasurer {
    position: fixed;
    left: -99999px;
    top: 0;
    visibility: hidden;
    pointer-events: none;
    box-sizing: border-box;
    background: var(--card);
  }
</style>
</head>
<body>
<div id="stageRoot">
  <button id="navPrev" class="stage-nav-btn prev" aria-label="Previous spread" onclick="window.bookTurnDelta(-1, true)">&#8249;</button>
  <div id="bookContainer"></div>
  <button id="navNext" class="stage-nav-btn next" aria-label="Next spread" onclick="window.bookTurnDelta(1, true)">&#8250;</button>
</div>
<script>\(stScript)</script>
<script>
(function() {
  let currentPayload = null;
  let renderedPages = [];
  let pageHeights = [];
  let spokenRanges = [];
  let minFillRatio = 1.0;
  let currentSpread = 0;
  let spreadCount = 1;
  let activePF = null;
  let inFlipCall = false;
  let programmaticFlip = false;
  let wheelAccumX = 0;
  let wheelCooldownUntil = 0;
  let wheelResetTimer = null;

  function post(msg) {
    try {
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.bookBridge) {
        window.webkit.messageHandlers.bookBridge.postMessage(msg);
      }
    } catch (_) {}
  }

  function esc(str) {
    return String(str == null ? '' : str)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function destroyPF() {
    const pf = activePF;
    activePF = null;
    if (pf) {
      try { if (pf.render && typeof pf.render.finishAnimation === 'function') pf.render.finishAnimation(); } catch (_) {}
      try { pf.destroy(); } catch (_) {}
    }
  }

  function updateNavButtons() {
    const prev = document.getElementById('navPrev');
    const next = document.getElementById('navNext');
    if (prev) prev.disabled = spreadCount <= 1 || currentSpread <= 0;
    if (next) next.disabled = spreadCount <= 1 || currentSpread >= spreadCount - 1;
  }

  function applyThemeAndTypography(p) {
    const r = document.documentElement.style;
    r.setProperty('--canvas', p.canvasHex);
    r.setProperty('--card', p.cardHex);
    r.setProperty('--border', p.borderHex);
    r.setProperty('--ink', p.inkHex);
    r.setProperty('--ink2', p.secondaryInkHex);
    r.setProperty('--muted', p.mutedInkHex);
    r.setProperty('--accent', p.accentHex);
    r.setProperty('--passage-font', p.fontStack);
    r.setProperty('--passage-size', p.fontSize + 'px');
    r.setProperty('--passage-lh', String(p.lineHeightMultiplier));
    const spd = Math.min(2.0, Math.max(0.5, Number(p.pageTurnSpeed) || 1.0));
    r.setProperty('--turn-dur', (0.28 / spd).toFixed(3) + 's');
    document.body.classList.toggle('dark-theme', Boolean(p.isDark));
  }

  function makeHeaderHTML(p) {
    const tr = (p.showTranslator && p.translator) ? (' &middot; tr. ' + esc(p.translator)) : '';
    const ctx = (p.showExcerptContext && p.excerptContext) ? ('<div class="ctx">' + esc(p.excerptContext) + '</div>') : '';
    return '<div class="book-page-header"><h2>' + esc(p.workTitle) + '</h2><div class="meta">' + esc(p.author) + ' &middot; ' + esc(p.year) + tr + '</div>' + ctx + '<hr></div>';
  }

  function paginateEntry(p) {
    const measurer = document.createElement('div');
    measurer.id = 'bookMeasurer';
    measurer.className = 'book-page-content';
    measurer.style.display = 'flow-root';
    measurer.style.width = (p.pageW - 2) + 'px';
    measurer.style.height = (p.pageH - 2) + 'px';
    measurer.style.padding = p.padY + 'px ' + p.padX + 'px ' + p.bottomPad + 'px';
    measurer.style.overflow = 'hidden';
    document.body.appendChild(measurer);

    const maxTotalH = p.pageH - 2;
    const innerH = Math.max(120, maxTotalH - p.padY - p.bottomPad);
    const fits = (html) => {
      measurer.innerHTML = html;
      return measurer.scrollHeight <= maxTotalH;
    };
    const naturalHeight = (html) => {
      measurer.style.height = 'auto';
      measurer.innerHTML = html;
      const h = measurer.scrollHeight - p.padY - p.bottomPad;
      measurer.style.height = maxTotalH + 'px';
      return Math.max(0, h);
    };

    const pages = [];
    const heights = [];
    const ranges = [];
    const introLen = (p.workTitle || '').length + (p.author || '').length + 7;
    let spokenCursor = 0;
    let pageStart = 0;
    let pageChars = introLen;
    let curHTML = makeHeaderHTML(p);

    const flush = (force) => {
      if (force || curHTML.trim()) {
        pages.push(curHTML);
        heights.push(naturalHeight(curHTML));
        const end = Math.max(pageStart + 1, spokenCursor + pageChars);
        ranges.push([pageStart, end]);
        spokenCursor = end;
        pageStart = spokenCursor;
        pageChars = 0;
      }
      curHTML = '';
    };

    const chunkHTML = (isVerse, speaker, text, indentPx, isCont, vNum) => {
      const cls = isVerse ? 'passage-block verse-block' : ('passage-block prose-block' + (isCont ? ' is-continuation' : ''));
      const sp = speaker ? ('<div class="passage-speaker">' + esc(speaker) + '</div>') : '';
      if (isVerse) {
        const row = '<div class="verse-row' + (p.showLineNumbers ? '' : ' no-nums') + '">' +
          (p.showLineNumbers ? ('<span class="verse-ln">' + (vNum || '') + '</span>') : '') +
          '<span style="padding-left:' + indentPx + 'px">' + esc(text) + '</span></div>';
        return '<div class="' + cls + '">' + sp + row + '</div>';
      }
      return '<div class="' + cls + '" style="padding-left:' + indentPx + 'px">' + sp + '<p>' + esc(text) + '</p></div>';
    };

    const blocks = p.textBlocks || [];
    let runningVerse = 0;
    for (let bIdx = 0; bIdx < blocks.length; bIdx++) {
      const b = blocks[bIdx];
      const isVerse = b.type !== 'prose_paragraph';
      const indentPx = (b.indentLevel || 0) * 18;
      const lines = b.lines || [];

      if (bIdx > 0 && curHTML.trim()) {
        const prevVerse = blocks[bIdx - 1].type !== 'prose_paragraph';
        if (isVerse || prevVerse || b.speaker) {
          const gap = '<div class="book-stanza-gap"></div>';
          if (fits(curHTML + gap)) curHTML += gap;
          else flush(false);
        }
      }

      if (isVerse) {
        for (let lIdx = 0; lIdx < lines.length; lIdx++) {
          const rawLine = lines[lIdx];
          runningVerse += 1;
          const vNum = (p.showLineNumbers && (runningVerse === 1 || runningVerse % 5 === 0)) ? runningVerse : '';
          const spHere = (lIdx === 0 && b.speaker) ? b.speaker : null;
          const cand = chunkHTML(true, spHere, rawLine, indentPx, false, vNum);
          const weight = rawLine.length + (spHere ? spHere.length + 2 : 0) + 2;
          if (fits(curHTML + cand)) { curHTML += cand; pageChars += weight; continue; }
          if (curHTML.trim() && fits(cand)) { flush(false); curHTML += cand; pageChars += weight; continue; }
          const words = rawLine.split(/\\s+/).filter(Boolean);
          let pos = 0, firstChunk = true;
          while (pos < words.length) {
            let lo = 1, hi = words.length - pos, best = 0;
            while (lo <= hi) {
              const mid = (lo + hi) >> 1;
              const txt = words.slice(pos, pos + mid).join(' ');
              const h = chunkHTML(true, firstChunk ? spHere : null, txt, indentPx, !firstChunk, firstChunk ? vNum : '');
              if (fits(curHTML + h)) { best = mid; lo = mid + 1; } else { hi = mid - 1; }
            }
            if (best === 0 && curHTML.trim()) { flush(false); continue; }
            const take = Math.max(1, best);
            const txt = words.slice(pos, pos + take).join(' ');
            curHTML += chunkHTML(true, firstChunk ? spHere : null, txt, indentPx, !firstChunk, firstChunk ? vNum : '');
            pageChars += txt.length + (firstChunk && spHere ? spHere.length + 2 : 0) + 2;
            pos += take;
            firstChunk = false;
            if (pos < words.length) flush(false);
          }
        }
      } else {
        for (let lIdx = 0; lIdx < lines.length; lIdx++) {
          const rawPara = lines[lIdx];
          const spHere = (lIdx === 0 && b.speaker) ? b.speaker : null;
          const full = chunkHTML(false, spHere, rawPara, indentPx, false, '');
          const weight = rawPara.length + (spHere ? spHere.length + 2 : 0) + 2;
          if (fits(curHTML + full)) { curHTML += full; pageChars += weight; continue; }
          const words = rawPara.split(/\\s+/).filter(Boolean);
          let pos = 0, firstChunk = true;
          while (pos < words.length) {
            let lo = 1, hi = words.length - pos, best = 0;
            while (lo <= hi) {
              const mid = (lo + hi) >> 1;
              const txt = words.slice(pos, pos + mid).join(' ');
              const h = chunkHTML(false, firstChunk ? spHere : null, txt, indentPx, !firstChunk, '');
              if (fits(curHTML + h)) { best = mid; lo = mid + 1; } else { hi = mid - 1; }
            }
            if (best === 0 && curHTML.trim()) { flush(false); continue; }
            let take = Math.max(1, best);
            if (take < 4 && curHTML.trim() && (words.length - pos) > 6) { flush(false); continue; }
            const txt = words.slice(pos, pos + take).join(' ');
            curHTML += chunkHTML(false, firstChunk ? spHere : null, txt, indentPx, !firstChunk, '');
            pageChars += txt.length + (firstChunk && spHere ? spHere.length + 2 : 0) + 2;
            pos += take;
            firstChunk = false;
            if (pos < words.length) flush(false);
          }
        }
      }
    }
    flush(false);
    measurer.remove();

    const finalPages = pages.length ? pages : [makeHeaderHTML(p)];
    const finalHeights = heights.length ? heights : [0];
    const finalRanges = ranges.length ? ranges : [[0, Math.max(1, introLen)]];
    const nonFinal = finalHeights.slice(0, Math.max(1, finalPages.length - 1));
    const minFill = nonFinal.length ? Math.min(...nonFinal.map(h => h / innerH)) : 0;
    return { pages: finalPages, heights: finalHeights, ranges: finalRanges, innerH, minFill };
  }

  function renderSinglePageHTML(p, pIdx, col, innerH, extraCls) {
    const hasContent = pIdx < renderedPages.length;
    const html = hasContent ? renderedPages[pIdx] : '';
    const contentH = hasContent ? (pageHeights[pIdx] || 0) : 0;
    const opticalSink = (renderedPages.length === 1 && pIdx === 0 && contentH > 0 && contentH < innerH * 0.64)
      ? Math.round(Math.max(0, (innerH - contentH) * 0.24))
      : 0;
    const lead = p.cols === 2 ? (col === 0 ? p.outerPad : p.innerPad) : p.outerPad;
    const trail = p.cols === 2 ? (col === 0 ? p.innerPad : p.outerPad) : p.outerPad;
    const padStyle = 'padding:' + (p.padY + opticalSink) + 'px ' + trail + 'px ' + p.bottomPad + 'px ' + lead + 'px;';
    const gutterCls = p.cols === 2 ? (col === 0 ? 'book-verso' : 'book-recto') : '';
    const rh = (hasContent && pIdx > 0)
      ? (p.cols === 2 ? (col === 0 ? p.author : p.workTitle) : p.workTitle)
      : '';
    const rhHTML = rh ? ('<div class="book-running-head">' + esc(rh) + '</div>') : '';
    const numHTML = hasContent ? ('<div class="book-page-num">' + (pIdx + 1) + '</div>') : '';
    return '<div class="book-page ' + gutterCls + ' ' + (extraCls || '') + '" style="width:' + p.pageW + 'px;height:' + p.pageH + 'px;" data-page-num="' + (pIdx + 1) + '">' +
      rhHTML + '<div class="book-page-content" style="' + padStyle + '">' + html + '</div>' + numHTML + '</div>';
  }

  function mountStage(p, innerH, animCls) {
    destroyPF();
    const container = document.getElementById('bookContainer');
    const useCurl = p.pageTurnStyle === 'Page Curl' && renderedPages.length > 1 && window.St && window.St.PageFlip;

    if (useCurl) {
      const totalStPages = (p.cols === 2 && renderedPages.length % 2 === 1) ? renderedPages.length + 1 : renderedPages.length;
      const startPage = Math.min(totalStPages - 1, currentSpread * p.cols);
      let allHTML = '';
      for (let i = 0; i < totalStPages; i++) {
        allHTML += renderSinglePageHTML(p, i, p.cols === 2 ? (i % 2) : 0, innerH, 'st-page');
      }
      container.innerHTML = '<div id="stFlipHost" class="book-st-host" style="width:' + (p.pageW * p.cols) + 'px;height:' + p.pageH + 'px;">' + allHTML + '</div>';
      const host = document.getElementById('stFlipHost');
      const nodes = host.querySelectorAll('.st-page');
      if (nodes.length >= 2) {
        const spd = Math.min(2.0, Math.max(0.5, Number(p.pageTurnSpeed) || 1.0));
        const flippingTimeMs = Math.round(650 / spd);
        const pf = new window.St.PageFlip(host, {
          width: p.pageW,
          height: p.pageH,
          size: 'fixed',
          usePortrait: p.cols === 1,
          startPage: startPage,
          drawShadow: true,
          maxShadowOpacity: 0.48,
          flippingTime: flippingTimeMs,
          showCover: false,
          showPageCorners: true,
          useMouseEvents: true,
          swipeDistance: 24,
          clickEventForward: true
        });
        pf.loadFromHTML(nodes);
        try {
          if (pf.ui && typeof pf.ui.update === 'function') pf.ui.update();
          if (pf.render && typeof pf.render.render === 'function') pf.render.render(0);
        } catch (_) {}
        pf.on('flip', (e) => {
          if (activePF !== pf || inFlipCall) return;
          const nextSpread = Math.max(0, Math.min(spreadCount - 1, Math.floor((Number(e && e.data) || 0) / Math.max(1, p.cols))));
          const wasProgrammatic = programmaticFlip;
          programmaticFlip = false;
          currentSpread = nextSpread;
          updateNavButtons();
          post({ type: 'flip', spread: nextSpread, isManual: !wasProgrammatic });
        });
        activePF = pf;
      }
    } else {
      let colsHTML = '';
      for (let c = 0; c < p.cols; c++) {
        colsHTML += renderSinglePageHTML(p, currentSpread * p.cols + c, c, innerH, '');
        if (p.cols === 2 && c === 0) colsHTML += '<div class="book-spine"></div>';
      }
      container.innerHTML =
        '<div class="fallback-tap-zone left" onclick="window.bookTurnDelta(-1, true)"></div>' +
        '<div id="nonCurlSpread" class="book-spread ' + (animCls || '') + '" style="width:' + (p.pageW * p.cols + (p.cols === 2 ? 12 : 0)) + 'px;height:' + p.pageH + 'px;">' + colsHTML + '</div>' +
        '<div class="fallback-tap-zone right" onclick="window.bookTurnDelta(1, true)"></div>';
      const spreadEl = document.getElementById('nonCurlSpread');
      if (spreadEl) {
        let dragStartX = null;
        let dragStartY = null;
        spreadEl.addEventListener('pointerdown', function(ev) {
          if (ev.button !== 0) return;
          dragStartX = ev.clientX;
          dragStartY = ev.clientY;
        });
        spreadEl.addEventListener('pointerup', function(ev) {
          if (dragStartX === null) return;
          const dx = ev.clientX - dragStartX;
          const dy = ev.clientY - dragStartY;
          dragStartX = null;
          dragStartY = null;
          if (Math.abs(dx) > 44 && Math.abs(dx) > Math.abs(dy) * 1.4) {
            window.bookTurnDelta(dx < 0 ? 1 : -1, true);
          }
        });
      }
    }
    updateNavButtons();
  }

  window.bookUpdate = function(payload) {
    if (!payload) return;
    currentPayload = payload;
    applyThemeAndTypography(payload);
    const res = paginateEntry(payload);
    renderedPages = res.pages;
    pageHeights = res.heights;
    spokenRanges = res.ranges;
    minFillRatio = res.minFill;
    spreadCount = Math.max(1, Math.ceil(renderedPages.length / Math.max(1, payload.cols)));
    currentSpread = Math.max(0, Math.min(spreadCount - 1, Number(payload.initialSpread) || 0));
    mountStage(payload, res.innerH, '');
    post({
      type: 'layout',
      totalPages: renderedPages.length,
      spreadCount: spreadCount,
      cols: payload.cols,
      spokenRanges: spokenRanges,
      minFillRatio: Number(minFillRatio.toFixed(3))
    });
  };

  window.bookFlipToSpread = function(targetSpread, animated, isManual) {
    if (!currentPayload) return;
    const next = Math.max(0, Math.min(spreadCount - 1, Number(targetSpread) || 0));
    if (next === currentSpread) return;
    const delta = next - currentSpread;
    currentSpread = next;
    updateNavButtons();
    if (activePF) {
      const targetPage = next * Math.max(1, currentPayload.cols);
      programmaticFlip = true;
      inFlipCall = true;
      try {
        if (!animated) activePF.turnToPage(targetPage);
        else if (delta === 1) activePF.flipNext('bottom');
        else if (delta === -1) activePF.flipPrev('bottom');
        else activePF.flip(targetPage, 'bottom');
      } catch (_) {
        try { activePF.turnToPage(targetPage); } catch (__) {}
      } finally {
        inFlipCall = false;
      }
      if (!animated) programmaticFlip = false;
    } else {
      let animCls = '';
      if (animated) {
        if (currentPayload.pageTurnStyle === 'Slide') animCls = delta > 0 ? 'turn-slide-next' : 'turn-slide-prev';
        else if (currentPayload.pageTurnStyle === 'Fade') animCls = 'turn-fade';
      }
      const innerH = Math.max(120, currentPayload.pageH - 2 - currentPayload.padY - currentPayload.bottomPad);
      mountStage(currentPayload, innerH, animCls);
    }
    post({ type: 'flip', spread: next, isManual: Boolean(isManual) });
  };

  window.bookTurnDelta = function(delta, isManual) {
    window.bookFlipToSpread(currentSpread + Number(delta || 0), currentPayload ? currentPayload.pageTurnStyle !== 'Instant' : true, isManual);
  };

  window.__bookDebug = function() {
    let flipState = 'none';
    if (activePF && typeof activePF.getState === 'function') {
      try { flipState = activePF.getState(); } catch (_) {}
    }
    const spd = Math.min(2.0, Math.max(0.5, Number(currentPayload && currentPayload.pageTurnSpeed) || 1.0));
    return {
      hasStPageFlip: Boolean(activePF),
      currentSpread: currentSpread,
      totalPages: renderedPages.length,
      spreadCount: spreadCount,
      flipState: flipState,
      pageTurnSpeed: spd,
      flippingTime: Math.round(650 / spd),
      minFillRatio: Number(minFillRatio.toFixed(3))
    };
  };

  // MacBook Trackpad two-finger horizontal swipe & Magic Mouse horizontal scroll
  window.addEventListener('wheel', function(e) {
    const absX = Math.abs(e.deltaX || 0);
    const absY = Math.abs(e.deltaY || 0);
    if (absX > absY && absX > 2) {
      e.preventDefault();
      const now = Date.now();
      if (now < wheelCooldownUntil) return;
      wheelAccumX += e.deltaX;
      clearTimeout(wheelResetTimer);
      wheelResetTimer = setTimeout(function() { wheelAccumX = 0; }, 160);
      if (Math.abs(wheelAccumX) >= 34) {
        const dir = wheelAccumX > 0 ? 1 : -1;
        wheelAccumX = 0;
        wheelCooldownUntil = now + 460;
        window.bookTurnDelta(dir, true);
      }
    }
  }, { passive: false });

  // Keyboard navigation directly inside WebView focus
  window.addEventListener('keydown', function(e) {
    if (e.metaKey || e.ctrlKey || e.altKey) return;
    if (e.key === 'ArrowRight' || e.key === ' ' || e.key === 'PageDown') {
      e.preventDefault();
      window.bookTurnDelta(1, true);
    } else if (e.key === 'ArrowLeft' || e.key === 'PageUp') {
      e.preventDefault();
      window.bookTurnDelta(-1, true);
    }
  });

  // Right-click passage block to ask the native Socratic AI Seminar
  window.addEventListener('contextmenu', function(e) {
    const blk = e.target && e.target.closest ? e.target.closest('.passage-block') : null;
    if (!blk) return;
    e.preventDefault();
    const quote = (blk.innerText || blk.textContent || '').trim().slice(0, 600);
    if (quote) post({ type: 'askSeminar', quote: quote });
  });

  post({ type: 'ready' });
})();
</script>
</body>
</html>
"""
    }
}

private struct MacBookStageView: NSViewRepresentable {
    let payload: MacBookStagePayload
    let flipCommand: MacBookFlipCommand?
    let onLayout: (MacBookLayoutMetrics) -> Void
    let onFlip: (Int, Bool) -> Void
    let onAskSeminar: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> WKWebView {
        let webView = MacBookStageHTMLBuilder.makeConfiguredWebView(
            frame: CGRect(x: 0, y: 0, width: max(320, payload.pageW * Double(payload.cols) + 120), height: max(260, payload.pageH)),
            messageHandler: context.coordinator
        )
        context.coordinator.webView = webView
        context.coordinator.pendingPayload = payload
        webView.loadHTMLString(MacBookStageHTMLBuilder.buildShellHTML(), baseURL: nil)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.webView = webView
        if !context.coordinator.isReady {
            context.coordinator.pendingPayload = payload
            return
        }
        if let prev = context.coordinator.lastPayload {
            if !prev.hasSameLayout(as: payload) {
                context.coordinator.pushUpdate(payload, to: webView)
                context.coordinator.lastCommandID = flipCommand?.id
                return
            }
        } else {
            context.coordinator.pushUpdate(payload, to: webView)
            context.coordinator.lastCommandID = flipCommand?.id
            return
        }
        if let cmd = flipCommand, cmd.id != context.coordinator.lastCommandID {
            context.coordinator.lastCommandID = cmd.id
            let js = "window.bookFlipToSpread(\(cmd.spread), \(cmd.animated ? "true" : "false"), \(cmd.isManual ? "true" : "false"));"
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        nsView.configuration.userContentController.removeScriptMessageHandler(forName: "bookBridge")
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler {
        var parent: MacBookStageView
        weak var webView: WKWebView?
        var isReady: Bool = false
        var pendingPayload: MacBookStagePayload?
        var lastPayload: MacBookStagePayload?
        var lastCommandID: UUID?

        init(parent: MacBookStageView) {
            self.parent = parent
        }

        func pushUpdate(_ payload: MacBookStagePayload, to webView: WKWebView) {
            guard let json = payload.jsonString() else { return }
            lastPayload = payload
            webView.evaluateJavaScript("window.bookUpdate(\(json));", completionHandler: nil)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "bookBridge", let body = message.body as? [String: Any],
                  let type = body["type"] as? String else { return }
            switch type {
            case "ready":
                isReady = true
                if let webView, let pending = pendingPayload {
                    pendingPayload = nil
                    pushUpdate(pending, to: webView)
                }
            case "layout":
                let totalPages = (body["totalPages"] as? NSNumber)?.intValue ?? 1
                let spreadCount = (body["spreadCount"] as? NSNumber)?.intValue ?? 1
                let cols = (body["cols"] as? NSNumber)?.intValue ?? 1
                let minFill = (body["minFillRatio"] as? NSNumber)?.doubleValue ?? 0
                var ranges: [Range<Int>] = []
                if let rawRanges = body["spokenRanges"] as? [[NSNumber]] {
                    for pair in rawRanges where pair.count >= 2 {
                        let lo = max(0, pair[0].intValue)
                        let hi = max(lo + 1, pair[1].intValue)
                        ranges.append(lo..<hi)
                    }
                }
                parent.onLayout(MacBookLayoutMetrics(
                    totalPages: max(1, totalPages),
                    spreadCount: max(1, spreadCount),
                    cols: max(1, cols),
                    spokenRanges: ranges,
                    minFillRatio: minFill
                ))
            case "flip":
                let spread = (body["spread"] as? NSNumber)?.intValue ?? 0
                let isManual = (body["isManual"] as? NSNumber)?.boolValue ?? true
                parent.onFlip(spread, isManual)
            case "askSeminar":
                if let quote = body["quote"] as? String, !quote.isEmpty {
                    parent.onAskSeminar(quote)
                }
            default:
                break
            }
        }
    }
}
#endif

// MARK: - Book Pages Reader (Apple Books / Physical Hardcover Edition)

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
    @State private var autoFollowAudio: Bool = true
    @State private var userPausedAutoFollow: Bool = false
    #if os(macOS)
    @State private var macLayout: MacBookLayoutMetrics? = nil
    @State private var macFlipCommand: MacBookFlipCommand? = nil
    #endif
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

    private func nonCurlTransition() -> AnyTransition {
        switch effectiveStyle {
        case .instant:
            return .identity
        case .fade, .curl:
            return .opacity
        case .slide:
            return movedForward
                ? .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))
                : .asymmetric(insertion: .move(edge: .leading), removal: .move(edge: .trailing))
        }
    }

    private func jump(
        to target: Int,
        count: Int,
        isManual: Bool,
        doc: PaginatedBookDocument? = nil,
        geom: BookPageLayoutGeometry? = nil,
        curlAngle: Float? = nil
    ) {
        let clamped = min(max(0, target), max(0, count - 1))
        guard clamped != spreadIndex else { return }
        let forward = clamped > spreadIndex
        movedForward = forward
        if isManual && narration.activeDayNumber == entry.dayNumber && narration.isPlaying {
            userPausedAutoFollow = true
        }
        let style = effectiveStyle

        #if os(macOS)
        spreadIndex = clamped
        macFlipCommand = MacBookFlipCommand(
            spread: clamped,
            animated: style != .instant,
            isManual: isManual
        )
        return
        #else
        if style == .instant {
            spreadIndex = clamped
        } else if style == .curl {
            // On iOS, UIKitPageCurlBookView observes spreadIndex changes and runs real UIPageViewController curl
            spreadIndex = clamped
        } else {
            DispatchQueue.main.async {
                withAnimation(.easeInOut(duration: store.preferences.slideFadeDurationSeconds)) {
                    spreadIndex = clamped
                }
            }
        }
        #endif
    }

    private func syncPageToAudioIfNeeded(doc: PaginatedBookDocument, geom: BookPageLayoutGeometry, spreadCount: Int, forceResync: Bool = false) {
        guard narration.activeDayNumber == entry.dayNumber else { return }
        guard narration.isPlaying || forceResync else { return }
        guard autoFollowAudio else { return }
        if !forceResync && userPausedAutoFollow { return }
        if forceResync { userPausedAutoFollow = false }
        #if os(macOS)
        let spokenPage: Int = {
            if let macLayout, !macLayout.spokenRanges.isEmpty {
                return macLayout.pageIndex(forSpokenFraction: narration.spokenProgressFraction)
            }
            return BookPaginationEngine.pageIndex(
                forSpokenFraction: narration.spokenProgressFraction,
                pages: doc.pages
            )
        }()
        #else
        let spokenPage = BookPaginationEngine.pageIndex(
            forSpokenFraction: narration.spokenProgressFraction,
            pages: doc.pages
        )
        #endif
        let targetSpread = min(max(0, spokenPage / max(1, geom.cols)), max(0, spreadCount - 1))
        if targetSpread != spreadIndex {
            jump(to: targetSpread, count: spreadCount, isManual: false, doc: doc, geom: geom)
        }
    }

    public var body: some View {
        GeometryReader { geo in
            let prefs = store.preferences
            let showDock = narration.isSessionActive(forDay: entry.dayNumber)
            let dockH: CGFloat = showDock ? 60 : 0
            let footerH: CGFloat = 52
            let headerH: CGFloat = isFocusMode ? 28 : 42
            let availW = max(180, geo.size.width - 32)
            let availH = max(260, geo.size.height - footerH - headerH - dockH - 10)
            let isPhone = isPhoneDevice || (sizeClass == .compact && !isDesktopPlatform && geo.size.width < 700)
            let cols = BookPaginationEngine.spreadColumns(
                width: Double(geo.size.width),
                height: Double(geo.size.height),
                isPhone: isPhone,
                isDesktop: isDesktopPlatform,
                isLandscapeViewport: isOuterLandscape,
                preference: prefs.bookSpread
            )
            let fontSize = prefs.fontSizePoints * prefs.globalFontScale
            let geom = BookPageLayoutGeometry.resolve(
                availW: availW,
                availH: availH,
                cols: cols,
                fontSize: fontSize,
                density: prefs.pageDensity
            )
            let doc = CoreTextBookPaginator.paginate(
                entry: entry,
                geom: geom,
                family: prefs.fontFamily,
                showLineNumbers: prefs.showLineNumbersForVerse,
                globalScale: prefs.globalFontScale
            )
            #if os(macOS)
            let effectiveTotalPages = macLayout?.totalPages ?? doc.pages.count
            let spreadCount = max(1, macLayout?.spreadCount ?? Int((Double(doc.pages.count) / Double(cols)).rounded(.up)))
            #else
            let effectiveTotalPages = doc.pages.count
            let spreadCount = max(1, Int((Double(doc.pages.count) / Double(cols)).rounded(.up)))
            #endif
            let idx = min(max(0, spreadIndex), spreadCount - 1)
            let spreadW = geom.pageW * CGFloat(cols) + (cols == 2 ? 12 : 0)

            VStack(spacing: 0) {
                topBar(doc: doc, geom: geom, spreadCount: spreadCount)
                    .frame(height: headerH)
                    .padding(.horizontal, 16)

                bookStage(
                    doc: doc,
                    idx: idx,
                    spreadCount: spreadCount,
                    geom: geom,
                    spreadW: spreadW,
                    containerW: geo.size.width
                )
                .frame(maxWidth: .infinity)
                .frame(height: geom.pageH)

                if showDock {
                    CompactNarrationDockView(entry: entry, store: store, palette: palette)
                        .padding(.horizontal, 16)
                        .frame(height: dockH)
                }

                footer(idx: idx, spreadCount: spreadCount, totalPages: effectiveTotalPages, doc: doc, geom: geom)
                    .frame(height: footerH)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .focusable()
            .focused($hasFocus)
            .focusEffectDisabled()
            .onKeyPress(.leftArrow) { jump(to: idx - 1, count: spreadCount, isManual: true, doc: doc, geom: geom); return .handled }
            .onKeyPress(.rightArrow) { jump(to: idx + 1, count: spreadCount, isManual: true, doc: doc, geom: geom); return .handled }
            .onKeyPress(.space) { jump(to: idx + 1, count: spreadCount, isManual: true, doc: doc, geom: geom); return .handled }
            .onAppear { hasFocus = true }
            .onChange(of: entry.dayNumber) { _, _ in
                spreadIndex = 0
                userPausedAutoFollow = false
                #if os(macOS)
                macLayout = nil
                macFlipCommand = nil
                #endif
            }
            .onChange(of: narration.currentTime) { _, _ in
                syncPageToAudioIfNeeded(doc: doc, geom: geom, spreadCount: spreadCount)
            }
            .onChange(of: narration.isPlaying) { _, nowPlaying in
                if nowPlaying {
                    syncPageToAudioIfNeeded(doc: doc, geom: geom, spreadCount: spreadCount)
                }
            }
            .onChange(of: narration.seekGeneration) { _, _ in
                syncPageToAudioIfNeeded(doc: doc, geom: geom, spreadCount: spreadCount, forceResync: true)
            }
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

    @ViewBuilder
    private func bookStage(
        doc: PaginatedBookDocument,
        idx: Int,
        spreadCount: Int,
        geom: BookPageLayoutGeometry,
        spreadW: CGFloat,
        containerW: CGFloat
    ) -> some View {
        #if os(iOS)
        if effectiveStyle == .curl && spreadCount > 1 {
            let layoutSig: Int = {
                var h = Hasher()
                h.combine(entry.dayNumber)
                h.combine(geom)
                h.combine(store.preferences.fontFamily)
                h.combine(store.preferences.theme)
                h.combine(store.preferences.showLineNumbersForVerse)
                h.combine(doc.pages.count)
                return h.finalize()
            }()
            UIKitPageCurlBookView(
                totalPages: doc.pages.count,
                cols: geom.cols,
                spreadIndex: $spreadIndex,
                layoutSignature: layoutSig,
                pageBuilder: { pageIdx in
                    let col = geom.cols == 2 ? (pageIdx % 2) : 0
                    return AnyView(
                        pageView(
                            doc: doc,
                            pageIndex: pageIdx,
                            col: col,
                            geom: geom,
                            showSpineShadow: geom.cols == 2
                        )
                    )
                },
                onManualTurn: { _ in
                    if narration.activeDayNumber == entry.dayNumber && narration.isPlaying {
                        userPausedAutoFollow = true
                    }
                }
            )
            .id(geom.cols)
            .frame(width: spreadW, height: geom.pageH)
            .shadow(color: Color.black.opacity(0.14), radius: 14, x: 0, y: 6)
        } else {
            fallbackInteractiveStage(doc: doc, idx: idx, spreadCount: spreadCount, geom: geom, spreadW: spreadW, containerW: containerW)
        }
        #else
        let payload = MacBookStagePayload.make(
            entry: entry,
            cols: geom.cols,
            pageW: Double(geom.pageW),
            pageH: Double(geom.pageH),
            padX: Double(geom.outerPad),
            padY: Double(geom.topPad),
            bottomPad: Double(geom.bottomPad),
            innerPad: Double(geom.innerPad),
            outerPad: Double(geom.outerPad),
            preferences: store.preferences,
            effectiveStyle: effectiveStyle,
            initialSpread: idx
        )
        MacBookStageView(
            payload: payload,
            flipCommand: macFlipCommand,
            onLayout: { metrics in
                macLayout = metrics
                if spreadIndex >= metrics.spreadCount {
                    spreadIndex = max(0, metrics.spreadCount - 1)
                }
            },
            onFlip: { newSpread, isManual in
                if isManual && narration.activeDayNumber == entry.dayNumber && narration.isPlaying && newSpread != spreadIndex {
                    userPausedAutoFollow = true
                }
                if spreadIndex != newSpread {
                    spreadIndex = newSpread
                }
            },
            onAskSeminar: { quote in
                seminarLine = quote
            }
        )
        .frame(maxWidth: .infinity)
        .frame(height: geom.pageH)
        #endif
    }

    @ViewBuilder
    private func fallbackInteractiveStage(
        doc: PaginatedBookDocument,
        idx: Int,
        spreadCount: Int,
        geom: BookPageLayoutGeometry,
        spreadW: CGFloat,
        containerW: CGFloat
    ) -> some View {
        ZStack {
            spreadView(doc: doc, idx: idx, geom: geom)
                .id(idx)
                .transition(nonCurlTransition())
        }
        .frame(width: spreadW, height: geom.pageH)
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                if value.translation.width < -40 {
                    jump(to: idx + 1, count: spreadCount, isManual: true, doc: doc, geom: geom)
                } else if value.translation.width > 40 {
                    jump(to: idx - 1, count: spreadCount, isManual: true, doc: doc, geom: geom)
                }
            }
        )
        .overlay {
            HStack(spacing: 0) {
                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: min(spreadW * 0.16, 72))
                    .onTapGesture { jump(to: idx - 1, count: spreadCount, isManual: true, doc: doc, geom: geom) }
                Spacer(minLength: 0)
                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: min(spreadW * 0.16, 72))
                    .onTapGesture { jump(to: idx + 1, count: spreadCount, isManual: true, doc: doc, geom: geom) }
            }
        }
    }

    private func topBar(doc: PaginatedBookDocument, geom: BookPageLayoutGeometry, spreadCount: Int) -> some View {
        let isPlayingThis = (narration.activeDayNumber == entry.dayNumber && narration.isPlaying)
        let isActiveThis = narration.isSessionActive(forDay: entry.dayNumber)
        return HStack(spacing: 8) {
            Text("\(entry.studyLabel) · \(entry.author)")
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            Spacer(minLength: 8)

            if isActiveThis && spreadCount > 1 {
                if userPausedAutoFollow && autoFollowAudio {
                    Button {
                        syncPageToAudioIfNeeded(doc: doc, geom: geom, spreadCount: spreadCount, forceResync: true)
                    } label: {
                        Label("Sync Page", systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(palette.accent)
                            .foregroundStyle(Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Jump back to the page currently being read aloud")
                } else {
                    Button {
                        autoFollowAudio.toggle()
                        if autoFollowAudio {
                            syncPageToAudioIfNeeded(doc: doc, geom: geom, spreadCount: spreadCount, forceResync: true)
                        }
                    } label: {
                        Label(autoFollowAudio ? "Auto-Flip On" : "Auto-Flip Off", systemImage: autoFollowAudio ? "book.pages.fill" : "book.pages")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(autoFollowAudio ? palette.accentSoftFill : palette.subtleSurface)
                            .foregroundStyle(autoFollowAudio ? palette.accent : palette.mutedInk)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Automatically turn pages in sync with voice narration")
                }
            }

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
                    Section("Flip Speed") {
                        ForEach([
                            (0.6, "Slow (0.6×)"),
                            (1.0, "Natural (1.0×)"),
                            (1.4, "Brisk (1.4×)"),
                            (1.8, "Snappy (1.8×)")
                        ], id: \.0) { speed, label in
                            Button {
                                store.preferences.pageTurnSpeed = speed
                            } label: {
                                HStack {
                                    Text(label)
                                    if abs(store.preferences.clampedPageTurnSpeed - speed) < 0.12 {
                                        Image(systemName: "checkmark")
                                    }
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

    private func footer(idx: Int, spreadCount: Int, totalPages: Int, doc: PaginatedBookDocument, geom: BookPageLayoutGeometry) -> some View {
        let first = idx * geom.cols + 1
        let last = min(first + geom.cols - 1, totalPages)
        let label = (geom.cols == 2 && last > first) ? "Pages \(first)–\(last) of \(totalPages)" : "Page \(first) of \(totalPages)"
        let isLast = idx >= spreadCount - 1
        return HStack(spacing: 12) {
            Button { jump(to: idx - 1, count: spreadCount, isManual: true, doc: doc, geom: geom) } label: {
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
                        set: { jump(to: Int($0.rounded()), count: spreadCount, isManual: true, doc: doc, geom: geom) }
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
                Button { jump(to: idx + 1, count: spreadCount, isManual: true, doc: doc, geom: geom) } label: {
                    Image(systemName: "chevron.right").font(.body.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.primaryInk)
                .accessibilityIdentifier("book_next_button")
            }
        }
        .padding(.horizontal, 18)
    }

    private func spreadView(doc: PaginatedBookDocument, idx: Int, geom: BookPageLayoutGeometry) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<geom.cols, id: \.self) { c in
                let pageIndex = idx * geom.cols + c
                pageView(
                    doc: doc,
                    pageIndex: pageIndex,
                    col: c,
                    geom: geom,
                    showSpineShadow: geom.cols == 2
                )
                if geom.cols == 2 && c == 0 {
                    LinearGradient(
                        colors: [Color.black.opacity(0.06), Color.black.opacity(0.24), Color.black.opacity(0.08)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 12, height: geom.pageH)
                }
            }
        }
        .shadow(color: Color.black.opacity(0.14), radius: 14, x: 0, y: 6)
    }

    private func pageView(
        doc: PaginatedBookDocument,
        pageIndex: Int,
        col: Int,
        geom: BookPageLayoutGeometry,
        showSpineShadow: Bool
    ) -> some View {
        let page: BookPage? = (pageIndex >= 0 && pageIndex < doc.pages.count) ? doc.pages[pageIndex] : nil
        let pageNumber = pageIndex + 1
        let isSingleShortPage = doc.pages.count == 1 && pageIndex == 0
        let contentH = (pageIndex >= 0 && pageIndex < doc.contentHeights.count) ? doc.contentHeights[pageIndex] : 0
        let opticalTopSink: CGFloat = (isSingleShortPage && contentH > 0 && contentH < geom.textH * 0.64)
            ? min(geom.pageH * 0.14, (geom.textH - contentH) * 0.34)
            : 0
        let leadPad = geom.leadingPad(forColumn: col)
        let trailPad = geom.trailingPad(forColumn: col)

        return ZStack(alignment: .top) {
            Rectangle().fill(palette.elevatedCard)

            if let page {
                // Subtle classical running header on pages 2+
                if pageNumber > 1 {
                    HStack {
                        Text((col == 0 ? entry.author : entry.workTitle).uppercased())
                            .font(.system(size: 9, weight: .medium))
                            .tracking(1.4)
                            .foregroundStyle(palette.mutedInk.opacity(0.75))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, max(10, geom.topPad * 0.34))
                    .padding(.leading, leadPad)
                    .padding(.trailing, trailPad)
                }

                VStack(alignment: .leading, spacing: 0) {
                    if opticalTopSink > 0 {
                        Color.clear.frame(height: opticalTopSink)
                    }
                    if pageNumber == 1 {
                        firstPageHeader
                    }
                    ForEach(Array(page.items.enumerated()), id: \.element.id) { itemIdx, item in
                        itemView(
                            item,
                            prevKind: itemIdx > 0 ? page.items[itemIdx - 1].kind : nil,
                            geom: geom
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, leadPad)
                .padding(.trailing, trailPad)
                .padding(.top, geom.topPad)
                .padding(.bottom, geom.bottomPad)
                .frame(width: geom.pageW, height: geom.pageH, alignment: .topLeading)

                VStack {
                    Spacer()
                    Text("\(pageNumber)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                        .padding(.bottom, 10)
                }
            }

            if showSpineShadow {
                HStack(spacing: 0) {
                    if col == 1 {
                        LinearGradient(
                            colors: [Color.black.opacity(0.11), Color.clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 22)
                        Spacer()
                    } else {
                        Spacer()
                        LinearGradient(
                            colors: [Color.clear, Color.black.opacity(0.11)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 22)
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .frame(width: geom.pageW, height: geom.pageH)
        .clipped()
        .overlay(Rectangle().strokeBorder(palette.borderHairline.opacity(0.65), lineWidth: 0.5))
    }

    private var firstPageHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.workTitle)
                .font(LiteraryTypography.displayTitleFont(size: 21))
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
    private func itemView(_ item: BookPageItem, prevKind: BookPageItemKind?, geom: BookPageLayoutGeometry) -> some View {
        let family = store.preferences.fontFamily
        let font = LiteraryTypography.passageFont(family: family, size: geom.fontSize)
        let flat = item.text.replacingOccurrences(of: "\n", with: " ")
        let stanzaGapH = max(8, CGFloat(geom.lineHeight) * 0.72)
        let proseGapH = max(3, CGFloat(geom.fontSize) * 0.24)

        switch item.kind {
        case .gap:
            Color.clear.frame(height: stanzaGapH)
        case .speaker:
            Text(item.text)
                .font(.caption.weight(.bold))
                .tracking(1.3)
                .foregroundStyle(palette.accent)
                .padding(.bottom, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .prose:
            Text((item.isContinuation ? "" : "\u{2003}") + flat)
                .font(font)
                .foregroundStyle(palette.primaryInk)
                .lineSpacing(geom.lineSpacing)
                .padding(.leading, item.indentPoints)
                .padding(.top, prevKind == .prose ? proseGapH : 0)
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
                    .lineSpacing(geom.lineSpacing)
                    .padding(.leading, item.indentPoints)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .contextMenu {
                        Button("Ask about this line") { seminarLine = flat }
                    }
            }
            .padding(.bottom, 2)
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

