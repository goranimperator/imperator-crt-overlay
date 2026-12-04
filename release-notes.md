The on/off switch moved from the header to its own Activate row under it, as in Imperator EQ.
With the switch off, the sliders, Screens, Presets and the update check fade to a dimmer level
but stay usable, so you can set up a look before turning the overlay on.

The Screens and Presets sections now look like the ones in Imperator EQ: the chevron sits at the
right edge, and presets are radio rows with the save button above them. A red dot marks the
active preset's name on the Presets title row. Pencil and trash show when you point at one of
your own presets.

You can drag your own presets up and down to reorder them, the way Imperator EQ does it: the row lifts under the pointer and the others slide out of its way. Your own presets show a grip on the left, the pencil and trash slide in when you point at a row, and the trash asks before it deletes.

The Activate switch is now remembered. If you turn the overlay off, it stays off after a
restart instead of always starting on.

Fixes:

- A newer version found by the update check now stays in the panel after a restart, and a failed check no longer hides it.
- The update status text is readable: it is no longer drawn in dark red.
- A version tag with a suffix such as -rc1 compares by its numbers.
- Upgrading no longer switches the overlay back on for displays you had turned off.
- A look with no moving effect draws its first frame reliably.
- The app shows a message instead of crashing if its menu bar icon or Metal shader cannot load.

Ad-hoc signed, so Gatekeeper blocks the first launch: right-click the app and choose Open, or
run `xattr -dr com.apple.quarantine "/Applications/Imperator CRT Overlay.app"`.
