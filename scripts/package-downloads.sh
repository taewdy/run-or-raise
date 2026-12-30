#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

distribution=.build/distribution
app="$distribution/Notarized/RunOrRaise.app"
extension=.build/RunOrRaise-Tabs.vsix
if [[ ! -d "$app" || ! -f "$extension" ]]; then
  echo "Export the notarized Xcode archive and package the VS Code extension first." >&2
  exit 1
fi

version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
extension_version="$(node -p "require('./vscode/package.json').version")"
archive="RunOrRaise-$version.zip"
vsix="RunOrRaise-Tabs-$extension_version.vsix"
staging="$(mktemp -d "$distribution/downloads.XXXXXXXX")"
trap 'rm -r "$staging"' EXIT

# Keep the stapled ticket readable when the app is installed for multiple users.
ditto "$app" "$staging/RunOrRaise.app"
chmod 644 "$staging/RunOrRaise.app/Contents/CodeResources"
ditto -c -k --norsrc --keepParent "$staging/RunOrRaise.app" "$staging/$archive"
ditto -x -k "$staging/$archive" "$staging/check"
check="$staging/check/RunOrRaise.app"
for architecture in arm64 x86_64; do
  lipo "$check/Contents/MacOS/RunOrRaise" -verify_arch "$architecture"
done
codesign --verify --strict --all-architectures -R='identifier "com.msxsoftware.RunOrRaise" and anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$check"
xcrun stapler validate "$check"
spctl --assess --type execute "$check"
syspolicy_check distribution "$check"

unzip -tq "$extension"
unzip -p "$extension" extension/extension.js | cmp - vscode/extension.js
unzip -p "$extension" extension/package.json | cmp - vscode/package.json
cp "$extension" "$staging/$vsix"
(cd "$staging" && shasum -a 256 "$archive" "$vsix" > SHA256SUMS.txt)
mkdir -p web/downloads
cp "$staging/$archive" "$staging/$vsix" "$staging/SHA256SUMS.txt" web/downloads/
cat web/downloads/SHA256SUMS.txt
