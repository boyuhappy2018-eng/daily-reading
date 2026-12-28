import Foundation
import Testing
@testable import DailyReadingCore

@Suite("Magic Cloud Sync Cryptography, Compact Delta & AI Key Auto-Detector")
struct MagicCloudSyncTests {
    @Test("BIP-340 Schnorr official test vectors #0, #1, #2 match byte-for-byte")
    func verifyBIP340OfficialVectors() throws {
        struct Vector {
            let sk: String
            let pk: String
            let aux: String
            let msg: String
            let sig: String
        }
        let vectors: [Vector] = [
            Vector(
                sk: "0000000000000000000000000000000000000000000000000000000000000003",
                pk: "F9308A019258C31049344F85F89D5229B531C845836F99B08601F113BCE036F9",
                aux: "0000000000000000000000000000000000000000000000000000000000000000",
                msg: "0000000000000000000000000000000000000000000000000000000000000000",
                sig: "E907831F80848D1069A5371B402410364BDF1C5F8307B0084C55F1CE2DCA821525F66A4A85EA8B71E482A74F382D2CE5EBEEE8FDB2172F477DF4900D310536C0"
            ),
            Vector(
                sk: "B7E151628AED2A6ABF7158809CF4F3C762E7160F38B4DA56A784D9045190CFEF",
                pk: "DFF1D77F2A671C5F36183726DB2341BE58FEAE1DA2DECED843240F7B502BA659",
                aux: "0000000000000000000000000000000000000000000000000000000000000001",
                msg: "243F6A8885A308D313198A2E03707344A4093822299F31D0082EFA98EC4E6C89",
                sig: "6896BD60EEAE296DB48A229FF71DFE071BDE413E6D43F917DC8DCF8C78DE33418906D11AC976ABCCB20B091292BFF4EA897EFCB639EA871CFA95F6DE339E4B0A"
            ),
            Vector(
                sk: "C90FDAA22168C234C4C6628B80DC1CD129024E088A67CC74020BBEA63B14E5C9",
                pk: "DD308AFEC5777E13121FA72B9CC1B7CC0139715309B086C960E18FD969774EB8",
                aux: "C87AA53824B4D7AE2EB035A2B5BBBCCC080E76CDC6D1692C4B0B62D798E6D906",
                msg: "7E2D58D8B3BCDF1ABADEC7829054F90DDA9805AAB56C77333024B9D0A508B75C",
                sig: "5831AAEED7B44BB74E5EAB94BA9D4294C49BCF2A60728D8B4C200F50DD313C1BAB745879A5AD954A72C45A91C3A51D3C7ADEA98D82F8481E0E1E03674A6F3FB7"
            )
        ]

        for v in vectors {
            let sk = try #require(MagicRandom.hexDecode(v.sk))
            let aux = try #require(MagicRandom.hexDecode(v.aux))
            let msg = try #require(MagicRandom.hexDecode(v.msg))
            let pk = try #require(Secp256k1BIP340.publicKey(for: sk))
            #expect(MagicRandom.hexEncode(pk).uppercased() == v.pk)
            let sig = try #require(Secp256k1BIP340.sign(message32: msg, privateKey32: sk, auxRand32: aux))
            #expect(MagicRandom.hexEncode(sig).uppercased() == v.sig)
            #expect(Secp256k1BIP340.verify(signature64: sig, message32: msg, publicKey32: pk))

            // 1-bit tamper rejection
            var tampered = [UInt8](sig)
            tampered[10] ^= 0x01
            #expect(!Secp256k1BIP340.verify(signature64: Data(tampered), message32: msg, publicKey32: pk))
        }
    }

    @Test("AES-256-GCM round-trip, wrong-key rejection, and tamper rejection")
    func verifyAESGCMRoundTripAndTamper() throws {
        let key = MagicRandom.bytes(32)
        let wrongKey = MagicRandom.bytes(32)
        let plaintext = Data("Daily Reading Vault AES-256-GCM / slash test 2026".utf8)
        let sealed = try MagicAESGCM.sealBase64(plaintext: plaintext, key32: key)
        let opened = try MagicAESGCM.openBase64(sealed, key32: key)
        #expect(opened == plaintext)

        #expect(throws: MagicCryptoError.self) {
            _ = try MagicAESGCM.openBase64(sealed, key32: wrongKey)
        }

        var raw = try #require(Data(base64Encoded: sealed))
        raw[raw.count - 5] ^= 0x40
        #expect(throws: MagicCryptoError.self) {
            _ = try MagicAESGCM.openBase64(raw.base64EncodedString(), key32: key)
        }
    }

    @Test("MagicVaultKeys and MagicPairingCode derivation are deterministic")
    func verifyVaultAndPairingDerivation() throws {
        let secret = MagicVaultKeys.generateSecret()
        let k1 = try #require(MagicVaultKeys(vaultSecret: secret))
        let k2 = try #require(MagicVaultKeys(vaultSecret: secret))
        #expect(k1 == k2)
        #expect(k1.nostrPubKeyHex.count == 64)
        #expect(k1.persistentLanToken.count == 32)
        #expect(k1.vaultAESKey.count == 32)

        #expect(MagicPairingCode.normalize("482-910") == "482910")
        #expect(MagicPairingCode.format("482910") == "482 910")
        #expect(MagicPairingCode.normalize("12345") == nil)

        let c1 = try #require(MagicPairingCode.deriveChannel(code: "482 910", bucket: 5_900_000))
        let c2 = try #require(MagicPairingCode.deriveChannel(code: "482910", bucket: 5_900_000))
        let c3 = try #require(MagicPairingCode.deriveChannel(code: "482910", bucket: 5_900_001))
        #expect(c1 == c2)
        #expect(c1.dTag != c3.dTag)
        #expect(c1.dTag.hasPrefix("dr-pair-"))
    }

    @Test("Nostr NIP-01 canonical event with unescaped slash signs and verifies cleanly")
    func verifyNostrEventSignAndVerify() throws {
        let secret = MagicVaultKeys.generateSecret()
        let keys = try #require(MagicVaultKeys(vaultSecret: secret))
        let content = "abc/def+ghi=jkl=="
        let event = try #require(NostrEvent.signAndBuild(
            privateKey32: keys.nostrPrivKey,
            kind: 30078,
            tags: [["d", NostrEvent.vaultDTag]],
            content: content,
            createdAt: 1_766_800_000
        ))
        #expect(event.verifySignature())

        let tampered = NostrEvent(
            id: event.id,
            pubkey: event.pubkey,
            created_at: event.created_at,
            kind: event.kind,
            tags: event.tags,
            content: content + "x",
            sig: event.sig
        )
        #expect(!tampered.verifySignature())

        // Verify unescaped wire JSON and NIP-42 AUTH event builder
        let wireJSON = try #require(event.encodeWireJSON())
        #expect(wireJSON.contains("abc/def+ghi=jkl=="))
        #expect(!wireJSON.contains("\\/"))

        let authEvent = try #require(NostrEvent.makeAuthEvent(
            privateKey32: keys.nostrPrivKey,
            relay: "wss://offchain.pub",
            challenge: "test-challenge-123",
            createdAt: 1_766_800_000
        ))
        #expect(authEvent.kind == 22242)
        #expect(authEvent.content.isEmpty)
        #expect(authEvent.tags == [["relay", "wss://offchain.pub"], ["challenge", "test-challenge-123"]])
        #expect(authEvent.verifySignature())

        // Verify 8 curated global+Asia relays without flaky relay.damus.io
        #expect(NostrEvent.defaultRelays.count == 8)
        #expect(NostrEvent.defaultRelays.contains("wss://relay.nostr.wirednet.jp"))
        #expect(NostrEvent.defaultRelays.contains("wss://nostr-01.yakihonne.com"))
        #expect(!NostrEvent.defaultRelays.contains("wss://relay.damus.io"))
    }

    @Test("DailyReadingCompactDelta round-trips progress, vocab, custom reading, chat, preferences, and SyncedAIConfig")
    func verifyCompactDeltaRoundTrip() throws {
        let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")
        var readings = curriculum.readings
        let idx = try #require(readings.firstIndex(where: { $0.dayNumber == 3 }))
        readings[idx].completed = true
        readings[idx].score = 3
        readings[idx].completedAtISO = "2026-12-26T10:00:00.000Z"
        readings[idx].personalReflection = "Sharp imagery and tragic poise."
        readings[idx].vocabulary[0].mastered = true
        readings[idx].vocabulary[0].reviewCount = 2

        var custom = readings[idx]
        custom.dayNumber = 29
        custom.workTitle = "Special Seminar Essay"
        custom.unitTheme = "Special Edition"
        readings.append(custom)

        var craft = curriculum.craftNotes
        craft[0].readCompleted = true
        let turn = SeminarDialogueTurn(role: .user, text: "Explain the volta.", createdAt: Date(timeIntervalSince1970: 1_766_800_000))
        var prefs = ReaderPreferences()
        prefs.pageTurnSpeed = 1.6
        let env = DailyReadingSyncEnvelope(
            schemaVersion: 2,
            updatedAtISO: "2026-12-26T10:05:00.000Z",
            deviceLabel: "MacBook Pro",
            readings: readings,
            craftNotes: craft,
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams,
            scholarMemory: ScholarMemoryProfile(updatedAt: Date(timeIntervalSince1970: 1_766_800_000)),
            seminarHistoryByDay: ["3": [turn]],
            preferences: prefs
        )
        let ai = SyncedAIConfig(
            provider: AIProviderKind.googleGemini.rawValue,
            endpointURL: AICompanionConfiguration.defaultGeminiBaseURL,
            modelName: AICompanionConfiguration.defaultGeminiModel,
            apiKey: "AIzaSyTestRoundTripKey1234567890",
            enableGoogleSearchGrounding: true,
            updatedAtISO: "2026-12-26T10:04:00.000Z"
        )

        let keys = try #require(MagicVaultKeys(vaultSecret: MagicVaultKeys.generateSecret()))
        let packed = DailyReadingCompactDelta.pack(envelope: env, aiConfig: ai)
        let sealed = try DailyReadingCompactDelta.sealDelta(packed, keys: keys)
        let reopened = try DailyReadingCompactDelta.openDelta(sealed, keys: keys)
        let baseEnv = DailyReadingSyncEnvelope(
            schemaVersion: 2,
            updatedAtISO: "2026-12-02T00:00:00.000Z",
            deviceLabel: "iPhone",
            readings: curriculum.readings,
            craftNotes: curriculum.craftNotes,
            weeklyQuizzes: curriculum.weeklyCraftQuizzes,
            monthlyExams: curriculum.monthlyExams,
            scholarMemory: ScholarMemoryProfile(updatedAt: Date(timeIntervalSince1970: 1_764_633_600)),
            seminarHistoryByDay: [:],
            preferences: ReaderPreferences()
        )
        let unpacked = reopened.unpack(onto: baseEnv)
        let day3 = try #require(unpacked.envelope.readings.first(where: { $0.dayNumber == 3 }))
        #expect(day3.completed)
        #expect(day3.score == 3)
        #expect(day3.personalReflection == "Sharp imagery and tragic poise.")
        #expect(day3.vocabulary[0].mastered == true)
        #expect(day3.vocabulary[0].reviewCount == 2)
        #expect(unpacked.envelope.readings.contains(where: { $0.dayNumber == 29 && $0.workTitle == "Special Seminar Essay" }))
        #expect(unpacked.envelope.craftNotes[0].readCompleted)
        #expect(unpacked.envelope.seminarHistoryByDay["3"]?.first?.text == "Explain the volta.")
        #expect(unpacked.envelope.preferences.pageTurnSpeed == 1.6)
        #expect(unpacked.aiConfig == ai)
    }

    @Test("AIKeyAutoDetector recognizes Gemini, Groq, OpenAI, and env-wrapped keys")
    func verifyAIKeyAutoDetector() {
        let g = AIKeyAutoDetector.detect(from: "GEMINI_API_KEY=\"AIzaSyABCDEFGHIJKLMNOPQRSTUVWXYZ123\"")
        #expect(g?.provider == .googleGemini)
        #expect(g?.apiKey == "AIzaSyABCDEFGHIJKLMNOPQRSTUVWXYZ123")
        #expect(g?.enableGoogleSearchGrounding == true)

        let q = AIKeyAutoDetector.detect(from: "  gsk_1234567890abcdefghijkl  ")
        #expect(q?.provider == .openAICompatible)
        #expect(q?.endpointURL.contains("groq.com") == true)
        #expect(q?.modelName == "openai/gpt-oss-120b")

        let o = AIKeyAutoDetector.detect(from: "sk-proj-1234567890abcdefghijkl")
        #expect(o?.provider == .openAICompatible)
        #expect(o?.endpointURL.contains("openai.com") == true)
        #expect(o?.modelName == "gpt-4.1-mini")

        #expect(AIKeyAutoDetector.detect(from: "sk-ant-1234567890abcdefghijkl") == nil)
        #expect(AIKeyAutoDetector.detect(from: "not-a-key") == nil)
    }

    @Test("Optional cross-language Swift <-> JS interop fixture hook")
    func verifyInteropFixtureHook() throws {
        let envVars = ProcessInfo.processInfo.environment
        if let outPath = envVars["MAGIC_INTEROP_OUT"], !outPath.isEmpty {
            let curriculum = try CurriculumBundleLoader.loadBootstrappedCurriculum(asOfDateBJT: "2026-12-02")
            var readings = curriculum.readings
            let idx = try #require(readings.firstIndex(where: { $0.dayNumber == 3 }))
            readings[idx].completed = true
            readings[idx].score = 2
            readings[idx].personalReflection = "Cross-language Swift to JS reflection."
            readings[idx].vocabulary[0].mastered = true
            let env = DailyReadingSyncEnvelope(
                schemaVersion: 2,
                updatedAtISO: "2026-12-26T12:00:00.000Z",
                deviceLabel: "SwiftMac",
                readings: readings,
                craftNotes: curriculum.craftNotes,
                weeklyQuizzes: curriculum.weeklyCraftQuizzes,
                monthlyExams: curriculum.monthlyExams,
                scholarMemory: ScholarMemoryProfile(updatedAt: Date(timeIntervalSince1970: 1_766_800_000)),
                seminarHistoryByDay: [:],
                preferences: ReaderPreferences()
            )
            let ai = SyncedAIConfig(
                provider: AIProviderKind.googleGemini.rawValue,
                endpointURL: AICompanionConfiguration.defaultGeminiBaseURL,
                modelName: AICompanionConfiguration.defaultGeminiModel,
                apiKey: "AIzaSyInteropSwiftToJSKey0123456789",
                enableGoogleSearchGrounding: true,
                updatedAtISO: "2026-12-26T12:01:00.000Z"
            )
            let secret = MagicVaultKeys.generateSecret()
            let keys = try #require(MagicVaultKeys(vaultSecret: secret))
            let delta = DailyReadingCompactDelta.pack(envelope: env, aiConfig: ai)
            let sealedDelta = try DailyReadingCompactDelta.sealDelta(delta, keys: keys)
            let vaultEvent = try #require(NostrEvent.signAndBuild(
                privateKey32: keys.nostrPrivKey,
                kind: 30078,
                tags: [["d", NostrEvent.vaultDTag]],
                content: sealedDelta,
                createdAt: 1_766_800_123
            ))

            let pairCode = "482910"
            let pairBucket: Int64 = 5_889_333
            let ch = try #require(MagicPairingCode.deriveChannel(code: pairCode, bucket: pairBucket))
            let bundle = MagicPairingBundle(
                vaultSecret: secret,
                deviceName: "SwiftMac",
                aiConfig: ai,
                createdAtISO: "2026-12-26T12:01:00.000Z"
            )
            let bundleEnc = try MagicAESGCM.sealBase64(plaintext: JSONEncoder().encode(bundle), key32: ch.aesKey)
            let pairEvent = try #require(NostrEvent.signAndBuild(
                privateKey32: ch.privKey,
                kind: 30078,
                tags: [["d", ch.dTag], ["expiration", "1766800723"]],
                content: bundleEnc,
                createdAt: 1_766_800_123
            ))

            let fixture: [String: Any] = [
                "vaultSecret": secret,
                "pubKeyHex": keys.nostrPubKeyHex,
                "persistentLanToken": keys.persistentLanToken,
                "pairCode": pairCode,
                "pairBucket": pairBucket,
                "pairDTag": ch.dTag,
                "pairPubKeyHex": ch.pubKeyHex,
                "defaultRelays": NostrEvent.defaultRelays,
                "vaultEventJSON": String(decoding: try JSONEncoder().encode(vaultEvent), as: UTF8.self),
                "pairEventJSON": String(decoding: try JSONEncoder().encode(pairEvent), as: UTF8.self)
            ]
            let data = try JSONSerialization.data(withJSONObject: fixture, options: [.sortedKeys])
            try data.write(to: URL(fileURLWithPath: outPath))
        }

        if let inPath = envVars["MAGIC_INTEROP_IN"], !inPath.isEmpty {
            let raw = try Data(contentsOf: URL(fileURLWithPath: inPath))
            let obj = try #require(JSONSerialization.jsonObject(with: raw) as? [String: Any])
            let secret = try #require(obj["vaultSecret"] as? String)
            let eventJSON = try #require(obj["jsEventJSON"] as? String)
            let keys = try #require(MagicVaultKeys(vaultSecret: secret))
            let event = try JSONDecoder().decode(NostrEvent.self, from: Data(eventJSON.utf8))
            #expect(event.pubkey == keys.nostrPubKeyHex)
            #expect(event.verifySignature())
            let opened = try DailyReadingCompactDelta.openDelta(event.content, keys: keys)
            #expect(opened.deviceLabel == "JSBrowser")
            #expect(opened.aiConfig?.apiKey == "AIzaSyInteropJSToSwiftKey0123456789")
            let syncedProvider = opened.aiConfig.flatMap { AIProviderKind.fromSyncString($0.provider) }
            #expect(syncedProvider == .googleGemini)
            #expect(opened.readingProgress.first(where: { $0.dayNumber == 3 })?.personalReflection == "JS to Swift round-trip!")
        }
    }

    @Test("AIProviderKind.fromSyncString accepts both Swift snake_case and PWA camelCase")
    func aiProviderFromSyncString() {
        #expect(AIProviderKind.fromSyncString("google_gemini") == .googleGemini)
        #expect(AIProviderKind.fromSyncString("googleGemini") == .googleGemini)
        #expect(AIProviderKind.fromSyncString("GOOGLE_GEMINI") == .googleGemini)
        #expect(AIProviderKind.fromSyncString("  gemini ") == .googleGemini)
        #expect(AIProviderKind.fromSyncString("openai_compatible") == .openAICompatible)
        #expect(AIProviderKind.fromSyncString("openAICompatible") == .openAICompatible)
        #expect(AIProviderKind.fromSyncString("groq") == .openAICompatible)
        #expect(AIProviderKind.fromSyncString("openai") == .openAICompatible)
        #expect(AIProviderKind.fromSyncString("unknown_provider") == nil)
        #expect(AIProviderKind.fromSyncString("") == nil)
    }
}
