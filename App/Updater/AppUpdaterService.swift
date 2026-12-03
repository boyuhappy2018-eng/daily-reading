import Foundation
import Observation
#if os(macOS)
import AppKit
#endif

public struct RemoteAppUpdateManifest: Codable, Hashable, Sendable {
    public let version: String
    public let buildNumber: Int
    public let commitSHA: String
    public let publishedAt: String
    public let notes: String
}

@Observable
@MainActor
public final class AppUpdaterService {
    public static let shared = AppUpdaterService()

    public var githubToken: String {
        didSet {
            UserDefaults.standard.set(githubToken, forKey: tokenDefaultsKey)
        }
    }

    public var isChecking: Bool = false
    public var isDownloading: Bool = false
    public var availableManifest: RemoteAppUpdateManifest? = nil
    public var dmgAssetAPIURL: URL? = nil
    public var dmgBrowserDownloadURL: URL? = nil
    public var statusMessage: String? = nil
    public var updateIsNewer: Bool = false

    private let tokenDefaultsKey = "DailyReading.githubUpdateToken.v1"
    private let releaseAPIEndpoint = "https://api.github.com/repos/boyuhappy2018-eng/daily-reading/releases/tags/latest-macos-dmg"

    private init() {
        self.githubToken = UserDefaults.standard.string(forKey: tokenDefaultsKey) ?? ""
    }

    public var currentVersionString: String {
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = currentBuildNumber
        return "v\(shortVersion) (Build #\(build))"
    }

    public var currentBuildNumber: Int {
        let raw = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return Int(raw) ?? 1
    }

    public func checkForUpdates() async {
        isChecking = true
        statusMessage = nil
        defer { isChecking = false }

        guard let url = URL(string: releaseAPIEndpoint) else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let cleanToken = githubToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanToken.isEmpty {
            request.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse {
                if http.statusCode == 404 || http.statusCode == 401 || http.statusCode == 403 {
                    statusMessage = "Repository is private or token unauthorized (HTTP \(http.statusCode)). Paste a read-only GitHub token once above, or set the repo public on GitHub for zero-token updates."
                    return
                }
                guard (200...299).contains(http.statusCode) else {
                    statusMessage = "Update check failed with HTTP \(http.statusCode)."
                    return
                }
            }

            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let assets = root["assets"] as? [[String: Any]] else {
                statusMessage = "Could not parse release metadata."
                return
            }

            let manifestAsset = assets.first { ($0["name"] as? String) == "update-manifest.json" }
            let dmgAsset = assets.first { ($0["name"] as? String) == "DailyReading-macOS.dmg" }

            self.dmgAssetAPIURL = (dmgAsset?["url"] as? String).flatMap(URL.init(string:))
            self.dmgBrowserDownloadURL = (dmgAsset?["browser_download_url"] as? String).flatMap(URL.init(string:))

            if let manifestAsset,
               let downloadURLString = cleanToken.isEmpty
                   ? (manifestAsset["browser_download_url"] as? String ?? manifestAsset["url"] as? String)
                   : (manifestAsset["url"] as? String),
               let manifestURL = URL(string: downloadURLString) {
                var mReq = URLRequest(url: manifestURL)
                mReq.timeoutInterval = 30
                mReq.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
                if !cleanToken.isEmpty {
                    mReq.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
                }
                let (mData, _) = try await URLSession.shared.data(for: mReq)
                let decoded = try JSONDecoder().decode(RemoteAppUpdateManifest.self, from: mData)
                self.availableManifest = decoded
                self.updateIsNewer = decoded.buildNumber > currentBuildNumber

                if decoded.buildNumber > currentBuildNumber {
                    statusMessage = "Update ready: v\(decoded.version) (Build #\(decoded.buildNumber)) — \(decoded.notes)"
                } else {
                    statusMessage = "You are on the latest release (Build #\(currentBuildNumber), remote Build #\(decoded.buildNumber))."
                }
            } else if dmgAsset != nil {
                self.updateIsNewer = true
                statusMessage = "Latest DailyReading-macOS.dmg found on GitHub Releases. Click Download & Mount Update below."
            } else {
                statusMessage = "No macOS release asset found yet."
            }
        } catch {
            statusMessage = "Update check error: \(error.localizedDescription)"
        }
    }

    public func downloadAndMountUpdate() async {
        #if os(macOS)
        let cleanToken = githubToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let targetURL = cleanToken.isEmpty
            ? (dmgBrowserDownloadURL ?? dmgAssetAPIURL)
            : (dmgAssetAPIURL ?? dmgBrowserDownloadURL) else {
            statusMessage = "Check for updates first to locate the latest installer."
            return
        }

        isDownloading = true
        statusMessage = "Downloading latest DailyReading-macOS.dmg inside app..."
        defer { isDownloading = false }

        var request = URLRequest(url: targetURL)
        request.timeoutInterval = 180
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        if !cleanToken.isEmpty {
            request.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (tempDownloadedURL, response) = try await URLSession.shared.download(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                statusMessage = "Download failed (HTTP \(http.statusCode)). Verify your token or repo visibility."
                return
            }

            let cachesDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let destinationURL = cachesDir.appendingPathComponent("DailyReading-macOS-Latest.dmg")
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.moveItem(at: tempDownloadedURL, to: destinationURL)

            NSWorkspace.shared.open(destinationURL)
            statusMessage = "Mounted DailyReading-macOS-Latest.dmg in Finder! Drag DailyReading.app onto Applications to finish upgrading."
        } catch {
            statusMessage = "Download failed: \(error.localizedDescription)"
        }
        #else
        statusMessage = "In-app DMG updates apply to macOS only."
        #endif
    }
}
