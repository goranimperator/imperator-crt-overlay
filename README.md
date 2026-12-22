<p align="center">
  <img src="app-icon.png" width="128" alt="Imperator CRT Overlay app icon">
</p>

<h1 align="center">Imperator CRT Overlay</h1>

<p align="center">A macOS menu bar app that lays a live CRT and VHS effect over your screen.</p>

<p align="center">
  <img src="screenshots/panel-off.png" width="340" alt="The panel with Activate switched off, the body faded">
  <img src="screenshots/panel-on.png" width="340" alt="The panel with Activate switched on">
</p>

<p align="center">
  <img src="screenshots/effect.jpg" width="700" alt="A video playing under the CRT and VHS overlay">
</p>

## What it is

The app draws a transparent overlay on top of everything else: scanlines, darkened tube
corners, vignette, flicker, RGB fringing, tape noise and jitter. The overlay is rendered in
Metal, at 30fps while something in it moves, and ignores the mouse, so you keep working
underneath it.

Everything lives in the menu bar. There is no Dock icon and no window to manage.

- Ten effect sliders, plus a master intensity
- Built-in presets, and your own saved on top of them
- Per display: turn the overlay on for one screen and leave the others alone
- Stays put through Mission Control, Spaces and Show Desktop
- Open at Login toggle
- A daily check for a newer release, with a switch to turn it off

Requires macOS 27.3 or later, Apple silicon. Built and tested on macOS 27.3.

Install at your own risk. The app is not notarized and carries no Apple Developer signature,
so macOS cannot vouch for it. It is provided as is, with no warranty, under the MIT license.

## Install

Download the zip from [Releases](https://github.com/goranimperator/imperator-crt-overlay/releases),
unpack it, and drag `Imperator CRT Overlay.app` into `/Applications`.

The app is ad-hoc signed, so Gatekeeper blocks the first launch. Clear the quarantine flag:

```bash
xattr -dr com.apple.quarantine "/Applications/Imperator CRT Overlay.app"
```

Or open the app once and choose **Done**. Then open **System Settings > Privacy & Security**, scroll
down and choose **Open Anyway**. Right-clicking the app and choosing **Open** no longer gets past
Gatekeeper.

## Permissions

| Permission | When | Why |
| --- | --- | --- |
| Notifications | Only when a newer release is out, never at first launch | One banner per new version. Deny it and the panel still shows the update |

No Accessibility, Screen Recording or Automation grant. The overlay is an ordinary borderless
window that passes mouse events through. Open at Login uses `SMAppService`, which registers
the app with the system without a permission prompt.

## Network

One request a day, the update check (a failed check retries on the next hourly tick): a `GET` to
`api.github.com/repos/goranimperator/imperator-crt-overlay/releases/latest`. It sends nothing
but the app's name and version as the User-Agent GitHub requires. No telemetry, no analytics,
nothing about you. Turn it off with **Check for updates** in the panel.

## Use

Click the menu bar icon to open the panel.

| Control | What it does |
| --- | --- |
| Activate switch | Turns the overlay on and off. With it off the rest of the panel fades but stays usable, so you can set up a look first |
| Intensity | Master strength for every effect below. Saved with presets |
| Scanlines | Horizontal line darkness |
| Vignette | Corner falloff |
| Flicker | Brightness wobble over time |
| Noise | Static grain |
| Curvature | Darkens the corners and edges, the shadow of a curved tube. The image itself is not warped |
| RGB Dark | Shadow mask darkening between phosphor stripes |
| RGB Color | Colour separation across the stripes |
| VHS | Tape smear and chroma bleed |
| Static | Horizontal jump and tearing |
| Size | Scale of the pattern: the pitch of the scanlines, the RGB grid, the VHS bands and the static blocks |
| Screens | One switch per display. A display the app has not seen before starts on |
| Presets | Your own presets and the Save button on top, the built-in looks below them. A preset holds every slider, Intensity included. Saving under an existing name overwrites that preset. Change a slider while one of your own presets is selected and an Update button appears on its row, which saves the changes into it. A pencil on each of your own presets renames it, and a trash deletes it after asking. Drag your own presets up and down to reorder them: the row lifts, the others slide out of its way, and when you let go it glides into its new place. The built-in looks stay where they are |

Settings are written to `UserDefaults` under `crt.*` keys and survive a restart, the Activate switch included: the overlay comes back on or off the way you left it.

### Updates

Once a day the app asks GitHub for the latest release and compares it with its own version.
A failed check does not count toward the day, so it retries within the hour. A newer version
stays in the panel across restarts until you install it.
A newer one shows in the panel's UPDATES section, which opens itself the first time an update appears, and as one notification per version. The
Download button and the notification open the release page, nothing more. **Check Now** runs
even with the daily check switched off.

Installing is by hand. A downloaded update meets Gatekeeper again, so run the `xattr` command
from Install again.

Opening the app again from Finder or Spotlight opens the panel, which is the way back to the settings if the menu bar icon is hidden.

## Build

No Xcode project. The app is compiled with `swiftc` from a Makefile, in Swift 6 language mode
with main actor isolation by default.

```bash
make build
```
```bash
make run
```
```bash
make install
```
```bash
make clean
```

`make install` builds, quits the running copy, replaces `/Applications/Imperator CRT Overlay.app`
and opens it.

```bash
make readme-screenshot
```

Replaces the two panel screenshots in `screenshots/` with the real panel, captured from its own
window with Activate off and on. The app runs without saving anything, so your own settings stay
as they are. The terminal that runs it needs Screen Recording permission.

The build stamps the binary with the installed SDK, separately from the deployment target of
macOS 27.3:

```
minos 27.3
  sdk 27.3
```

Both halves matter. AppKit picks which generation of a control to draw from the `sdk` field
in `LC_BUILD_VERSION`, not from the macOS it is running on, so a binary stamped with an old
SDK draws old switches and old control chrome forever. The `minos` half has to match the macOS
27.3 this `Info.plist` advertises: without an explicit `-target`, swiftc stamps the minimum
with the toolchain's own version. `-platform_version` then pins the SDK rather than leaving it
to the linker default, so the stamp follows each Xcode upgrade. Check both with:

```bash
otool -l "build/Imperator CRT Overlay.app/Contents/MacOS/CRTImperator" | grep -A4 LC_BUILD_VERSION
```

Ad-hoc codesigning runs as part of `make build` and is not optional. Without it Gatekeeper
refuses the bundle outright.

## Release

```bash
make dist VERSION=x.y.z
```

Builds the app, stamps the version into the built bundle, re-signs it and writes
`dist/Imperator-CRT-Overlay-x.y.z.zip`. It touches nothing in git.

```bash
make release VERSION=x.y.z
```

Bumps `Info.plist`, commits, tags `vx.y.z`, pushes, and publishes the GitHub release with the
zip attached. A small fix can carry a fourth component (`v1.0.0.1`). It refuses to run on a dirty
working tree. Release notes come from `release-notes.md`. The `check-version` and `release`
targets live in `imperator.mk`, the release part every Imperator app shares; the Makefile keeps
the build, `install`, `dist` and the screenshots.

## Layout

Ten Swift files, no external dependencies.

| File | What is in it |
| --- | --- |
| `Sources/main.swift` | Entry point. Builds `NSApplication` and the delegate by hand, no `@main` |
| `Sources/AppDelegate.swift` | Metal device, one overlay window per screen, forced dark mode, accent override, screen and Space change handling |
| `Sources/OverlayWindow.swift` | Borderless transparent `NSPanel`, mouse-passthrough, maximum window level, `.stationary` |
| `Sources/CRTMetalView.swift` | `MTKView` subclass that renders the effect. The Metal shader is an inline string, and its `Uniforms` struct must stay field-for-field in sync with the Swift one |
| `Sources/CRTSettings.swift` | `CRTSettings.shared`, persistence to `UserDefaults`, presets, change notifications |
| `Sources/StatusBarController.swift` | The whole UI: status item, panel contents, SwiftUI views, About panel |
| `Sources/StatusItemIcon.swift` | The menu bar glyph, a screen and its stand drawn in code on whole pixels; the panel header shows it too |
| `Sources/DropLanding.swift` | Glides a dropped preset into its place: gives the drag image the place's frame, through SwiftUI's private drop view (brandbook 7.18) |
| `Sources/UpdateChecker.swift` | The daily GitHub release check, the one-per-version notification and the numeric version comparison |
| `Sources/MenuBarPanel.swift` | The menu bar panel itself. A borderless `NSPanel` over `NSVisualEffectView`, so the corner radius is the app's to set. Owns click-outside, Escape and deactivation dismissal |

Checks used during development live in `scripts/`. They are plain Node and take no
dependencies. Run each from the repo root, for example:

```bash
node scripts/check-panel.mjs
```

| Check | What it gates |
| --- | --- |
| `check-toggles.mjs` | The brandbook switch recipe on every Toggle |
| `check-pointer.mjs` | No custom hover cursor in any source |
| `check-panel.mjs` | The panel body stays translucent over its material |
| `check-readme.mjs` | This README still describes the app |
| `check-hygiene.mjs` | Nothing local-only tracked, no absolute paths |
| `check-release-zip.mjs` | The release zip carries the right version, a valid signature and the SDK stamp |

`check-panel.mjs` compiles the app's own panel content, renders it to a bitmap, and proves
the body stays translucent. `MenuBarPanel` lays down the system's `.popover` material and the
content tints it; an opaque fill would hide the material the match depends on.

## The menu bar panel

The panel is drawn by `Sources/MenuBarPanel.swift`, not by `NSPopover`.

`NSPopover` draws its own frame, exposes no radius to set, and neither frame it draws is the
one macOS uses in the menu bar: a binary stamped `sdk 27.0` gets a 26.25 pt squircle, one
stamped `sdk 14.0` gets a 9.5 pt circular corner. The system's own menu bar panel is neither:
on macOS 27.3, Control Centre's Sound panel, captured with `screencapture -o -l` and read on
its alpha silhouette, has a continuous corner of 16.75 pt.

So the app draws the surface itself: a borderless `NSPanel` whose content is an
`NSVisualEffectView` with the `.popover` material, and a continuous layer corner of 16.75 pt
on that view. Captured the same way, the app's panel matches the system's within 0.24 px.

No arrow and no open or close animation, because macOS 27's own menu bar panels have neither.

## Known limits

- Apple silicon only. The Makefile builds for arm64, whatever Mac it runs on.
- While an effect moves, the overlay redraws at a fixed 30fps, not at the display's refresh rate.
- The menu bar panel grows with its open sections and has no height cap, the same as in the
  other Imperator apps. With both sections open and many saved presets it can run past the
  bottom of a small display.
- Effect parameters are global. Per-screen settings cover on and off, nothing more.
- The glide of a dropped preset goes through a private SwiftUI view. If a macOS update changes
  that view, the drop still works but the row lands with a jump.
- Not notarized, so Gatekeeper blocks every downloaded update too. Clear the quarantine flag as in
  Install.

## Third-party

None. Apple's own frameworks only: AppKit, Foundation, SwiftUI, Combine, Observation, Metal,
MetalKit, QuartzCore, ServiceManagement, UserNotifications and the Objective-C runtime.

## App details

Bundle identifier `com.goranimperator.ImperatorCRTOverlay`. `LSUIElement` is true, which is
why there is no Dock icon.

## License

MIT. See [LICENSE](LICENSE).
