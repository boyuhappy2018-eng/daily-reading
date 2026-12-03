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
        #if os(macOS)
        @Bindable var bindableUpdater = updater
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("App Updates (Direct Inside Mac App)", systemImage: "arrow.down.app.fill")
                    .font(LiteraryTypography.sectionHeadingFont(size: 18))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(updater.currentVersionString)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(palette.subtleSurface)
                    .foregroundStyle(palette.secondaryInk)
                    .clipShape(Capsule())
            }

            Text("Check for newer builds and mount DailyReading-macOS.dmg straight in Finder without opening GitHub in a browser. If your repo is private, save a read-only GitHub token once below.")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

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
        #else
        EmptyView()
        #endif
    }
}
