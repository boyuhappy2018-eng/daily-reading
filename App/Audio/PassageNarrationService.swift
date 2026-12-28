import Foundation
import AVFoundation
import Observation
#if canImport(MediaPlayer)
import MediaPlayer
#endif
import DailyReadingCore

public struct NarrationVoiceOption: Identifiable, Hashable, Codable, Sendable {
    public var id: String { apiName }
    public let apiName: String
    public let displayLabel: String
    public let styleTag: String
    public let accentTag: String
    public let styleDirection: String
    public let isBritishLibrary: Bool

    public init(
        apiName: String,
        displayLabel: String,
        styleTag: String,
        accentTag: String = "Studio",
        styleDirection: String = "Unhurried, cultured audiobook narrator; expressive cadence honoring punctuation, verse pauses, and dramatic tension.",
        isBritishLibrary: Bool = false
    ) {
        self.apiName = apiName
        self.displayLabel = displayLabel
        self.styleTag = styleTag
        self.accentTag = accentTag
        self.styleDirection = styleDirection
        self.isBritishLibrary = isBritishLibrary
    }

    public static let studioPresets: [NarrationVoiceOption] = [
        // Classical, Royal & Dramatic
        NarrationVoiceOption(
            apiName: "Charon",
            displayLabel: "Charon",
            styleTag: "Oxford Scholar · Deep Baritone",
            accentTag: "Classical",
            styleDirection: "Measured, erudite Oxford scholar and BBC Radio 4 narrator; refined diction, unhurried breath, quiet gravitas honoring verse meter and punctuation."
        ),
        NarrationVoiceOption(
            apiName: "Algenib",
            displayLabel: "Algenib",
            styleTag: "Tragic Stage · Gravelly & Weighty",
            accentTag: "Dramatic",
            styleDirection: "Seasoned classical stage actor delivering Shakespearean tragedy; resonant gravelly timbre, deliberate dramatic pauses, restrained power."
        ),
        NarrationVoiceOption(
            apiName: "Gacrux",
            displayLabel: "Gacrux",
            styleTag: "Royal Matriarch · Poised Authority",
            accentTag: "Royal",
            styleDirection: "Dignified, aristocratic matron with regal poise and cultured enunciation; calm sovereign authority, crystal-clear consonants, measured cadence."
        ),
        NarrationVoiceOption(
            apiName: "Sadaltager",
            displayLabel: "Sadaltager",
            styleTag: "Senior Fellow · Erudite Lecturer",
            accentTag: "Scholarly",
            styleDirection: "Well-educated university don reading literary prose aloud in a quiet library; lucid phrasing, warm intellectual curiosity, classic pacing."
        ),
        NarrationVoiceOption(
            apiName: "Fenrir",
            displayLabel: "Fenrir",
            styleTag: "Tempestuous Stage · Bold Drama",
            accentTag: "Dramatic",
            styleDirection: "Passionate West End and Royal Shakespeare Company performer; sweeping dynamic range, charged dramatic tension, theatrical clarity."
        ),
        NarrationVoiceOption(
            apiName: "Orus",
            displayLabel: "Orus",
            styleTag: "Stern Orator · Commanding Cadence",
            accentTag: "Rhetorical",
            styleDirection: "Formal, commanding classical orator; crisp rhetorical emphasis, balanced antitheses, stately gravity suited to epics and soliloquies."
        ),
        NarrationVoiceOption(
            apiName: "Iapetus",
            displayLabel: "Iapetus",
            styleTag: "Classic Announcer · Sculpted Diction",
            accentTag: "Classical",
            styleDirection: "Classic literary broadcast voice; spotless articulation, balanced warmth, serene pacing suited to essays and nineteenth-century novels."
        ),
        NarrationVoiceOption(
            apiName: "Rasalgethi",
            displayLabel: "Rasalgethi",
            styleTag: "Literary Historian · Thoughtful",
            accentTag: "Scholarly",
            styleDirection: "Reflective historian and essayist; articulate, poised storytelling with subtle intellectual emphasis and generous breathing room."
        ),
        // Lyric, Warm & Refined
        NarrationVoiceOption(
            apiName: "Aoede",
            displayLabel: "Aoede",
            styleTag: "Lyric Alto · Musical & Poetic",
            accentTag: "Poetic",
            styleDirection: "Warm, graceful lyric alto reading poetry; delicate musical phrasing, tender emotional nuance, honoring line breaks and assonance."
        ),
        NarrationVoiceOption(
            apiName: "Sulafat",
            displayLabel: "Sulafat",
            styleTag: "Fireside Storyteller · Intimate",
            accentTag: "Warm",
            styleDirection: "Gentle, cultured fireside audiobook narrator; enveloping warmth, unhurried intimacy, soft transitions suited to reflective prose."
        ),
        NarrationVoiceOption(
            apiName: "Despina",
            displayLabel: "Despina",
            styleTag: "Velvet Prose · Smooth & Refined",
            accentTag: "Refined",
            styleDirection: "Silky, poised literary reader; effortless elegance, smooth legato phrasing, refined classical sensibility."
        ),
        NarrationVoiceOption(
            apiName: "Kore",
            displayLabel: "Kore",
            styleTag: "Clear Seminar · Crisp & Incisive",
            accentTag: "Clear",
            styleDirection: "Sharp, articulate seminar leader; clean modern diction, confident steady pacing, attentive to irony and argument structure."
        ),
        // Witty & Atmospheric
        NarrationVoiceOption(
            apiName: "Puck",
            displayLabel: "Puck",
            styleTag: "Witty Essayist · Sprightly & Dry",
            accentTag: "Witty",
            styleDirection: "Cultured, nimble reader with dry literary wit; agile comedic timing, sparkling irony, expressive charm without rushing."
        ),
        NarrationVoiceOption(
            apiName: "Enceladus",
            displayLabel: "Enceladus",
            styleTag: "Midnight Reader · Soft & Reflective",
            accentTag: "Atmospheric",
            styleDirection: "Quiet, breathy late-night reader of gothic verse and confessions; hushed atmosphere, delicate pauses, haunting intimacy."
        )
    ]
}

public struct SavedNarrationPosition: Codable, Hashable, Sendable {
    public var currentTime: Double
    public var duration: Double
    public var voiceName: String
    public var updatedAt: TimeInterval

    public init(currentTime: Double, duration: Double, voiceName: String, updatedAt: TimeInterval) {
        self.currentTime = currentTime
        self.duration = duration
        self.voiceName = voiceName
        self.updatedAt = updatedAt
    }
}

@Observable
@MainActor
public final class PassageNarrationService: NSObject {
    public static let shared = PassageNarrationService()

    public static let supportedRates: [Float] = [0.75, 0.85, 1.0, 1.15, 1.25, 1.5, 1.75, 2.0]
    private static let positionsDefaultsKey = "DailyReading.narration.positions.v1"
    private static let playbackRateDefaultsKey = "DailyReading.narration.playbackRate.v1"
    private static let britishVoicesCacheKey = "DailyReading.narration.britishVoices.v1"

    public var isLoadingAudio: Bool = false
    public var isPlaying: Bool = false
    public var isPaused: Bool = false
    public var isScrubbing: Bool = false
    public var activeDayNumber: Int? = nil
    public var activeTitle: String = ""
    public var activeAuthor: String = ""
    public var activeVoiceName: String = "Charon"
    public var currentTime: Double = 0.0
    public var duration: Double = 0.0
    public var showRemainingTime: Bool = false
    public var usingFallbackSpeech: Bool = false
    public var lastFallbackReason: String? = nil
    public var britishLibraryVoices: [NarrationVoiceOption] = []
    public var isLoadingBritishVoices: Bool = false
    public var britishVoicesLoadError: String? = nil
    public var playbackRate: Float = 1.0 {
        didSet {
            let clamped = min(2.0, max(0.5, playbackRate))
            if playbackRate != clamped {
                playbackRate = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Self.playbackRateDefaultsKey)
            if usingFallbackSpeech {
                recomputeFallbackDurationAndTime()
                if isPlaying {
                    let resumeOffset = fallbackSpokenCharOffset
                    speakFallbackFromCharOffset(resumeOffset)
                }
            } else {
                audioPlayer?.rate = clamped
            }
            updateNowPlayingInfo()
        }
    }
    public var engineBadge: String = "Gemini 3.8 Studio AI Voice"
    public var statusMessage: String? = nil

    public var savedPositionsByDay: [Int: SavedNarrationPosition] = [:]

    private var audioPlayer: AVAudioPlayer? = nil
    private let fallbackSynthesizer = AVSpeechSynthesizer()
    private var progressTask: Task<Void, Never>? = nil
    private var lastPersistedTick: TimeInterval = 0
    private var activeRequestID: UUID? = nil
    private var activeEntry: ReadingEntryDTO? = nil
    private var activeConfig: AICompanionConfiguration? = nil
    private var remoteCommandsConfigured: Bool = false
    private var audioObserversInstalled: Bool = false

    // Character-level tracking so Apple Neural fallback also supports timestamp, scrubbing, and skip
    private var fallbackFullScript: String = ""
    private var fallbackSliceStartOffset: Int = 0
    private var fallbackSpokenCharOffset: Int = 0
    private var fallbackBaseRateCharsPerSec: Double = 14.5

    private override init() {
        super.init()
        fallbackSynthesizer.delegate = self
        loadPersistedState()
        configureRemoteCommandsIfAvailable()
        installAudioSessionObserversIfNeeded()
    }

    // MARK: - Formatting & Saved Position Helpers

    public static func formatTimestamp(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, mins, secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }

    public func savedPosition(forDay day: Int) -> SavedNarrationPosition? {
        guard let saved = savedPositionsByDay[day], saved.currentTime >= 2.0 else { return nil }
        if saved.duration > 0 && saved.currentTime >= saved.duration - 1.5 { return nil }
        return saved
    }

    public func isSessionActive(forDay day: Int) -> Bool {
        activeDayNumber == day && (isLoadingAudio || isPlaying || isPaused)
    }

    public var seekGeneration: Int = 0

    public var progressFraction: Double {
        guard duration > 0.1 else { return 0 }
        return min(1.0, max(0.0, currentTime / duration))
    }

    public var spokenProgressFraction: Double {
        if usingFallbackSpeech && !fallbackFullScript.isEmpty {
            return min(1.0, max(0.0, Double(fallbackSpokenCharOffset) / Double(fallbackFullScript.count)))
        }
        return progressFraction
    }

    public var formattedElapsed: String {
        Self.formatTimestamp(currentTime)
    }

    public var formattedTrailingTime: String {
        if showRemainingTime && duration > 0 {
            return "-\(Self.formatTimestamp(max(0, duration - currentTime)))"
        }
        return Self.formatTimestamp(duration)
    }

    // MARK: - Primary Playback Controls

    public func togglePlayPause(
        entry: ReadingEntryDTO,
        config: AICompanionConfiguration,
        voiceName: String
    ) async {
        if activeDayNumber == entry.dayNumber {
            if isLoadingAudio {
                cancelLoading()
                return
            }
            if isPlaying {
                pause()
                return
            }
            if isPaused {
                resume()
                return
            }
        }
        let resumeAt = savedPosition(forDay: entry.dayNumber)?.currentTime ?? 0
        await startNarration(
            entry: entry,
            config: config,
            voiceName: voiceName,
            startAtSeconds: resumeAt,
            forceGeminiRetry: false
        )
    }

    public func restart(
        entry: ReadingEntryDTO,
        config: AICompanionConfiguration,
        voiceName: String
    ) async {
        clearSavedPosition(forDay: entry.dayNumber)
        if activeDayNumber == entry.dayNumber, audioPlayer != nil || usingFallbackSpeech {
            seek(to: 0)
            if !isPlaying {
                resume()
            }
            return
        }
        await startNarration(
            entry: entry,
            config: config,
            voiceName: voiceName,
            startAtSeconds: 0,
            forceGeminiRetry: false
        )
    }

    public func changeVoice(
        to newVoice: String,
        entry: ReadingEntryDTO,
        config: AICompanionConfiguration
    ) async {
        guard isSessionActive(forDay: entry.dayNumber) else {
            activeVoiceName = newVoice
            return
        }
        let relative = (duration > 0.5) ? min(0.98, max(0.0, currentTime / duration)) : 0
        let wasPaused = isPaused
        await startNarration(
            entry: entry,
            config: config,
            voiceName: newVoice,
            startAtFraction: relative,
            forceGeminiRetry: true
        )
        if wasPaused && isPlaying {
            pause()
        }
    }

    public func retryStudioVoice(
        entry: ReadingEntryDTO,
        config: AICompanionConfiguration,
        voiceName: String
    ) async {
        let relative = (duration > 0.5) ? min(0.98, max(0.0, currentTime / duration)) : 0
        await startNarration(
            entry: entry,
            config: config,
            voiceName: voiceName,
            startAtFraction: relative,
            forceGeminiRetry: true
        )
    }

    public func startNarration(
        entry: ReadingEntryDTO,
        config: AICompanionConfiguration,
        voiceName: String,
        startAtSeconds: Double? = nil,
        startAtFraction: Double? = nil,
        forceGeminiRetry: Bool = false
    ) async {
        let savedTime = savedPosition(forDay: entry.dayNumber)?.currentTime ?? 0
        let desiredSeconds = startAtSeconds ?? savedTime

        stopWithoutClearingSavedPosition()
        let reqID = UUID()
        activeRequestID = reqID
        activeDayNumber = entry.dayNumber
        activeTitle = entry.workTitle
        activeAuthor = entry.author
        activeVoiceName = voiceName
        activeEntry = entry
        activeConfig = config
        lastFallbackReason = nil
        statusMessage = nil

        let cleanKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let isGeminiCapable = (config.provider == .googleGemini && !cleanKey.isEmpty)

        if isGeminiCapable {
            Task { await loadBritishVoicesIfNeeded(config: config) }
            let friendlyName = displayLabel(for: voiceName)
            isLoadingAudio = true
            engineBadge = "Gemini 3.8 Studio · \(friendlyName)"
            statusMessage = "Loading studio voice (\(friendlyName))…"
            do {
                let wavData = try await fetchOrLoadCachedGeminiTTS(
                    entry: entry,
                    apiKey: cleanKey,
                    baseURL: config.endpointURL,
                    voiceName: voiceName,
                    ignoreCache: forceGeminiRetry && !hasCachedGeminiTTS(dayNumber: entry.dayNumber, voiceName: voiceName)
                )
                guard activeRequestID == reqID else { return }
                isLoadingAudio = false
                try playWAVData(wavData, startAtSeconds: desiredSeconds, startAtFraction: startAtFraction)
                statusMessage = "Gemini 3.8 Studio · \(friendlyName)"
                startProgressLoop()
                updateNowPlayingInfo()
                return
            } catch {
                guard activeRequestID == reqID else { return }
                isLoadingAudio = false
                let shortErr = String(error.localizedDescription.prefix(140))
                lastFallbackReason = shortErr
                statusMessage = "Studio voice unavailable (\(shortErr)); playing device neural voice."
            }
        } else {
            lastFallbackReason = nil
            statusMessage = "Add a Gemini API key in Settings for Studio AI voice; playing device voice."
        }

        guard activeRequestID == reqID else { return }
        playWithAppleNeuralFallback(entry: entry, startAtSeconds: desiredSeconds, startAtFraction: startAtFraction)
    }

    public func pause() {
        guard isPlaying else { return }
        if usingFallbackSpeech {
            fallbackSynthesizer.pauseSpeaking(at: .word)
        } else {
            audioPlayer?.pause()
            if let player = audioPlayer {
                currentTime = player.currentTime
                duration = player.duration
            }
        }
        isPlaying = false
        isPaused = true
        stopProgressLoop()
        persistCurrentPosition(force: true)
        updateNowPlayingInfo()
    }

    public func resume() {
        guard isPaused else { return }
        if usingFallbackSpeech {
            if fallbackSynthesizer.isPaused {
                fallbackSynthesizer.continueSpeaking()
            } else {
                speakFallbackFromCharOffset(fallbackSpokenCharOffset)
            }
        } else if let player = audioPlayer {
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try? AVAudioSession.sharedInstance().setActive(true)
            #endif
            player.rate = playbackRate
            player.play()
        }
        isPlaying = true
        isPaused = false
        startProgressLoop()
        updateNowPlayingInfo()
    }

    public func seek(to targetSeconds: Double) {
        guard duration > 0 else { return }
        let clamped = min(max(0, targetSeconds), max(0, duration - 0.1))
        currentTime = clamped

        if usingFallbackSpeech {
            let ratio = clamped / max(0.1, duration)
            let rawOffset = Int(Double(fallbackFullScript.count) * ratio)
            let snapped = snapToWordBoundary(in: fallbackFullScript, near: rawOffset)
            fallbackSpokenCharOffset = snapped
            if isPlaying {
                speakFallbackFromCharOffset(snapped)
            } else {
                // Keep paused at the new scrubbed position
                if fallbackSynthesizer.isSpeaking || fallbackSynthesizer.isPaused {
                    fallbackSynthesizer.stopSpeaking(at: .immediate)
                }
            }
        } else if let player = audioPlayer {
            player.currentTime = clamped
            if isPlaying && !player.isPlaying {
                player.play()
            }
        }
        seekGeneration &+= 1
        persistCurrentPosition(force: true)
        updateNowPlayingInfo()
    }

    public func skip(by deltaSeconds: Double) {
        seek(to: currentTime + deltaSeconds)
    }

    public func cancelLoading() {
        activeRequestID = nil
        isLoadingAudio = false
        statusMessage = "Cancelled."
        stopProgressLoop()
    }

    /// Saves current timestamp so the user can resume later, then closes the active player bar.
    public func dismissAndSave() {
        persistCurrentPosition(force: true)
        stopWithoutClearingSavedPosition()
    }

    public func stop() {
        if let day = activeDayNumber {
            clearSavedPosition(forDay: day)
        }
        stopWithoutClearingSavedPosition()
    }

    private func stopWithoutClearingSavedPosition() {
        activeRequestID = nil
        stopProgressLoop()
        audioPlayer?.stop()
        audioPlayer = nil
        if fallbackSynthesizer.isSpeaking || fallbackSynthesizer.isPaused {
            fallbackSynthesizer.stopSpeaking(at: .immediate)
        }
        usingFallbackSpeech = false
        isLoadingAudio = false
        isPlaying = false
        isPaused = false
        isScrubbing = false
        activeDayNumber = nil
        currentTime = 0
        duration = 0
        fallbackFullScript = ""
        fallbackSliceStartOffset = 0
        fallbackSpokenCharOffset = 0
        clearNowPlayingInfo()
    }

    // MARK: - Progress Polling & Persistence

    private func startProgressLoop() {
        stopProgressLoop()
        progressTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.isPlaying {
                if !self.isScrubbing {
                    if !self.usingFallbackSpeech, let player = self.audioPlayer {
                        self.currentTime = player.currentTime
                        self.duration = player.duration
                    }
                    let now = Date().timeIntervalSince1970
                    if now - self.lastPersistedTick >= 3.0 {
                        self.persistCurrentPosition(force: false)
                        self.updateNowPlayingInfo()
                    }
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    private func stopProgressLoop() {
        progressTask?.cancel()
        progressTask = nil
    }

    private func loadPersistedState() {
        let savedRate = UserDefaults.standard.float(forKey: Self.playbackRateDefaultsKey)
        if savedRate >= 0.5 && savedRate <= 2.0 {
            playbackRate = savedRate
        }
        if let data = UserDefaults.standard.data(forKey: Self.positionsDefaultsKey),
           let decoded = try? JSONDecoder().decode([String: SavedNarrationPosition].self, from: data) {
            var map: [Int: SavedNarrationPosition] = [:]
            for (k, v) in decoded {
                if let day = Int(k) {
                    map[day] = v
                }
            }
            savedPositionsByDay = map
        }
        if let vData = UserDefaults.standard.data(forKey: Self.britishVoicesCacheKey),
           let cachedVoices = try? JSONDecoder().decode([NarrationVoiceOption].self, from: vData) {
            britishLibraryVoices = cachedVoices
        }
    }

    public func voiceOption(for apiName: String) -> NarrationVoiceOption? {
        if let match = britishLibraryVoices.first(where: { $0.apiName == apiName }) {
            return match
        }
        return NarrationVoiceOption.studioPresets.first(where: { $0.apiName == apiName })
    }

    public func displayLabel(for apiName: String) -> String {
        if let opt = voiceOption(for: apiName) {
            return opt.displayLabel
        }
        return apiName
    }

    public func styleDirection(for apiName: String) -> String {
        if let opt = voiceOption(for: apiName) {
            return opt.styleDirection
        }
        return Self.recitationStyle
    }

    /// Loads authentic native British (`en-GB`) voices from Gemini's Extended Voice Library (`GET /v1beta/voices`)
    /// using the same single Gemini API key, scoring literary/dramatic/RP/low-pitch narrators first.
    public func loadBritishVoicesIfNeeded(config: AICompanionConfiguration, force: Bool = false) async {
        guard config.provider == .googleGemini else { return }
        let cleanKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else { return }
        if !force && !britishLibraryVoices.isEmpty { return }
        if isLoadingBritishVoices { return }

        let base = config.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let versioned = (base.hasSuffix("/v1beta") || base.hasSuffix("/v1")) ? base : "\(base)/v1beta"
        guard var comps = URLComponents(string: "\(versioned)/voices") else { return }
        comps.queryItems = [
            URLQueryItem(name: "type", value: "prebuilt"),
            URLQueryItem(name: "language_code", value: "en-GB"),
            URLQueryItem(name: "page_size", value: "200")
        ]
        guard let url = comps.url else { return }

        isLoadingBritishVoices = true
        britishVoicesLoadError = nil
        defer { isLoadingBritishVoices = false }

        do {
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 20
            req.setValue(cleanKey, forHTTPHeaderField: "x-goog-api-key")
            let (data, response) = try await URLSession.shared.data(for: req)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(status) else {
                let errText = String(decoding: data, as: UTF8.self)
                britishVoicesLoadError = "Voices HTTP \(status): \(errText.prefix(80))"
                return
            }
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let voices = root["voices"] as? [[String: Any]] else {
                return
            }

            let ranked = Self.rankBritishLibraryVoices(voices)
            if !ranked.isEmpty {
                britishLibraryVoices = ranked
                if let encoded = try? JSONEncoder().encode(ranked) {
                    UserDefaults.standard.set(encoded, forKey: Self.britishVoicesCacheKey)
                }
            }
        } catch {
            britishVoicesLoadError = String(error.localizedDescription.prefix(100))
        }
    }

    private static func rankBritishLibraryVoices(_ rawVoices: [[String: Any]]) -> [NarrationVoiceOption] {
        var scored: [(Int, NarrationVoiceOption)] = []
        var seen = Set<String>()

        for item in rawVoices {
            guard let id = (item["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !id.isEmpty,
                  !seen.contains(id) else { continue }
            seen.insert(id)

            let rawDisplay = (item["display_name"] as? String) ?? (item["displayName"] as? String) ?? id
            let accent = (item["accent"] as? String) ?? "British"
            let persona = (item["persona"] as? String) ?? ""
            let context = (item["context"] as? String) ?? ""
            let gender = ((item["gender"] as? String) ?? "").capitalized
            let pitch = ((item["pitch"] as? String) ?? "").lowercased()
            let desc = (item["description"] as? String) ?? ""
            let haystack = "\(id) \(rawDisplay) \(accent) \(persona) \(context) \(desc)".lowercased()

            var score = 0
            if haystack.contains("rp") || haystack.contains("received") || haystack.contains("posh") || haystack.contains("royal") || haystack.contains("oxford") || haystack.contains("cambridge") || haystack.contains("upper") { score += 45 }
            if haystack.contains("london") || haystack.contains("southern") || haystack.contains("british") || haystack.contains("bbc") || haystack.contains("england") { score += 20 }
            if haystack.contains("audiobook") || haystack.contains("narrat") || haystack.contains("story") || haystack.contains("classic") || haystack.contains("literar") || haystack.contains("poetry") { score += 35 }
            if haystack.contains("dramat") || haystack.contains("theat") || haystack.contains("stage") || haystack.contains("actor") || haystack.contains("shakespear") { score += 30 }
            if haystack.contains("advisor") || haystack.contains("educat") || haystack.contains("professor") || haystack.contains("author") || haystack.contains("host") || haystack.contains("documentary") { score += 22 }
            if haystack.contains("warm") || haystack.contains("calm") || haystack.contains("deep") || haystack.contains("rich") || haystack.contains("resonant") || haystack.contains("refined") || haystack.contains("authorit") { score += 16 }
            if pitch == "low" { score += 14 }
            else if pitch == "medium" { score += 8 }
            if haystack.contains("scottish") || haystack.contains("irish") || haystack.contains("welsh") { score += 12 }
            if haystack.contains("kid") || haystack.contains("child") || haystack.contains("teen") || haystack.contains("gamer") || haystack.contains("ad ") || haystack.contains("sales") { score -= 40 }

            let cleanRole = persona.split(separator: "/").last.map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            let shortTitle: String = {
                if !rawDisplay.isEmpty && rawDisplay != id && !rawDisplay.lowercased().hasPrefix("en-gb-") {
                    return rawDisplay
                }
                let cleaned = id
                    .replacingOccurrences(of: "en-gb-", with: "")
                    .replacingOccurrences(of: "-", with: " ")
                    .capitalized
                return cleaned
            }()
            let metaParts = [gender, pitch.isEmpty ? nil : "\(pitch.capitalized) Pitch", accent, cleanRole.isEmpty ? nil : cleanRole].compactMap { $0 }.filter { !$0.isEmpty }
            let styleTag = metaParts.joined(separator: " · ")

            let direction = "Native British literary audiobook narrator; authentic \(accent) accent, unhurried refined phrasing, honoring punctuation, verse pauses, and dramatic tension."
            let option = NarrationVoiceOption(
                apiName: id,
                displayLabel: shortTitle,
                styleTag: styleTag.isEmpty ? "British Library Voice" : styleTag,
                accentTag: accent.isEmpty ? "British" : accent,
                styleDirection: direction,
                isBritishLibrary: true
            )
            scored.append((score, option))
        }

        let sorted = scored.sorted { lhs, rhs in
            if lhs.0 != rhs.0 { return lhs.0 > rhs.0 }
            return lhs.1.displayLabel < rhs.1.displayLabel
        }
        return Array(sorted.prefix(18).map(\.1))
    }

    private func persistCurrentPosition(force: Bool) {
        guard let day = activeDayNumber, currentTime >= 1.0 else { return }
        if duration > 0 && currentTime >= duration - 1.5 {
            clearSavedPosition(forDay: day)
            return
        }
        let now = Date().timeIntervalSince1970
        if !force && now - lastPersistedTick < 2.5 { return }
        lastPersistedTick = now
        savedPositionsByDay[day] = SavedNarrationPosition(
            currentTime: currentTime,
            duration: duration,
            voiceName: activeVoiceName,
            updatedAt: now
        )
        flushPositionsToDisk()
    }

    private func clearSavedPosition(forDay day: Int) {
        savedPositionsByDay.removeValue(forKey: day)
        flushPositionsToDisk()
    }

    private func flushPositionsToDisk() {
        var encodedMap: [String: SavedNarrationPosition] = [:]
        for (k, v) in savedPositionsByDay {
            encodedMap[String(k)] = v
        }
        if let data = try? JSONEncoder().encode(encodedMap) {
            UserDefaults.standard.set(data, forKey: Self.positionsDefaultsKey)
        }
    }

    // MARK: - Gemini 3.8 Flash TTS (Studio-Grade Expressive Recitation)

    private static let recitationStyle = "Unhurried, cultured Royal Shakespeare Company audiobook narrator; refined British cadence honoring punctuation, verse pauses, and dramatic tension."

    private func buildRecitationScript(for entry: ReadingEntryDTO) -> String {
        let passage = entry.textBlocks.map { block in
            let header = block.speaker.map { "\($0).\n" } ?? ""
            return header + block.lines.joined(separator: "\n")
        }.joined(separator: "\n\n")

        return "\(entry.workTitle), by \(entry.author).\n\n\(passage)"
    }

    private func cacheFileURL(dayNumber: Int, voiceName: String) -> URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = caches.appendingPathComponent("DailyReadingTTSCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeVoice = voiceName.map { ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") ? String($0) : "_" }.joined()
        return dir.appendingPathComponent("day_\(dayNumber)_\(safeVoice)_v3.wav")
    }

    private func hasCachedGeminiTTS(dayNumber: Int, voiceName: String) -> Bool {
        guard let url = cacheFileURL(dayNumber: dayNumber, voiceName: voiceName),
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int else { return false }
        return size > 1024
    }

    private func buildTTSRequestBody(
        script: String,
        voiceName: String,
        includeMetadata: Bool,
        includeLanguageCode: Bool
    ) -> [String: Any] {
        var part: [String: Any] = ["text": script]
        if includeMetadata {
            part["speech_metadata"] = [
                "style": styleDirection(for: voiceName)
            ]
        }
        var speechConfig: [String: Any] = [
            "voiceConfig": [
                "prebuiltVoiceConfig": [
                    "voiceName": voiceName
                ]
            ]
        ]
        if includeLanguageCode {
            speechConfig["languageCode"] = "en-GB"
        }
        return [
            "contents": [
                [
                    "role": "user",
                    "parts": [part]
                ]
            ],
            "generationConfig": [
                "responseModalities": ["AUDIO"],
                "speechConfig": speechConfig
            ]
        ]
    }

    private func sendTTSRequest(url: URL, apiKey: String, body: [String: Any]) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (data, status)
    }

    private func fetchOrLoadCachedGeminiTTS(
        entry: ReadingEntryDTO,
        apiKey: String,
        baseURL: String,
        voiceName: String,
        ignoreCache: Bool = false
    ) async throws -> Data {
        if !ignoreCache,
           let cacheURL = cacheFileURL(dayNumber: entry.dayNumber, voiceName: voiceName),
           let cached = try? Data(contentsOf: cacheURL),
           cached.count > 1024 {
            return cached
        }

        let script = buildRecitationScript(for: entry)
        let modelChain: [(model: String, allowMeta: Bool)] = [
            ("gemini-3.8-flash-tts", true),
            ("gemini-3.8-flash-lite-tts", true),
            ("gemini-2.5-flash-preview-tts", false)
        ]

        var lastErrorDescription = "Gemini TTS failed."
        var extractedAudio: (data: Data, sampleRate: UInt32)? = nil

        for spec in modelChain {
            guard let url = GeminiClient.buildGeminiGenerateURL(baseURL: baseURL, model: spec.model) else {
                throw CurriculumExpansionError.missingEndpointOrKey
            }

            var data = Data()
            var status = 0
            if spec.allowMeta {
                (data, status) = try await sendTTSRequest(
                    url: url,
                    apiKey: apiKey,
                    body: buildTTSRequestBody(script: script, voiceName: voiceName, includeMetadata: true, includeLanguageCode: true)
                )
                if status == 400 {
                    (data, status) = try await sendTTSRequest(
                        url: url,
                        apiKey: apiKey,
                        body: buildTTSRequestBody(script: script, voiceName: voiceName, includeMetadata: true, includeLanguageCode: false)
                    )
                }
                if status == 400 {
                    (data, status) = try await sendTTSRequest(
                        url: url,
                        apiKey: apiKey,
                        body: buildTTSRequestBody(script: script, voiceName: voiceName, includeMetadata: false, includeLanguageCode: false)
                    )
                }
            } else {
                (data, status) = try await sendTTSRequest(
                    url: url,
                    apiKey: apiKey,
                    body: buildTTSRequestBody(script: script, voiceName: voiceName, includeMetadata: false, includeLanguageCode: false)
                )
                if status == 400 && voiceName != "Charon" {
                    (data, status) = try await sendTTSRequest(
                        url: url,
                        apiKey: apiKey,
                        body: buildTTSRequestBody(script: script, voiceName: "Charon", includeMetadata: false, includeLanguageCode: false)
                    )
                }
            }

            if (200...299).contains(status),
               let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let candidates = root["candidates"] as? [[String: Any]],
               let first = candidates.first,
               let content = first["content"] as? [String: Any],
               let parts = content["parts"] as? [[String: Any]],
               let inlineData = parts.compactMap({ $0["inlineData"] as? [String: Any] }).first,
               let base64Audio = inlineData["data"] as? String,
               let rawAudio = Data(base64Encoded: base64Audio) {
                let mime = (inlineData["mimeType"] as? String) ?? "audio/wav"
                var parsedRate: UInt32 = 24000
                if let range = mime.range(of: #"rate=(\d+)"#, options: .regularExpression) {
                    let digits = mime[range].replacingOccurrences(of: "rate=", with: "")
                    if let r = UInt32(digits), r >= 8000, r <= 96000 {
                        parsedRate = r
                    }
                }
                extractedAudio = (rawAudio, parsedRate)
                break
            }

            let errText = String(decoding: data, as: UTF8.self)
            lastErrorDescription = "TTS (\(spec.model)) HTTP \(status): \(errText.prefix(180))"
            if status == 401 {
                throw CurriculumExpansionError.networkFailure(lastErrorDescription)
            }
            if !(status == 403 || status == 404 || status == 429 || (500...599).contains(status) || (200...299).contains(status)) {
                throw CurriculumExpansionError.networkFailure(lastErrorDescription)
            }
        }

        guard let audioResult = extractedAudio else {
            throw CurriculumExpansionError.networkFailure(lastErrorDescription)
        }

        let wavData = Self.ensureWAVContainer(rawAudio: audioResult.data, sampleRate: audioResult.sampleRate, channels: 1, bitsPerSample: 16)
        if let cacheURL = cacheFileURL(dayNumber: entry.dayNumber, voiceName: voiceName) {
            try? wavData.write(to: cacheURL, options: .atomic)
        }
        return wavData
    }

    /// If Gemini returns raw 16-bit signed PCM (`audio/L16`), wraps it with a standard 44-byte RIFF/WAVE header
    /// so `AVAudioPlayer` plays it natively on macOS, iOS, and iPadOS.
    public static func ensureWAVContainer(
        rawAudio: Data,
        sampleRate: UInt32 = 24000,
        channels: UInt16 = 1,
        bitsPerSample: UInt16 = 16
    ) -> Data {
        if rawAudio.count >= 4, String(data: rawAudio.prefix(4), encoding: .ascii) == "RIFF" {
            return rawAudio
        }
        let byteRate = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
        let blockAlign = channels * (bitsPerSample / 8)
        let dataSize = UInt32(rawAudio.count)
        let chunkSize = 36 + dataSize

        var header = Data()
        header.append(contentsOf: "RIFF".utf8)
        header.append(contentsOf: withUnsafeBytes(of: chunkSize.littleEndian) { Array($0) })
        header.append(contentsOf: "WAVE".utf8)
        header.append(contentsOf: "fmt ".utf8)
        header.append(contentsOf: withUnsafeBytes(of: UInt32(16).littleEndian) { Array($0) })
        header.append(contentsOf: withUnsafeBytes(of: UInt16(1).littleEndian) { Array($0) }) // PCM
        header.append(contentsOf: withUnsafeBytes(of: channels.littleEndian) { Array($0) })
        header.append(contentsOf: withUnsafeBytes(of: sampleRate.littleEndian) { Array($0) })
        header.append(contentsOf: withUnsafeBytes(of: byteRate.littleEndian) { Array($0) })
        header.append(contentsOf: withUnsafeBytes(of: blockAlign.littleEndian) { Array($0) })
        header.append(contentsOf: withUnsafeBytes(of: bitsPerSample.littleEndian) { Array($0) })
        header.append(contentsOf: "data".utf8)
        header.append(contentsOf: withUnsafeBytes(of: dataSize.littleEndian) { Array($0) })
        header.append(rawAudio)
        return header
    }

    private func playWAVData(_ data: Data, startAtSeconds: Double, startAtFraction: Double?) throws {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        let player = try AVAudioPlayer(data: data)
        player.delegate = self
        player.enableRate = true
        player.rate = playbackRate
        player.prepareToPlay()

        let resolvedDuration = player.duration
        let target: Double
        if let frac = startAtFraction {
            target = resolvedDuration * min(0.98, max(0, frac))
        } else {
            target = min(max(0, startAtSeconds), max(0, resolvedDuration - 1.0))
        }
        player.currentTime = target
        player.play()

        self.audioPlayer = player
        self.usingFallbackSpeech = false
        self.duration = resolvedDuration
        self.currentTime = target
        self.isPlaying = true
        self.isPaused = false
    }

    // MARK: - High-Quality Apple Enhanced/Premium Neural Fallback (with Progress & Seek)

    private func recomputeFallbackDurationAndTime() {
        let totalChars = max(1, fallbackFullScript.count)
        let cps = max(6.0, fallbackBaseRateCharsPerSec * Double(playbackRate))
        duration = Double(totalChars) / cps
        currentTime = min(duration, Double(fallbackSpokenCharOffset) / cps)
    }

    private func snapToWordBoundary(in text: String, near offset: Int) -> Int {
        let clamped = min(max(0, offset), max(0, text.count - 1))
        guard clamped > 0 else { return 0 }
        let idx = text.index(text.startIndex, offsetBy: clamped)
        if text[idx].isWhitespace || text[idx].isNewline {
            return clamped
        }
        var cursor = idx
        while cursor > text.startIndex {
            let prev = text.index(before: cursor)
            if text[prev].isWhitespace || text[prev].isNewline {
                return text.distance(from: text.startIndex, to: cursor)
            }
            cursor = prev
        }
        return 0
    }

    private func bestAppleEnglishVoice() -> AVSpeechSynthesisVoice? {
        let englishVoices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
        return englishVoices.first(where: { $0.quality == .premium && $0.language == "en-GB" })
            ?? englishVoices.first(where: { $0.quality == .premium })
            ?? englishVoices.first(where: { $0.quality == .enhanced && $0.language == "en-GB" })
            ?? englishVoices.first(where: { $0.quality == .enhanced })
            ?? AVSpeechSynthesisVoice(language: "en-GB")
            ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    private func speakFallbackFromCharOffset(_ charOffset: Int) {
        if fallbackSynthesizer.isSpeaking || fallbackSynthesizer.isPaused {
            fallbackSynthesizer.stopSpeaking(at: .immediate)
        }
        let safeOffset = min(max(0, charOffset), max(0, fallbackFullScript.count - 1))
        let startIndex = fallbackFullScript.index(fallbackFullScript.startIndex, offsetBy: safeOffset)
        let slice = String(fallbackFullScript[startIndex...])
        guard !slice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        fallbackSliceStartOffset = safeOffset
        fallbackSpokenCharOffset = safeOffset

        let utterance = AVSpeechUtterance(string: slice)
        utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate, max(AVSpeechUtteranceMinimumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * playbackRate * 0.92))
        utterance.pitchMultiplier = 0.98
        utterance.postUtteranceDelay = 0.25
        utterance.voice = bestAppleEnglishVoice()
        fallbackSynthesizer.speak(utterance)
    }

    private func playWithAppleNeuralFallback(entry: ReadingEntryDTO, startAtSeconds: Double, startAtFraction: Double?) {
        fallbackFullScript = buildRecitationScript(for: entry)
        let cps = max(6.0, fallbackBaseRateCharsPerSec * Double(playbackRate))
        let estimatedTotal = Double(max(1, fallbackFullScript.count)) / cps
        let targetSec = startAtFraction.map { estimatedTotal * min(0.98, max(0, $0)) } ?? min(max(0, startAtSeconds), max(0, estimatedTotal - 1.0))
        let rawOffset = Int(Double(fallbackFullScript.count) * (targetSec / max(0.1, estimatedTotal)))
        let snapped = snapToWordBoundary(in: fallbackFullScript, near: rawOffset)

        let voice = bestAppleEnglishVoice()
        engineBadge = "Device Neural Voice · \(voice?.name ?? "English")"
        usingFallbackSpeech = true
        duration = estimatedTotal
        currentTime = targetSec
        isPlaying = true
        isPaused = false
        speakFallbackFromCharOffset(snapped)
        startProgressLoop()
        updateNowPlayingInfo()
    }

    // MARK: - Lock Screen / Control Center / AirPods Integration

    private func configureRemoteCommandsIfAvailable() {
        #if canImport(MediaPlayer)
        guard !remoteCommandsConfigured else { return }
        remoteCommandsConfigured = true
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.resume()
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pause()
            }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.isPlaying { self.pause() } else if self.isPaused { self.resume() }
            }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [10]
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.skip(by: 10)
            }
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [10]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.skip(by: -10)
            }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor [weak self] in
                self?.seek(to: posEvent.positionTime)
            }
            return .success
        }
        #endif
    }

    private func updateNowPlayingInfo() {
        #if canImport(MediaPlayer)
        guard activeDayNumber != nil else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: activeTitle,
            MPMediaItemPropertyArtist: activeAuthor,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(playbackRate) : 0.0
        ]
        if let day = activeDayNumber {
            info[MPMediaItemPropertyAlbumTitle] = "Daily Reading · Day \(day)"
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        #endif
    }

    private func clearNowPlayingInfo() {
        #if canImport(MediaPlayer)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        #endif
    }

    private func installAudioSessionObserversIfNeeded() {
        #if os(iOS)
        guard !audioObserversInstalled else { return }
        audioObserversInstalled = true
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor [weak self] in
                guard let self, let typeRaw,
                      let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
                if type == .began && self.isPlaying {
                    self.pause()
                }
            }
        }
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let reasonRaw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor [weak self] in
                guard let self, let reasonRaw,
                      let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else { return }
                if reason == .oldDeviceUnavailable && self.isPlaying {
                    self.pause()
                }
            }
        }
        #endif
    }
}

extension PassageNarrationService: AVAudioPlayerDelegate {
    nonisolated public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if let day = self.activeDayNumber {
                self.clearSavedPosition(forDay: day)
            }
            self.stopProgressLoop()
            self.isPlaying = false
            self.isPaused = false
            self.currentTime = 0
            self.updateNowPlayingInfo()
        }
    }
}

extension PassageNarrationService: AVSpeechSynthesizerDelegate {
    nonisolated public func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let loc = characterRange.location
        let len = characterRange.length
        let utteranceText = utterance.speechString
        Task { @MainActor in
            guard self.usingFallbackSpeech, self.isPlaying, !self.isScrubbing else { return }
            let totalUtteranceLen = max(1, utteranceText.count)
            let localProgress = min(totalUtteranceLen, loc + len)
            self.fallbackSpokenCharOffset = min(self.fallbackFullScript.count, self.fallbackSliceStartOffset + localProgress)
            self.recomputeFallbackDurationAndTime()
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            // Ignore synthetic didFinish caused by an intentional seek/stop restart
            guard self.usingFallbackSpeech, self.isPlaying else { return }
            if let day = self.activeDayNumber {
                self.clearSavedPosition(forDay: day)
            }
            self.stopProgressLoop()
            self.isPlaying = false
            self.isPaused = false
            self.currentTime = 0
            self.fallbackSpokenCharOffset = 0
            self.updateNowPlayingInfo()
        }
    }
}
