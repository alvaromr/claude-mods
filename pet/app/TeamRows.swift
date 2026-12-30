// What the rows of a team draw that a session's own row does not: the heading's picture and its arrow, and the
// line of each chat and agent under it.

import AppKit

extension TeamRow {
    /// How far in the texts start, after the picture.
    func indent(in size: BubbleSize) -> CGFloat { team.picture == nil ? 0 : size == .compact ? 22 : 36 }

    func pictureBox(at x: CGFloat, top: CGFloat, in size: BubbleSize) -> NSRect {
        let side: CGFloat = size == .compact ? 16 : 28
        return NSRect(x: x, y: size == .compact ? top + 1 : top + 3, width: side, height: side)
    }
}

extension MemberRow {
    var height: CGFloat { (session.isAgent ? 22 : 20) + (isLast ? 5 : 0) }
}

extension Session {
    /// What the compact bubble's one line ends with: how long ago, after how it is where its tab does not say it.
    func lineEnd(_ ago: String, at now: Date) -> String {
        [hasOwnTab ? shortened(briefState(at: now)) : "", ago].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// How it is, for its line under its team: nothing for a chat at rest where the team's rules leave it out.
    func shortened(_ state: String) -> String {
        state == Text.inactive && team?.team.rules.isBriefAtRest == true ? "" : state
    }
}

extension RowView {
    /// What an assistive app says of the row: its dot and its bold name in words too.
    func label(of row: MemberRow) -> String {
        let (what, when) = detail(of: row), dot = row.session.isAgent ? Dot(of: row.session).label : ""
        let news = row.session.team?.isUnread == true ? Text.unread : ""
        return [name(of: row), dot, news, what + when].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// A chat goes by its own name, as its project is its team, which the heading names.
    private func name(of row: MemberRow) -> String { row.session.isAgent ? lines.headline : row.session.name }

    /// What a line says after its name, in two, as the first is cut short where both do not fit.
    private func detail(of row: MemberRow) -> (what: String, when: String) {
        let session = row.session
        // an agent's dot says how it is, but for its mark
        let state = session.isAgent ? Mark.of(session)?.label(for: session) ?? ""
            : session.shortened(session.state(at: Date()))
        let what = [state, session.isAgent ? lines.other : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        return (what, (what.isEmpty ? "" : " · ") + row.ago)
    }

    /// How an agent is, as a dot or what stands for it, or a chat's glyph: a house for the team's main one.
    private func drawBullet(of row: MemberRow, at x: CGFloat) {
        let dot = row.session.isAgent ? Dot(of: row.session) : nil
        let besidesColor = NSWorkspace.shared.accessibilityDisplayShouldDifferentiateWithoutColor
        guard let symbol = dot.map({ $0.symbol(besidesColor: besidesColor) })
            ?? (row.session.team?.isMain == true ? "house" : "bubble.left") else {
            dot?.color.setFill()
            return NSBezierPath(ovalIn: NSRect(x: x + 2, y: 7, width: 7, height: 7)).fill()
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: dot == nil ? .regular : .bold)
                .applying(.init(paletteColors: [dot?.color ?? .secondaryLabelColor])))
        guard let image else { return }
        // centred where a dot would be, beside the name
        let middle = NSPoint(x: x + 5.5, y: dot == nil ? 9 : 10.5)
        draw(image, in: NSRect(x: middle.x - image.size.width / 2, y: middle.y - image.size.height / 2,
                               width: image.size.width, height: image.size.height))
    }

    /// A chat's name is in small type, and bold while it has something the person has not read.
    func nameFont(of row: MemberRow) -> NSFont {
        row.session.isAgent ? nameFont
            : row.session.team?.isUnread == true ? .boldSystemFont(ofSize: smallFont.pointSize) : smallFont
    }

    /// An agent's dot, name, detail and project's icon on one line, or a chat's name and detail.
    func draw(_ row: MemberRow, nameColor: NSColor) {
        let isAgent = row.session.isAgent
        let pictured = row.session.team?.team.picture != nil
        var line = line, x = line.minX + (size == .compact || !pictured ? 22 : 36) + CGFloat(row.depth - 1) * 12
        drawBullet(of: row, at: x)
        x += 16
        if let icon = row.icon {
            draw(icon, in: NSRect(x: line.maxX - 15, y: 4, width: 14, height: 14))
            line.size.width -= 21
        }
        let font = nameFont(of: row)
        let name = name(of: row)
        func width(_ text: String, _ font: NSFont) -> CGFloat {
            ceil((text as NSString).size(withAttributes: [.font: font]).width)
        }
        // how long ago always shows, and what is left is the name's first, but for a few words of an agent's
        // title, or how a chat is
        var (what, when) = detail(of: row)
        if size == .compact { (what, when) = ("", isAgent ? row.ago : row.session.lineEnd(row.ago, at: Date())) }
        let whenWidth = width(when, smallFont), room = line.maxX - x - whenWidth - 8
        let whatWidth = width(what, smallFont)
        let nameWidth = min(width(name, font), room - min(whatWidth, isAgent ? 36 : room / 2))
        write(name, in: NSRect(x: x, y: 2, width: nameWidth, height: 18), font: font, color: nameColor)
        guard size != .compact else {
            return write(when, in: NSRect(x: line.maxX - whenWidth, y: 4, width: whenWidth, height: 16),
                         font: smallFont, color: .secondaryLabelColor)
        }
        let y: CGFloat = isAgent ? 4 : 2, left = x + nameWidth + 8, shown = min(whatWidth, room - nameWidth)
        write(what, in: NSRect(x: left, y: y, width: shown, height: 16), font: smallFont, color: .secondaryLabelColor)
        write(when, in: NSRect(x: left + shown, y: y, width: whenWidth, height: 16), font: smallFont,
              color: .secondaryLabelColor)
    }
}

/// The arrow that folds a team to its heading, and unfolds it: the change of the setting has the bubble drawn
/// again, as any change of Ajustes does (Controller.watchSystem).
final class FoldButton: NSButton {
    private let team: Team

    init(_ team: Team, isFolded: Bool) {
        self.team = team
        super.init(frame: .zero)
        let label = isFolded ? Text.unfold(team.name) : Text.fold(team.name)
        image = NSImage(systemSymbolName: isFolded ? "chevron.right" : "chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 9, weight: .semibold))
        isBordered = false
        contentTintColor = .secondaryLabelColor
        toolTip = label
        setAccessibilityLabel(label)
        target = self
        action = #selector(fold)
    }

    required init?(coder: NSCoder) { fatalError("not loaded from a nib") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    @objc private func fold() { Settings.toggleFold(of: team.id) }
}
