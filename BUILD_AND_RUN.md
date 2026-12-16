# Daily Reading — Build, Run, Download DMG & CloudKit Sync Guide

**Daily Reading** is a universal SwiftUI + SwiftData application targeting **macOS 14.0+**, **iOS 17.0+**, and **iPadOS 17.0+** featuring:
- **Bundled Month 1 Curriculum (28 Days / Units 1–4):** Exact Section 7 Day 1–2 synced progress preserved alongside verified public-domain readings for Days 3–28, **Craft Notes #1–24**, **Weekly Craft Quizzes #1–4**, **Monthly Milestone Exam #1**, and **140 Vocabulary Words**.
- **4-Pillar 3-Year Sustainability (Days 29–1,095):**
  1. `CurriculumHorizonPlanner` mapping Units 1–12+ across the Grade 10–12 IB Literature & Philosophy spiral.
  2. In-App AI 7-Day Unit Generator (`AICurriculumService` supporting OpenAI / DeepSeek / custom Chat Completions endpoints).
  3. Remote JSON Feed Subscription (`fetchRemoteFeed`).
  4. Zero-API-Key Prompt Copy + `.json` File / Clipboard Pack Importer validated by `CurriculumValidator`.

---

## Folio upgrade and compatibility

- Export a JSON backup before switching clients. The Folio app reads old backups and writes version 2 with per-item edit times. Upgrade both ends before resuming sync. Older builds can discard edit history. Use separate copies of the backup to try a branch alongside the published version.
- Mac Wi-Fi sharing starts off. Turn it on only on a trusted network and scan a new direct pairing code after restarting it. Local HTTP is unencrypted. The HTTPS page uses a separate Gist token, entered on each browser session. Gists are unlisted, readable by anyone with the URL. Keep sensitive notes local.
- Use **Passage** to omit stored memories, **Guided** for earlier readings, selected profile data, mistakes and recent turns, or **Deep** to include prior writing. Saved chats can sync in every mode. Copy for ChatGPT only includes the current passage and question. Paste it into ChatGPT manually. Direct OpenAI API calls require separate billing.
- Generated texts and attributions need review. Open the source in the preview before adding a unit or special reading. Quote checks match wording against the in-app passage and cannot certify an edition or an interpretation.
- Run `python3 scripts/build_pwa.py` to rebuild the web app. Run `python3 scripts/test_folio_web.py` with Playwright and Chromium to check the browser flows using local fixtures. The standalone legacy HTML demo is separate from the installed web app in `docs/`.

## 1. Zero-Coding Way: Download Pre-Built macOS `.dmg`

1. Open the GitHub Releases page in Safari or Chrome:
   - **`https://github.com/boyuhappy2018-eng/daily-reading/releases`**
2. Download **`DailyReading-macOS.dmg`**.
3. Double-click the `.dmg` file and drag **`DailyReading.app`** into **`Applications`**.
4. **First Launch (Unsigned Build Gatekeeper Note):** Because this binary is ad-hoc signed without an Apple Developer ID certificate, macOS may block double-clicking once. Right-click (Control-click) **`DailyReading.app`** in Applications -> click **Open** -> click **Open** in the confirmation dialog (needed only once).

---

## 2. Building on Your Mac (One-Click `.command` or Xcode)

- **One-Click DMG Builder:** Double-click `DoubleClick_Build_DMG_On_Mac.command` in Finder to compile `DailyReading.app` and drop a fresh `DailyReading-macOS.dmg` onto your Desktop (requires Xcode installed from the Mac App Store).
- **Or open in Xcode:**
  ```bash
  open DailyReading.xcodeproj
  ```
  Select the **`DailyReading`** scheme, pick **My Mac**, **iPhone Simulator**, or **iPad Simulator**, and press **`Cmd + R`**.

---

## 3. Command-Line Verification (All 3 Apple Platforms)

```bash
# 1. Pure-Swift Core Domain, Month 1 & Sustainability Test Suite
swift test --package-path Packages/DailyReadingCore

# 2. macOS 14+ Target
xcodebuild test \
  -project DailyReading.xcodeproj \
  -scheme DailyReading \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO

# 3. iOS 17+ (iPhone Simulator)
IPHONE_ID=$(xcrun simctl list devices available | grep -E "iPhone 16|iPhone 15" | head -n 1 | sed -E 's/.*\(([0-9A-F-]+)\).*/\1/')
xcodebuild test \
  -project DailyReading.xcodeproj \
  -scheme DailyReading \
  -destination "platform=iOS Simulator,id=$IPHONE_ID" \
  CODE_SIGNING_ALLOWED=NO

# 4. iPadOS 17+ (iPad Simulator)
IPAD_ID=$(xcrun simctl list devices available | grep -E "iPad Pro|iPad Air" | head -n 1 | sed -E 's/.*\(([0-9A-F-]+)\).*/\1/')
xcodebuild build \
  -project DailyReading.xcodeproj \
  -scheme DailyReading \
  -destination "platform=iOS Simulator,id=$IPAD_ID" \
  CODE_SIGNING_ALLOWED=NO
```

---

## 4. Enabling Your Apple Developer Team ID for iCloud / CloudKit Sync

1. Open `DailyReading.xcodeproj` -> select target **`DailyReading`** -> **Signing & Capabilities**.
2. Set **Team** to your Apple Developer Program Team and change **Bundle Identifier** (e.g., `com.<yourname>.dailyreading`).
3. Switch `CODE_SIGN_ENTITLEMENTS` in Build Settings from `App/Resources/DailyReading.entitlements` to `App/Resources/DailyReading.CloudKit.entitlements` and update `ModelContainerFactory.cloudKitContainerIdentifier` (`App/Persistence/ModelContainerFactory.swift`) to match `iCloud.<your.bundle.id>`.
4. Add **iCloud -> CloudKit** and **Background Modes -> Remote notifications** capabilities, then turn on **Prefer iCloud Private Database Sync on Launch** in **Settings, Sync & Owl Lab**.
