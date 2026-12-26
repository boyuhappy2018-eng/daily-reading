import SwiftUI
import CoreText
import CoreImage
import CoreImage.CIFilterBuiltins
#if os(macOS)
import AppKit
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
/// GPU-accelerated real conical paper-curl transition using Apple CoreImage `CIPageCurlWithShadowTransition`
/// with live interactive mouse/trackpad corner-peeling and translucent mirrored paper backside.
@MainActor
private struct MacPageCurlEngine {
    static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    static func snapshot<V: View>(_ view: V, size: CGSize, colorScheme: ColorScheme, scale: CGFloat = 2.0) -> CIImage? {
        let wrapped = view
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, colorScheme)
        let renderer = ImageRenderer(content: wrapped)
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(size)
        guard let cg = renderer.cgImage else { return nil }
        return CIImage(cgImage: cg)
    }

    static func makeBackside(from source: CIImage, extent: CGRect, isDark: Bool) -> CIImage {
        let mirrored = source
            .transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -extent.width, y: 0))
            .cropped(to: extent)
        let veilColor: CIColor = isDark
            ? CIColor(red: 0.145, green: 0.145, blue: 0.165, alpha: 0.86)
            : CIColor(red: 0.965, green: 0.945, blue: 0.905, alpha: 0.86)
        let veil = CIImage(color: veilColor).cropped(to: extent)
        return veil.composited(over: mirrored).cropped(to: extent)
    }

    static func renderFrame(
        from frontImage: CIImage,
        to targetImage: CIImage,
        backside: CIImage,
        progress: Double,
        forward: Bool,
        angle: Float
    ) -> CGImage? {
        let extent = frontImage.extent
        guard extent.width > 4, extent.height > 4 else { return nil }
        let clamped = min(0.999, max(0.001, progress))
        let filter = CIFilter.pageCurlWithShadowTransition()
        if forward {
            filter.inputImage = frontImage
            filter.targetImage = targetImage
            filter.backsideImage = backside
            filter.time = Float(clamped)
        } else {
            // Reverse curl: lay the leaf cleanly from left back down onto the book
            filter.inputImage = targetImage
            filter.targetImage = frontImage
            filter.backsideImage = backside
            filter.time = Float(1.0 - clamped)
        }
        filter.extent = extent
        filter.angle = angle
        filter.radius = Float(min(extent.width, extent.height) * 0.14)
        filter.shadowAmount = 0.62
        filter.shadowSize = 0.42
        filter.shadowExtent = extent
        guard let output = filter.outputImage?.cropped(to: extent) else { return nil }
        return ciContext.createCGImage(output, from: extent)
    }
}

private struct ActiveCurlSession {
    let id = UUID()
    let fromSpread: Int
    let toSpread: Int
    let forward: Bool
    let frontCI: CIImage
    let targetCI: CIImage
    let backsideCI: CIImage
    let angle: Float
    var isInteractiveDrag: Bool
    var dragProgress: Double
    var animStartDate: Date
    var animStartProgress: Double
    var animEndProgress: Double
    var animDuration: Double
    var commitsTarget: Bool
    var isManual: Bool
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
    @State private var curlSession: ActiveCurlSession? = nil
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
        if style == .curl, let doc, let geom {
            startMacProgrammaticCurl(
                from: spreadIndex,
                to: clamped,
                forward: forward,
                doc: doc,
                geom: geom,
                angle: curlAngle ?? Float.pi * 0.93,
                isManual: isManual
            )
            return
        }
        #endif

        if style == .instant {
            spreadIndex = clamped
        } else if style == .curl {
            // On iOS, UIKitPageCurlBookView observes spreadIndex changes and runs real UIPageViewController curl
            spreadIndex = clamped
        } else {
            DispatchQueue.main.async {
                withAnimation(.easeInOut(duration: 0.28)) {
                    spreadIndex = clamped
                }
            }
        }
    }

    #if os(macOS)
    @MainActor
    private func startMacProgrammaticCurl(
        from srcIdx: Int,
        to dstIdx: Int,
        forward: Bool,
        doc: PaginatedBookDocument,
        geom: BookPageLayoutGeometry,
        angle: Float,
        isManual: Bool
    ) {
        let spreadSize = CGSize(
            width: geom.pageW * CGFloat(geom.cols) + (geom.cols == 2 ? 12 : 0),
            height: geom.pageH
        )
        let scheme = palette.preferredColorScheme(for: store.preferences.theme)
        guard let fromCI = MacPageCurlEngine.snapshot(
            spreadView(doc: doc, idx: srcIdx, geom: geom),
            size: spreadSize,
            colorScheme: scheme
        ),
        let toCI = MacPageCurlEngine.snapshot(
            spreadView(doc: doc, idx: dstIdx, geom: geom),
            size: spreadSize,
            colorScheme: scheme
        ) else {
            withAnimation(.easeInOut(duration: 0.28)) { spreadIndex = dstIdx }
            return
        }
        let backSource = forward ? fromCI : toCI
        let backside = MacPageCurlEngine.makeBackside(
            from: backSource,
            extent: fromCI.extent,
            isDark: store.preferences.theme == .dark
        )
        curlSession = ActiveCurlSession(
            fromSpread: srcIdx,
            toSpread: dstIdx,
            forward: forward,
            frontCI: fromCI,
            targetCI: toCI,
            backsideCI: backside,
            angle: angle,
            isInteractiveDrag: false,
            dragProgress: 0.01,
            animStartDate: Date(),
            animStartProgress: 0.01,
            animEndProgress: 1.0,
            animDuration: 0.56,
            commitsTarget: true,
            isManual: isManual
        )
    }

    @MainActor
    private func handleMacDragChanged(
        value: DragGesture.Value,
        idx: Int,
        spreadCount: Int,
        doc: PaginatedBookDocument,
        geom: BookPageLayoutGeometry
    ) {
        let dx = value.translation.width
        guard abs(dx) > 6 else { return }
        let forward = dx < 0
        let target = forward ? idx + 1 : idx - 1
        guard target >= 0 && target < spreadCount else { return }

        let spreadW = geom.pageW * CGFloat(geom.cols) + (geom.cols == 2 ? 12 : 0)
        let progress = min(0.96, max(0.02, Double(abs(dx)) / Double(max(180, spreadW * 0.72))))
        let grabUpper = value.startLocation.y < geom.pageH * 0.42
        let angle: Float = grabUpper ? -Float.pi * 0.93 : Float.pi * 0.93

        if var existing = curlSession, existing.isInteractiveDrag, existing.fromSpread == idx, existing.toSpread == target {
            existing.dragProgress = progress
            curlSession = existing
            return
        }

        let spreadSize = CGSize(width: spreadW, height: geom.pageH)
        let scheme = palette.preferredColorScheme(for: store.preferences.theme)
        guard let fromCI = MacPageCurlEngine.snapshot(spreadView(doc: doc, idx: idx, geom: geom), size: spreadSize, colorScheme: scheme),
              let toCI = MacPageCurlEngine.snapshot(spreadView(doc: doc, idx: target, geom: geom), size: spreadSize, colorScheme: scheme) else {
            return
        }
        let backside = MacPageCurlEngine.makeBackside(
            from: forward ? fromCI : toCI,
            extent: fromCI.extent,
            isDark: store.preferences.theme == .dark
        )
        curlSession = ActiveCurlSession(
            fromSpread: idx,
            toSpread: target,
            forward: forward,
            frontCI: fromCI,
            targetCI: toCI,
            backsideCI: backside,
            angle: angle,
            isInteractiveDrag: true,
            dragProgress: progress,
            animStartDate: Date(),
            animStartProgress: progress,
            animEndProgress: 1.0,
            animDuration: 0.34,
            commitsTarget: true,
            isManual: true
        )
    }

    @MainActor
    private func handleMacDragEnded(value: DragGesture.Value) {
        guard var session = curlSession, session.isInteractiveDrag else { return }
        let predicted = abs(value.predictedEndTranslation.width)
        let shouldCommit = session.dragProgress >= 0.22 || predicted >= 140
        session.isInteractiveDrag = false
        session.animStartDate = Date()
        session.animStartProgress = session.dragProgress
        session.animEndProgress = shouldCommit ? 1.0 : 0.0
        session.animDuration = shouldCommit
            ? max(0.18, 0.44 * (1.0 - session.dragProgress))
            : max(0.16, 0.32 * session.dragProgress)
        session.commitsTarget = shouldCommit
        curlSession = session
    }
    #endif

    private func syncPageToAudioIfNeeded(doc: PaginatedBookDocument, geom: BookPageLayoutGeometry, spreadCount: Int, forceResync: Bool = false) {
        guard narration.activeDayNumber == entry.dayNumber else { return }
        guard narration.isPlaying || forceResync else { return }
        guard autoFollowAudio else { return }
        if !forceResync && userPausedAutoFollow { return }
        if forceResync { userPausedAutoFollow = false }
        let spokenPage = BookPaginationEngine.pageIndex(
            forSpokenFraction: narration.spokenProgressFraction,
            pages: doc.pages
        )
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
            let spreadCount = max(1, Int((Double(doc.pages.count) / Double(cols)).rounded(.up)))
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

                footer(idx: idx, spreadCount: spreadCount, doc: doc, geom: geom)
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
                curlSession = nil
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
        ZStack {
            if let session = curlSession, effectiveStyle == .curl {
                macCurlRenderView(session: session, spreadW: spreadW, pageH: geom.pageH)
            } else {
                spreadView(doc: doc, idx: idx, geom: geom)
                    .id(idx)
                    .transition(nonCurlTransition())
            }
        }
        .frame(width: spreadW, height: geom.pageH)
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    if effectiveStyle == .curl && spreadCount > 1 {
                        handleMacDragChanged(value: value, idx: idx, spreadCount: spreadCount, doc: doc, geom: geom)
                    }
                }
                .onEnded { value in
                    if effectiveStyle == .curl && curlSession != nil {
                        handleMacDragEnded(value: value)
                    } else if value.translation.width < -40 {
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
                    .frame(width: min(spreadW * 0.14, 72))
                    .onTapGesture {
                        jump(to: idx - 1, count: spreadCount, isManual: true, doc: doc, geom: geom)
                    }
                Spacer(minLength: 0)
                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: min(spreadW * 0.14, 72))
                    .onTapGesture {
                        jump(to: idx + 1, count: spreadCount, isManual: true, doc: doc, geom: geom)
                    }
            }
        }
        #endif
    }

    #if os(macOS)
    @ViewBuilder
    private func macCurlRenderView(session: ActiveCurlSession, spreadW: CGFloat, pageH: CGFloat) -> some View {
        if session.isInteractiveDrag {
            if let cg = MacPageCurlEngine.renderFrame(
                from: session.frontCI,
                to: session.targetCI,
                backside: session.backsideCI,
                progress: session.dragProgress,
                forward: session.forward,
                angle: session.angle
            ) {
                Image(decorative: cg, scale: 2.0)
                    .resizable()
                    .frame(width: spreadW, height: pageH)
            }
        } else {
            TimelineView(.animation) { timeline in
                let elapsed = timeline.date.timeIntervalSince(session.animStartDate)
                let raw = min(1.0, max(0.0, elapsed / max(0.05, session.animDuration)))
                // Smooth cubic ease-in-out paper settle curve
                let eased = raw < 0.5
                    ? 4.0 * raw * raw * raw
                    : 1.0 - pow(-2.0 * raw + 2.0, 3.0) / 2.0
                let t = session.animStartProgress + (session.animEndProgress - session.animStartProgress) * eased

                Group {
                    if let cg = MacPageCurlEngine.renderFrame(
                        from: session.frontCI,
                        to: session.targetCI,
                        backside: session.backsideCI,
                        progress: t,
                        forward: session.forward,
                        angle: session.angle
                    ) {
                        Image(decorative: cg, scale: 2.0)
                            .resizable()
                            .frame(width: spreadW, height: pageH)
                    }
                }
                .onChange(of: raw >= 1.0) { _, done in
                    if done {
                        finishMacCurl(session)
                    }
                }
            }
            .task(id: session.id) {
                let ns = UInt64((session.animDuration + 0.06) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: ns)
                if curlSession?.id == session.id {
                    finishMacCurl(session)
                }
            }
        }
    }

    @MainActor
    private func finishMacCurl(_ session: ActiveCurlSession) {
        guard curlSession?.id == session.id else { return }
        if session.commitsTarget {
            spreadIndex = session.toSpread
            if session.isManual && narration.activeDayNumber == entry.dayNumber && narration.isPlaying {
                userPausedAutoFollow = true
            }
        }
        curlSession = nil
    }
    #endif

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

    private func footer(idx: Int, spreadCount: Int, doc: PaginatedBookDocument, geom: BookPageLayoutGeometry) -> some View {
        let totalPages = doc.pages.count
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

