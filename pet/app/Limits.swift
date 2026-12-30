// The usage limits at the foot of the bubble: what the mod leaves for the app (hooks/limits.ts),
// read as bar-limits reads it, and the view that draws a gauge for each.

import AppKit

/// One limit window as the mod left it: the 5-hour session, the week, or a model's week by its
/// name; its share used, 0 to 100, and when it resets, ISO 8601.
struct Limit: Decodable, Equatable {
    let kind: String
    let name: String?
    let percentUsed: Double
    let resetsAt: String?
}

/// How fast a window is spent, as bar-limits colors it, by the thresholds Ajustes keep: low while its pace is not
/// judged yet.
enum Tier: Equatable {
    case low, mid, high
}

/// The share of the window that must have gone by before its pace is judged.
private let paceMinElapsed = 2

/// What one window's gauge tells, worked out as bar-limits' line does (bar-limits/hooks/readout.ts).
struct Gauge: Equatable {
    let label: String
    /// Its name on the plate under the pet (Plate.swift), which shows no model's.
    let letter: String
    /// The share used, whole; 0 past the reset, until a response tells the new one.
    let percent: Int
    /// How much of the window has gone by, 0 to 1: where the rhombus sits. None with no reset to count from.
    let elapsed: Double?
    /// The share used against the share of the window gone by: 100 is the fair pace.
    let pace: Int?
    /// Its pace's tier, which colors the whole gauge.
    let tier: Tier
    /// Seconds until it resets.
    let resetsIn: Int?
    /// Seconds until it runs out at this pace, when spent fast.
    let runsOutIn: Int?

    /// Its name and share used, as the folded limits show it.
    var short: String { "\(label) \(percent) %" }
    /// Spent fast enough to say when it runs out: its pace is high.
    var isFast: Bool { tier == .high }
    /// The whole of it in words, for when the pointer rests on it.
    var inWords: String {
        var parts = [Text.limitUsed(percent)]
        if let pace { parts.append(Text.limitPace(pace)) }
        if let runsOutIn { parts.append(Text.limitRunsOut(Text.span(runsOutIn))) }
        if let resetsIn { parts.append(Text.limitResets(Text.span(resetsIn))) }
        return "\(label): " + parts.joined(separator: ", ")
    }

    init(_ limit: Limit, at now: Date) {
        let window = limit.kind == "five_hour" ? 18_000 : 604_800
        // the endpoint writes a fraction of a second, which the formatter does not read
        let reset = limit.resetsAt.flatMap {
            ISO8601DateFormatter().date(from: $0.replacingOccurrences(of: #"\.\d+"#, with: "",
                                                                    options: .regularExpression))
        }
        let resetsAt = reset.flatMap { $0 > now ? Int(floor($0.timeIntervalSince1970)) : nil }
        let seconds = Int(floor(now.timeIntervalSince1970))
        let percent = reset == nil || resetsAt != nil ? Int(floor(limit.percentUsed)) : 0
        // none before the window starts: a reset more than a window away, as a clock that runs late reads it
        let elapsed = resetsAt.map { max(seconds - ($0 - window), 0) }
        let timePercent = elapsed.map { $0 * 100 / window }
        let pace = timePercent.flatMap { $0 == 0 ? nil : percent * 100 / $0 }
        // judged whole, as it is told, so its color matches the number shown
        let judged = (timePercent ?? 0) >= paceMinElapsed ? pace : nil
        let (mid, high) = (Settings.paceMidFrom, Settings.paceHighAbove)
        let tier: Tier = judged.map { $0 > high ? .high : $0 >= mid ? .mid : .low } ?? .low

        (label, letter) = switch limit.kind {
        case "five_hour": (Text.limitSession, Text.plateSession)
        case "seven_day": (Text.limitWeek, Text.plateWeek)
        default: (limit.name ?? "", "")
        }
        self.percent = percent
        self.elapsed = elapsed.map { Double($0) / Double(window) }
        self.pace = pace
        self.tier = tier
        resetsIn = resetsAt.map { $0 - seconds }
        runsOutIn = tier == .high ? elapsed.map { $0 * 100 / percent - $0 } : nil
    }
}

/// The app's own folder (launch.sh), where the mod's hooks leave the limits and read who opens the pet.
let appFolder = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/claude-pet")

/// The limits in one of the mod's files: none while there is no file yet, as on a session with no
/// subscription; a file that cannot be read shows none, and tells why once.
private func limits(in name: String) -> [Limit] {
    let file = appFolder.appendingPathComponent(name)
    guard FileManager.default.fileExists(atPath: file.path) else { return [] }
    return orNil("reading \(name)") { try JSONDecoder().decode([Limit].self, from: Data(contentsOf: file)) } ?? []
}

/// The gauges Ajustes shows, the session's and the week's first, then each model's.
func shownGauges(at now: Date) -> [Gauge] {
    let models = Settings.showsModelLimits ? limits(in: "model-limits.json") : []
    return windowGauges(session: Settings.showsSessionLimit, week: Settings.showsWeekLimit, at: now)
        + models.map { Gauge($0, at: now) }
}

/// The session's gauge and the week's, in that order, of those asked for and known.
func windowGauges(session: Bool, week: Bool, at now: Date) -> [Gauge] {
    let windows = limits(in: "limits.json"), shown = ["five_hour": session, "seven_day": week]
    return ["five_hour", "seven_day"].filter { shown[$0] == true }.compactMap { kind in
        windows.first { $0.kind == kind }.map { Gauge($0, at: now) }
    }
}

// MARK: - The view

/// A tier's color; the low one is no color, gray for a bar's fill and `plain` for a text.
func color(of tier: Tier, plain: NSColor = .secondaryLabelColor) -> NSColor {
    switch tier {
    case .low: plain
    case .mid: .systemOrange
    case .high: .systemRed
    }
}

/// The gauges, one under another: the name, the share used and what is left of the window over a
/// bar filled to the share, with a rhombus where the time is: a bar past it is spent faster than
/// the window runs. Each takes the color of its pace, and a red one, spent fast enough to run out
/// before the reset, has its rhombus filled in red.
final class LimitsView: NSView {
    static let gaugeHeight: CGFloat = 32
    static let top: CGFloat = 8
    /// The line that folds and unfolds them: their title, or folded each one's share.
    static let headerHeight: CGFloat = 20
    /// Drawn again on each change; as many as the view was made tall for.
    var gauges: [Gauge] = [] {
        didSet {
            guard gauges != oldValue else { return }
            toolTip = gauges.map(\.inWords).joined(separator: "\n")
            needsDisplay = true
        }
    }
    private let boldFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
    private let figures = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)

    override var isFlipped: Bool { true }

    /// As tall as the hairline over them, their header and, unfolded, the gauges.
    static func height(of gauges: [Gauge]) -> CGFloat {
        gauges.isEmpty ? 0 : top + headerHeight + (Settings.areLimitsFolded ? 0 : CGFloat(gauges.count) * gaugeHeight)
    }

    /// Folds them to one line, or unfolds them, for good: the change of the setting has the bubble drawn
    /// again at its new height, as any change of Ajustes does (Controller.watchSystem).
    func toggle() {
        Settings.areLimitsFolded.toggle()
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        if convert(event.locationInWindow, from: nil).y < Self.top + Self.headerHeight { toggle() }
    }

    override func draw(_ dirtyRect: NSRect) {
        let line = bounds.insetBy(dx: 12, dy: 0)
        NSColor.separatorColor.setFill()
        NSRect(x: line.minX, y: 0, width: line.width, height: 1).fill()
        drawHeader(in: NSRect(x: line.minX, y: Self.top, width: line.width, height: Self.headerHeight))
        guard !Settings.areLimitsFolded else { return }
        for (index, gauge) in gauges.enumerated() {
            draw(gauge, in: NSRect(x: line.minX, y: Self.top + Self.headerHeight + CGFloat(index) * Self.gaugeHeight,
                                   width: line.width, height: Self.gaugeHeight))
        }
    }

    /// A chevron that points down while they are unfolded, then their title; folded, each gauge's share
    /// in its tier's color, with an arrow up for one spent fast.
    private func drawHeader(in box: NSRect) {
        let isFolded = Settings.areLimitsFolded
        let header = NSMutableAttributedString()
        func add(_ text: String, _ color: NSColor, _ font: NSFont) {
            header.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
        }
        if isFolded {
            for (index, gauge) in gauges.enumerated() {
                add(index == 0 ? "" : "  ·  ", .tertiaryLabelColor, figures)
                add(gauge.short + (gauge.isFast ? " ↑" : ""), color(of: gauge.tier, plain: .labelColor), figures)
            }
        } else {
            add(Text.limits, .secondaryLabelColor, boldFont)
        }
        header.draw(at: NSPoint(x: box.minX + 14, y: box.minY + 2))

        let middle = NSPoint(x: box.minX + 4, y: box.minY + 9), chevron = NSBezierPath()
        let (arm, reach): (NSPoint, NSPoint) = isFolded ? (NSPoint(x: -2, y: -4), NSPoint(x: 2, y: 0))
                                                         : (NSPoint(x: -4, y: -2), NSPoint(x: 0, y: 2))
        chevron.move(to: NSPoint(x: middle.x + arm.x, y: middle.y + arm.y))
        chevron.line(to: NSPoint(x: middle.x + reach.x, y: middle.y + reach.y))
        chevron.line(to: NSPoint(x: middle.x + (isFolded ? arm.x : -arm.x), y: middle.y + (isFolded ? -arm.y : arm.y)))
        chevron.lineWidth = 1.5
        chevron.lineCapStyle = .round
        chevron.lineJoinStyle = .round
        NSColor.secondaryLabelColor.setStroke()
        chevron.stroke()
    }

    override func accessibilityRole() -> NSAccessibility.Role? { .disclosureTriangle }
    override func accessibilityLabel() -> String? {
        Settings.areLimitsFolded ? Text.limitsUnfold : Text.limitsFold
    }
    override func accessibilityPerformPress() -> Bool {
        toggle()
        return true
    }
    override func isAccessibilityElement() -> Bool { true }

    private func draw(_ gauge: Gauge, in box: NSRect) {
        // the name at the left; at the right the share, the pace and the time to reset
        (gauge.label as NSString).draw(at: NSPoint(x: box.minX, y: box.minY + 2),
                                       withAttributes: [.font: boldFont, .foregroundColor: NSColor.labelColor])
        let figures = NSMutableAttributedString()
        func add(_ text: String, _ color: NSColor) {
            figures.append(NSAttributedString(string: text, attributes: [.font: self.figures, .foregroundColor: color]))
        }
        add("\(gauge.percent) %", color(of: gauge.tier, plain: .labelColor))
        if let pace = gauge.pace {
            add("  \(gauge.isFast || pace >= 100 ? "↑" : "↓")\(pace) %", color(of: gauge.tier))
        }
        if let reset = gauge.resetsIn { add("  ↻ \(Text.span(reset))", .secondaryLabelColor) }
        figures.draw(at: NSPoint(x: box.maxX - figures.size().width, y: box.minY + 2))

        // the track and its fill, as round as they are high
        let track = NSRect(x: box.minX, y: box.minY + 19, width: box.width, height: 6)
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: track, xRadius: 3, yRadius: 3).fill()
        let share = CGFloat(min(gauge.percent, 100)) / 100
        if share > 0 {
            color(of: gauge.tier).setFill()
            let fill = NSRect(x: track.minX, y: track.minY, width: max(track.height, track.width * share),
                              height: track.height)
            NSBezierPath(roundedRect: fill, xRadius: 3, yRadius: 3).fill()
        }

        // the rhombus, where the time is: hollow until the pace is high, then filled in red as the bar is,
        // with the bubble's own color round it, so it stands out of a red bar too
        guard let elapsed = gauge.elapsed else { return }
        let x = track.minX + track.width * CGFloat(elapsed), y = track.midY, half: CGFloat = gauge.isFast ? 6.5 : 5.5
        let rhombus = NSBezierPath()
        rhombus.move(to: NSPoint(x: x, y: y - half))
        rhombus.line(to: NSPoint(x: x + half, y: y))
        rhombus.line(to: NSPoint(x: x, y: y + half))
        rhombus.line(to: NSPoint(x: x - half, y: y))
        rhombus.close()
        rhombus.lineWidth = 1.5
        (gauge.isFast ? NSColor.systemRed : NSColor.windowBackgroundColor).setFill()
        (gauge.isFast ? NSColor.windowBackgroundColor : NSColor.labelColor).setStroke()
        rhombus.fill()
        rhombus.stroke()
    }
}
