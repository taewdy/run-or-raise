# RunOrRaise development and distribution

## Local release package

Run `scripts/build-app.sh --package-local` to build a universal release ZIP under `.build/packages/`. This leaves the development app in place. The script checks the extracted app’s signature and verifies both Apple silicon and Intel binaries.

This package is for local testing. It uses the existing development signing settings and has no notarization or Mac App Store distribution signature. The full launcher depends on cross-app Accessibility, Automation and a local VS Code socket. See [Apple’s App Sandbox restrictions](https://developer.apple.com/documentation/security/protecting-user-data-with-app-sandbox) before planning a separate store build.

## Direct distribution

The product page at [runorraise.msxsoftware.com](https://runorraise.msxsoftware.com/) is a Cloudflare Worker that redirects HTTP to HTTPS in `worker.mjs` and serves the files in `web/`. The demo searches sample data. The downloads section contains the notarized universal Mac app, the optional VS Code extension and SHA-256 checksums.

Use Xcode and XcodeGen to create the universal macOS archive. Set `DEVELOPMENT_TEAM` to the team ID associated with the Apple Development certificate on the build Mac.

```bash
swift test
npm --prefix vscode test
DEVELOPMENT_TEAM=YOUR_TEAM_ID scripts/archive-mac.sh
```

The archive uses the bundle identifier `com.msxsoftware.RunOrRaise`, the Hardened Runtime and the Automation entitlement. The local Swift package build retains its development bundle ID. Permissions and usage history are separate between the two identities.

### Developer ID signing and notarization

For a new release, choose a fresh version and build number in `Resources/Info.plist` before archiving. Submit the archive to [Apple for notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) with the signed-in Xcode team. Automatic signing can create a cloud-managed certificate. Keep the archive in place until export completes.

```bash
xcodebuild -exportArchive -allowProvisioningUpdates \
  -archivePath .build/distribution/RunOrRaise.xcarchive \
  -exportOptionsPlist Resources/DeveloperIDExport.plist \
  -exportPath .build/distribution/Submission
```

After acceptance, export the signed application into a fresh output directory. If Xcode reports that the archive is still processing, wait and retry the export step. Save previous exports elsewhere before starting the next release.

```bash
xcodebuild -exportNotarizedApp \
  -archivePath .build/distribution/RunOrRaise.xcarchive \
  -exportPath .build/distribution/Notarized
npm --prefix vscode run package
scripts/package-downloads.sh
```

The packaging script extracts the ZIP and checks the bundle ID, Developer ID signature, stapled ticket, Gatekeeper assessment and both CPU architectures. It also compares the packaged extension with its source. Update the versioned links in `README.md`, `web/index.html` (including structured data) and `web/tab-search.html` and the attachment headers in `web/_headers` to match the generated files. Keep credentials, Xcode archives and local test packages outside `web/`.

### Website deployment

Run the website tests with Node.js 24 from the repository root. They check redirects, metadata, links, versioned downloads, the sitemap and the error page.

```bash
npm --prefix Tests/Website ci
npm --prefix Tests/Website test
```

Google Analytics is configured in `web/analytics.js` and runs only on the production hostname. It stays off while `measurementId` is empty. Downloads are recorded as `app_download` events. Any new analytics host also needs to be allowed in the Content-Security-Policy in `web/_headers`.

Review the contents of `web/` before uploading. The custom domain is configured in `wrangler.jsonc`. Run these commands from the repository root with the Cloudflare account for msxsoftware.com.

```bash
npx wrangler@4.177.0 deploy --dry-run
npx wrangler@4.177.0 deploy
```

## Build the VS Code extension

Install the local companion extension once. To build the VSIX from the repository root, use Node.js 22 or newer and npm.

```bash
mkdir -p .build
npm --prefix vscode test
npm --prefix vscode run package
code --install-extension .build/RunOrRaise-Tabs.vsix
```

You can also use **Extensions → Install from VSIX…** in VS Code. Reload existing windows if necessary. The extension exposes open text editors in each window through a per-user Unix socket. Closing a tab makes its temporary ID invalid. Terminals, notebooks and diff views are excluded.

## Implementing a different integration

Create a Swift type conforming to [TabProvider](Sources/RunOrRaiseApp/Services/TabProvider.swift) and add an instance to `TabProviderConfiguration.builtIns`. Give it an app name and bundle identifier. Implement `listTabs()` to return `AppTab` values and `focusTab(_:)` to select one. Use a stable tab identifier and, when necessary, a container identifier such as a window ID. Return an empty list for a closed app and throw if a selected tab is gone.

For apps that expose macOS scripting, [ITermTabProvider](Sources/RunOrRaiseApp/Services/ITermTabProvider.swift) shows how to reuse the Automation runner. [VSCodeTabProvider](Sources/RunOrRaiseApp/Services/VSCodeTabProvider.swift) shows an integration using a local extension. The registry tests demonstrate a complete provider with no external app dependency.

## Architecture

- `AppCoordinator` wires services and controllers.
- `CarbonGlobalHotKeyService` owns global hotkey registration.
- `StatusItemController` owns the menu bar item and menu.
- `CommandPaletteWindowController` owns the floating AppKit panel and keyboard handling.
- `CommandPaletteView` and `CommandPaletteViewModel` keep SwiftUI rendering separate from launcher behavior.
- `FuzzyCommandMatcher` ranks and highlights command results.
- `TabProviderRegistry` queries providers concurrently and combines results in registration order.
- `TabSnapshot` filters tabs and prioritises the previously active application.
- `TabTarget` routes selection back to the provider that listed the tab.
- `NSWorkspaceLauncher` executes app launch, app activation, window focus and tab selection.
