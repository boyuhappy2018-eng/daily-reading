import SwiftUI
import DailyReadingCore

public struct AppUpdateCardView: View {
    public let store: CurriculumStore
    @State private var updater = AppUpdaterService.shared
    @State private var showManualOptions: Bool = false

    public init(store: CurriculumStore) {
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        @Bindable var bindableUpdater = updater
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Label(
                    {
                        #if os(macOS)
                        return "App Updates"
                        #else
                        return "iPhone / iPad Updates"
                        #endif
                    }(),
                    systemImage: "arrow.down.app.fill"
                )
                .font(LiteraryTypography.sectionHeadingFont(size: 17))
                .foregroundStyle(palette.primaryInk)

                Spacer()

                Text(updater.currentVersionString)
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.subtleSurface)
                    .foregroundStyle(palette.secondaryInk)
                    .clipShape(Capsule())
            }

            #if os(macOS)
            Text("One click downloads, verifies, replaces DailyReading.app, and restarts automatically — your reading progress and settings stay intact.")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            #else
            Text("Check for newer iOS/iPadOS builds on GitHub Releases to refresh via AltStore, Sideloadly, or Xcode.")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            #endif

            if case .downloading(let progress) = updater.phase {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: progress)
                        .tint(palette.accent)
                    Text("Downloading \(Int((progress * 100).rounded()))%…")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                }
            } else if updater.phase == .extracting || updater.phase == .installing || updater.phase == .relaunching {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(updater.statusMessage ?? "Applying update…")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.accent)
                }
            }

            HStack(spacing: 10) {
                #if os(macOS)
                if updater.hasInstallableMacAsset {
                    Button {
                        Task {
                            await updater.downloadInstallAndRelaunch {
                                store.flushDiskSnapshotNow()
                            }
                        }
                    } label: {
                        Label(
                            updater.updateIsNewer ? "Update & Restart" : "Reinstall Latest",
                            systemImage: "arrow.clockwise.circle.fill"
                        )
                        .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .disabled(updater.phase.isBusy)
                }
                #else
                if let releaseURL = URL(string: "https://github.com/boyuhappy2018-eng/daily-reading/releases/tag/latest-macos-dmg") {
                    Link(destination: releaseURL) {
                        Label("Open Latest Release", systemImage: "arrow.up.right.square")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                }
                #endif

                Button {
                    Task {
                        await updater.checkForUpdates(silent: false)
                    }
                } label: {
                    if updater.isChecking {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Check for Updates", systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(.bordered)
                .disabled(updater.phase.isBusy)
            }

            if let msg = updater.statusMessage,
               updater.phase != .extracting,
               updater.phase != .installing,
               updater.phase != .relaunching {
                Text(msg)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(
                        {
                            if case .failed = updater.phase { return palette.warning }
                            return updater.updateIsNewer ? palette.success : palette.secondaryInk
                        }()
                    )
                    .fixedSize(horizontal: false, vertical: true)
            }

            DisclosureGroup("Manual DMG & Private Repo Options", isExpanded: $showManualOptions) {
                VStack(alignment: .leading, spacing: 10) {
                    SecureField("Optional Read-Only GitHub Token", text: $bindableUpdater.githubToken)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)

                    #if os(macOS)
                    if updater.dmgAssetAPIURL != nil || updater.dmgBrowserDownloadURL != nil {
                        Button {
                            Task {
                                await updater.downloadAndMountUpdate()
                            }
                        } label: {
                            Label("Download DMG Manually", systemImage: "square.and.arrow.down")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(updater.phase.isBusy)
                    }
                    #endif
                }
                .padding(.top, 8)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(palette.mutedInk)
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 14)
        .accessibilityIdentifier("app_update_card")
    }
}
