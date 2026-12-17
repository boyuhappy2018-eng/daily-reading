#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
echo "=== Building Daily Reading for macOS ==="
xcodebuild build \
  -project DailyReading.xcodeproj \
  -scheme DailyReading \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath build_mac \
  CODE_SIGNING_ALLOWED=NO

rm -rf dmg_staging
mkdir -p dmg_staging
cp -R "build_mac/Build/Products/Release/DailyReading.app" dmg_staging/
mkdir -p dmg_staging/DailyReading.app/Contents/Resources/PWA
cp -R docs/. dmg_staging/DailyReading.app/Contents/Resources/PWA/
codesign --force --deep --sign - dmg_staging/DailyReading.app
ln -s /Applications dmg_staging/Applications

DMG_OUT="$HOME/Desktop/DailyReading-macOS.dmg"
hdiutil create \
  -volname "Daily Reading" \
  -srcfolder dmg_staging \
  -ov -format UDZO \
  "$DMG_OUT"

echo "=== Success! Created $DMG_OUT ==="
open "$DMG_OUT"
