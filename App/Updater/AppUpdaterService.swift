import Foundation
import Observation
import DailyReadingCore
#if os(macOS)
import AppKit
#endif

public struct RemoteAppUpdateManifest: Codable, Hashable, Sendable {
    public let version: String
    public let buildNumber: Int
    public let commitSHA: String
    public let publishedAt: String
    public let notes: String
    public let dmgFilename: String?
    public let macZipFilename: String?
    public let iosIpaFilename: String?

    public init(
        version: String,
        buildNumber: Int,
        commitSHA: String,
        publishedAt: String,
        notes: String,
        dmgFilename: String? = nil,
        macZipFilename: String? = nil,
        iosIpaFilename: String? = nil
    ) {
        self.version = version
        self.buildNumber = buildNumber
        self.commitSHA = commitSHA
        self.publishedAt = publishedAt
        self.notes = notes
        self.dmgFilename = dmgFilename
        self.macZipFilename = macZipFilename
        self.iosIpaFilename = iosIpaFilename
    }
}

public enum UpdatePhase: Equatable, Sendable {
    case idle
    case checking
    case available
    case upToDate
    case downloading(Double)
    case extracting
    case installing
    case relaunching
    case failed(String)

    public var isBusy: Bool {
        switch self {
        case .checking, .downloading, .extracting, .installing, .relaunching:
            return true
        default:
            return false
        }
    }
}

#if os(macOS)
public enum LegacySandboxMigrator {
    private static let legacyBundleID = "com.dailyreading.app"
    private static let migratedKeys = [
        "DailyReading.aiConfiguration.v1",
        "DailyReading.cloudSync.gistId.v1",
        "DailyReading.githubUpdateToken.v1",
        "DailyReading.readerPreferences.v1",
        "DailyReading.scholarMemory.v1",
        "DailyReading.seminarHistoryByDay.v1",
        "DailyReading.lastMutationAtISO.v1",
        "DailyReading.lastResetAtISO.v1",
        "DailyReading.edits",
        "DailyReading.tutorMode"
    ]

    @discardableResult
    public static func migrateIfNeeded(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        destinationAppSupportDir: URL? = DiskSnapshotVault.defaultApplicationSupportDirectory(),
        defaults: UserDefaults = .standard,
        flagKey: String = "DailyReading.didCheckLegacySandboxMigration.v39"
    ) -> Bool {
        guard !defaults.bool(forKey: flagKey) else { return false }
        guard !homeDirectoryURL.path.contains("/Library/Containers/") else { return false }
        defaults.set(true, forKey: flagKey)

        let fm = FileManager.default
        let containerDataDir = homeDirectoryURL
            .appendingPathComponent("Library/Containers/\(legacyBundleID)/Data", isDirectory: true)
        var migratedAnything = false

        // 1. Copy state.json (+ state.bak.json) if the unsandboxed destination does not yet have one.
        let legacyAppSupport = containerDataDir
            .appendingPathComponent("Library/Application Support/DailyReading", isDirectory: true)
        let legacyStateURL = DiskSnapshotVault.stateFileURL(in: legacyAppSupport)
        let legacyBakURL = DiskSnapshotVault.backupFileURL(in: legacyAppSupport)

        if let destDir = destinationAppSupportDir {
            let destStateURL = DiskSnapshotVault.stateFileURL(in: destDir)
            let destBakURL = DiskSnapshotVault.backupFileURL(in: destDir)
            if fm.fileExists(atPath: legacyStateURL.path), !fm.fileExists(atPath: destStateURL.path) {
                do {
                    try fm.createDirectory(at: destDir, withIntermediateDirectories: true)
                    try fm.copyItem(at: legacyStateURL, to: destStateURL)
                    if fm.fileExists(atPath: legacyBakURL.path), !fm.fileExists(atPath: destBakURL.path) {
                        try? fm.copyItem(at: legacyBakURL, to: destBakURL)
                    }
                    migratedAnything = true
                } catch {
                    // Best-effort copy; store will continue cleanly even if container is unreadable.
                }
            }
        }

        // 2. Copy missing UserDefaults keys from legacy sandbox plist.
        let legacyPlistURL = containerDataDir
            .appendingPathComponent("Library/Preferences/\(legacyBundleID).plist")
        if let plistData = try? Data(contentsOf: legacyPlistURL),
           let legacyDict = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any] {
            for key in migratedKeys {
                if defaults.object(forKey: key) == nil, let value = legacyDict[key] {
                    defaults.set(value, forKey: key)
                    migratedAnything = true
                }
            }
        }

        if migratedAnything {
            defaults.synchronize()
        }
        return migratedAnything
    }
}
#endif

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
    public var phase: UpdatePhase = .idle
    public var downloadProgress: Double = 0
    public var availableManifest: RemoteAppUpdateManifest? = nil
    public var zipAssetAPIURL: URL? = nil
    public var zipBrowserDownloadURL: URL? = nil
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

    public var hasInstallableMacAsset: Bool {
        zipAssetAPIURL != nil || zipBrowserDownloadURL != nil || dmgAssetAPIURL != nil || dmgBrowserDownloadURL != nil
    }

    // MARK: - Testable Installer Helpers

    public nonisolated static func resolveInstallTargetURL(currentBundleURL: URL) -> URL {
        let standardized = currentBundleURL.standardizedFileURL
        let path = standardized.path
        if standardized.pathExtension != "app"
            || path.hasPrefix("/Volumes/")
            || path.contains("/AppTranslocation/") {
            return URL(fileURLWithPath: "/Applications/DailyReading.app", isDirectory: true)
        }
        return standardized
    }

    public nonisolated static func validateStagedAppBundle(
        at appURL: URL,
        expectedBundleID: String = "com.dailyreading.app"
    ) -> Bool {
        let fm = FileManager.default
        let infoPlistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoPlistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let bundleID = plist["CFBundleIdentifier"] as? String,
              bundleID == expectedBundleID else {
            return false
        }
        let executableName = (plist["CFBundleExecutable"] as? String) ?? "DailyReading"
        let execURL = appURL.appendingPathComponent("Contents/MacOS/\(executableName)")
        return fm.fileExists(atPath: execURL.path)
    }

    public nonisolated static func makeAtomicReplaceScript(requiresAdmin: Bool) -> String {
        if requiresAdmin {
            return """
            #!/bin/sh
            set -eu
            PID="$1"
            STAGED="$2"
            TARGET="$3"
            STAGING="$4"

            i=0
            while [ "$i" -lt 60 ]; do
              if ! kill -0 "$PID" 2>/dev/null; then
                break
              fi
              sleep 0.25
              i=$((i + 1))
            done

            /usr/bin/osascript - "$STAGED" "$TARGET" <<'APPLESCRIPT'
            on run argv
              set stagedPath to item 1 of argv
              set targetPath to item 2 of argv
              set backupPath to targetPath & ".prev-update"
              set qStaged to quoted form of stagedPath
              set qTarget to quoted form of targetPath
              set qBackup to quoted form of backupPath
              set shellCmd to "rm -rf " & qBackup & "; if [ -e " & qTarget & " ]; then mv " & qTarget & " " & qBackup & "; fi; if ! mv " & qStaged & " " & qTarget & " 2>/dev/null; then /usr/bin/ditto " & qStaged & " " & qTarget & " || { rm -rf " & qTarget & "; if [ -e " & qBackup & " ]; then mv " & qBackup & " " & qTarget & "; fi; exit 1; }; fi; /usr/bin/xattr -dr com.apple.quarantine " & qTarget & " 2>/dev/null || true; rm -rf " & qBackup
              do shell script shellCmd with administrator privileges
            end run
            APPLESCRIPT

            if [ "${DRY_RUN_NO_OPEN:-0}" != "1" ]; then
              /usr/bin/open "$TARGET" >/dev/null 2>&1 || true
            fi
            rm -rf "$STAGING" >/dev/null 2>&1 || true
            """
        }

        return """
        #!/bin/sh
        set -eu
        PID="$1"
        STAGED="$2"
        TARGET="$3"
        STAGING="$4"
        BACKUP="${TARGET}.prev-update"

        i=0
        while [ "$i" -lt 60 ]; do
          if ! kill -0 "$PID" 2>/dev/null; then
            break
          fi
          sleep 0.25
          i=$((i + 1))
        done

        rm -rf "$BACKUP"
        if [ -e "$TARGET" ]; then
          mv "$TARGET" "$BACKUP"
        fi

        if ! mv "$STAGED" "$TARGET" 2>/dev/null; then
          if ! /usr/bin/ditto "$STAGED" "$TARGET"; then
            rm -rf "$TARGET"
            if [ -e "$BACKUP" ]; then
              mv "$BACKUP" "$TARGET"
            fi
            exit 1
          fi
        fi

        /usr/bin/xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true
        rm -rf "$BACKUP"

        if [ "${DRY_RUN_NO_OPEN:-0}" != "1" ]; then
          /usr/bin/open "$TARGET" >/dev/null 2>&1 || true
        fi
        rm -rf "$STAGING" >/dev/null 2>&1 || true
        """
    }

    // MARK: - Update Checking

    public func checkForUpdates(silent: Bool = false) async {
        guard !isChecking && !isDownloading else { return }
        isChecking = true
        if !silent {
            phase = .checking
            statusMessage = nil
        }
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
                    if !silent {
                        let msg = "Private repo or unauthorized token (HTTP \(http.statusCode)). Add a read-only token under Manual Options."
                        statusMessage = msg
                        phase = .failed(msg)
                    }
                    return
                }
                guard (200...299).contains(http.statusCode) else {
                    if !silent {
                        let msg = "Update check failed (HTTP \(http.statusCode))."
                        statusMessage = msg
                        phase = .failed(msg)
                    }
                    return
                }
            }

            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let assets = root["assets"] as? [[String: Any]] else {
                if !silent {
                    let msg = "Could not parse release metadata."
                    statusMessage = msg
                    phase = .failed(msg)
                }
                return
            }

            let manifestAsset = assets.first { ($0["name"] as? String) == "update-manifest.json" }
            let zipAsset = assets.first { ($0["name"] as? String) == "DailyReading-macOS.zip" }
            let dmgAsset = assets.first { ($0["name"] as? String) == "DailyReading-macOS.dmg" }

            self.zipAssetAPIURL = (zipAsset?["url"] as? String).flatMap(URL.init(string:))
            self.zipBrowserDownloadURL = (zipAsset?["browser_download_url"] as? String).flatMap(URL.init(string:))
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
                    phase = .available
                    statusMessage = "Ready: v\(decoded.version) (Build #\(decoded.buildNumber)) — \(decoded.notes)"
                } else {
                    phase = .upToDate
                    if !silent {
                        statusMessage = "You are up to date (Build #\(currentBuildNumber))."
                    }
                }
            } else if zipAsset != nil || dmgAsset != nil {
                self.updateIsNewer = true
                phase = .available
                statusMessage = "Latest macOS build found on GitHub Releases."
            } else if !silent {
                let msg = "No macOS release asset found yet."
                statusMessage = msg
                phase = .failed(msg)
            }
        } catch {
            if !silent {
                let msg = "Update check error: \(error.localizedDescription)"
                statusMessage = msg
                phase = .failed(msg)
            }
        }
    }

    // MARK: - 1-Click Auto-Update & Relaunch (macOS)

    public func downloadInstallAndRelaunch(beforeTerminate: (() -> Void)? = nil) async {
        #if os(macOS)
        let cleanToken = githubToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let preferredZipURL = cleanToken.isEmpty
            ? (zipBrowserDownloadURL ?? zipAssetAPIURL)
            : (zipAssetAPIURL ?? zipBrowserDownloadURL)
        let fallbackDmgURL = cleanToken.isEmpty
            ? (dmgBrowserDownloadURL ?? dmgAssetAPIURL)
            : (dmgAssetAPIURL ?? dmgBrowserDownloadURL)

        let useZip = (preferredZipURL != nil)
        guard let targetURL = preferredZipURL ?? fallbackDmgURL else {
            let msg = "Check for updates first to locate the latest package."
            statusMessage = msg
            phase = .failed(msg)
            return
        }

        isDownloading = true
        downloadProgress = 0
        phase = .downloading(0)
        statusMessage = useZip ? "Downloading update package..." : "Downloading DMG update package..."
        defer { isDownloading = false }

        let fm = FileManager.default
        let stagingDir = fm.temporaryDirectory
            .appendingPathComponent("DailyReading-Update-\(UUID().uuidString)", isDirectory: true)

        do {
            try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
            let archiveURL = stagingDir.appendingPathComponent(useZip ? "update.zip" : "update.dmg")
            try await streamDownload(from: targetURL, to: archiveURL, bearerToken: cleanToken)

            phase = .extracting
            statusMessage = "Extracting & verifying DailyReading.app..."
            let extractedDir = stagingDir.appendingPathComponent("extracted", isDirectory: true)
            try fm.createDirectory(at: extractedDir, withIntermediateDirectories: true)

            let stagedAppURL: URL
            if useZip {
                try runProcess(executable: "/usr/bin/ditto", arguments: ["-x", "-k", archiveURL.path, extractedDir.path])
                stagedAppURL = extractedDir.appendingPathComponent("DailyReading.app", isDirectory: true)
            } else {
                let mountPoint = stagingDir.appendingPathComponent("mnt", isDirectory: true)
                try fm.createDirectory(at: mountPoint, withIntermediateDirectories: true)
                try runProcess(
                    executable: "/usr/bin/hdiutil",
                    arguments: ["attach", "-nobrowse", "-readonly", "-mountpoint", mountPoint.path, archiveURL.path]
                )
                defer {
                    try? runProcess(executable: "/usr/bin/hdiutil", arguments: ["detach", "-force", mountPoint.path])
                }
                let mountedApp = mountPoint.appendingPathComponent("DailyReading.app", isDirectory: true)
                stagedAppURL = extractedDir.appendingPathComponent("DailyReading.app", isDirectory: true)
                try runProcess(executable: "/usr/bin/ditto", arguments: [mountedApp.path, stagedAppURL.path])
            }

            guard Self.validateStagedAppBundle(at: stagedAppURL) else {
                try? fm.removeItem(at: stagingDir)
                let msg = "Downloaded app bundle failed verification. Existing app was left untouched."
                statusMessage = msg
                phase = .failed(msg)
                return
            }

            // Strip quarantine from staged copy before swap
            try? runProcess(executable: "/usr/bin/xattr", arguments: ["-dr", "com.apple.quarantine", stagedAppURL.path])

            let targetAppURL = Self.resolveInstallTargetURL(currentBundleURL: Bundle.main.bundleURL)
            let targetParent = targetAppURL.deletingLastPathComponent()
            let requiresAdmin = !fm.isWritableFile(atPath: targetParent.path)

            phase = .installing
            statusMessage = requiresAdmin
                ? "Requesting administrator permission to update & restart..."
                : "Installing update & restarting..."

            beforeTerminate?()
            UserDefaults.standard.synchronize()

            let scriptURL = stagingDir.appendingPathComponent("apply_update.sh")
            let script = Self.makeAtomicReplaceScript(requiresAdmin: requiresAdmin)
            try Data(script.utf8).write(to: scriptURL, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

            let pidString = String(ProcessInfo.processInfo.processIdentifier)
            let helper = Process()
            helper.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
            helper.arguments = ["/bin/sh", scriptURL.path, pidString, stagedAppURL.path, targetAppURL.path, stagingDir.path]
            helper.standardInput = FileHandle.nullDevice
            helper.standardOutput = FileHandle.nullDevice
            helper.standardError = FileHandle.nullDevice
            try helper.run()

            phase = .relaunching
            statusMessage = "Restarting Daily Reading..."
            try? await Task.sleep(for: .milliseconds(250))
            NSApplication.shared.terminate(nil)
        } catch {
            try? fm.removeItem(at: stagingDir)
            let msg = "Auto-update failed: \(error.localizedDescription)"
            statusMessage = msg
            phase = .failed(msg)
        }
        #else
        statusMessage = "In-app auto-update applies to macOS only."
        #endif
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
        downloadProgress = 0
        phase = .downloading(0)
        statusMessage = "Downloading DailyReading-macOS.dmg..."
        defer { isDownloading = false }

        do {
            let cachesDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let destinationURL = cachesDir.appendingPathComponent("DailyReading-macOS-Latest.dmg")
            try await streamDownload(from: targetURL, to: destinationURL, bearerToken: cleanToken)
            NSWorkspace.shared.open(destinationURL)
            phase = .idle
            statusMessage = "Mounted DailyReading-macOS-Latest.dmg in Finder."
        } catch {
            let msg = "Download failed: \(error.localizedDescription)"
            statusMessage = msg
            phase = .failed(msg)
        }
        #else
        statusMessage = "In-app DMG updates apply to macOS only."
        #endif
    }

    #if os(macOS)
    private func streamDownload(from url: URL, to destination: URL, bearerToken: String) async throws {
        var request = URLRequest(url: url)
        request.timeoutInterval = 180
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        if !bearerToken.isEmpty {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "AppUpdater", code: http.statusCode, userInfo: [
                NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"
            ])
        }

        let expected = response.expectedContentLength
        let fm = FileManager.default
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        fm.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }

        var buffer = Data()
        buffer.reserveCapacity(65_536)
        var received: Int64 = 0
        var lastReported: Double = -1

        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count >= 65_536 {
                try handle.write(contentsOf: buffer)
                received += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if expected > 0 {
                    let frac = min(1.0, Double(received) / Double(expected))
                    if frac - lastReported >= 0.02 || frac >= 1.0 {
                        lastReported = frac
                        downloadProgress = frac
                        phase = .downloading(frac)
                    }
                }
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            received += Int64(buffer.count)
        }
        downloadProgress = 1.0
        phase = .downloading(1.0)
    }

    private func runProcess(executable: String, arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let stderrPipe = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderrPipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let errStr = String(decoding: errData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw NSError(domain: "AppUpdater", code: Int(process.terminationStatus), userInfo: [
                NSLocalizedDescriptionKey: errStr.isEmpty ? "\(executable) exited \(process.terminationStatus)" : errStr
            ])
        }
    }
    #endif
}
