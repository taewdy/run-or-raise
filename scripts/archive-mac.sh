#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEAM="${DEVELOPMENT_TEAM:-}"
if [[ -z "$TEAM" ]]; then
  echo 'Set DEVELOPMENT_TEAM to the Apple Developer team ID to use for the archive.' >&2
  exit 2
fi
mkdir -p .build/distribution
xcodegen generate --spec project.yml
xcodebuild archive -project RunOrRaise.xcodeproj \
  -scheme RunOrRaise -configuration Release -destination 'generic/platform=macOS' \
  -archivePath "$PWD/.build/distribution/RunOrRaise.xcarchive" \
  -derivedDataPath "$PWD/.build/distribution/DerivedData" \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Apple Development"

APP=".build/distribution/RunOrRaise.xcarchive/Products/Applications/RunOrRaise.app"
codesign --verify --strict "$APP"
for architecture in arm64 x86_64; do
  lipo "$APP/Contents/MacOS/RunOrRaise" -verify_arch "$architecture"
done
plutil -lint "$APP/Contents/Info.plist" "$APP/Contents/Resources/PrivacyInfo.xcprivacy"
