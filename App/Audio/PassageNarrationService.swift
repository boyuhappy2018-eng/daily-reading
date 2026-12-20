import Foundation
import AVFoundation
import Observation
import DailyReadingCore

public struct NarrationVoiceOption: Identifiable, Hashable, Sendable {
    public var id: String { apiName }
    public let apiName: String
    public let displayLabel: String
    public let styleTag: String

    public static let studioPresets: [NarrationVoiceOption] = [
        NarrationVoiceOption(apiName: "Charon", displayLabel: "Charon", styleTag: "Deep Resonant Baritone"),
        NarrationVoiceOption(apiName: "Aoede", displayLabel: "Aoede", styleTag: "Warm Lyric Alto"),
        NarrationVoiceOption(apiName: "Kore", displayLabel: "Kore", styleTag: "Clear Seminar Voice"),
        NarrationVoiceOption(apiName: "Fenrir", displayLabel: "Fenrir", styleTag: "Dramatic Stage Voice"),
        NarrationVoiceOption(apiName: "Puck", displayLabel: "Puck", styleTag: "Lively Essayist")
    ]
}

@Observable
@MainActor
public final class PassageNarrationService: NSObject {
    public static let shared = PassageNarrationService()

    public var isLoadingAudio: Bool = false
    public var isPlaying: Bool = false
    public var isPaused: Bool = false
    public var activeDayNumber: Int? = nil
    public var playbackRate: Float = 1.0 {
        didSet {
            audioPlayer?.rate = playbackRate
        }
    }
    public var engineBadge: String = "Gemini 3.8 Studio AI Voice"
    public var statusMessage: String? = nil

    private var audioPlayer: AVAudioPlayer? = nil
    private let fallbackSynthesizer = AVSpeechSynthesizer()
    private var usingFallbackSpeech: Bool = false

    private override init() {
        super.init()
        fallbackSynthesizer.delegate = self
    }

    public func togglePlayPause(
        entry: ReadingEntryDTO,
        config: AICompanionConfiguration,
        voiceName: String
    ) async {
        if activeDayNumber == entry.dayNumber {
            if isPlaying {
                pause()
                return
            } else if isPaused {
                resume()
                return
            }
        }
        await startNarration(entry: entry, config: config, voiceName: voiceName)
    }

    public func startNarration(
        entry: ReadingEntryDTO,
        config: AICompanionConfiguration,
        voiceName: String
    ) async {
        stop()
        activeDayNumber = entry.dayNumber
        statusMessage = nil

        let cleanKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let isGeminiCapable = (config.provider == .googleGemini && !cleanKey.isEmpty)

        if isGeminiCapable {
            isLoadingAudio = true
            engineBadge = "Gemini 3.8 Studio AI (\(voiceName))"
            do {
                let wavData = try await fetchOrLoadCachedGeminiTTS(
                    entry: entry,
                    apiKey: cleanKey,
                    baseURL: config.endpointURL,
                    voiceName: voiceName
                )
                isLoadingAudio = false
                try playWAVData(wavData)
                statusMessage = "Reciting with Gemini 3.8 Studio Voice (\(voiceName))"
                return
            } catch {
                isLoadingAudio = false
                statusMessage = "Gemini Studio TTS unavailable (\(error.localizedDescription)); using Apple Neural Voice."
            }
        } else {
            statusMessage = "Connect a Google Gemini API key in Settings for Gemini 3.8 Studio AI acting; playing Apple Neural Voice now."
        }

        playWithAppleNeuralFallback(entry: entry)
    }

    public func pause() {
        if usingFallbackSpeech {
            fallbackSynthesizer.pauseSpeaking(at: .word)
        } else {
            audioPlayer?.pause()
        }
        isPlaying = false
        isPaused = true
    }

    public func resume() {
        if usingFallbackSpeech {
            fallbackSynthesizer.continueSpeaking()
        } else {
            audioPlayer?.play()
        }
        isPlaying = true
        isPaused = false
    }

    public func stop() {
        audioPlayer?.stop()
        audioPlayer = nil
        if fallbackSynthesizer.isSpeaking || fallbackSynthesizer.isPaused {
            fallbackSynthesizer.stopSpeaking(at: .immediate)
        }
        usingFallbackSpeech = false
        isLoadingAudio = false
        isPlaying = false
        isPaused = false
        activeDayNumber = nil
    }

    // MARK: - Gemini 3.8 Flash TTS (Studio-Grade Expressive Recitation)

    private static let recitationStyle = "Unhurried, warm Royal Shakespeare Company audiobook narrator; expressive cadence honoring punctuation, verse pauses, and dramatic tension."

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
        return dir.appendingPathComponent("day_\(dayNumber)_\(voiceName)_v2.wav")
    }

    private func buildTTSRequestBody(script: String, voiceName: String, includeMetadata: Bool) -> [String: Any] {
        var part: [String: Any] = ["text": script]
        if includeMetadata {
            part["speech_metadata"] = [
                "style": Self.recitationStyle
            ]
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
                "speechConfig": [
                    "voiceConfig": [
                        "prebuiltVoiceConfig": [
                            "voiceName": voiceName
                        ]
                    ]
                ]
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
        voiceName: String
    ) async throws -> Data {
        if let cacheURL = cacheFileURL(dayNumber: entry.dayNumber, voiceName: voiceName),
           let cached = try? Data(contentsOf: cacheURL),
           cached.count > 1024 {
            return cached
        }

        let ttsModel = "gemini-3.8-flash-tts"
        guard let url = GeminiClient.buildGeminiGenerateURL(baseURL: baseURL, model: ttsModel) else {
            throw CurriculumExpansionError.missingEndpointOrKey
        }

        let script = buildRecitationScript(for: entry)
        var (data, status) = try await sendTTSRequest(
            url: url,
            apiKey: apiKey,
            body: buildTTSRequestBody(script: script, voiceName: voiceName, includeMetadata: true)
        )
        if status == 400 {
            (data, status) = try await sendTTSRequest(
                url: url,
                apiKey: apiKey,
                body: buildTTSRequestBody(script: script, voiceName: voiceName, includeMetadata: false)
            )
        }
        if !(200...299).contains(status) {
            let errText = String(decoding: data, as: UTF8.self)
            throw CurriculumExpansionError.networkFailure("TTS HTTP \(status): \(errText.prefix(180))")
        }

        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = root["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let inlineData = parts.compactMap({ $0["inlineData"] as? [String: Any] }).first,
              let base64Audio = inlineData["data"] as? String,
              let rawAudio = Data(base64Encoded: base64Audio) else {
            throw CurriculumExpansionError.invalidJSON("Gemini TTS response did not contain audio bytes.")
        }

        let wavData = Self.ensureWAVContainer(rawAudio: rawAudio, sampleRate: 24000, channels: 1, bitsPerSample: 16)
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

    private func playWAVData(_ data: Data) throws {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        let player = try AVAudioPlayer(data: data)
        player.delegate = self
        player.enableRate = true
        player.rate = playbackRate
        player.prepareToPlay()
        player.play()
        self.audioPlayer = player
        self.usingFallbackSpeech = false
        self.isPlaying = true
        self.isPaused = false
    }

    // MARK: - High-Quality Apple Enhanced/Premium Neural Fallback

    private func playWithAppleNeuralFallback(entry: ReadingEntryDTO) {
        let spokenText = entry.textBlocks.map { block in
            block.lines.joined(separator: "\n")
        }.joined(separator: "\n\n")

        let utterance = AVSpeechUtterance(string: "\(entry.workTitle), by \(entry.author).\n\n\(spokenText)")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * min(1.15, max(0.75, playbackRate * 0.92))
        utterance.pitchMultiplier = 0.98
        utterance.postUtteranceDelay = 0.35

        let englishVoices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
        let bestVoice = englishVoices.first(where: { $0.quality == .premium && $0.language == "en-GB" })
            ?? englishVoices.first(where: { $0.quality == .premium })
            ?? englishVoices.first(where: { $0.quality == .enhanced && $0.language == "en-GB" })
            ?? englishVoices.first(where: { $0.quality == .enhanced })
            ?? AVSpeechSynthesisVoice(language: "en-GB")
            ?? AVSpeechSynthesisVoice(language: "en-US")

        utterance.voice = bestVoice
        engineBadge = "Apple Neural Voice (\(bestVoice?.name ?? "English"))"
        usingFallbackSpeech = true
        isPlaying = true
        isPaused = false
        fallbackSynthesizer.speak(utterance)
    }
}

extension PassageNarrationService: AVAudioPlayerDelegate {
    nonisolated public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
            self.isPaused = false
        }
    }
}

extension PassageNarrationService: AVSpeechSynthesizerDelegate {
    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isPlaying = false
            self.isPaused = false
        }
    }
}
