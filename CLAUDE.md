# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

Imperator CRT Overlay is a macOS menu bar app that renders a real-time CRT/VHS screen effect as a transparent overlay on all displays. Built with pure Swift + Metal and no Xcode project: it is compiled with `swiftc` via the Makefile.

## Build & Run

| Command | What it does |
| --- | --- |
| `make build` | Compile and codesign into `build/Imperator CRT Overlay.app` |
| `make run` | Build and open |
| `make install` | Build, quit the running copy, replace the app in `/Applications` and open it |
| `make readme-screenshot` | Capture the real panel with Activate off and on into `screenshots/`; the app runs with `CRTSettings.isEphemeral`, so nothing is saved |
| `make clean` | Remove `build/` and `dist/` |
| `make dist VERSION=x.y.z` | Versioned, signed zip in `dist/`; touches nothing in git |
| `make release VERSION=x.y.z` | Bump, commit, tag, push and publish the GitHub release (from `imperator.mk`, the release part every Imperator app shares, copied from the brandbook; change it there). A small fix can carry a fourth component, `1.0.6.2` |

No test framework. Verification is a successful build plus the checks in `scripts/`, which
are plain Node and take no dependencies:

| Check | What it gates |
| --- | --- |
| `node scripts/check-toggles.mjs` | The brandbook switch recipe on every Toggle |
| `node scripts/check-pointer.mjs` | No custom hover cursor in any source |
| `node scripts/check-panel.mjs` | The panel body stays translucent over its material |
| `node scripts/check-readme.mjs` | The README still describes the app |
| `node scripts/check-hygiene.mjs` | Nothing local-only tracked, no absolute paths |
| `node scripts/check-release-zip.mjs` | The release zip carries the version, a valid signature and sdk 27.x |

Commands are kept out of comment-carrying code blocks on purpose: pasted into zsh with
interactive comments off, a trailing `# ...` turns into extra arguments.

To install: `cp -R "build/Imperator CRT Overlay.app" /Applications/`

## Architecture

Ten source files, no external dependencies:

- **main.swift**: app entry point. Creates NSApplication and AppDelegate by hand (no @main/@NSApplicationMain).
- **AppDelegate.swift**: sets up the Metal device, creates one overlay window per screen, forces dark mode, sets the accent override and installs the Edit menu (key equivalents only, the app shows no menu bar). Decides per overlay whether it is shown and whether its view keeps drawing. Listens for screen and Space changes to keep overlays on top.
- **OverlayWindow.swift**: NSPanel subclass. Borderless, transparent, mouse-passthrough, maximum window level, `.stationary` (persists through Mission Control and Show Desktop).
- **CRTMetalView.swift**: MTKView subclass that renders the CRT effect, at 30fps while an effect moves and paused otherwise. The Metal shader is compiled from an inline string (not a .metal file). The `Uniforms` struct must match between Swift and the shader source.
- **CRTSettings.swift**: singleton (`CRTSettings.shared`) holding all effect parameters. Persists to UserDefaults with `crt.*` keys. Uses `NotificationCenter` (.crtSettingsChanged, .crtPresetsChanged) to broadcast changes. Built-in and user-created presets are stored as `PresetData`.
- **StatusBarController.swift**: the panel's contents. `AppColors`, View extensions, `CRTSettingsViewModel` (ObservableObject bridging CRTSettings), `PopoverContentView` (SwiftUI), the component structs (SettingsSlider, CustomSlider, PresetRow, LaunchAtLoginToggle, PressedButtonStyle), `AboutView`/`AboutPanelController`, and `StatusBarController` (status item and panel management).
- **StatusItemIcon.swift**: the menu bar glyph, drawn in code: a 13pt screen and stand with 1pt strokes on half
  points, so they land on whole pixels at 1x and 2x, in a 16pt canvas. The panel header shows the same image.
  It replaced Lucide's `tv-minimal` PNGs and draws the same pixels at 2x.
- **DropLanding.swift**: a dropped preset glides into its place (brandbook 7.18). It wraps
  `performDragOperation(_:)` of SwiftUI's private drop view at runtime: private API, never dead code.
- **UpdateChecker.swift**: the daily update check (see Key Constraints). `UpdateChecker.shared`, an `ObservableObject` that the Updates rows observe with `@ObservedObject`. Started from `applicationDidFinishLaunching`; `UpdatesSection` in StatusBarController shows it behind an UPDATES accordion (brandbook 7.4): collapsed, last band of the body above the footer, no animation, opens itself once per launch the first time an update is available. The title stays `.secondary` even while one waits, as brandbook 7.4 requires (red text is about 1.7:1 on this panel).
- **MenuBarPanel.swift**: the menu bar panel itself, shared with the other Imperator menu bar apps. A borderless `NSPanel` over an `NSVisualEffectView`, so the corner radius is the app's to set. Owns click-outside, Escape and deactivation dismissal.

### Data flow

```
StatusBarController (MenuBarPanel + NSStatusItem)
  └─ PopoverContentView (SwiftUI, 340pt wide)
       └─ CRTSettingsViewModel (@Published properties)
            ↕ syncs bidirectionally via NotificationCenter
       └─ CRTSettings.shared (singleton, persists to UserDefaults)
            ↕ .crtSettingsChanged notification
       └─ AppDelegate → OverlayWindow[] → CRTMetalView (reads CRTSettings.shared each frame)
```

## Brandbook

This app follows the Imperator Apps BrandBook (`github.com:goranimperator/imperator-apps-brandbook`). Key rules:

- **Accent color**: `AppColors.brand` (#A01818) everywhere. Never use bare `Color.accentColor`.
- **Toggles**: `.switch` style, `.tint(AppColors.brand)`, `.scaleEffect(0.55)`, `.labelsHidden()`. A switch at the right edge anchors the scale `.trailing`: `scaleEffect` shrinks what is drawn but keeps the full layout width, so a centred one drifts off the padding. The Open at Login switch anchors `.leading` with 8pt spacing, so the gap to its label is 8pt as drawn (brandbook 7.2; it drew 19pt from the centre)
- **Sliders**: 4pt track, 14pt white knob, `AppColors.brand` fill, shadow `color: .black.opacity(0.3), radius: 2, y: 1`
- **Toggles carry no frame**: the macOS 27 switch is 54x24pt, so `scaleEffect(0.55)` gives
  29.7x13.2. A `.frame(width: 36, height: 20)` only adds invisible padding while reading as a
  size guarantee it does not provide. `controlSize` does nothing to a switch any more.
- **Buttons**: `PressedButtonStyle`: full opacity, no hover state, opacity 0.7 only while the mouse button is held down (brandbook 7.1). Nothing in the panel changes under the pointer: no hover background, tint, dimming or slide
- **Rows with a switch** are held to `.frame(height: 16)` (on the `HStack`, never the `Toggle`): the scaled switch keeps a 24pt layout height, and without it the band grows by 8pt (brandbook 7.2)
- **Bands**: every band of the panel (header, Activate, each body section, UPDATES, footer) has 16pt at the sides and 12pt at the top and bottom (brandbook 4.1)
- **Header**: `HStack { Glyph, AppName(.headline), Spacer }`, padding H:16 V:12. The on/off switch is its own row under it, as in imperator-eq: `ACTIVATE` (11pt .semibold .secondary) left, the switch right with `scaleEffect(0.55, anchor: .trailing)`, the row held to 16pt, padding H:16 V:12, dividers above and below. With the switch off, everything between that row and the footer, Updates section included, fades to 0.3 opacity, as in imperator-eq, and stays usable. The glyph is the app's own menu bar icon, 16pt, `.renderingMode(.template)` (brandbook 9.1), drawn 1pt inside its image on each side and pulled out by `.padding(.horizontal, -1)`, so it sits 16pt from the panel edge and 8pt from the name as drawn
- **Footer**: `HStack { LaunchAtLoginToggle, Spacer, About, Quit }`, padding H:16 V:12
- **Accordions**: `CollapsibleHeader`, as in imperator-eq: title 11pt .semibold .secondary, the active choice after it in regular behind an 8pt `AppColors.brand` dot, chevron.right 11pt .medium .secondary at the trailing edge, rotation 90°. They open and close without animation and hold plain rows, no `ScrollView`. Preset rows are radio rows (brandbook 7.5: a row with tools at its right marks the active one with a radio mark at its left): `ActiveDot` at 13pt, a 13pt name in one weight whether active or not, 8pt between grip, mark and name, 4pt between rows, the list pulled out 8pt so the grip sits 16pt from the panel edge like every band, the grip in `.secondary` with a `DragGrip` on the left of the user's own and an empty slot of the same width on the built-in ones; pencil and trash are always shown on the user's own, in the text colour (never red), with no hover, and trash asks before deleting; a changed user preset shows the red Update pill (12pt semibold, brandbook 3.2); the save button right-aligned above the list. The user's own presets reorder by drag (`PresetListView`, Apple's drag to reorder: `.reorderable()` on your own presets and `.reorderContainer(for:)` on the stack, Move Up and Move Down for VoiceOver); the built-in rows never move. The list states its own height, so keep it free of `ScrollView`
- **Dark mode forced**: `NSApp.appearance = NSAppearance(named: .darkAqua)`
- **Bundle ID**: `com.goranimperator.ImperatorCRTOverlay`

## Key Constraints

- **No Xcode**: Build uses `swiftc` directly. Asset catalogs require `actool` (full Xcode); the Makefile has a fallback `|| true`.
- **Swift 6**: `SWIFT_SETTINGS` in the Makefile passes the brandbook's house set: `-swift-version 6 -default-isolation MainActor` and the upcoming features `NonisolatedNonsendingByDefault`, `InferIsolatedConformances` and `MemberImportVisibility`. Everything is main actor by default, and Swift 6 checks that at runtime: a closure AppKit may call off the main thread must be `nonisolated`, or it traps there. `StatusItemIcon` is that case (NSImage calls its drawing handler on whatever thread draws the image). `CRTMetalView` draws on main: MetalKit marks both delegate methods `NS_SWIFT_UI_ACTOR`. With `MemberImportVisibility` each file imports the modules whose members it uses, such as `Combine` for `@Published`.
- **Shader changes**: The Metal shader is an inline string in CRTMetalView.swift. The `Uniforms` struct in Swift and the shader `struct Uniforms` must stay in sync: field order matters for Metal buffer layout. Bind it with `MemoryLayout<Uniforms>.stride`, not `size`.
- **Ad-hoc codesigning** is mandatory (`codesign --sign - --force --deep`) or Gatekeeper blocks the app.
- **Build stamp** must read `minos 27.3 / sdk 27.x (whatever SDK is installed, the gates check the 27 generation)`. Two separate flags produce it, and both
  are load-bearing. `-target arm64-apple-macos27.3` sets `minos`: without it swiftc stamps the
  minimum with the toolchain's version (measured: `minos 27.0`), which contradicts
  `LSMinimumSystemVersion 27.3`.
  `-platform_version` pins `sdk` explicitly instead of trusting the linker default, and `sdk`
  is what AppKit reads to decide which generation of control to draw. Verify after any
  Makefile edit:
  `otool -l "build/Imperator CRT Overlay.app/Contents/MacOS/CRTImperator" | grep -A4 LC_BUILD_VERSION`
- **The menu bar panel is the app's own**, `Sources/MenuBarPanel.swift`, not an `NSPopover`.
  Do not go back to `NSPopover`: it exposes no radius, and neither frame it draws is the one
  macOS uses in the menu bar. The measurements and the reason for the 16.75 continuous corner are
  in the README's "The menu bar panel" section and in brandbook 6.1; read them there rather than
  restating them. No arrow and no animation, on purpose (`animationBehavior = .none`).
  `MenuBarPanel` owns click-outside, Escape and deactivation dismissal, so the app must not add
  monitors of its own.
- **Panel content must be rigid.** The panel grows and shrinks with its content's minimum
  height. A `ScrollView` has a minimum height of zero, so a ScrollView in an accordion opens
  with no height at all: the presets list and its Save button vanished that way. Accordions
  also toggle without animation: the window resizes at once, and animated content slid
  against it so the whole panel jumped. Do not change `MenuBarPanel`'s sizing to work around
  either; three other apps rely on its `contentHeight` hook.
- **Rendering pauses** when an overlay is hidden or nothing in it moves
  (`CRTSettings.isAnimated`), and draws once per settings change instead. A running 30fps
  loop behind a switched-off overlay cost about 11% of the GPU.
- **Shader time wraps every 60 s.** Past about two minutes the Float products inside
  `hash21` lose every fractional bit and the VHS and static effects die.
- **Activate state is stored** (`crt.isActive`). The overlay starts the way it was left; a first
  run, or a build that predates the key, starts on.
- **Screens**: `crt.knownScreens` remembers every display seen. A new display starts on; one
  the user switched off stays off.
- **Dialogs from the panel are sheets on it** (`beginSheetModal(for:)`), never `runModal()`.
  The panel floats at `.popUpMenu`, above the level of an app-modal alert, so a modal alert
  opens underneath it.
- **Settings writes**: `syncToSettings()` writes only the values that changed. Every setter
  saves and notifies, and the effect setters clear the active preset.
- **Preset state**: a preset holds every slider, Intensity included (presets saved before
  1.0.3 take the intensity in use when they are loaded). `activePresetName` is the exact
  match and clears on the first slider edit. `basePresetName` is the user preset the values came from and survives edits; the
  Update pill on that row shows while `isBasePresetModified` is true.
- **Panel background**: `AppColors.popoverBackground` is `Color.black.opacity(0.15)`, the
  brandbook tint laid over the panel's `.popover` material. It must stay translucent; an
  opaque fill hides the material. `scripts/check-panel.mjs` gates this.
- **Hover cursor**: never change it. No `pointerStyle`, no `NSCursor.push()`/`pop()`, no
  `linkPointer()` helper. macOS does not put a hand on a control, so neither does this app.
  `scripts/check-pointer.mjs` gates this.
- **Update checker is deliberate, keep it.** One `GET` a day (a failed check retries on the next hourly tick) to
  `api.github.com/repos/goranimperator/imperator-crt-overlay/releases/latest` is the app's only
  network traffic. It sends nothing but the app name and version as User-Agent. Do not widen
  what it sends and do not remove it as unrequested network code. On by default with a switch
  (`checkForUpdates`) and Check Now, which runs even with the switch off. The notification
  permission is asked only when there is an update, one notification per version
  (`notifiedUpdateVersion`). Links open only for `https://github.com`. Versions compare
  numerically per component. Only a successful check counts toward the day
  (`lastUpdateCheck`). A newer release found is kept in `latestKnownVersion` and
  `latestKnownPage`, restored at launch and left showing when a later check fails. Installing stays manual: the app is not notarized and Sparkle is ruled
  out (third-party library, key per app). Needs the repo public and a `.app` bundle.
- **LSUIElement = true**: No Dock icon. Menu bar only.
- **Remote**: GitHub at `github.com:goranimperator/imperator-crt-overlay.git`
