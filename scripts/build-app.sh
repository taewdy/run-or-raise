#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIGURATION="${CONFIGURATION:-debug}"
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
cd "$ROOT_DIR"

BUILD_FLAGS=(--configuration "$CONFIGURATION")
APP_DIR="$ROOT_DIR/.build/RunOrRaise.app"
case "${1:-}" in
  --package-local)
    BUILD_FLAGS=(--configuration release --arch arm64 --arch x86_64)
    PACKAGE_DIR="$ROOT_DIR/.build/packages"
    mkdir -p "$PACKAGE_DIR"
    STAGING="$(mktemp -d "$PACKAGE_DIR/staging.XXXXXXXX")"
    trap 'rm -r "$STAGING"' EXIT
    APP_DIR="$STAGING/RunOrRaise.app"
    ;;
  "") ;;
  *) echo "Usage: $0 [--package-local]" >&2; exit 2 ;;
esac

swift build "${BUILD_FLAGS[@]}"
BIN_DIR="$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)"
if [[ -d "$APP_DIR" ]]; then
  rm -r "$APP_DIR"
fi
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_DIR/RunOrRaise" "$APP_DIR/Contents/MacOS/RunOrRaise"
cp Resources/Info.plist "$APP_DIR/Contents/"
plutil -replace CFBundleIdentifier -string local.run-or-raise.RunOrRaise "$APP_DIR/Contents/Info.plist"
cp Resources/PrivacyInfo.xcprivacy Resources/RunOrRaise.icns "$APP_DIR/Contents/Resources/"
plutil -lint "$APP_DIR/Contents/Info.plist" "$APP_DIR/Contents/Resources/PrivacyInfo.xcprivacy"

if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(
    security find-identity -v -p codesigning |
      sed -n 's/.*"\(Apple Development:.*\)"/\1/p' |
      head -n 1
  )"
fi

if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="-"
fi

codesign --force --sign "$SIGN_IDENTITY" "$APP_DIR"
codesign --verify --strict "$APP_DIR"

if [[ "${1:-}" == "--package-local" ]]; then
  VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP_DIR/Contents/Info.plist")"
  ARCHIVE="$PACKAGE_DIR/RunOrRaise-$VERSION-local.zip"
  ditto -c -k --keepParent "$APP_DIR" "$STAGING/app.zip"
  ditto -x -k "$STAGING/app.zip" "$STAGING/check"
  CHECK_APP="$STAGING/check/RunOrRaise.app"
  codesign --verify --strict "$CHECK_APP"
  for architecture in arm64 x86_64; do
    lipo "$CHECK_APP/Contents/MacOS/RunOrRaise" -verify_arch "$architecture"
  done
  mv "$STAGING/app.zip" "$ARCHIVE"
  echo "$ARCHIVE"
else
  echo "$APP_DIR"
fi
