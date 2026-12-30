// The app: its two windows, the pet's and the bubble's, and what makes them follow the sessions.

import AppKit

func makePanel() -> NSPanel {
    let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.level = .floating
    panel.hidesOnDeactivate = false
    // the pet's app is never the active one: without this its tooltips would never show
    panel.allowsToolTipsWhenApplicationIsInactive = true
    panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
    return panel
}

final class Controller: NSObject, NSApplicationDelegate {
    private let pet = makePanel()
    private let bubble = makePanel()
    let petView = PetView(frame: NSRect(x: 0, y: 0, width: petSide, height: petSide))
    private let bubbleView = BubbleView()
    private lazy var plate = Plate(of: petView)
    private lazy var settings = makeSettingsWindow(target: self)
    private lazy var help = makeHelpWindow()

    private let transcripts = Transcripts()
    /// The sessions the bubble lists.
    private var sessions: [Session] = []
    /// Every live session, those the bubble leaves out too, which keep their place.
    private var alive: [Session] = []
    /// Those the hosts keep with no process.
    private var kept: [Session] = []
    /// When each session the person has seen last changed, by its pid.
    private var seen: [Int32: Date] = [:]
    /// The phase each session was in at the last look.
    private var was: [Int32: Phase] = [:]
    /// Where each session lives, by its pid, with the session's id so that another one given the
    /// pid does not take its place: found out off the main thread, and kept until the session
    /// ends. A session whose place could not be found out has none here yet, and is asked again.
    var places: [Int32: (id: String, place: Place)] = [:]
    /// The pids whose place is being looked for.
    private var locating: Set<Int32> = []
    private let lookups = DispatchQueue(label: "places", qos: .utility)
    private var tab = 0
    /// What the bubble last drew, so it is rebuilt only when that changes.
    private struct Drawing: Equatable {
        let labels: [BubbleTab.Label]
        let tab: Int
        let rows: [Row]
        /// How tall its foot of gauges is, folded or not: they move every moment, and are drawn again in place.
        let gaugesHeight: CGFloat
        let size: BubbleSize
        let side: Side
        let headline: Headline
    }
    private var drawn: Drawing?
    /// The first look is over: from the next one on, what changes is an event.
    private var hasRefreshed = false
    private let started = Date()
    /// The person opened the bubble with no session waiting, so it stays until they close it.
    private var isKeptOpen = false

    /// A "Probar" button, tagged with the place of its animation among them all: it plays
    /// whole cycles for about three seconds.
    @objc func preview(_ sender: NSButton) {
        let animation = Animation.allCases[sender.tag]
        petView.play(animation, cycles: max(1, Int((3 / animation.duration).rounded())))
    }

    /// Ajustes' "Restablecer ajustes…" button, once the person says so.
    @objc func resetSettings() {
        let alert = NSAlert()
        alert.messageText = Text.resetTitle
        alert.informativeText = Text.resetNote
        alert.addButton(withTitle: Text.reset).hasDestructiveAction = true
        alert.addButton(withTitle: Text.cancel).keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for: settings) { answer in
            if answer == .alertFirstButtonReturn { Settings.reset() }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Settings.register()
        pet.hasShadow = false
        pet.setContentSize(petView.frame.size)
        pet.contentView = petView
        if let saved = Settings.store.string(forKey: "origin") {
            pet.setFrameOrigin(NSPointFromString(saved))
            keepOnScreen()
        } else {
            moveToCorner()
        }
        fitPet()
        pet.orderFrontRegardless()
        // built now, well away from any menu, for the reason `openSettings` gives
        _ = settings
        _ = help

        bubble.contentView = bubbleView
        answerPet()
        answerBubble()
        watchSystem()
        refresh()
    }

    private func moveToCorner() {
        guard let visible = NSScreen.main?.visibleFrame else { return }
        pet.setFrameOrigin(NSPoint(x: visible.maxX - pet.frame.width - 40, y: visible.minY + 40))
    }

    /// Sizes the pet as Ajustes asks, about the same middle, when it is not that size already.
    private func fitPet() {
        let side = (petSide * Settings.petScale).rounded()
        guard pet.frame.width != side else { return }
        let middle = NSPoint(x: pet.frame.midX, y: pet.frame.midY)
        pet.setFrame(NSRect(x: middle.x - side / 2, y: middle.y - side / 2, width: side, height: side), display: true)
        petView.frame = NSRect(x: 0, y: 0, width: side, height: side)
        petView.fit()
        Settings.store.set(NSStringFromPoint(pet.frame.origin), forKey: "origin")
        placeBubble()
    }

    /// A pet left on a display that is gone comes back to the main one's corner.
    private func keepOnScreen() {
        let center = NSPoint(x: pet.frame.midX, y: pet.frame.midY)
        if !NSScreen.screens.contains(where: { $0.frame.contains(center) }) { moveToCorner() }
    }

    private func refresh() {
        alive = liveSessions()
        sessions = currentSessions()
        seen = seen.filter { pid, updated in sessions.contains { $0.pid == pid && $0.updated == updated } }
        let (events, calling) = changesSinceLastLook()
        locatePlaces()

        let now = Date(), entries = entries(of: sessions)
        let waiting = entries.filter { $0.group(at: now) == .waiting }.count
        let blocked = entries.filter(\.isBlocked).count
        petView.waiting = (waiting, blocked)
        let mood: Mood = blocked > 0 ? .blocked : waiting > 0 ? .waiting
            : sessions.contains { $0.phase == .busy } ? .working : .resting
        petView.animation = mood.animation
        events.forEach { petView.react(to: $0) }

        playSound(for: events)
        let isSettling = isSettling(at: now)
        updateBubble(events: events, calling: calling, waiting: waiting, isFirstLook: !hasRefreshed && !isSettling)
        hasRefreshed = !isSettling
        render()
        leaveOpeners(hosts.flatMap(\.openingFolders))
    }

    /// Whether the pet just started and a host has yet to tell of its sessions: one at work or that calls nobody,
    /// as its team says, would pass for one that waits. With no host there is nothing to wait for.
    private func isSettling(at now: Date) -> Bool {
        guard !hasRefreshed, !hosts.isEmpty, now.timeIntervalSince(started) < 6 else { return false }
        return alive.contains { places[$0.pid] == nil } || hosts.contains(where: \.isAsking)
    }

    /// The sessions alive now that the bubble lists, each with what its transcript and its processes tell of it,
    /// and its host.
    private func currentSessions() -> [Session] {
        // seen for as long as it stays as it was when the person said so
        let listed = alive.filter { session in
            guard let place = places[session.pid]?.place.hosted else { return true }
            return place.app?.hasLeft(session, at: place) != true
        }
        let told = withWork(listed, from: transcripts, servers: servers(of:)).map { session in
            var session = session
            session.isSeen = seen[session.pid] == session.updated
            guard let place = places[session.pid]?.place.hosted, let host = place.app else { return session }
            session = host.named(session, at: place)
            session.team = host.team(of: session, at: place)
            return session
        }
        // until it is known where each one alive lives, its host would seem to keep it with no process
        if !alive.contains(where: { places[$0.pid] == nil }) {
            let running = places.values.compactMap(\.place.hosted)
            kept = hosts.flatMap { $0.kept(besides: running) }
        }
        // a chat is at work with its agents, whether the bubble lists them or not
        return supervising(told + kept).filter(\.isListed)
    }

    /// What changed since the last look, nothing until the first is over.
    private func changesSinceLastLook() -> (events: [Event], calling: [Int32]) {
        let running = sessions.filter { $0.kept == nil }
        defer { was = Dictionary(running.map { ($0.pid, $0.phase) }) { first, _ in first } }
        return hasRefreshed ? changes(to: running, from: was) : ([], [])
    }

    /// Looks for where each session lives, off the main thread, for those not found yet.
    private func locatePlaces() {
        places = places.filter { pid, known in alive.contains { $0.pid == pid && $0.id == known.id } }
        for session in alive where places[session.pid] == nil && locating.insert(session.pid).inserted {
            lookups.async { [unowned self] in
                let found = place(of: session)
                DispatchQueue.main.async { [self] in
                    locating.remove(session.pid)
                    // the session may be gone by the time it is found, and its pid another's
                    guard let found,
                          alive.contains(where: { $0.pid == session.pid && $0.id == session.id }) else { return }
                    places[session.pid] = (session.id, found)
                    // at the start, the hosts are asked of every session as soon as it is known where they are
                    if hasRefreshed || !locating.isEmpty { render() } else { refresh() }
                }
            }
        }
    }

    /// One sound at most, the more pressing one.
    private func playSound(for events: [Event]) {
        if events.contains(.needed) && Settings.hasNeedSound {
            NSSound(named: "Ping")?.play()
        } else if events.contains(.finished) && Settings.hasSound {
            NSSound(named: "Glass")?.play()
        }
    }

    /// Opens the bubble for what just happened, unless the person already has it in front of them,
    /// and closes it once nothing waits any more; neither where Ajustes leave it to a click.
    private func updateBubble(events: [Event], calling: [Int32], waiting: Int, isFirstLook: Bool) {
        if waiting > 0 { isKeptOpen = false }
        let isTold = (events.contains(.needed) || events.contains(.finished)) && !isInFront(calling)
        let look = BubbleLook(isTold: isTold, isFirstLook: isFirstLook, waiting: waiting, isKeptOpen: isKeptOpen)
        switch look.change(opens: Settings.bubbleOpens) {
        case .open:
            tab = tabWaiting(in: tabs(at: Date()))
            if !bubble.isVisible { showBubble() }
        case .close where bubble.isVisible:
            // nothing waits any more: the bubble goes, once the pointer is off it and the pet
            if ![pet.frame, bubble.frame].contains(where: { $0.contains(NSEvent.mouseLocation) }) { hideBubble() }
        case .close, nil: break
        }
    }

    private func tabs(at now: Date) -> [BubbleTab] {
        bubbleTabs(of: entries(of: sessions), teams: hosts.lazy.compactMap(\.teamTab).first, at: now)
    }

    func render() {
        let now = Date()
        plate.update(isBubbleOpen: bubble.isVisible, at: now)
        let tabs = tabs(at: now), shown = min(tab, tabs.count - 1), labels = tabs.map(\.label)
        let size = Settings.bubbleSize, headline = Settings.headline
        let look = RowLook(place: knownPlace(of:), message: { [transcripts] session in
            size == .large && session.kept == nil ? transcripts.message(of: session) : ""
        }, icon: { [unowned self] in knownPlace(of: $0).hosted?.app?.agentIcon(of: $0) })
        func icon(of session: Session) -> NSImage? {
            if let picture = session.picture { return picture }
            guard headline == .project, let place = knownPlace(of: session).hosted else { return nil }
            return place.app?.projectIcon(of: session, at: place)
        }
        var rows = tabs[shown].entries.flatMap { entry -> [Row] in
            switch entry {
            case .session(let session):
                let row = Row.session(session, ago: ago(session.updated, from: now), place: look.place(session),
                                      message: look.message(session), icon: icon(of: session))
                return [row]
            case .team(let team, let members): return teamRows(of: team, members, at: now, look: look)
            }
        }
        if rows.isEmpty { rows = [.note(tabs[shown].empty)] }

        let gauges = shownGauges(at: now)
        let drawing = Drawing(labels: labels, tab: shown, rows: rows, gaugesHeight: LimitsView.height(of: gauges),
                              size: size, side: Settings.bubbleSide, headline: headline)
        if drawing == drawn { return bubbleView.update(gauges) }
        drawn = drawing
        bubbleView.show(tabs: labels, selected: shown, rows: rows, gauges: gauges)
        placeBubble()
    }
}

// MARK: - What the pet and the bubble ask

extension Controller {
    /// What the pet does when pressed, moved, or asked for its windows or to quit.
    private func answerPet() {
        petView.onClick = { [unowned self] in
            isKeptOpen = !bubble.isVisible && petView.waiting.count == 0
            if bubble.isVisible { return hideBubble() }
            // the badge may count only what waits in the teams' tab, with nothing in the first one to show for it
            if tab == 0 { tab = tabWaiting(in: tabs(at: Date())) }
            render()
            showBubble()
        }
        petView.onMoved = { [unowned self] in
            Settings.store.set(NSStringFromPoint(pet.frame.origin), forKey: "origin")
            placeBubble()
        }
        petView.onSettings = { [unowned self] in
            NSApp.activate(ignoringOtherApps: true)
            settings.makeKeyAndOrderFront(nil)
        }
        petView.onHelp = { [unowned self] in
            NSApp.activate(ignoringOtherApps: true)
            help.makeKeyAndOrderFront(nil)
        }
        petView.onQuit = {
            _ = orNil("writing \(quitMark().path)") { try Data().write(to: quitMark()) }
            NSApp.terminate(nil)
        }
    }

    /// What the bubble does when a tab or a row is pressed, or one of its rows is asked to be seen or closed.
    private func answerBubble() {
        bubbleView.onTab = { [unowned self] index in
            tab = index
            render()
        }
        bubbleView.onPress = { [unowned self] row, isDouble in
            // a double click's first one took the person there; its second closes the bubble
            if isDouble { return hideBubble() }
            if let session = row.session { open(session) } else if case .team(let row) = row { open(row.team) }
        }
        bubbleView.onSeen = { [unowned self] row in
            guard let session = row.session else { return }
            seen[session.pid] = session.updated
            refresh()
        }
        bubbleView.onClose = { [unowned self] row in
            if let session = row.session { close(session) }
        }
    }

    /// Follows the screens and the settings as they change, and looks at the sessions every two seconds.
    private func watchSystem() {
        let center = NotificationCenter.default
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                           queue: .main) { [unowned self] _ in
            keepOnScreen()
            placeBubble()
        }
        center.addObserver(forName: UserDefaults.didChangeNotification, object: Settings.store,
                           queue: .main) { [unowned self] _ in
            fitPet()
            refresh()
        }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [unowned self] _ in refresh() }
    }
}

// MARK: - Where the bubble sits

extension Controller {
    private func showBubble() {
        pet.addChildWindow(bubble, ordered: .above)
        placeBubble()
    }

    func hideBubble() {
        pet.removeChildWindow(bubble)
        bubble.orderOut(nil)
        plate.update(isBubbleOpen: false, at: Date())
    }

    /// On the side of the pet Ajustes asks for, or on the opposite one when only that one has
    /// the room, and never off the screen's edges; the plate, which leaves it its place, too.
    private func placeBubble() {
        plate.update(isBubbleOpen: bubble.isVisible, at: Date())
        guard let screen = (pet.screen ?? NSScreen.main)?.visibleFrame else { return }
        let around = pet.frame.insetBy(dx: 10, dy: 10)
        /// The bubble on that side: against the pet and centred on it.
        func frame(on side: Side) -> NSRect {
            let size = bubbleView.size(on: side)
            let origin: NSPoint
            switch side {
            case .above: origin = NSPoint(x: around.midX - size.width / 2, y: around.maxY)
            case .below: origin = NSPoint(x: around.midX - size.width / 2, y: around.minY - size.height)
            case .left: origin = NSPoint(x: around.minX - size.width, y: around.midY - size.height / 2)
            case .right: origin = NSPoint(x: around.maxX, y: around.midY - size.height / 2)
            }
            return NSRect(origin: origin, size: size)
        }
        /// Whether the screen has the room the bubble needs away from the pet on that side.
        func fits(_ side: Side) -> Bool {
            let frame = frame(on: side)
            switch side {
            case .above: return frame.maxY <= screen.maxY
            case .below: return frame.minY >= screen.minY
            case .left: return frame.minX >= screen.minX
            case .right: return frame.maxX <= screen.maxX
            }
        }
        var side = Settings.bubbleSide
        if !fits(side) && fits(side.opposite) { side = side.opposite }
        var frame = frame(on: side)
        // slid along the pet's side as far as the screen's edges ask
        if side.isVertical {
            frame.origin.x = max(screen.minX + 4, min(frame.minX, screen.maxX - frame.width - 4))
        } else {
            frame.origin.y = max(screen.minY + 4, min(frame.minY, screen.maxY - frame.height - 4))
        }
        bubbleView.point(from: side, at: side.isVertical ? around.midX - frame.minX : frame.maxY - around.midY)
        bubble.setFrame(frame, display: true)
        bubble.invalidateShadow()
    }
}
