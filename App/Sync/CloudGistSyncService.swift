import Foundation
import Observation
import Security

enum ReadingSecrets {
    private static func query(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Bundle.main.bundleIdentifier ?? "DailyReading",
         kSecAttrAccount as String: name]
    }

    static func read(_ name: String) -> String? {
        var q = query(name)
        q[kSecReturnData as String] = true
        var value: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &value) == errSecSuccess,
              let bytes = value as? Data else { return nil }
        return String(data: bytes, encoding: .utf8)
    }

    static func save(_ secret: String, as name: String) -> Bool {
        let q = query(name)
        if secret.isEmpty {
            let status = SecItemDelete(q as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let attrs = [kSecValueData as String: Data(secret.utf8)]
        let status = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        var item = q
        item[kSecValueData as String] = Data(secret.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}

import DailyReadingCore

@MainActor
@Observable
public final class CloudGistSyncService {
    public static let shared = CloudGistSyncService()

    public var githubToken: String {
        didSet {
            if ReadingSecrets.save(githubToken, as: tokenDefaultsKey) {
                UserDefaults.standard.removeObject(forKey: tokenDefaultsKey)
            } else { statusMessage = "Keychain unavailable. Token change is temporary." }
        }
    }

    public var gistId: String {
        didSet {
            UserDefaults.standard.set(gistId, forKey: gistIdDefaultsKey)
        }
    }

    public var isSyncing: Bool = false
    public var lastSyncedAt: Date? = nil
    public var lastSyncedDevice: String? = nil
    public var statusMessage: String = "Not connected yet — paste a GitHub token once to enable automatic cloud sync."
    public var lastError: String? = nil

    private let tokenDefaultsKey = "DailyReading.cloudSync.githubToken.v1"
    private let gistIdDefaultsKey = "DailyReading.cloudSync.gistId.v1"
    private let syncFilename = "daily-reading-sync.json"

    private weak var attachedStore: CurriculumStore?
    private var debounceTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?

    public var isConfigured: Bool {
        !githubToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !gistId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private init() {
        let legacy = UserDefaults.standard.string(forKey: tokenDefaultsKey)
        let token = ReadingSecrets.read(tokenDefaultsKey) ?? legacy ?? ""
        self.githubToken = token
        if legacy != nil && ReadingSecrets.save(token, as: tokenDefaultsKey) {
            UserDefaults.standard.removeObject(forKey: tokenDefaultsKey)
        }
        self.gistId = UserDefaults.standard.string(forKey: gistIdDefaultsKey) ?? ""
        if isConfigured {
            self.statusMessage = "Auto Cloud Sync armed (syncs automatically on open & changes)."
        }
    }

    public func attach(store: CurriculumStore) {
        self.attachedStore = store
        store.onLocalDataMutated = { [weak self] in
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedSync()
            }
        }
        startBackgroundPoller()
        if isConfigured {
            Task {
                await syncNow(reason: "launch")
            }
        }
    }

    public func scheduleDebouncedSync() {
        guard isConfigured else { return }
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            await self?.syncNow(reason: "auto-change")
        }
    }

    private func startBackgroundPoller() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(90))
                guard !Task.isCancelled else { break }
                if let self, self.isConfigured, !self.isSyncing {
                    await self.syncNow(reason: "periodic")
                }
            }
        }
    }

    public func createPrivateGistAndConnect() async {
        guard let store = attachedStore else { return }
        let cleanToken = githubToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else {
            lastError = "Paste a GitHub Personal Access Token (with 'gist' scope) first."
            return
        }

        isSyncing = true
        lastError = nil
        statusMessage = "Creating your private cloud sync Gist..."
        defer { isSyncing = false }

        do {
            let envelope = store.buildSyncEnvelope()
            let jsonData = try DailyReadingSyncCoder.makeEncoder().encode(envelope)
            let jsonString = String(decoding: jsonData, as: UTF8.self)

            let payload: [String: Any] = [
                "description": "Daily Reading — Private Cross-Device Sync Vault (No API Keys Stored)",
                "public": false,
                "files": [
                    syncFilename: [
                        "content": jsonString
                    ]
                ]
            ]

            var req = URLRequest(url: URL(string: "https://api.github.com/gists")!)
            req.httpMethod = "POST"
            req.timeoutInterval = 30
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: payload)

            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let errText = String(decoding: data, as: UTF8.self)
                throw NSError(domain: "CloudGistSync", code: http.statusCode, userInfo: [
                    NSLocalizedDescriptionKey: "GitHub API HTTP \(http.statusCode): \(errText.prefix(200))"
                ])
            }

            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let createdId = root["id"] as? String, !createdId.isEmpty else {
                throw NSError(domain: "CloudGistSync", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "GitHub did not return a Gist ID."
                ])
            }

            self.gistId = createdId
            self.lastSyncedAt = Date()
            self.lastSyncedDevice = envelope.deviceLabel
            self.statusMessage = "Connected! Private Gist \(createdId.prefix(8))… created & auto-syncing."
        } catch {
            self.lastError = error.localizedDescription
            self.statusMessage = "Cloud setup failed."
        }
    }

    public func syncNow(reason: String = "manual") async {
        guard let store = attachedStore else { return }
        let cleanToken = githubToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanGistId = gistId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty, !cleanGistId.isEmpty else { return }
        guard !isSyncing else { return }

        isSyncing = true
        lastError = nil
        defer { isSyncing = false }

        do {
            // 1. Pull remote Gist
            let remoteEnvelope = try await fetchRemoteEnvelope(gistId: cleanGistId, token: cleanToken)

            // 2. Build local envelope & conflict-free merge
            let localEnvelope = store.buildSyncEnvelope()
            try DailyReadingSyncCoder.validate(remoteEnvelope, against: localEnvelope)
            let merged = DailyReadingSyncMerger.merge(local: localEnvelope, remote: remoteEnvelope, deviceLabel: localEnvelope.deviceLabel)
            guard store.applyMergedSyncEnvelope(merged) else { throw CocoaError(.fileWriteUnknown) }
            self.lastSyncedDevice = remoteEnvelope.deviceLabel

            // 3. Push merged state back to private Gist
            try await pushEnvelope(merged, gistId: cleanGistId, token: cleanToken)

            self.lastSyncedAt = Date()
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm:ss"
            self.statusMessage = "Auto-synced (\(reason)) at \(formatter.string(from: Date()))"
        } catch {
            self.lastError = error.localizedDescription
            self.statusMessage = "Sync paused: \(error.localizedDescription)"
        }
    }

    private func fetchRemoteEnvelope(gistId: String, token: String) async throws -> DailyReadingSyncEnvelope {
        guard let url = URL(string: "https://api.github.com/gists/\(gistId)") else { throw CocoaError(.fileReadCorruptFile) }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 25
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let errText = String(decoding: data, as: UTF8.self)
            throw NSError(domain: "CloudGistSync", code: http.statusCode, userInfo: [
                NSLocalizedDescriptionKey: "GitHub Pull HTTP \(http.statusCode): \(errText.prefix(180))"
            ])
        }

        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = root["files"] as? [String: Any],
              let fileObj = files[syncFilename] as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let contentString: String
        if let truncated = fileObj["truncated"] as? Bool, truncated,
           let rawURLStr = fileObj["raw_url"] as? String,
           let rawURL = URL(string: rawURLStr), rawURL.scheme == "https", rawURL.host == "gist.githubusercontent.com" {
            var rawReq = URLRequest(url: rawURL)
            rawReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (rawData, rawResponse) = try await URLSession.shared.data(for: rawReq)
            guard (rawResponse as? HTTPURLResponse)?.statusCode == 200 else { throw CocoaError(.fileReadCorruptFile) }
            contentString = String(decoding: rawData, as: UTF8.self)
        } else if fileObj["truncated"] as? Bool != true, let direct = fileObj["content"] as? String {
            contentString = direct
        } else {
            throw CocoaError(.fileReadCorruptFile)
        }

        guard let payloadData = contentString.data(using: .utf8) else { throw CocoaError(.fileReadCorruptFile) }
        return try DailyReadingSyncCoder.makeDecoder().decode(DailyReadingSyncEnvelope.self, from: payloadData)
    }

    private func pushEnvelope(_ envelope: DailyReadingSyncEnvelope, gistId: String, token: String) async throws {
        guard let url = URL(string: "https://api.github.com/gists/\(gistId)") else { return }
        let jsonData = try DailyReadingSyncCoder.makeEncoder().encode(envelope)
        let jsonString = String(decoding: jsonData, as: UTF8.self)

        let body: [String: Any] = [
            "files": [
                syncFilename: [
                    "content": jsonString
                ]
            ]
        ]

        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        req.timeoutInterval = 30
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let errText = String(decoding: data, as: UTF8.self)
            throw NSError(domain: "CloudGistSync", code: http.statusCode, userInfo: [
                NSLocalizedDescriptionKey: "GitHub Push HTTP \(http.statusCode): \(errText.prefix(180))"
            ])
        }
    }
}

// MARK: - Zero-Account Magic Cloud Sync (E2E AES-256-GCM over Nostr NIP-78 Relays)

@MainActor
@Observable
public final class MagicCloudSyncService {
    public static let shared = MagicCloudSyncService()
    public static let publicPWABaseURL = "https://boyuhappy2018-eng.github.io/daily-reading/"

    public var vaultSecret: String {
        didSet {
            if vaultSecret.isEmpty {
                _ = ReadingSecrets.save("", as: vaultSecretKey)
                UserDefaults.standard.removeObject(forKey: vaultSecretFallbackKey)
            } else if ReadingSecrets.save(vaultSecret, as: vaultSecretKey) {
                UserDefaults.standard.removeObject(forKey: vaultSecretFallbackKey)
            } else {
                UserDefaults.standard.set(vaultSecret, forKey: vaultSecretFallbackKey)
            }
        }
    }

    public var syncAIConfig: Bool {
        didSet {
            UserDefaults.standard.set(syncAIConfig, forKey: syncAIConfigKey)
        }
    }

    public var pairedDeviceName: String? {
        didSet {
            if let pairedDeviceName, !pairedDeviceName.isEmpty {
                UserDefaults.standard.set(pairedDeviceName, forKey: pairedDeviceNameKey)
            } else {
                UserDefaults.standard.removeObject(forKey: pairedDeviceNameKey)
            }
        }
    }

    public var activePairingCode: String = ""
    public var pairingCodeExpiresAt: Date? = nil
    public var isPublishingPairing: Bool = false
    public var isRedeemingPairing: Bool = false
    public var isSyncing: Bool = false
    public var lastSyncedAt: Date? = nil
    public var lastSyncedDevice: String? = nil
    public var connectedRelaysCount: Int = 0
    public var statusMessage: String = "One tap to turn on free, forever, zero-account encrypted sync."
    public var lastError: String? = nil

    private let vaultSecretKey = "DailyReading.magicSync.vaultSecret.v1"
    private let vaultSecretFallbackKey = "DailyReading.magicSync.vaultSecretFallback.v1"
    private let syncAIConfigKey = "DailyReading.magicSync.syncAIConfig.v1"
    private let pairedDeviceNameKey = "DailyReading.magicSync.pairedDeviceName.v1"

    private weak var attachedStore: CurriculumStore?
    private var debounceTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?

    public var isEnabled: Bool {
        MagicVaultKeys(vaultSecret: vaultSecret) != nil
    }

    public var activeKeys: MagicVaultKeys? {
        MagicVaultKeys(vaultSecret: vaultSecret)
    }

    public var formattedPairingCode: String {
        MagicPairingCode.format(activePairingCode)
    }

    public var localDeviceName: String {
        #if os(macOS)
        return Host.current().localizedName ?? "Mac"
        #else
        return "iPhone / iPad"
        #endif
    }

    private init() {
        let fromKeychain = ReadingSecrets.read(vaultSecretKey)
        let fromFallback = UserDefaults.standard.string(forKey: vaultSecretFallbackKey)
        let resolvedSecret = (fromKeychain?.isEmpty == false ? fromKeychain : fromFallback) ?? ""
        self.vaultSecret = resolvedSecret
        if UserDefaults.standard.object(forKey: syncAIConfigKey) == nil {
            self.syncAIConfig = true
        } else {
            self.syncAIConfig = UserDefaults.standard.bool(forKey: syncAIConfigKey)
        }
        self.pairedDeviceName = UserDefaults.standard.string(forKey: pairedDeviceNameKey)
        if MagicVaultKeys(vaultSecret: resolvedSecret) != nil {
            self.statusMessage = "Instant Cloud Sync is ON (end-to-end encrypted)."
        }
    }

    public func attach(store: CurriculumStore) {
        self.attachedStore = store

        // Chain onto existing mutation hook so legacy GitHub Gist sync stays active too
        let previousLocalMutation = store.onLocalDataMutated
        store.onLocalDataMutated = { [weak self] in
            previousLocalMutation?()
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedSync()
            }
        }

        let previousAIMutation = store.onAIConfigMutated
        store.onAIConfigMutated = { [weak self] in
            previousAIMutation?()
            Task { @MainActor [weak self] in
                guard let self, self.syncAIConfig else { return }
                self.scheduleDebouncedSync()
            }
        }

        startBackgroundPoller()

        if let keys = activeKeys {
            #if os(macOS)
            LanSyncServer.shared.start(store: store, persistentToken: keys.persistentLanToken)
            #endif
            Task {
                await syncNow(reason: "launch")
            }
        }
    }

    public func scheduleDebouncedSync() {
        guard isEnabled else { return }
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            await self?.syncNow(reason: "auto")
        }
    }

    private func startBackgroundPoller() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(45))
                guard !Task.isCancelled else { break }
                if let self, self.isEnabled, !self.isSyncing {
                    await self.syncNow(reason: "background")
                }
            }
        }
    }

    public func magicQRPairingURL() -> String {
        guard !vaultSecret.isEmpty else { return Self.publicPWABaseURL }
        return "\(Self.publicPWABaseURL)#magic=\(vaultSecret)"
    }

    public func enableInstantSyncAndPair() async {
        guard let store = attachedStore else { return }
        lastError = nil
        if activeKeys == nil {
            let fresh = MagicVaultKeys.generateSecret()
            self.vaultSecret = fresh
        }
        guard let keys = activeKeys else {
            lastError = "Could not create encryption keys on this device."
            statusMessage = "Sync setup failed."
            return
        }
        #if os(macOS)
        LanSyncServer.shared.start(store: store, persistentToken: keys.persistentLanToken)
        #endif
        statusMessage = "Activating your encrypted cloud vault..."
        await syncNow(reason: "setup")
        await generateAndPublishPairingCode()
    }

    public func generateAndPublishPairingCode() async {
        guard let store = attachedStore, let keys = activeKeys else {
            lastError = "Turn on Instant Sync first."
            return
        }
        guard !isPublishingPairing else { return }
        isPublishingPairing = true
        lastError = nil
        defer { isPublishingPairing = false }

        let code = MagicPairingCode.generateSixDigitCode()
        statusMessage = "Refreshing pairing code…"
        let now = Int64(Date().timeIntervalSince1970)
        let bucket = MagicPairingCode.currentBucket(unixSeconds: now)
        guard let channel = MagicPairingCode.deriveChannel(code: code, bucket: bucket) else {
            lastError = "Could not generate pairing channel."
            return
        }

        let lan = LanSyncServer.shared
        let bundle = MagicPairingBundle(
            v: 1,
            vaultSecret: keys.vaultSecret,
            deviceName: localDeviceName,
            lanURL: lan.isRunning ? lan.baseURLString : nil,
            lanToken: lan.isRunning ? keys.persistentLanToken : nil,
            aiConfig: syncAIConfig ? store.buildSyncedAIConfig() : nil,
            createdAtISO: DailyReadingSyncCoder.isoString(from: Date())
        )

        do {
            let bundleData = try JSONEncoder().encode(bundle)
            let encrypted = try MagicAESGCM.sealBase64(plaintext: bundleData, key32: channel.aesKey)
            let tags = [
                ["d", channel.dTag],
                ["expiration", String(now + 600)]
            ]
            guard let event = NostrEvent.signAndBuild(
                privateKey32: channel.privKey,
                kind: 30078,
                tags: tags,
                content: encrypted,
                createdAt: now
            ) else {
                throw MagicCryptoError.invalidKey
            }

            var outcome = await Self.publishToRelays(
                event: event,
                signingKey32: channel.privKey,
                relays: NostrEvent.defaultRelays
            )
            if outcome.okCount == 0 {
                try? await Task.sleep(for: .milliseconds(400))
                outcome = await Self.publishToRelays(
                    event: event,
                    signingKey32: channel.privKey,
                    relays: NostrEvent.defaultRelays
                )
            }
            connectedRelaysCount = max(connectedRelaysCount, outcome.okCount)
            if outcome.okCount > 0 {
                activePairingCode = code
                pairingCodeExpiresAt = Date(timeIntervalSince1970: Double((bucket + 2) * 300))
                lastError = nil
                statusMessage = "Ready! Enter \(MagicPairingCode.format(code)) on your iPhone/iPad (synced to \(outcome.okCount) relays)."
            } else {
                lastError = outcome.failureSummary ?? "Could not reach sync relays. Check Wi-Fi / VPN and try again."
                statusMessage = "Pairing code could not be published."
            }
        } catch {
            lastError = error.localizedDescription
            statusMessage = "Could not prepare pairing code."
        }
    }

    @discardableResult
    public func redeemPairingCode(_ rawCode: String) async -> Bool {
        guard let store = attachedStore else { return false }
        guard let clean = MagicPairingCode.normalize(rawCode) else {
            lastError = "Enter all 6 digits shown on your other device."
            return false
        }
        guard !isRedeemingPairing else { return false }
        isRedeemingPairing = true
        lastError = nil
        statusMessage = "Linking with code \(MagicPairingCode.format(clean))..."
        defer { isRedeemingPairing = false }

        let nowBucket = MagicPairingCode.currentBucket()
        let candidates = [nowBucket, nowBucket - 1].compactMap {
            MagicPairingCode.deriveChannel(code: clean, bucket: $0)
        }

        var newestBundle: (bundle: MagicPairingBundle, createdAt: Int64)? = nil
        for ch in candidates {
            let events = await Self.fetchFromRelays(
                pubKeyHex: ch.pubKeyHex,
                dTag: ch.dTag,
                signingKey32: ch.privKey,
                relays: NostrEvent.defaultRelays
            )
            for evt in events where evt.verifySignature() {
                if let plain = try? MagicAESGCM.openBase64(evt.content, key32: ch.aesKey),
                   let bundle = try? JSONDecoder().decode(MagicPairingBundle.self, from: plain),
                   MagicVaultKeys(vaultSecret: bundle.vaultSecret) != nil {
                    if newestBundle == nil || evt.created_at > newestBundle!.createdAt {
                        newestBundle = (bundle, evt.created_at)
                    }
                }
            }
            if newestBundle != nil { break }
        }

        guard let found = newestBundle?.bundle else {
            lastError = "No active device matched code \(MagicPairingCode.format(clean)). Tap New Code on your other device and retry."
            statusMessage = "Code not found or expired."
            return false
        }

        self.vaultSecret = found.vaultSecret
        self.pairedDeviceName = found.deviceName
        self.lastSyncedDevice = found.deviceName
        if self.syncAIConfig, let remoteAI = found.aiConfig {
            _ = store.applyRemoteAIConfigIfNewer(remoteAI)
        }
        #if os(macOS)
        if let keys = activeKeys {
            LanSyncServer.shared.start(store: store, persistentToken: keys.persistentLanToken)
        }
        #endif
        await syncNow(reason: "paired")
        statusMessage = "Linked with \(found.deviceName)! All future syncs happen automatically."
        return true
    }

    public func syncNow(reason: String = "manual") async {
        guard let store = attachedStore, let keys = activeKeys else { return }
        guard !isSyncing else { return }

        isSyncing = true
        lastError = nil
        defer { isSyncing = false }

        // 1. Pull latest encrypted vault event across public relays in parallel
        let remoteEvents = await Self.fetchFromRelays(
            pubKeyHex: keys.nostrPubKeyHex,
            dTag: NostrEvent.vaultDTag,
            signingKey32: keys.nostrPrivKey,
            relays: NostrEvent.defaultRelays
        )
        let sortedEvents = remoteEvents
            .filter { $0.verifySignature() }
            .sorted { $0.created_at > $1.created_at }

        var remoteDelta: DailyReadingCompactDelta? = nil
        for evt in sortedEvents {
            if let decoded = try? DailyReadingCompactDelta.openDelta(evt.content, keys: keys) {
                remoteDelta = decoded
                break
            }
        }

        // 2. Merge conflict-free if a remote snapshot exists
        let localEnvelope = store.buildSyncEnvelope()
        let mergedEnvelope: DailyReadingSyncEnvelope
        var appliedAI = false
        if let remoteDelta {
            let unpacked = remoteDelta.unpack(onto: localEnvelope)
            if (try? DailyReadingSyncCoder.validate(unpacked.envelope, against: localEnvelope)) != nil {
                mergedEnvelope = DailyReadingSyncMerger.merge(
                    local: localEnvelope,
                    remote: unpacked.envelope,
                    deviceLabel: localEnvelope.deviceLabel
                )
                _ = store.applyMergedSyncEnvelope(mergedEnvelope)
                self.lastSyncedDevice = remoteDelta.deviceLabel
            } else {
                mergedEnvelope = localEnvelope
            }
            if syncAIConfig, let remoteAI = unpacked.aiConfig {
                appliedAI = store.applyRemoteAIConfigIfNewer(remoteAI)
            }
        } else {
            mergedEnvelope = localEnvelope
        }

        // 3. Seal compact delta (+ encrypted AI config when enabled) and publish
        let outgoingAI = syncAIConfig ? store.buildSyncedAIConfig() : nil
        let outgoingDelta = DailyReadingCompactDelta.pack(envelope: mergedEnvelope, aiConfig: outgoingAI)

        do {
            let sealed = try DailyReadingCompactDelta.sealDelta(outgoingDelta, keys: keys)
            guard let event = NostrEvent.signAndBuild(
                privateKey32: keys.nostrPrivKey,
                kind: 30078,
                tags: [["d", NostrEvent.vaultDTag]],
                content: sealed,
                createdAt: Int64(Date().timeIntervalSince1970)
            ) else {
                throw MagicCryptoError.invalidKey
            }
            let outcome = await Self.publishToRelays(
                event: event,
                signingKey32: keys.nostrPrivKey,
                relays: NostrEvent.defaultRelays
            )
            connectedRelaysCount = outcome.okCount
            if outcome.okCount > 0 {
                lastSyncedAt = Date()
                let formatter = DateFormatter()
                formatter.dateFormat = "HH:mm:ss"
                let aiSuffix = appliedAI ? " · AI synced" : ""
                statusMessage = "Synced (\(outcome.okCount) relays) at \(formatter.string(from: Date()))\(aiSuffix)"
            } else {
                lastError = outcome.failureSummary ?? "Offline or relays unreachable — changes stay safe locally and will sync automatically."
                statusMessage = "Waiting for connection…"
            }
        } catch {
            lastError = error.localizedDescription
            statusMessage = "Sync paused: \(error.localizedDescription)"
        }
    }

    public func disableInstantSync() {
        debounceTask?.cancel()
        vaultSecret = ""
        activePairingCode = ""
        pairingCodeExpiresAt = nil
        pairedDeviceName = nil
        lastSyncedAt = nil
        connectedRelaysCount = 0
        lastError = nil
        statusMessage = "Instant Cloud Sync turned off. Local data is untouched."
    }

    // MARK: - Parallel Nostr WebSocket Relay Helpers (Ephemeral URLSession, NIP-42 AUTH & Fast Quorum)

    private struct RelayPublishResult: Sendable {
        let relay: String
        let ok: Bool
        let reason: String?
    }

    private struct RelayBatchOutcome: Sendable {
        let okCount: Int
        let failureSummary: String?
    }

    private enum RelayGroupItem: Sendable {
        case result(RelayPublishResult)
        case graceTimeout
    }

    private enum FetchGroupItem: Sendable {
        case batch([NostrEvent])
        case graceTimeout
    }

    private nonisolated static func makeEphemeralSession(timeoutSeconds: TimeInterval) -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.waitsForConnectivity = false
        cfg.timeoutIntervalForRequest = timeoutSeconds
        cfg.timeoutIntervalForResource = timeoutSeconds + 2
        return URLSession(configuration: cfg)
    }

    private nonisolated static func publishToRelays(
        event: NostrEvent,
        signingKey32: Data?,
        relays: [String]
    ) async -> RelayBatchOutcome {
        guard let eventJSON = event.encodeWireJSON() else {
            return RelayBatchOutcome(okCount: 0, failureSummary: "Could not encode sync packet.")
        }
        let messageText = "[\"EVENT\",\(eventJSON)]"
        let targetId = event.id

        return await withTaskGroup(of: RelayGroupItem.self) { group in
            for relay in relays {
                group.addTask {
                    let res = await publishSingleRelay(
                        relay: relay,
                        messageText: messageText,
                        eventId: targetId,
                        signingKey32: signingKey32
                    )
                    return .result(res)
                }
            }
            var okCount = 0
            var completedRelays = 0
            var graceStarted = false
            var reasons: [String] = []

            for await item in group {
                switch item {
                case .result(let res):
                    completedRelays += 1
                    if res.ok {
                        okCount += 1
                        if okCount >= 3 {
                            group.cancelAll()
                            return RelayBatchOutcome(okCount: okCount, failureSummary: nil)
                        }
                        if okCount == 1 && !graceStarted {
                            graceStarted = true
                            group.addTask {
                                try? await Task.sleep(for: .milliseconds(900))
                                return .graceTimeout
                            }
                        }
                    } else if let r = res.reason?.trimmingCharacters(in: .whitespacesAndNewlines),
                              !r.isEmpty,
                              !reasons.contains(r),
                              reasons.count < 2 {
                        reasons.append(r)
                    }
                    if completedRelays >= relays.count {
                        group.cancelAll()
                        return RelayBatchOutcome(
                            okCount: okCount,
                            failureSummary: okCount == 0 ? (reasons.isEmpty ? nil : reasons.joined(separator: " | ")) : nil
                        )
                    }
                case .graceTimeout:
                    if okCount > 0 {
                        group.cancelAll()
                        return RelayBatchOutcome(okCount: okCount, failureSummary: nil)
                    }
                }
            }
            return RelayBatchOutcome(
                okCount: okCount,
                failureSummary: okCount == 0 ? (reasons.isEmpty ? nil : reasons.joined(separator: " | ")) : nil
            )
        }
    }

    private nonisolated static func publishSingleRelay(
        relay: String,
        messageText: String,
        eventId: String,
        signingKey32: Data?,
        timeoutMs: Int = 10_000
    ) async -> RelayPublishResult {
        guard let url = URL(string: relay) else {
            return RelayPublishResult(relay: relay, ok: false, reason: "Invalid relay URL")
        }
        let session = makeEphemeralSession(timeoutSeconds: TimeInterval(timeoutMs) / 1000.0)
        let ws = session.webSocketTask(with: url)
        let timeoutTask = Task {
            try? await Task.sleep(for: .milliseconds(timeoutMs))
            ws.cancel(with: .goingAway, reason: nil)
        }
        defer {
            timeoutTask.cancel()
            ws.cancel(with: .normalClosure, reason: nil)
            session.invalidateAndCancel()
        }

        ws.resume()
        var sentAuth = false
        var retriedAfterAuth = false
        do {
            try await ws.send(.string(messageText))
            for _ in 0..<16 {
                let msg = try await ws.receive()
                let text: String
                switch msg {
                case .string(let s): text = s
                case .data(let d): text = String(decoding: d, as: UTF8.self)
                @unknown default: continue
                }
                guard let data = text.data(using: .utf8),
                      let arr = try? JSONSerialization.jsonObject(with: data) as? [Any],
                      let kind = arr.first as? String else {
                    continue
                }
                if kind == "AUTH", arr.count >= 2,
                   let challenge = arr[1] as? String,
                   let sk = signingKey32,
                   !sentAuth,
                   let authEvent = NostrEvent.makeAuthEvent(privateKey32: sk, relay: relay, challenge: challenge),
                   let authJSON = authEvent.encodeWireJSON() {
                    sentAuth = true
                    try? await ws.send(.string("[\"AUTH\",\(authJSON)]"))
                } else if kind == "OK", arr.count >= 3,
                          (arr[1] as? String) == eventId {
                    if (arr[2] as? Bool) == true {
                        return RelayPublishResult(relay: relay, ok: true, reason: nil)
                    }
                    let reason = (arr.count >= 4 ? (arr[3] as? String) : nil) ?? "rejected"
                    if reason.lowercased().contains("auth-required"), !retriedAfterAuth {
                        retriedAfterAuth = true
                        try? await Task.sleep(for: .milliseconds(250))
                        try? await ws.send(.string(messageText))
                        continue
                    }
                    return RelayPublishResult(relay: relay, ok: false, reason: reason)
                } else if kind == "NOTICE" {
                    continue
                }
            }
        } catch {
            return RelayPublishResult(relay: relay, ok: false, reason: error.localizedDescription)
        }
        return RelayPublishResult(relay: relay, ok: false, reason: "No confirmation received")
    }

    private nonisolated static func fetchFromRelays(
        pubKeyHex: String,
        dTag: String,
        signingKey32: Data?,
        relays: [String]
    ) async -> [NostrEvent] {
        await withTaskGroup(of: FetchGroupItem.self) { group in
            for relay in relays {
                group.addTask {
                    let batch = await fetchSingleRelay(
                        relay: relay,
                        pubKeyHex: pubKeyHex,
                        dTag: dTag,
                        signingKey32: signingKey32
                    )
                    return .batch(batch)
                }
            }
            var all: [NostrEvent] = []
            var completedRelays = 0
            var graceStarted = false
            for await item in group {
                switch item {
                case .batch(let batch):
                    completedRelays += 1
                    if !batch.isEmpty {
                        all.append(contentsOf: batch)
                        if !graceStarted {
                            graceStarted = true
                            group.addTask {
                                try? await Task.sleep(for: .milliseconds(900))
                                return .graceTimeout
                            }
                        }
                    }
                    if completedRelays >= relays.count {
                        group.cancelAll()
                        return all
                    }
                case .graceTimeout:
                    if !all.isEmpty {
                        group.cancelAll()
                        return all
                    }
                }
            }
            return all
        }
    }

    private nonisolated static func fetchSingleRelay(
        relay: String,
        pubKeyHex: String,
        dTag: String,
        signingKey32: Data?,
        timeoutMs: Int = 10_000
    ) async -> [NostrEvent] {
        guard let url = URL(string: relay) else { return [] }
        let subId = "dr-\(UUID().uuidString.prefix(8))"
        let reqObj: [Any] = [
            "REQ",
            subId,
            [
                "kinds": [30078],
                "authors": [pubKeyHex],
                "#d": [dTag],
                "limit": 3
            ]
        ]
        guard let reqData = try? JSONSerialization.data(withJSONObject: reqObj),
              let reqText = String(data: reqData, encoding: .utf8) else {
            return []
        }

        let session = makeEphemeralSession(timeoutSeconds: TimeInterval(timeoutMs) / 1000.0)
        let ws = session.webSocketTask(with: url)
        let timeoutTask = Task {
            try? await Task.sleep(for: .milliseconds(timeoutMs))
            ws.cancel(with: .goingAway, reason: nil)
        }
        defer {
            timeoutTask.cancel()
            ws.cancel(with: .normalClosure, reason: nil)
            session.invalidateAndCancel()
        }

        ws.resume()
        var found: [NostrEvent] = []
        var sentAuth = false
        var retriedAfterAuth = false
        do {
            try await ws.send(.string(reqText))
            let decoder = JSONDecoder()
            for _ in 0..<24 {
                let msg = try await ws.receive()
                let text: String
                switch msg {
                case .string(let s): text = s
                case .data(let d): text = String(decoding: d, as: UTF8.self)
                @unknown default: continue
                }
                guard let data = text.data(using: .utf8),
                      let arr = try? JSONSerialization.jsonObject(with: data) as? [Any],
                      let kind = arr.first as? String else {
                    continue
                }
                if kind == "AUTH", arr.count >= 2,
                   let challenge = arr[1] as? String,
                   let sk = signingKey32,
                   !sentAuth,
                   let authEvent = NostrEvent.makeAuthEvent(privateKey32: sk, relay: relay, challenge: challenge),
                   let authJSON = authEvent.encodeWireJSON() {
                    sentAuth = true
                    try? await ws.send(.string("[\"AUTH\",\(authJSON)]"))
                } else if kind == "EVENT", arr.count >= 3,
                   let eventDict = arr[2] as? [String: Any],
                   let eventData = try? JSONSerialization.data(withJSONObject: eventDict),
                   let event = try? decoder.decode(NostrEvent.self, from: eventData) {
                    found.append(event)
                } else if kind == "CLOSED" {
                    let msgReason = (arr.count >= 3 ? (arr[2] as? String) : nil) ?? ""
                    if msgReason.lowercased().contains("auth-required"), !retriedAfterAuth {
                        retriedAfterAuth = true
                        try? await Task.sleep(for: .milliseconds(250))
                        try? await ws.send(.string(reqText))
                        continue
                    }
                    break
                } else if kind == "EOSE" {
                    try? await ws.send(.string("[\"CLOSE\",\"\(subId)\"]"))
                    break
                }
            }
        } catch {
            return found
        }
        return found
    }
}
