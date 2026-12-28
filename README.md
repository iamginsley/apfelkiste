# Apfelkiste

"Programs and Features" for the Mac: every app in one sortable list, with size, version, source and when you
last used it. Uninstall an app together with everything it leaves behind in `~/Library`.

- **List:** icon, name, version, size on disk with a bar relative to the biggest app, source (App Store,
  Homebrew, downloaded directly, Apple) and last activity. Sort by any column, search by name or bundle ID.
- **The crate:** the signature element. Every app in view lies in a wooden crate as an apple: its area is the disk
  space, its color the time since it was last used, its icon the sticker on the fruit. Click one to pick it.
  Leftovers of removed apps are apple cores. See "Design".
- **Last activity:** Spotlight's "last opened" is missing for many apps (login items, Setapp, helpers), so it
  is combined with Spotlight's usage days, the modification dates of the app's own files in `~/Library`
  (preferences, caches, web data, saved state, container) and whether it is running right now.
- **Panel:** the picked app with name and size like a price sign, what removing it really frees, and "Entfernen"
  and "Zurücksetzen" always in the same place. With nothing picked it shows how fresh the crate is.
- **Fallobst (windfall):** apples are green when used in the last 30 days, yellow while they ripen, brown and
  fallen over once they haven't been opened for 90 days (adjustable in the settings). The "Fallobst" section
  collects these candidates for cleaning up.
- **Clean uninstall:** finds leftovers (Application Support, caches, preferences, containers, group
  containers, logs, saved state, web data, launch agents) and moves the app and the selected leftovers to
  the Trash. Nothing is deleted permanently. Running apps are asked to quit first. App Store apps owned by
  root trigger Finder's admin prompt.
- **Reste (leftovers of removed apps):** a section that lists what apps left behind after they were
  dragged to the Trash, grouped by bundle ID, with size. See "How orphaned leftovers are found" below.
- **Reset:** keeps the app and moves only its data (preferences, caches, containers, saved state) to the Trash,
  so it starts like freshly installed. Services, helpers and installer files stay. Context menu, panel
  or ⌥⌘⌫.
- **Full Disk Access:** without it macOS hides other apps' containers. Granted once, it stays: a hint above the
  list explains it until it is granted or closed for good, offers a restart if macOS needs one, and the settings
  show the state. Debug builds are
  a separate app for macOS ("Apfelkiste Dev"), so they never take the permission away from the installed one.
- Homebrew casks are recognized; the uninstall sheet offers `brew uninstall --cask --zap` to copy.
- No backend, no account, no network. Nothing leaves the Mac.

## Design

Its own look, a crate at the market, instead of Apple's glass and sidebar:

- **One heart:** the crate. `CratePacking` piles the apples (big ones roughly first, each dropped where it rests
  lowest) and picks the largest scale that still fits; it is pure and deterministic. VoiceOver gets a summary,
  everything in the crate is also in the list.
- **Red (`Remove`) always and only means "goes to the Trash".** Green, yellow and brown always and only mean how
  long an app has been lying around; tilt shows windfall without color.
- **Lettering:** system font, heavy and compressed (`Font.sign`), for names, titles and amounts. Text stays SF.
- **Surfaces** are opaque and flat, light and dark follow the system. All colors are tokens in the asset catalog;
  text reaches at least 4.5:1.
- Actions are named directly ("Entfernen", "Zurücksetzen") and never hide behind an icon.

## How leftovers are matched

`LeftoverFinder` only looks, it never deletes. It searches `~/Library`, `/Library`, launchd and installer receipts.

- **Sure matches** (preselected): `<folder>/<bundleID>` in both libraries and entries that start with
  `<bundleID>.` (helpers, `ByHost` preferences, privileged helpers). An entry is never claimed if a longer
  installed bundle ID matches it (`com.foo.app` never takes `com.foo.app.pro`).
- **Background services** (preselected): launch agents and daemons in `~/Library` and `/Library` that are
  named after the app, list it in `AssociatedBundleIdentifiers`, or run a program from inside its bundle.
  The privileged helper a daemon runs comes along. Services are stopped (`launchctl bootout`) before removal.
- **Installer receipts** (preselected): the `.pkg` that installed the app is found by checking third-party
  receipts for the bundle (`pkgutil --file-info` returns nothing for bundles on current macOS). Its receipt is
  forgotten (`pkgutil --forget`). Files it installed elsewhere are offered (at most 40, never system places).
- **Likely matches** (offered, not preselected): group containers with the app's team ID prefix (shared by all
  apps of that vendor), and folders named after the app in Application Support, Caches and Logs.
- Apps protected by SIP (Safari, apps that resolve into `/System`) are listed but can't be uninstalled.

## How orphaned leftovers are found

`OrphanFinder` lists entries in `~/Library` (Application Support, Caches, Containers, Preferences, Saved
Application State, HTTPStorages, WebKit, Logs) that are named after a bundle ID with at least three parts, plus
launch agents and daemons whose program no longer exists. An ID counts as orphaned when no installed app is that
ID, a prefix of it or an extension of it, and LaunchServices knows no app with it outside the Trash.

- `com.apple.` entries are only offered for Apple apps from the App Store (GarageBand, iMovie, iWork, Xcode …);
  everything else of Apple's belongs to macOS.
- Data shared by SDKs (Firebase, Crashlytics, Amplitude …), app groups and command line tools (SwiftPM,
  Python, Docker …) is never offered.
- When another app of the same vendor is still installed, the group is marked "bitte prüfen" and left out of
  "Alle auswählen".
- Nothing is preselected; removal goes to the Trash like an uninstall.

## How removal works

`UninstallPlan` decides everything before anything is touched:

1. The app is asked to quit.
2. Items outside the home folder or owned by root (App Store apps, `/Library`, daemons, receipts) go into one
   shell script run with `do shell script … with administrator privileges`: one password prompt. It stops
   daemons, moves the items into the user's Trash (`mv`, with Finder-style names on collisions) and forgets
   receipts. Cancelling the prompt leaves everything untouched, because this step runs first.
3. Launch agents in the user's session are stopped.
4. Everything in the home folder goes to the Trash through Finder (`NSWorkspace.recycle`).

Nothing is deleted permanently. Items root moved into the Trash stay root-owned, as with Finder, so emptying
the Trash asks for the password again.

Not yet covered: leftovers of apps that are already gone, login items registered with `SMAppService`
(macOS cleans those up when the app disappears), system extensions.

## Distribution

No App Sandbox, so no Mac App Store: the sandbox doesn't allow reading other apps' data or moving them
to the Trash. Distribution is Developer ID signed and notarized, see [docs/release.md](docs/release.md).

macOS asks once for "access data from other apps" when Apfelkiste looks into another app's container.
Leftovers in protected places are only found with that permission (or Full Disk Access).

## Project structure

```
Apfelkiste/
  App/                  App entry, menu commands, launch flags
  Core/Models/          InstalledApp, AppSource, Freshness, Leftover
  Core/Repositories/    AppRepository (live: LocalAppRepository)
  Core/Services/        AppScanner (bundles, Spotlight last use, signature team), DirectorySize,
                        HomebrewCasks, LeftoverFinder, Uninstaller (quit, Trash via Finder)
  Core/Demo/            Demo repository and icons for screenshots and tests (Debug only)
  Design/               Theme (tokens, lettering, buttons), FreshnessApple and CoreMark, AppIconView with cache
  Features/Crate/       CrateView (signature element) and CratePacking
  Features/Apps/        Main window: top bar, table, panel, view model
  Features/Orphans/     Leftovers of removed apps
  Features/Uninstall/   Uninstall sheet and view model
  Features/Settings/    Settings (windfall threshold)
ApfelkisteTests/        Unit tests (freshness, leftover matching, casks, sizes, view models),
                        snapshot render and an opt-in scan of the real Mac
scripts/                release.sh (DMG, notarization), make-icon.swift (renders the app icon), publish-site.sh
site/                   Website with download, privacy policy and imprint (German), plain HTML for GitHub Pages
docs/                   Release guide
```

## Run

```
cp Config.example.xcconfig Config.xcconfig
xcodegen generate
open Apfelkiste.xcodeproj
```

Debug launch flags: `-ApfelkisteDemo` (sample apps, nothing touches the disk),
`-ApfelkisteFilter windfall|orphans|appStore|homebrew|direct|apple`, `-ApfelkisteSelect <name>`,
`-ApfelkisteUninstall` (opens the uninstall sheet for the selected app), `-ApfelkisteNoAccess` (pretends Full Disk Access is missing).

Tests: `xcodebuild test -scheme Apfelkiste -destination 'platform=macOS'`.
Snapshots: `TEST_RUNNER_SNAPSHOT_DIR=/some/dir xcodebuild test … -only-testing:ApfelkisteTests/SnapshotRender`,
only some of them with `TEST_RUNNER_SNAPSHOT_ONLY=alle-hell,reste`. The website uses these, always with demo apps.
Scan this Mac: `TEST_RUNNER_REAL_SCAN=1 xcodebuild test … -only-testing:ApfelkisteTests/RealScanSmoke`.
