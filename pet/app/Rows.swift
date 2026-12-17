// A row of the bubble: a session, a team or one of its sessions, or a note where there is none, and the view
// that draws it; what a team's rows draw is in TeamRows.swift.

import AppKit

enum Row: Equatable {
    case note(String)
    /// `ago` is how long since it last changed, `message` what the large bubble shows under it, `icon` its
    /// team's picture, or the one its host gives its project when Ajustes asks for it before the project.
    case session(Session, ago: String, place: Place, message: String, icon: NSImage?)
    case team(TeamRow)
    case member(MemberRow)

    /// The session it stands for; nil for a note, and for a team with several chats open, or none.
    var session: Session? {
        switch self {
        case .note: return nil
        case .session(let session, _, _, _, _): return session
        case .team(let row): return row.chat
        case .member(let row): return row.session
        }
    }

    var place: Place {
        switch self {
        case .note: return .nowhere
        case .session(_, _, let place, _, _): return place
        case .team(let row): return row.place
        case .member(let row): return row.place
        }
    }

    /// The session its mark is of.
    fileprivate var marked: Session? {
        switch self {
        case .session(let session, _, _, _, _): return session
        case .team(let row): return row.marked
        case .note, .member: return nil
        }
    }

    var message: String {
        switch self {
        case .session(_, _, _, let message, _): return message
        case .team(let row): return row.message
        case .note, .member: return ""
        }
    }

    var isPressable: Bool {
        if case .team(let row) = self, row.chat == nil { return row.team.link != nil }
        return place != .nowhere
    }

    /// Whether the person can say they have seen it: one that waits, and is not stuck on them.
    var isDismissible: Bool {
        guard let session else { return false }
        return session.phase == .idle && session.group(at: Date()) == .waiting
    }
}

/// The mark before a session's name (see `Mark`), where it sits, and what it says in the detail
/// under the name and when pointed at.
struct RowMark {
    let kind: Mark
    let box: NSRect
    let label: String
    let tip: String
}

final class RowView: NSView {
    private let row: Row
    private let isFirst: Bool
    let size = Settings.bubbleSize
    /// Pressed, with whether it was the second click of a double one.
    private let onPress: (_ isDouble: Bool) -> Void
    private let onSeen: () -> Void
    private let onClose: () -> Void
    private var isHovered = false { didSet { needsDisplay = true } }
    let nameFont = NSFont.systemFont(ofSize: 13), smallFont = NSFont.systemFont(ofSize: 11)

    /// What it shows large as Ajustes picks, and the other of its name and project, unless it says the same.
    var lines: (headline: String, other: String) {
        guard let session = row.session else { return ("", "") }
        let (headline, other) = Settings.headline == .project ? (session.project, session.name)
                                                               : (session.name, session.project)
        return (headline, other == headline ? "" : other)
    }

    /// What its mark says in short, or the agents it supervises, whose agent it is, then the other of its name
    /// and project, how long ago, and that it cannot be opened when it cannot.
    private var detail: String {
        guard case .session(let session, let ago, _, _, _) = row else { return "" }
        let state = session.hasOwnTab || session.supervised > 0 ? session.state(at: Date()) : mark?.label ?? ""
        let chat = session.isAgent ? Text.agentOf(session.team?.team.name ?? "") : ""
        return ([state, chat, lines.other, ago].filter { !$0.isEmpty }
            + (row.isPressable ? [] : [Text.noWindow])).joined(separator: " · ")
    }

    /// As tall as the message is in the large bubble, up to three lines; nothing elsewhere.
    var messageHeight: CGFloat {
        guard size == .large, !row.message.isEmpty else { return 0 }
        // measured as it is drawn, so the box is no taller than the lines that end up in it
        let line = ("x" as NSString).size(withAttributes: [.font: smallFont]).height
        return ceil((row.message as NSString).boundingRect(
            with: NSSize(width: size.width - 24 - indent, height: 3 * line),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: [.font: smallFont]).height)
    }

    /// The room over the name: more where a hairline parts the rows, as much as is left under their last line.
    var top: CGFloat { size == .compact ? 4 : 8 }
    var line: NSRect { bounds.insetBy(dx: 12, dy: 0) }
    /// How far in its texts start, after a team's picture.
    private var indent: CGFloat {
        if case .team(let row) = row { return row.indent(in: size) }
        return 0
    }

    /// The row's mark, if its session has one.
    var mark: RowMark? {
        guard let session = row.marked, let kind = Mark.of(session) else { return nil }
        return RowMark(kind: kind, box: NSRect(x: line.minX + indent, y: top + 3, width: 11, height: 11),
                       label: kind.label(for: session), tip: kind.tip(for: session))
    }

    /// Where the icon of the app the row opens sits, at the end of the name's line; none in the compact bubble,
    /// nor for a session under its team, whose heading has it.
    var appBox: NSRect? {
        if case .member = row { return nil }
        guard size != .compact, row.place.icon != nil else { return nil }
        return NSRect(x: line.maxX - 16, y: top + 1, width: 16, height: 16)
    }

    /// What each icon says when pointed at, over where it is drawn.
    private var tips: [(box: NSRect, tip: String)] {
        var tips: [(box: NSRect, tip: String)] = []
        if let mark { tips.append((mark.box.insetBy(dx: -3, dy: -3), mark.tip)) }
        if let appBox, let app = row.place.appName {
            tips.append((appBox, Text.openIn(app)))
        }
        return tips
    }

    /// The tips registered, by the tag AppKit gave each.
    private var tipsByTag: [NSView.ToolTipTag: String] = [:]

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // the row is laid out before it joins the bubble; the view answers for its tips itself, as
        // AppKit does not keep the owner it is given
        removeAllToolTips()
        tipsByTag = Dictionary(tips.map { (addToolTip($0.box, owner: self, userData: nil), $0.tip) },
                               uniquingKeysWith: { first, _ in first })
    }

    var height: CGFloat {
        switch row {
        case .note: return 30
        case .session, .team: return size == .compact ? 26 : 47 + (messageHeight > 0 ? messageHeight + 4 : 0)
        case .member(let row): return row.height
        }
    }

    init(_ row: Row, isFirst: Bool, onPress: @escaping (Bool) -> Void = { _ in }, onSeen: @escaping () -> Void = {},
         onClose: @escaping () -> Void = {}) {
        self.row = row
        self.isFirst = isFirst
        self.onPress = onPress
        self.onSeen = onSeen
        self.onClose = onClose
        super.init(frame: .zero)
        if let session = row.session, session.kept == nil {
            let menu = NSMenu()
            if row.isDismissible {
                menu.addItem(withTitle: Text.markSeen, action: #selector(markSeen), keyEquivalent: "").target = self
            }
            menu.addItem(withTitle: Text.closeSession, action: #selector(closeSession), keyEquivalent: "").target = self
            self.menu = menu
        }
        setAccessibilityElement(true)
        setAccessibilityRole(row.isPressable ? .button : .staticText)
        switch row {
        case .note(let text): setAccessibilityLabel(text)
        case .session(_, _, _, let message, _): setAccessibilityLabel("\(lines.headline), \(detail). \(message)")
        case .team(let row):
            setAccessibilityLabel("\(row.team.name), \(row.detail). \(row.message)")
            guard let isFolded = row.isFolded else { break }
            let arrow = FoldButton(row.team, isFolded: isFolded), team = row.team.id
            addSubview(arrow)
            // an assistive app sees the row as one button, and not the arrow in it
            let fold = NSAccessibilityCustomAction(name: arrow.toolTip ?? "") {
                Settings.toggleFold(of: team)
                return true
            }
            setAccessibilityCustomActions([fold])
        case .member(let row): setAccessibilityLabel(label(of: row))
        }
    }

    /// The arrow that folds a team sits at the end of its heading's name, before the app's icon.
    override func layout() {
        super.layout()
        for arrow in subviews {
            arrow.frame = NSRect(x: (appBox?.minX ?? line.maxX) - 22, y: top - 1, width: 20, height: 20)
        }
    }

    required init?(coder: NSCoder) { fatalError("not loaded from a nib") }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        // its own alone: AppKit keeps the tooltips' in the same list
        trackingAreas.filter { $0.owner as AnyObject? === self }.forEach(removeTrackingArea)
        guard row.isPressable else { return }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    /// The second click of a double one closes the bubble too: the first already took the person there.
    override func mouseUp(with event: NSEvent) {
        if row.isPressable && bounds.contains(convert(event.locationInWindow, from: nil)) {
            onPress(event.clickCount > 1)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        guard row.isPressable else { return false }
        onPress(false)
        return true
    }

    override func accessibilityPerformShowMenu() -> Bool {
        menu?.popUp(positioning: nil, at: NSPoint(x: bounds.midX, y: bounds.midY), in: self)
        return menu != nil
    }

    @objc private func markSeen() { onSeen() }
    @objc private func closeSession() { onClose() }

    override func draw(_ dirtyRect: NSRect) {
        if isHovered {
            NSColor.labelColor.withAlphaComponent(0.08).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 1), xRadius: 6, yRadius: 6).fill()
        }
        // a hairline between one row and the next, where rows have lines enough to run together, but not
        // between those of a team
        var isMember = false
        if case .member = row { isMember = true }
        if !isFirst && !isMember && size != .compact {
            NSColor.separatorColor.setFill()
            NSRect(x: line.minX, y: 0, width: line.width, height: 1).fill()
        }
        switch row {
        case .note(let text):
            write(text, in: NSRect(x: line.minX, y: 7, width: line.width, height: 18), font: smallFont,
                  color: .secondaryLabelColor)
        case .session(_, let ago, _, _, let icon):
            drawLines(lines.headline, icon: icon, detail: detail, ago: ago)
        case .team(let row):
            draw(row.team.picture, in: row.pictureBox(at: line.minX, top: top, in: size))
            drawLines(row.team.name, icon: nil, detail: row.detail, ago: row.ago)
        case .member(let row):
            draw(row, nameColor: nameColor)
        }
    }

    private var nameColor: NSColor { row.isPressable ? .labelColor : .tertiaryLabelColor }

    /// The name's line, with the mark and the icon before it, and the detail and the message under it.
    private func drawLines(_ headline: String, icon: NSImage?, detail: String, ago: String) {
        let left = line.minX + indent, width = line.width - indent
        var name = NSRect(x: left, y: top, width: width, height: 18)
        if let mark {
            draw(mark.kind.image(), in: mark.box)
            name = NSRect(x: left + 16, y: top, width: width - 16, height: 18)
        }
        // after the mark, its team's picture or the icon its host gives the project the line starts with
        if let icon {
            draw(icon, in: NSRect(x: name.minX, y: top + 2, width: 14, height: 14))
            name = NSRect(x: name.minX + 18, y: top, width: name.width - 18, height: 18)
        }
        if !subviews.isEmpty { name.size.width -= 22 }
        guard size != .compact else {
            // the one line it has is the headline's, less the room what it ends with takes
            let room = subviews.isEmpty ? 0 : CGFloat(22), end = row.marked?.lineEnd(ago, at: Date()) ?? ago
            let endWidth = ceil((end as NSString).size(withAttributes: [.font: smallFont]).width)
            name.size.width -= endWidth + 8
            write(headline, in: name, font: nameFont, color: nameColor)
            write(end, in: NSRect(x: line.maxX - room - endWidth, y: top + 2, width: endWidth, height: 16),
                  font: smallFont, color: .secondaryLabelColor)
            return
        }
        // at the end of the name's line, the app the row opens
        if let appBox {
            draw(row.place.icon, in: appBox)
            name.size.width -= 22
        }
        write(headline, in: name, font: nameFont, color: nameColor)
        write(detail, in: NSRect(x: left, y: top + 17, width: width, height: 16), font: smallFont,
              color: .secondaryLabelColor)
        write(row.message, in: NSRect(x: left, y: top + 35, width: width, height: messageHeight),
              font: smallFont, color: .labelColor)
    }

    func draw(_ image: NSImage?, in box: NSRect) {
        image?.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    /// Draws the text in the box, as many lines as fit it, the last one cut short with an ellipsis.
    func write(_ string: String, in box: NSRect, font: NSFont, color: NSColor) {
        (string as NSString).draw(with: box, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                  attributes: [.font: font, .foregroundColor: color])
    }
}

extension RowView: NSViewToolTipOwner {
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
              userData data: UnsafeMutableRawPointer?) -> String {
        tipsByTag[tag] ?? ""
    }
}
