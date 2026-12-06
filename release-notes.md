The app has a new icon.

The update check now sits behind an UPDATES accordion at the bottom of the panel, closed by
default. It opens by itself the first time an update shows up, and the title turns red while
one is waiting. The panel text says "Version X is available" instead of naming both versions.

Updating is still by hand: download, unpack, replace the app.

Ad-hoc signed, so Gatekeeper blocks the first launch: right-click the app and choose Open, or
run `xattr -dr com.apple.quarantine "/Applications/Imperator CRT Overlay.app"`.
