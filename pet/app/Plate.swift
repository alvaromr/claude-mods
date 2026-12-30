// The plate under the pet while the bubble is closed: the session's and the week's usage limits, each with its letter
// and its share used over a line. It has a window of its own that follows the pet's, so neither where the pet stands
// nor where its bubble goes depends on it.

import AppKit

/// When a limit shows on the plate.
enum PlateShows: Int {
    case always
    /// Only while its pace is mid or high, as its color tells.
    case offPace
    case never
}

/// The gauges the plate shows, as Ajustes ask.
func plateGauges(at now: Date) -> [Gauge] {
    let shows = Settings.plateShows
    guard shows != .never else { return [] }
    return windowGauges(session: Settings.showsPlateSession, week: Settings.showsPlateWeek, at: now)
        .filter { shows == .always || $0.tier != .low }
}

/// Where a plate of `size` goes: centred under the spark, or over it where the screen has no room below, and never
/// off the screen's sides.
func plateFrame(_ size: NSSize, by pet: NSRect, in screen: NSRect) -> NSRect {
    // clear of the spark's own side, half of 44, and of most of what its arms stretch as it moves
    let away = 32 * pet.width / petSide
    let under = pet.midY - away - size.height
    return NSRect(x: max(screen.minX, min(pet.midX - size.width / 2, screen.maxX - size.width)),
                  y: under >= screen.minY ? under : pet.midY + away, width: size.width, height: size.height)
}

/// The plate's window, a child of the pet's, so it goes where the pet is dragged.
final class Plate {
    private let pet: PetView
    private let panel = makePanel()
    private let view: PlateView

    init(of pet: PetView) {
        self.pet = pet
        view = PlateView(pet: pet)
        panel.hasShadow = false
        panel.contentView = view
    }

    /// Shows the limits as they are now, or nothing where there are none to show or the bubble, which tells them, is
    /// open.
    func update(isBubbleOpen: Bool, at now: Date) {
        guard let window = pet.window else { return }
        let gauges = isBubbleOpen ? [] : plateGauges(at: now)
        // out of the screen, it is no child of the pet's window either
        guard !gauges.isEmpty else { return panel.orderOut(nil) }
        view.show(gauges, hasLines: Settings.hasPlateLines,
                  besidesColor: NSWorkspace.shared.accessibilityDisplayShouldDifferentiateWithoutColor,
                  scale: window.frame.width / petSide)
        let screen = (window.screen ?? NSScreen.main)?.visibleFrame ?? .infinite
        panel.setFrame(plateFrame(view.frame.size, by: window.frame, in: screen), display: true)
        // under the pet, whose arms may reach over it as they stretch
        if panel.parent == nil { window.addChildWindow(panel, ordered: .below) }
    }
}

/// What the plate draws; pressed, dragged or asked for its menu, it answers as the pet does.
final class PlateView: NSView {
    /// What is drawn of a gauge: the plate draws again only when this changes.
    private struct Column: Equatable {
        let letter: String
        let number: String
        let percent: Int
        let tier: Tier
        /// How far along the line the notch is, in half points, a Retina screen's pixels.
        let notch: Int?

        init(_ gauge: Gauge, besidesColor: Bool) {
            letter = gauge.letter
            number = PlateView.number(of: gauge, besidesColor: besidesColor)
            percent = gauge.percent
            tier = gauge.tier
            notch = gauge.elapsed.map { Int(($0 * line(0).width * 2).rounded()) }
        }
    }

    private static let edge: CGFloat = 5
    private static let gap: CGFloat = 7
    /// Room for a W, 100 % and two points between them.
    private static let lineWidth: CGFloat = 39
    private static let lineHeight: CGFloat = 3
    private static let letterFont = NSFont.systemFont(ofSize: 7.5, weight: .semibold)
    private static let numberFont = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
    /// How far down the line's middle is.
    static let lineY: CGFloat = 14.7
    /// How far down the letter and the number stand.
    private static let baseline: CGFloat = 9.8

    private let pet: PetView
    private var columns: [Column] = []
    private var hasLines = true

    init(pet: PetView) {
        self.pet = pet
        super.init(frame: .zero)
        // dark on any desktop, so its colors are those of the dark appearance
        appearance = NSAppearance(named: .darkAqua)
        menu = pet.menu
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { fatalError("not loaded from a nib") }

    override var isFlipped: Bool { true }

    /// The line of the limit at that place, as wide as its letter and number over it.
    static func line(_ place: Int) -> NSRect {
        NSRect(x: edge + CGFloat(place) * (lineWidth + gap), y: lineY - lineHeight / 2, width: lineWidth,
               height: lineHeight)
    }

    static func size(columns: Int, hasLines: Bool) -> NSSize {
        NSSize(width: line(columns - 1).maxX + edge, height: hasLines ? 19 : 14)
    }

    static func letterWidth(_ letter: String) -> CGFloat { text(letter, letterFont, .white).size().width }
    static func width(ofNumber number: String) -> CGFloat { text(number, numberFont, .white).size().width }

    /// The share used and, `besidesColor`, what its color tells of its pace.
    static func number(of gauge: Gauge, besidesColor: Bool) -> String {
        Text.plateShare(gauge.percent, telling: besidesColor ? gauge.tier : .low)
    }

    private static func text(_ text: String, _ font: NSFont, _ color: NSColor) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
    }

    /// Takes on these gauges, at the pet's `scale` or, for the numbers to be read, at least as designed.
    func show(_ gauges: [Gauge], hasLines: Bool, besidesColor: Bool, scale: CGFloat) {
        let words = gauges.map(\.inWords).joined(separator: "\n")
        if words != toolTip {
            toolTip = words
            setAccessibilityLabel(words)
        }
        let designed = Self.size(columns: gauges.count, hasLines: hasLines), scale = max(1, scale)
        setFrameSize(NSSize(width: designed.width * scale, height: designed.height * scale))
        setBoundsSize(designed)
        let columns = gauges.map { Column($0, besidesColor: besidesColor) }
        guard columns != self.columns || hasLines != self.hasLines else { return }
        self.columns = columns
        self.hasLines = hasLines
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let rim = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.3, dy: 0.3), xRadius: 6, yRadius: 6)
        NSColor(white: 0.14, alpha: 0.9).setFill()
        rim.fill()
        NSColor(white: 1, alpha: 0.28).setStroke()
        rim.lineWidth = 0.6
        rim.stroke()
        for (place, column) in columns.enumerated() { draw(column, over: Self.line(place)) }
    }

    /// The letter at the left end of the line and the number at the right one, over it.
    private func draw(_ column: Column, over line: NSRect) {
        let letter = Self.text(column.letter, Self.letterFont, .secondaryLabelColor)
        letter.draw(at: NSPoint(x: line.minX, y: Self.baseline - Self.letterFont.ascender))
        let number = Self.text(column.number, Self.numberFont, color(of: column.tier, plain: .labelColor))
        number.draw(at: NSPoint(x: line.maxX - number.size().width, y: Self.baseline - Self.numberFont.ascender))
        if hasLines { drawLine(of: column, in: line) }
    }

    private func drawLine(of column: Column, in line: NSRect) {
        func fill(_ rect: NSRect, _ color: NSColor) {
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: line.height / 2, yRadius: line.height / 2).fill()
        }
        fill(line, .tertiaryLabelColor)
        let used = line.width * CGFloat(min(column.percent, 100)) / 100
        if used > 0 {
            fill(NSRect(x: line.minX, y: line.minY, width: max(line.height, used), height: line.height),
                 color(of: column.tier, plain: .labelColor))
        }
        // the notch where the time is, whole within the line: a dark cut in what is used past it, else a light mark a
        // little taller
        guard let notch = column.notch else { return }
        let time = CGFloat(notch) / 2, isPast = used >= time
        (isPast ? NSColor.black : .white).setFill()
        NSRect(x: line.minX + min(max(time - 0.8, 0), line.width - 1.6), y: line.minY, width: 1.6, height: line.height)
            .insetBy(dx: 0, dy: isPast ? 0 : -0.8).fill()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { pet.mouseDown(with: event) }
    override func mouseDragged(with event: NSEvent) { pet.mouseDragged(with: event) }
    override func mouseUp(with event: NSEvent) { pet.mouseUp(with: event) }
}
