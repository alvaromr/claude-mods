// The tests of the plate under the pet: which limits it shows, what it draws of each, where it stands and what
// pressing it does.

import AppKit

private let moment = Date(timeIntervalSince1970: 1_800_000_000)

/// A gauge with `percent` used and `elapsed` % of its window gone.
private func gauge(_ kind: String, _ percent: Double, elapsed: Double) -> Gauge {
    let window: Double = kind == "five_hour" ? 18_000 : 604_800
    let reset = ISO8601DateFormatter().string(from: moment.addingTimeInterval(window * (1 - elapsed / 100)))
    return Gauge(Limit(kind: kind, name: nil, percentUsed: percent, resetsAt: reset), at: moment)
}

/// The session at a relaxed pace and the week over it.
private let relaxed = gauge("five_hour", 24, elapsed: 48), fast = gauge("seven_day", 68, elapsed: 50)

/// The files the mod leaves the limits in, with the session relaxed and the week fast.
private func writeLimits() {
    func reset(in seconds: TimeInterval) -> String {
        ISO8601DateFormatter().string(from: now.addingTimeInterval(seconds))
    }
    let windows = """
        [{"kind":"five_hour","percentUsed":24,"resetsAt":"\(reset(in: 9000))"},
         {"kind":"seven_day","percentUsed":68,"resetsAt":"\(reset(in: 302_400))"}]
        """
    try! windows.write(to: appFolder.appendingPathComponent("limits.json"), atomically: true, encoding: .utf8)
}

func plateGaugeTests() {
    test("the plate shows the session's and the week's limits, each with its letter") {
        try! FileManager.default.createDirectory(at: appFolder, withIntermediateDirectories: true)
        writeLimits()
        expect(plateGauges(at: now).map(\.letter), ["S", "W"])
        expect(plateGauges(at: now).map(\.percent), [24, 68])
    }

    test("each limit hides from the plate on its own, whatever the bubble shows") {
        Settings.store.set(false, forKey: "plateSession")
        expect(plateGauges(at: now).map(\.letter), ["W"])
        Settings.store.set(false, forKey: "plateWeek")
        expect(plateGauges(at: now), [])
        Settings.reset()
        for key in ["limitsSession", "limitsWeek"] { Settings.store.set(false, forKey: key) }
        expect(plateGauges(at: now).map(\.letter), ["S", "W"])
        Settings.reset()
    }

    test("the plate shows always, only the limits near or over the pace, or never") {
        Settings.store.set(PlateShows.offPace.rawValue, forKey: "plateShows")
        expect(plateGauges(at: now).map(\.letter), ["W"])
        Settings.store.set(PlateShows.never.rawValue, forKey: "plateShows")
        expect(plateGauges(at: now), [])
        Settings.reset()
    }

    test("with no limits known the plate shows none") {
        try! FileManager.default.removeItem(at: appFolder.appendingPathComponent("limits.json"))
        expect(plateGauges(at: now), [])
    }
}

/// The plate's view as drawn, two pixels to a point, and the color `x`, `y` points from its top left corner.
private func drawn(_ view: PlateView) -> (_ x: CGFloat, _ y: CGFloat) -> NSColor {
    let size = view.frame.size
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
                                  pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
                                  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                                  bitsPerPixel: 0)!
    bitmap.size = size
    view.cacheDisplay(in: view.bounds, to: bitmap)
    return { bitmap.colorAt(x: Int($0 * 2), y: Int($1 * 2))! }
}

/// What a color is by eye: the reds, oranges, whites and grays the plate has.
private func hue(_ color: NSColor) -> String {
    let (red, green, blue) = (color.redComponent, color.greenComponent, color.blueComponent)
    if red > 0.7 && blue < 0.4 { return green > 0.45 ? "orange" : "red" }
    return red > 0.75 ? "white" : red > 0.25 ? "gray" : "dark"
}

private func plate(_ gauges: [Gauge], scale: CGFloat = 1) -> PlateView {
    let view = PlateView(pet: PetView(frame: NSRect(x: 0, y: 0, width: petSide, height: petSide)))
    view.show(gauges, hasLines: true, besidesColor: false, scale: scale)
    return view
}

func plateDrawingTests() {
    test("each line is filled to its limit's share, in the color of its pace") {
        let near = gauge("five_hour", 88, elapsed: 90)
        for (session, color) in [(relaxed, "white"), (near, "orange"), (fast, "red")] {
            let view = plate([session]), at = drawn(view)
            let line = PlateView.line(0), y = PlateView.lineY
            let used = CGFloat(session.percent) / 100 * line.width
            expect(hue(at(line.minX + 3, y)), color, "\(session.percent) % filled:")
            expect(hue(at(line.minX + used - 1.5, y)), color, "\(session.percent) % to its share:")
            expect(hue(at(line.minX + used + 2.5, y)), "gray", "\(session.percent) % beyond:")
        }
        expect(hue(drawn(plate([gauge("five_hour", 0, elapsed: 50)]))(PlateView.line(0).minX + 1.5, PlateView.lineY)),
               "gray", "nothing used, nothing filled:")
        // the week's own line, after the session's
        expect(hue(drawn(plate([relaxed, fast]))(PlateView.line(1).minX + 3, PlateView.lineY)), "red")
    }

    test("a notch marks the time gone by: light over the line's rest, dark over what is used past it") {
        for (gauge, color) in [(relaxed, "white"), (fast, "dark")] {
            let line = PlateView.line(0)
            let x = line.minX + line.width * CGFloat(gauge.elapsed ?? 0)
            expect(hue(drawn(plate([gauge]))(x, PlateView.lineY)), color, "\(gauge.percent) %:")
        }
        let ending = drawn(plate([gauge("five_hour", 20, elapsed: 99.9)]))
        expect(hue(ending(PlateView.line(0).maxX - 1, PlateView.lineY)), "white", "at its end:")
        expect(hue(ending(PlateView.line(0).maxX + 0.5, PlateView.lineY)), "dark", "and within the line:")
        let unknown = Gauge(Limit(kind: "five_hour", name: nil, percentUsed: 24, resetsAt: nil), at: moment)
        let line = PlateView.line(0), at = drawn(plate([unknown]))
        for x in stride(from: line.minX + 12, to: line.maxX - 2, by: 1) {
            expect(hue(at(x, PlateView.lineY)), "gray", "no reset, no notch at \(x):")
        }
    }

    test("asked to tell things apart without color, an arrow in place of the % tells a mid or high pace") {
        let near = gauge("five_hour", 88, elapsed: 90)
        expect([relaxed, near, fast].map { PlateView.number(of: $0, besidesColor: true) },
               ["24\u{202f}%", "88\u{202f}↗", "68\u{202f}↑"])
        expect([relaxed, near, fast].map { PlateView.number(of: $0, besidesColor: false) },
               ["24\u{202f}%", "88\u{202f}%", "68\u{202f}%"])
    }
}

func plateShapeTests() {
    test("the plate has room for 100 %, its letter beside it, and without the lines it is lower") {
        let line = PlateView.line(0)
        for full in [gauge("seven_day", 100, elapsed: 99), gauge("seven_day", 100, elapsed: 50)] {
            for besidesColor in [false, true] {
                let number = PlateView.number(of: full, besidesColor: besidesColor)
                expect(PlateView.letterWidth("W") + 2 + PlateView.width(ofNumber: number) <= line.width, true,
                       "room for \(number):")
            }
        }
        let two = PlateView.size(columns: 2, hasLines: true)
        expect(PlateView.size(columns: 1, hasLines: true).width < two.width, true, "one limit, narrower:")
        expect(PlateView.size(columns: 2, hasLines: false).width, two.width)
        expect(PlateView.size(columns: 2, hasLines: false).height < two.height, true, "lower:")
        let view = plate([relaxed, fast])
        view.show([relaxed, fast], hasLines: false, besidesColor: false, scale: 1)
        expect(view.frame.size, PlateView.size(columns: 2, hasLines: false))
        expectNear(PlateView.line(1).maxX + PlateView.line(0).minX, two.width, "as far from both edges:")
    }

    test("the plate grows with the pet, and never shrinks below its designed size") {
        let designed = PlateView.size(columns: 2, hasLines: true)
        expect(plate([relaxed, fast], scale: 0.6).frame.size, designed)
        expect(plate([relaxed, fast], scale: 2).frame.width, designed.width * 2)
        expect(plate([relaxed, fast], scale: 2).bounds.size, designed)
    }

    test("the plate says in words what the bubble says of each limit it shows") {
        let words = "Sesión: llevas el 24 % del límite, al 50 % del ritmo justo, se reinicia en 2 h 36 min"
        expect(plate([relaxed]).toolTip, words)
        expect(plate([relaxed, fast]).toolTip?.hasPrefix("\(words)\nSemana: llevas el 68 % del límite"), true)
        expect(plate([relaxed]).accessibilityLabel(), words)
    }

    test("the plate draws again only when what it shows changes") {
        let view = plate([relaxed])
        view.wantsLayer = true
        /// Whether showing them has the layer, which tells it with no window, drawn again.
        func redraws(_ gauge: Gauge, hasLines: Bool = true, besidesColor: Bool = false) -> Bool {
            view.layer?.displayIfNeeded()
            view.show([gauge], hasLines: hasLines, besidesColor: besidesColor, scale: 1)
            return view.layer?.needsDisplay() ?? false
        }
        // a second later: the time to the reset is another, and the plate looks the same
        let limit = Limit(kind: "five_hour", name: nil, percentUsed: 24,
                          resetsAt: ISO8601DateFormatter().string(from: moment.addingTimeInterval(9360)))
        expect(redraws(Gauge(limit, at: moment.addingTimeInterval(1))), false)
        expect(redraws(gauge("five_hour", 25, elapsed: 48)), true, "another share:")
        expect(redraws(gauge("five_hour", 25, elapsed: 60)), true, "more time gone:")
        expect(redraws(gauge("five_hour", 25, elapsed: 60), hasLines: false), true, "without the lines:")
        expect(redraws(fast), true, "another limit:")
        expect(redraws(fast, besidesColor: true), true, "with an arrow:")
    }
}

func plateFrameTests() {
    let screen = NSRect(x: 0, y: 0, width: 1000, height: 800), size = NSSize(width: 90, height: 19)

    test("the plate stands under the spark, centred on it, and closer the smaller the pet") {
        let pet = NSRect(x: 400, y: 300, width: 72, height: 72)
        expect(plateFrame(size, by: pet, in: screen), NSRect(x: 391, y: 285, width: 90, height: 19))
        let small = NSRect(x: 400, y: 300, width: 36, height: 36)
        expect(plateFrame(size, by: small, in: screen), NSRect(x: 373, y: 283, width: 90, height: 19))
    }

    test("the plate goes over the pet where the screen has no room under it, and never off its sides") {
        let low = NSRect(x: 400, y: 5, width: 72, height: 72)
        expect(plateFrame(size, by: low, in: screen).minY, 73)
        expect(plateFrame(size, by: NSRect(x: 0, y: 300, width: 72, height: 72), in: screen).minX, 0)
        expect(plateFrame(size, by: NSRect(x: 928, y: 300, width: 72, height: 72), in: screen).maxX, 1000)
    }
}

func plateWindowTests() {
    /// A pet in a window of its own, never put on screen.
    func pet() -> (window: NSPanel, view: PetView) {
        let window = makePanel(), view = PetView(frame: NSRect(x: 0, y: 0, width: petSide, height: petSide))
        window.contentView = view
        window.setFrame(NSRect(x: 300, y: 300, width: petSide, height: petSide), display: false)
        return (window, view)
    }

    test("the plate comes and goes with the limits, the bubble and Ajustes, and the pet stays where it is") {
        writeLimits()
        let (window, view) = pet(), plate = Plate(of: view), frame = window.frame
        plate.update(isBubbleOpen: false, at: now)
        expect(window.childWindows?.count, 1, "shown:")
        plate.update(isBubbleOpen: true, at: now)
        expect(window.childWindows?.count ?? 0, 0, "with the bubble open:")
        plate.update(isBubbleOpen: false, at: now)
        expect(window.childWindows?.count, 1, "with the bubble closed again:")
        let shown = window.childWindows?.first?.frame.height ?? 0
        Settings.store.set(false, forKey: "plateLines")
        plate.update(isBubbleOpen: false, at: now)
        expect((window.childWindows?.first?.frame.height ?? 0) < shown, true, "without the lines, lower:")
        Settings.store.set(PlateShows.never.rawValue, forKey: "plateShows")
        plate.update(isBubbleOpen: false, at: now)
        expect(window.childWindows?.count ?? 0, 0, "turned off:")
        expect(window.frame, frame)
        expect(view.frame.size, NSSize(width: petSide, height: petSide))
        Settings.reset()
        try! FileManager.default.removeItem(at: appFolder.appendingPathComponent("limits.json"))
        plate.update(isBubbleOpen: false, at: now)
        expect(window.childWindows?.count ?? 0, 0, "with no limits:")
    }

    test("a click on the plate is one on the pet, and so is its menu") {
        let (window, view) = pet(), plate = PlateView(pet: view)
        var clicks = 0
        view.onClick = { clicks += 1 }
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0,
                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                               pressure: 1)!
        }
        plate.mouseDown(with: event(.leftMouseDown))
        plate.mouseUp(with: event(.leftMouseUp))
        expect(clicks, 1)
        expect(plate.acceptsFirstMouse(for: nil), true)
        expect(plate.menu === view.menu && plate.menu != nil, true, "its menu:")
    }
}
