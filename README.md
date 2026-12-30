# <img src="web/mark.svg" width="40" height="40" alt=""> RunOrRaise for Mac

RunOrRaise is a native macOS window switcher and app launcher by MSX Software. Press **Command–Shift–Space** to find a window by title or launch an app. In the Mac download, press **Tab** to search open tabs across Chrome, iTerm2 and VS Code.

**[Download RunOrRaise 0.1.0 for Mac](https://runorraise.msxsoftware.com/downloads/RunOrRaise-0.1.0.zip)** · [Try the interactive demo](https://runorraise.msxsoftware.com/#demo) · [Tab search guide](https://runorraise.msxsoftware.com/tab-search) · [SHA-256 checksums](https://runorraise.msxsoftware.com/downloads/SHA256SUMS.txt)

The Mac app requires **macOS 14 or later**. The universal ZIP contains a Developer ID–signed, Apple-notarized app for Apple silicon and Intel Macs.

> The [published download](https://runorraise.msxsoftware.com/) includes tab search. The Swift source currently on `main` builds the app and window launcher only.

## How do I install RunOrRaise?

1. Download the ZIP, unzip it and drag **RunOrRaise.app** into **Applications**.
2. Open RunOrRaise. Its menu bar item shows the Accessibility permission status.
3. To focus individual windows, enable **RunOrRaise** in **System Settings → Privacy & Security → Accessibility**. Launching or activating an app works without this permission.

## How do I switch to a window by title?

Press **Command–Shift–Space**, type part of the title and press **Return**. For example, `README` finds windows whose titles include that word. Type `Code README` to narrow the matches to a Code window. Selecting an installed app opens it or brings it forward if it’s already running.

| Shortcut | Action in RunOrRaise 0.1.0 |
| --- | --- |
| Command–Shift–Space | Open the palette or move to the next result while it’s open |
| Tab | Switch to tab search or back to apps and windows without clearing the query |
| ↑ / ↓ | Move through results |
| Return | Open the selected app or focus the selected window or tab |
| Escape | Close the palette |

## How do I search tabs across apps?

Press **Command–Shift–Space**, then **Tab**. Start typing what you remember. You can leave out the app name. Matches from the app you were using appear first.

| App | Search by | Setup |
| --- | --- | --- |
| Google Chrome | Page title or domain, such as `github.com` | Allow Automation for Chrome. Tab search skips incognito windows. |
| iTerm2 | Tab title, active session name or current folder when available | Allow Automation for iTerm2. Each tab appears once, including tabs with split panes. |
| Visual Studio Code | Open text file, path or workspace | Install the [RunOrRaise Tabs extension](https://runorraise.msxsoftware.com/downloads/RunOrRaise-Tabs-0.1.0.vsix). |

**Chrome and iTerm2** may prompt for access the first time you search with the app running. Review permissions under **System Settings → Privacy & Security → Automation → RunOrRaise**.

**VS Code 1.100 or later** supports the optional extension. Press **Command–Shift–P**, choose **Extensions: Install from VSIX…**, select the downloaded file and reload your editor windows. Terminals, notebooks and diff views are excluded.

RunOrRaise fetches tabs when you enter tab search. To refresh, switch out and back with **Tab**. See the [setup and troubleshooting guide](https://runorraise.msxsoftware.com/tab-search#permissions) if a tab is missing.

## What stays on my Mac?

Search runs locally. RunOrRaise stores an installed-app cache and app and window selection history in `UserDefaults` to rank similar results. It excludes tab searches and selections from that history. The iTerm2 integration doesn’t read terminal output or shell history. The VS Code extension shares tab metadata over a per-user Unix socket and leaves file contents in the editor.

## Adding a Chrome-compatible browser

RunOrRaise reads `~/.run-or-raise/chromium-browsers.json` each time you enter tab mode. The file is optional. If the directory does not exist, create it with `mkdir -m 700 ~/.run-or-raise` so that the VS Code extension can also use it.

The file contains a JSON array. Replace the example values with the browser's display name and macOS bundle identifier.

```json
[
  {
    "appName": "Example Browser",
    "bundleIdentifier": "com.example.Browser"
  }
]
```

Find the identifier of an installed browser with `mdls -raw -name kMDItemCFBundleIdentifier "/Applications/Example Browser.app"`. Open the browser and enter tab mode. macOS may ask for Automation access. Remove the entry to stop including that browser.

The browser must implement Chrome's macOS scripting interface, including window modes, tab IDs and tab selection. Using the Chromium engine alone does not guarantee compatibility. The first entry for a bundle ID wins, with built-ins taking precedence. An invalid file leaves the built-ins available and shows a warning.

## Build and test the Swift launcher

Use macOS 14 or later and the Xcode command line tools with Swift 6. The launcher uses fuzzy matching across installed and running apps, window titles, bundle identifiers, executable names and paths. Frequently selected results rank higher when text matches are similar.

```bash
swift test
scripts/build-app.sh
open .build/RunOrRaise.app
```

`scripts/build-app.sh` builds `.build/RunOrRaise.app` and signs it. By default it uses the first available `Apple Development` code-signing identity, falling back to ad-hoc signing if no identity is available. To choose a signing identity, run the following command.

```bash
SIGN_IDENTITY="Apple Development: Your Name (TEAMID)" scripts/build-app.sh
```

Stable signing matters for Accessibility permission. If macOS still reports RunOrRaise as untrusted after a rebuild, remove the old entry from Accessibility settings and add the current `.build/RunOrRaise.app` again.

## Architecture

- `AppCoordinator` wires services and controllers.
- `CarbonGlobalHotKeyService` owns global hotkey registration.
- `StatusItemController` owns the menu bar item and menu.
- `CommandPaletteWindowController` owns the floating AppKit panel and keyboard handling.
- `CommandPaletteView` and `CommandPaletteViewModel` keep SwiftUI rendering separate from launcher behavior.
- `FuzzyCommandMatcher` ranks and highlights command results.
- `NSWorkspaceLauncher` executes app launch, app activation, and window focus behavior.

Tests cover command providers, fuzzy search, usage ranking, palette view-model behavior, keyboard handling, activation decisions, installed-app caching, and usage persistence.

## Limitations

- Window focusing depends on macOS Accessibility data and can fail if a target window closes or the app stops exposing the window through Accessibility.
- The installed-app cache is a fallback, not a background indexer.
- There is no preferences UI beyond the status menu.
- The global hotkey is currently fixed at `Command-Shift-Space`.

## Credits

RunOrRaise for macOS is inspired by [CZ-NIC/run-or-raise](https://github.com/CZ-NIC/run-or-raise).
