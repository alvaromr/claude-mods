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

extension RowView {
    /// What an assistive app says of the row: its dot in words too.
    func label(of row: MemberRow) -> String {
        "\(lines.headline), \(row.session.isAgent ? Dot(of: row.session).label + ", " : "")\(detail(of: row).what)"
            + "\(detail(of: row).when)"
    }

    /// What a line says after its name, in two, as the first is cut short where both do not fit.
    private func detail(of row: MemberRow) -> (what: String, when: String) {
        let session = row.session
        let state = session.supervised > 0 ? Text.supervises(session.supervised)
            : Mark.of(session)?.label(for: session)
                ?? (session.isAgent || session.group(at: Date()) != .waiting ? "" : Text.waitsForYou)
        // a chat's project is its team, which the heading names
        let what = [state, session.isAgent ? lines.other : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        return (what, (what.isEmpty ? "" : " · ") + row.ago)
    }

    /// An agent's dot, name and detail on one line, or a chat's name and detail in small type.
    func draw(_ row: MemberRow, nameColor: NSColor) {
        let isAgent = row.session.isAgent
        let pictured = row.session.team?.team.picture != nil
        var x = line.minX + (size == .compact || !pictured ? 22 : 36) + CGFloat(row.depth - 1) * 12
        if isAgent {
            Dot(of: row.session).color.setFill()
            NSBezierPath(ovalIn: NSRect(x: x, y: 7, width: 7, height: 7)).fill()
            x += 14
        }
        let font = isAgent ? nameFont : smallFont
        let name = isAgent ? lines.headline : row.session.name
        func width(_ text: String, _ font: NSFont) -> CGFloat {
            ceil((text as NSString).size(withAttributes: [.font: font]).width)
        }
        // how long ago always shows, and what is left is the name's first, but for a few words of an agent's
        // title, or how a chat is
        let (what, when) = detail(of: row)
        let whenWidth = width(when, smallFont), room = line.maxX - x - whenWidth - 8
        let whatWidth = size == .compact ? 0 : width(what, smallFont)
        let nameWidth = min(width(name, font), room - min(whatWidth, isAgent ? 36 : room / 2))
        write(name, in: NSRect(x: x, y: 2, width: nameWidth, height: 18), font: font, color: nameColor)
        guard size != .compact else {
            return write(row.ago, in: NSRect(x: line.maxX - width(row.ago, smallFont), y: 4,
                                             width: width(row.ago, smallFont), height: 16),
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
