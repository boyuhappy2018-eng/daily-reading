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

    @State private var magicSync = MagicCloudSyncService.shared
    @State private var cloudSync = CloudGistSyncService.shared
    @State private var lanServer = LanSyncServer.shared
    @State private var preferPublicHTTPSPWA: Bool = true
    @State private var showDangerZone: Bool = false
    @State private var showLegacySync: Bool = false
    @State private var showOfflineBackup: Bool = false
    @State private var showResetConfirm: Bool = false
    @State private var showDisableMagicConfirm: Bool = false
    @State private var resetConfirmationInput: String = ""
    @State private var pairCodeInput: String = ""
    @State private var copiedLinkMessage: Bool = false
    @State private var copiedMagicLink: Bool = false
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

    private var statusBadgeColor: Color {
        if magicSync.isEnabled { return palette.success }
        if cloudSync.isConfigured { return palette.accent }
        if lanServer.isRunning { return palette.accent }
        return palette.mutedInk
    }

    private var statusBadgeText: String {
        if magicSync.isEnabled { return "Sync ON" }
        if cloudSync.isConfigured { return "Gist ON" }
        if lanServer.isRunning { return "Wi-Fi Ready" }
        return "Local Only"
    }

    public var body: some View {
        @Bindable var bindableMagic = magicSync
        @Bindable var bindableCloud = cloudSync
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Label("Cross-Device Sync", systemImage: "iphone.and.arrow.forward")
                    .font(LiteraryTypography.uiFont(17, weight: .semibold, design: .serif, scale: scale))
                    .foregroundStyle(palette.primaryInk)

                Spacer()

                HStack(spacing: 5) {
                    Circle()
                        .fill(statusBadgeColor)
                        .frame(width: 8, height: 8)
                    Text(statusBadgeText)
                        .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                        .foregroundStyle(magicSync.isEnabled ? palette.success : palette.secondaryInk)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(palette.subtleSurface)
                .clipShape(Capsule())
            }

            // MARK: - Hero: 1-Button Forever Magic Cloud Sync (Zero Account, E2E Encrypted)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: magicSync.isEnabled ? "checkmark.icloud.fill" : "sparkles")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(magicSync.isEnabled ? palette.success : palette.accent)
                    Text("Instant Magic Sync")
                        .font(LiteraryTypography.uiFont(14, weight: .semibold, scale: scale))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Text("E2E Encrypted · Free")
                        .font(LiteraryTypography.uiFont(10.5, weight: .semibold, scale: scale))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.accent.opacity(0.12))
                        .foregroundStyle(palette.accent)
                        .clipShape(Capsule())
                }

                if !magicSync.isEnabled {
                    Text("No account, no GitHub token, free forever. One tap turns on automatic end-to-end encrypted sync for your progress, notes, chats, and AI key across Mac, iPhone, and iPad.")
                        .font(LiteraryTypography.uiFont(12, scale: scale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(2.5)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        Task {
                            await magicSync.enableInstantSyncAndPair()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if magicSync.isSyncing || magicSync.isPublishingPairing {
                                ProgressView().controlSize(.small).tint(.white)
                                Text("Setting Up Instant Sync…")
                            } else {
                                Image(systemName: "wand.and.stars")
                                Text("Turn On Instant Sync")
                            }
                        }
                        .font(LiteraryTypography.uiFont(13.5, weight: .semibold, scale: scale))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .disabled(magicSync.isSyncing || magicSync.isPublishingPairing || magicSync.isRedeemingPairing)
                    .accessibilityIdentifier("enable_magic_sync_button")

                    Divider()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Already turned it on on another device?")
                            .font(LiteraryTypography.uiFont(11.5, weight: .semibold, scale: scale))
                            .foregroundStyle(palette.primaryInk)
                        HStack(spacing: 8) {
                            TextField("Enter 6-digit code (e.g. 482 910)", text: $pairCodeInput)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            Button {
                                Task {
                                    let ok = await magicSync.redeemPairingCode(pairCodeInput)
                                    if ok { pairCodeInput = "" }
                                }
                            } label: {
                                if magicSync.isRedeemingPairing {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Text("Link Device")
                                        .font(LiteraryTypography.uiFont(12, weight: .semibold, scale: scale))
                                }
                            }
                            .buttonStyle(.bordered)
                            .disabled(MagicPairingCode.normalize(pairCodeInput) == nil || magicSync.isRedeemingPairing)
                            .accessibilityIdentifier("redeem_magic_code_button")
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        if magicSync.isSyncing {
                            ProgressView().controlSize(.small)
                        }
                        Text(magicSync.statusMessage)
                            .font(LiteraryTypography.uiFont(11.5, scale: scale))
                            .foregroundStyle(magicSync.lastError != nil ? palette.warning : palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button {
                            Task {
                                await magicSync.syncNow(reason: "manual")
                            }
                        } label: {
                            Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                                .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(magicSync.isSyncing)
                    }

                    if let lastErr = magicSync.lastError {
                        Text(lastErr)
                            .font(LiteraryTypography.uiFont(11, scale: scale))
                            .foregroundStyle(palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Toggle(isOn: $bindableMagic.syncAIConfig) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Sync AI Key & Model across my devices")
                                .font(LiteraryTypography.uiFont(12, weight: .medium, scale: scale))
                                .foregroundStyle(palette.primaryInk)
                            Text("End-to-end encrypted — set up AI once on Mac and your iPhone/iPad works immediately.")
                                .font(LiteraryTypography.uiFont(10.5, scale: scale))
                                .foregroundStyle(palette.mutedInk)
                        }
                    }

                    Divider()

                    HStack(alignment: .top, spacing: 16) {
                        if let qrImage = QRCodeImageHelper.makeImage(from: magicSync.magicQRPairingURL(), scale: 7) {
                            #if os(macOS)
                            Image(nsImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 128, height: 128)
                                .padding(7)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(palette.borderHairline, lineWidth: 1)
                                )
                            #else
                            Image(uiImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 128, height: 128)
                                .padding(7)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(palette.borderHairline, lineWidth: 1)
                                )
                            #endif
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("PAIR IPHONE OR IPAD")
                                .font(LiteraryTypography.uiFont(10, weight: .bold, scale: scale))
                                .tracking(0.8)
                                .foregroundStyle(palette.accent)

                            HStack(spacing: 10) {
                                Text(magicSync.activePairingCode.isEmpty ? "--- ---" : magicSync.formattedPairingCode)
                                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                                    .foregroundStyle(palette.primaryInk)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(palette.elevatedCard)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(palette.accent.opacity(0.35), lineWidth: 1)
                                    )

                                Button {
                                    Task {
                                        await magicSync.generateAndPublishPairingCode()
                                    }
                                } label: {
                                    if magicSync.isPublishingPairing {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Label(magicSync.activePairingCode.isEmpty ? "Show Code" : "New Code", systemImage: "arrow.clockwise")
                                            .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(magicSync.isPublishingPairing)
                            }

                            Text("Scan QR with your phone camera, or open Daily Reading on iPhone/iPad and type the 6 digits. Works over Wi-Fi and cellular — forever.")
                                .font(LiteraryTypography.uiFont(11, scale: scale))
                                .foregroundStyle(palette.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)

                            HStack(spacing: 8) {
                                Button {
                                    ClipboardHelper.copyText(magicSync.magicQRPairingURL())
                                    copiedMagicLink = true
                                    Task {
                                        try? await Task.sleep(for: .seconds(2))
                                        copiedMagicLink = false
                                    }
                                } label: {
                                    Label(copiedMagicLink ? "Copied!" : "Copy Magic Link", systemImage: copiedMagicLink ? "checkmark" : "doc.on.doc")
                                        .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button("Turn Off Sync", role: .destructive) {
                                    showDisableMagicConfirm = true
                                }
                                .font(LiteraryTypography.uiFont(11, weight: .medium, scale: scale))
                                .buttonStyle(.plain)
                                .foregroundStyle(palette.mutedInk)
                            }
                        }
                    }
                }
            }
            .padding(14)
            .background(palette.subtleSurface.opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(magicSync.isEnabled ? palette.success.opacity(0.3) : palette.accent.opacity(0.25), lineWidth: 1)
            )
            .confirmationDialog(
                "Turn off Instant Magic Sync?",
                isPresented: $showDisableMagicConfirm,
                titleVisibility: .visible
            ) {
                Button("Turn Off on This Device", role: .destructive) {
                    magicSync.disableInstantSync()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your readings, notes, and API keys stay untouched on this device. You can re-link anytime.")
            }

            // MARK: - Advanced: Legacy GitHub Gist & Direct Wi-Fi (Collapsible)
            DisclosureGroup(isExpanded: $showLegacySync) {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Private GitHub Gist Sync", systemImage: "icloud.fill")
                                .font(LiteraryTypography.uiFont(12.5, weight: .semibold, scale: scale))
                                .foregroundStyle(palette.primaryInk)
                            Spacer()
                            if let tokenURL = URL(string: "https://github.com/settings/tokens/new?scopes=gist&description=DailyReading+Sync") {
                                Link(destination: tokenURL) {
                                    Label("Generate Token", systemImage: "arrow.up.right.square")
                                        .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                                }
                            }
                        }

                        SecureField("GitHub Token ('gist' scope)", text: $bindableCloud.githubToken)
                            .textFieldStyle(.roundedBorder)
                            .font(LiteraryTypography.uiFont(12, scale: scale))

                        HStack(spacing: 8) {
                            TextField("Secret Gist ID (auto-created)", text: $bindableCloud.gistId)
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
                                        Label("Connect", systemImage: "sparkles")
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
                            .font(LiteraryTypography.uiFont(11, scale: scale))
                            .foregroundStyle(cloudSync.lastError != nil ? palette.warning : palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    #if os(macOS)
                    Divider()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Toggle("Direct Wi-Fi Sync (Trusted LAN)", isOn: Binding(
                                get: { lanServer.isRunning },
                                set: { enabled in
                                    if enabled {
                                        lanServer.start(store: store, persistentToken: magicSync.activeKeys?.persistentLanToken)
                                    } else {
                                        lanServer.stop()
                                        preferPublicHTTPSPWA = true
                                    }
                                }
                            ))
                            .font(LiteraryTypography.uiFont(12, scale: scale))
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

                        Picker("Pairing Link Mode", selection: $preferPublicHTTPSPWA) {
                            Text("Home Wi-Fi (\(lanServer.localIPAddress):\(lanServer.activePort))").tag(false).disabled(!lanServer.isRunning)
                            Text("HTTPS Web App").tag(true)
                        }
                        .pickerStyle(.segmented)

                        HStack(alignment: .top, spacing: 12) {
                            if let qrNSImage = QRCodeImageHelper.makeImage(from: activePairingURL, scale: 6) {
                                Image(nsImage: qrNSImage)
                                    .interpolation(.none)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 96, height: 96)
                                    .padding(6)
                                    .background(Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                Button {
                                    ClipboardHelper.copyText(activePairingURL)
                                    copiedLinkMessage = true
                                    Task {
                                        try? await Task.sleep(for: .seconds(2))
                                        copiedLinkMessage = false
                                    }
                                } label: {
                                    Label(copiedLinkMessage ? "Copied!" : "Copy Legacy Link", systemImage: copiedLinkMessage ? "checkmark" : "doc.on.doc")
                                        .font(LiteraryTypography.uiFont(11, weight: .semibold, scale: scale))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                if let lanMsg = lanServer.lastLanSyncMessage {
                                    Text(lanMsg)
                                        .font(LiteraryTypography.uiFont(11, weight: .medium, scale: scale))
                                        .foregroundStyle(palette.success)
                                }
                            }
                        }
                    }
                    #endif
                }
                .padding(.top, 8)
            } label: {
                Label("Advanced: Legacy GitHub Gist & Local Wi-Fi", systemImage: "gearshape.2")
                    .font(LiteraryTypography.uiFont(12, weight: .medium, scale: scale))
                    .foregroundStyle(palette.secondaryInk)
            }
            .padding(12)
            .background(palette.subtleSurface.opacity(0.42))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            // MARK: - Section C: Offline Backup (.json) (Collapsible)
            DisclosureGroup(isExpanded: $showOfflineBackup) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Button {
                            do {
                                exportBackupDocument = try DailyReadingBackupDocument(envelope: store.buildSyncEnvelope())
                                backupStatusIsError = false
                                showBackupExporter = true
                            } catch {
                                backupStatusIsError = true
                                backupStatusMessage = "Export failed: \(error.localizedDescription)"
                            }
                        } label: {
                            Label("Export .json", systemImage: "square.and.arrow.up")
                                .font(LiteraryTypography.uiFont(11.5, weight: .semibold, scale: scale))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            showBackupImporter = true
                        } label: {
                            Label("Import & Merge", systemImage: "square.and.arrow.down")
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
                        Text("Local vault: \(vaultMsg)")
                            .font(LiteraryTypography.uiFont(10.5, scale: scale))
                            .foregroundStyle(palette.mutedInk)
                    }

                    if let backupStatusMessage {
                        Text(backupStatusMessage)
                            .font(LiteraryTypography.uiFont(11, weight: .medium, scale: scale))
                            .foregroundStyle(backupStatusIsError ? palette.warning : palette.success)
                    }
                }
                .padding(.top, 8)
            } label: {
                Label("Offline Backup & Local Vault (.json)", systemImage: "externaldrive.fill.badge.checkmark")
                    .font(LiteraryTypography.uiFont(12.5, weight: .semibold, scale: scale))
                    .foregroundStyle(palette.primaryInk)
            }
            .padding(12)
            .background(palette.subtleSurface.opacity(0.45))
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
