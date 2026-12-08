import AppKit

/// The status symbol, with a dot in the top right corner while an update is waiting.
/// A single template image: the menu bar ignores SwiftUI overlays, and a template follows its light or dark look.
enum MenuBarImage {
    static func make(symbol: String, updateAvailable: Bool) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        guard let base = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return NSImage() }
        let description = updateAvailable ? "Sleepwalker, update available" : "Sleepwalker"

        let image = updateAvailable ? dotted(base) : base
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }

    private static func dotted(_ base: NSImage) -> NSImage {
        let diameter: CGFloat = 6
        let gap: CGFloat = 1
        // The dot gets its own width, so it does not cover the symbol.
        let size = NSSize(width: base.size.width + diameter, height: max(base.size.height, 16))
        return NSImage(size: size, flipped: false) { rect in
            base.draw(in: NSRect(x: 0, y: (rect.height - base.size.height) / 2,
                                 width: base.size.width, height: base.size.height))
            let dot = NSRect(x: rect.width - diameter, y: rect.height - diameter, width: diameter, height: diameter)
            // Erase a ring around the dot so it reads as separate from the symbol.
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: dot.insetBy(dx: -gap, dy: -gap)).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            NSColor.black.setFill()
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
    }
}
