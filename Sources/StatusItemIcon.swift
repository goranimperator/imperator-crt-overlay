import AppKit

/// The menu bar glyph: a screen and the line of its stand, drawn in code. It was Lucide's
/// `tv-minimal`, kept as a PNG; the Imperator apps use no Lucide (Goran, 2026-12-20), and
/// this draws the same pixels as that PNG at 2x.
///
/// A 13pt glyph with 1pt strokes on half points, so they land on whole pixels at 1x and
/// 2x and stay sharp. Imperator AirDrop's glyph is 13.1pt tall. The canvas is 16pt with
/// the spare points below the glyph: an even height centres without a half-pixel round
/// down, and the glyph then spans the same rows as AirDrop's in a 30pt menu bar.
///
/// `nonisolated` because AppKit may call the drawing handler on whatever thread draws the
/// image (NSImage.h). Under the app's main-actor default the handler carried a main-thread
/// check: measured, a draw on a background thread trapped (SIGTRAP), where Swift 5 drew it.
///
/// Drawn rather than an SF Symbol: this is the app's own mark, in the menu bar and the
/// panel header, and it has to read as this app at a glance (brandbook 8.1). The nearest
/// symbol, `display`, would make it look like any display setting (D-88, Goran 2026-12-21).
nonisolated enum StatusItemIcon {
    static func make() -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            NSColor.black.setStroke()
            let screen = NSBezierPath(roundedRect: NSRect(x: 1.5, y: 4.5, width: 13, height: 10), xRadius: 1, yRadius: 1)
            screen.lineWidth = 1
            screen.stroke()
            let stand = NSBezierPath()
            stand.move(to: NSPoint(x: 4, y: 2.5))
            stand.line(to: NSPoint(x: 12, y: 2.5))
            stand.lineWidth = 1
            stand.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Imperator CRT Overlay"
        return image
    }
}
