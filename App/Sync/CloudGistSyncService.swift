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
