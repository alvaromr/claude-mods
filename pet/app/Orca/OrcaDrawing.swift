// What the drawings of Orca's projects and bots share: its colors, and text centred on a tile.

import AppKit

extension NSColor {
    /// The color `#rrggbb` says; nil for any other text.
    convenience init?(hex: String) {
        guard hex.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil,
              let rgb = Int(hex.dropFirst(), radix: 16) else { return nil }
        self.init(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                  blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

/// The text in the middle of a square of that side, over a tile of a color with its corners cut that much.
func textImage(_ text: String, side: CGFloat, font: NSFont, color: NSColor = .black, tile: NSColor = .clear,
               radius: CGFloat = 0) -> NSImage {
    let text = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
    return NSImage(size: NSSize(width: side, height: side), flipped: false) { box in
        tile.setFill()
        NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius).fill()
        let size = text.size()
        text.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
        return true
    }
}
