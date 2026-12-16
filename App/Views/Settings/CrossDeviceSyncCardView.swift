import SwiftUI
import UniformTypeIdentifiers
import DailyReadingCore
#if os(macOS)
import AppKit
#endif

private struct DailyReadingBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(envelope: DailyReadingSyncEnvelope) throws {
        self.data = try DailyReadingSyncCoder.makeEncoder().encode(envelope)
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

public struct CrossDeviceSyncCardView: View {
    public let store: CurriculumStore

    @State private var cloudSync = CloudGistSyncService.shared
    @State private var lanServer = LanSyncServer.shared
    @State private var preferPublicHTTPSPWA: Bool = true
    @State private var showDangerZone: Bool = false
    @State private var showResetConfirm: Bool = false
    @State private var resetConfirmationInput: String = ""
    @State private var copiedLinkMessage: Bool = false
    @State private var showBackupExporter: Bool = false
    @State private var showBackupImporter: Bool = false
    @State private var exportBackupDocument: DailyReadingBackupDocument? = nil
    @State private var backupStatusMessage: String? = nil
    @State private var backupStatusIsError: Bool = false

    public init(store: CurriculumStore) {
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    private var scale: Double {
        store.preferences.globalFontScale
    }

    private var activePairingURL: String {
        lanServer.buildPairingURL(
            preferPublicPWA: preferPublicHTTPSPWA,
            cloudService: cloudSync
        )
    }

    public var body: some View {
        @Bindable var bindableCloud = cloudSync
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Label("Cross-Device Sync & iPhone / iPad App", systemImage: "iphone.and.arrow.forward")
                    .font(LiteraryTypography.uiFont(17.5, weight: .semibold, design: .serif, scale: scale))
                    .foregroundStyle(palette.primaryInk)

                Spacer()

                HStack(spacing: 5) {
                    Circle()
                        .fill(cloudSync.isConfigured ? palette.success : (lanServer.isRunning ? palette.accent : palette.mutedInk))
                        .frame(width: 8, height: 8)
                    Text(cloudSync.isConfigured ? "Cloud Auto-Sync ON" : (lanServer.isRunning ? "Wi-Fi Ready" : "Local Only"))
                        .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                        .foregroundStyle(cloudSync.isConfigured ? palette.success : palette.secondaryInk)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(palette.subtleSurface)
                .clipShape(Capsule())
            }

            Text("Sync your readings, quiz scores, vocabulary mastery, reflections, Scholar Memory, and AI seminar threads automatically between Mac, iPhone, and iPad. Zero Apple Developer fee, never expires, and never uploads your AI API keys.")
                .font(LiteraryTypography.uiFont(12, scale: scale))
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

            // MARK: - Section A: Permanent Auto Cloud Sync (Private GitHub Gist)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("1. Anywhere Auto Cloud Sync (Private GitHub Gist · Free Forever)", systemImage: "icloud.fill")
                        .font(LiteraryTypography.uiFont(13, weight: .semibold, scale: scale))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    if let tokenURL = URL(string: "https://github.com/settings/tokens/new?scopes=gist&description=DailyReading+Sync") {
                        Link(destination: tokenURL) {
                            Label("Generate Gist Token", systemImage: "arrow.up.right.square")
                                .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                        }
                    }
                }

                SecureField("GitHub Personal Access Token (only 'gist' checkbox needed)", text: $bindableCloud.githubToken)
                    .textFieldStyle(.roundedBorder)
                    .font(LiteraryTypography.uiFont(12, scale: scale))

                HStack(spacing: 8) {
                    TextField("Secret Gist ID (auto-created on first click)", text: $bindableCloud.gistId)
                        .textFieldStyle(.roundedBorder)
                        .font(LiteraryTypography.uiFont(12, scale: scale))

                    if cloudSync.gistId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            Task {
                                await cloudSync.createPrivateGistAndConnect()
                            }
                        } label: {
                            if cloudSync.isSyncing {
                                ProgressView().controlSize(.small)
                            } else {
                                Label("Create Vault & Connect", systemImage: "sparkles")
                                    .font(LiteraryTypography.uiFont(12, weight: .semibold, scale: scale))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.accent)
                        .disabled(cloudSync.githubToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || cloudSync.isSyncing)
                    } else {
                        Button {
                            Task {
                                await cloudSync.syncNow(reason: "manual")
                            }
                        } label: {
                            if cloudSync.isSyncing {
                                ProgressView().controlSize(.small)
                            } else {
                                Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                                    .font(LiteraryTypography.uiFont(12, weight: .semibold, scale: scale))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.accent)
                        .disabled(cloudSync.isSyncing)
                    }
                }

                Text(cloudSync.statusMessage)
                    .font(LiteraryTypography.uiFont(11.5, scale: scale))
                    .foregroundStyle(cloudSync.lastError != nil ? palette.warning : palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(palette.subtleSurface.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            // MARK: - Section B: iPhone / iPad Zero-Cert Pairing QR Code
            #if os(macOS)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("2. Scan on iPhone / iPad Camera (Zero-Cert Permanent App)", systemImage: "qrcode")
                        .font(LiteraryTypography.uiFont(13, weight: .semibold, scale: scale))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Button {
                        lanServer.refreshLocalIP()
                    } label: {
                        Label("Refresh IP", systemImage: "arrow.clockwise")
                            .font(LiteraryTypography.uiFont(11, weight: .medium, scale: scale))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                Toggle("Allow direct Wi-Fi sync on this trusted network", isOn: Binding(
                    get: { lanServer.isRunning },
                    set: { enabled in
                        if enabled { lanServer.start(store: store) }
                        else { lanServer.stop(); preferPublicHTTPSPWA = true }
                    }
                ))
                Text("Direct sync uses local HTTP. Scan again after restarting it. For cloud sync enter the Gist token separately on the phone.")
                    .font(.caption)
                Picker("Pairing Link Mode", selection: $preferPublicHTTPSPWA) {
                    Text("Home Wi-Fi Direct (\(lanServer.localIPAddress):\(lanServer.activePort))").tag(false).disabled(!lanServer.isRunning)
                    Text("Permanent HTTPS Web App (GitHub Pages)").tag(true)
                }
                .pickerStyle(.segmented)

                HStack(alignment: .top, spacing: 16) {
                    if let qrNSImage = QRCodeImageHelper.makeImage(from: activePairingURL, scale: 7) {
                        Image(nsImage: qrNSImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 148, height: 148)
                            .padding(8)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(palette.borderHairline, lineWidth: 1)
                            )
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("How to install on iPhone / iPad in 10 seconds:")
                            .font(LiteraryTypography.uiFont(12.5, weight: .semibold, scale: scale))
                            .foregroundStyle(palette.primaryInk)

                        Text("1. Point your iPhone or iPad Camera at this QR code and tap the Safari link.\n2. Tap Safari's Share icon → Add to Home Screen for a permanent full-screen app that never expires.\n3. Open the Home Screen app — if its top-right still says Local, tap Copy Pairing Link below (or in Safari) and paste once inside the app.")
                            .font(LiteraryTypography.uiFont(11.5, scale: scale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 8) {
                            Button {
                                ClipboardHelper.copyText(activePairingURL)
                                copiedLinkMessage = true
                                Task {
                                    try? await Task.sleep(for: .seconds(2))
                                    copiedLinkMessage = false
                                }
                            } label: {
                                Label(copiedLinkMessage ? "Pairing Link Copied!" : "Copy Pairing Link", systemImage: copiedLinkMessage ? "checkmark" : "doc.on.doc")
                                    .font(LiteraryTypography.uiFont(11.5, weight: .semibold, scale: scale))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        if let lanMsg = lanServer.lastLanSyncMessage {
                            Text(lanMsg)
                                .font(LiteraryTypography.uiFont(11, weight: .medium, scale: scale))
                                .foregroundStyle(palette.success)
                        }
                    }
                }

                Text("Keep pairing links private. Anyone with a secret Gist URL can read its contents, including synced notes and chats. Use local storage for private writing.")
                    .font(LiteraryTypography.uiFont(10.5, scale: scale))
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(palette.subtleSurface.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            #endif

            // MARK: - Section C: Offline Backup (.json) & Dual-File Local Snapshot Vault
            VStack(alignment: .leading, spacing: 10) {
                Label("3. Offline Backup, AirDrop & Local Safety Vault (.json)", systemImage: "externaldrive.fill.badge.checkmark")
                    .font(LiteraryTypography.uiFont(13, weight: .semibold, scale: scale))
                    .foregroundStyle(palette.primaryInk)

                Text("Export a secret-free .json backup to AirDrop between Mac & iPhone offline, or merge an older backup without losing newer progress.")
                    .font(LiteraryTypography.uiFont(11.5, scale: scale))
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Button {
                        do {
                            exportBackupDocument = try DailyReadingBackupDocument(envelope: store.buildSyncEnvelope())
                            backupStatusIsError = false
                            showBackupExporter = true
                        } catch {
                            backupStatusIsError = true
                            backupStatusMessage = "Could not create backup: \(error.localizedDescription)"
                        }
                    } label: {
                        Label("Export Backup (.json)", systemImage: "square.and.arrow.up")
                            .font(LiteraryTypography.uiFont(11.5, weight: .semibold, scale: scale))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        showBackupImporter = true
                    } label: {
                        Label("Import & Merge (.json)", systemImage: "square.and.arrow.down")
                            .font(LiteraryTypography.uiFont(11.5, weight: .semibold, scale: scale))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    #if os(macOS)
                    if let stateURL = store.diskSnapshotStateFileURL {
                        Button {
                            if FileManager.default.fileExists(atPath: stateURL.path) {
                                NSWorkspace.shared.activateFileViewerSelecting([stateURL])
                            } else {
                                NSWorkspace.shared.open(stateURL.deletingLastPathComponent())
                            }
                        } label: {
                            Label("Open Vault", systemImage: "folder")
                                .font(LiteraryTypography.uiFont(11.5, weight: .medium, scale: scale))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    #endif
                }

                if let vaultMsg = store.lastDiskSnapshotStatus {
                    Text("Local vault guard: \(vaultMsg)")
                        .font(LiteraryTypography.uiFont(10.5, scale: scale))
                        .foregroundStyle(palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let backupStatusMessage {
                    Text(backupStatusMessage)
                        .font(LiteraryTypography.uiFont(11, weight: .medium, scale: scale))
                        .foregroundStyle(backupStatusIsError ? palette.warning : palette.success)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .background(palette.subtleSurface.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            // MARK: - Danger Zone: Optional Clean Slate Reset (3-Layer Anti-Accidental Protection)
            DisclosureGroup(isExpanded: $showDangerZone) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Only use this if you or a friend want to erase all completed days, quiz scores, reflections, and AI chat threads to start from Day 1 with 0 progress. Your API keys remain untouched.")
                        .font(LiteraryTypography.uiFont(11, scale: scale))
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack {
                        Spacer()
                        Button("Reset to Fresh Day 1…", role: .destructive) {
                            resetConfirmationInput = ""
                            showResetConfirm = true
                        }
                        .font(LiteraryTypography.uiFont(11.5, weight: .semibold, scale: scale))
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(.top, 6)
            } label: {
                Label("Danger Zone · Clean-Slate Day 1 Reset", systemImage: "exclamationmark.shield.fill")
                    .font(LiteraryTypography.uiFont(11.5, weight: .medium, scale: scale))
                    .foregroundStyle(palette.mutedInk)
            }
            .sheet(isPresented: $showResetConfirm) {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Confirm Clean-Slate Reset", systemImage: "exclamationmark.triangle.fill")
                        .font(LiteraryTypography.uiFont(17, weight: .bold, design: .serif, scale: scale))
                        .foregroundStyle(Color.red)

                    Text("This will permanently clear all completed checkmarks, quiz scores, mistake history, reflections, vocabulary mastery, and AI seminar chats back to Day 1 (0 completed). Your AI API keys stay saved.")
                        .font(LiteraryTypography.uiFont(12.5, scale: scale))
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Type RESET in all caps below to unlock the reset button:")
                        .font(LiteraryTypography.uiFont(12, weight: .semibold, scale: scale))
                        .foregroundStyle(palette.primaryInk)

                    TextField("Type RESET", text: $resetConfirmationInput)
                        .textFieldStyle(.roundedBorder)
                        .font(LiteraryTypography.uiFont(13, scale: scale))

                    HStack {
                        Button("Cancel") {
                            resetConfirmationInput = ""
                            showResetConfirm = false
                        }
                        .keyboardShortcut(.escape, modifiers: [])

                        Spacer()

                        Button("Erase Progress & Reset to Day 1", role: .destructive) {
                            store.resetProgressToFreshDayOne()
                            resetConfirmationInput = ""
                            showResetConfirm = false
                            showDangerZone = false
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .disabled(resetConfirmationInput.trimmingCharacters(in: .whitespacesAndNewlines) != "RESET")
                    }
                }
                .padding(22)
                .frame(minWidth: 380, maxWidth: 440)
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
        .accessibilityIdentifier("cross_device_sync_card")
        .fileExporter(
            isPresented: $showBackupExporter,
            document: exportBackupDocument,
            contentType: .json,
            defaultFilename: "DailyReading-Backup-\(store.effectiveDateBJT).json"
        ) { result in
            switch result {
            case .success(let url):
                backupStatusIsError = false
                backupStatusMessage = "Exported backup to \(url.lastPathComponent) (no API keys included)."
            case .failure(let error):
                backupStatusIsError = true
                backupStatusMessage = "Backup export cancelled or failed: \(error.localizedDescription)"
            }
        }
        .fileImporter(
            isPresented: $showBackupImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let didStartAccess = url.startAccessingSecurityScopedResource()
                defer {
                    if didStartAccess {
                        url.stopAccessingSecurityScopedResource()
                    }
                }
                do {
                    let raw = try Data(contentsOf: url)
                    let decoded = try DailyReadingSyncCoder.makeDecoder().decode(DailyReadingSyncEnvelope.self, from: raw)
                    guard !decoded.readings.isEmpty else {
                        backupStatusIsError = true
                        backupStatusMessage = "This JSON file does not contain Daily Reading backup data."
                        return
                    }
                    let summary = store.importBackupEnvelope(decoded)
                    backupStatusIsError = false
                    backupStatusMessage = summary
                    if cloudSync.isConfigured {
                        Task {
                            await cloudSync.syncNow(reason: "import-backup")
                        }
                    }
                } catch {
                    backupStatusIsError = true
                    backupStatusMessage = "Invalid backup JSON: \(error.localizedDescription)"
                }
            case .failure(let error):
                backupStatusIsError = true
                backupStatusMessage = "Import failed: \(error.localizedDescription)"
            }
        }
    }
}
