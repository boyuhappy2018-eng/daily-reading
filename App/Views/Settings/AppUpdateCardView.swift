import SwiftUI
import DailyReadingCore

public struct AppUpdateCardView: View {
    public let store: CurriculumStore
    @State private var updater = AppUpdaterService.shared

    public init(store: CurriculumStore) {
        self.store = store
    }

    private var palette: ThemePalette {
        ThemePalette.resolve(for: store.preferences.theme)
    }

    public var body: some View {
        @Bindable var bindableUpdater = updater
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                #if os(macOS)
                Label("App Updates (Direct Inside Mac App)", systemImage: "arrow.down.app.fill")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
                    .foregroundStyle(palette.primaryInk)
                #else
                Label("iPhone / iPad App Updates", systemImage: "arrow.down.app.fill")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
                    .foregroundStyle(palette.primaryInk)
                #endif
                Spacer()
                Text(updater.currentVersionString)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(palette.subtleSurface)
                    .foregroundStyle(palette.secondaryInk)
                    .clipShape(Capsule())
            }

            #if os(macOS)
            Text("Check for newer builds and mount DailyReading-macOS.dmg straight in Finder without opening GitHub in a browser. If your repo is private, save a read-only GitHub token once below.")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            #else
            Text("Check whether a newer iOS/iPadOS build is published on GitHub Releases. Because iOS forbids apps from self-installing binaries outside Apple App Store / TestFlight, tap the release link below to refresh via AltStore, Sideloadly, or Xcode.")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            #endif

            SecureField("Optional Read-Only GitHub Token (only needed while repo is private)", text: $bindableUpdater.githubToken)
                .textFieldStyle(.roundedBorder)
                .font(.caption)

            HStack(spacing: 10) {
                Button {
                    Task {
                        await updater.checkForUpdates()
                    }
                } label: {
                    if updater.isChecking {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Check for Update", systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(.bordered)
                .disabled(updater.isChecking || updater.isDownloading)

                #if os(macOS)
                if updater.dmgAssetAPIURL != nil || updater.dmgBrowserDownloadURL != nil {
                    Button {
                        Task {
                            await updater.downloadAndMountUpdate()
                        }
                    } label: {
                        if updater.isDownloading {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label(
                                updater.updateIsNewer ? "Download & Mount New Version" : "Re-Download Latest DMG",
                                systemImage: "square.and.arrow.down.fill"
                            )
                            .font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .disabled(updater.isDownloading)
                }
                #else
                if let releaseURL = URL(string: "https://github.com/boyuhappy2018-eng/daily-reading/releases/tag/latest-macos-dmg") {
                    Link(destination: releaseURL) {
                        Label("Open Latest iOS .ipa Release", systemImage: "arrow.up.right.square")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                }
                #endif
            }

            if let msg = updater.statusMessage {
                Text(msg)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(updater.updateIsNewer ? palette.success : palette.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .literaryCard(palette: palette, cornerRadius: 16)
        .accessibilityIdentifier("app_update_card")
    }
}
