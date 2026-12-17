// Orca's bots: what each one's bot.json says of it, its picture, and what Ajustes ask of them.

import AppKit

/// What Ajustes ask of the bots, each kept by its key; how each starts is what the owner picked.
enum OrcaBotSetting: String, CaseIterable {
    case chats = "orcaBotChats", agents = "orcaBotAgents", picture = "orcaBotPicture", marks = "orcaBotMarks"
    case tab = "orcaBotTab", groups = "orcaBotGroups", supervises = "orcaBotSupervises", calls = "orcaBotAgentCalls"
    case opens = "orcaBotOpens", lines = "orcaBotSoleChat", closed = "orcaBotClosed", icons = "orcaBotAgentIcons"

    var isOn: Bool { Settings.store.bool(forKey: rawValue) }

    var setting: HostSetting {
        let (title, isOn) = switch self {
        case .chats: (Text.botChats, true)
        case .agents: (Text.botAgents, true)
        case .picture: (Text.botPicture, true)
        case .marks: (Text.botMarks, true)
        case .tab: (Text.botOwnTab, true)
        case .groups: (Text.botGroups, true)
        case .supervises: (Text.botSupervises, true)
        case .calls: (Text.botAgentCalls, false)
        case .opens: (Text.botOpens, false)
        case .lines: (Text.botSoleChat, true)
        case .closed: (Text.botClosed, true)
        case .icons: (Text.botAgentIcons, true)
        }
        return HostSetting(title: title, key: rawValue, isOn: isOn)
    }

    static var rules: TeamRules {
        TeamRules(showsChats: chats.isOn, showsAgents: agents.isOn, hasOwnTab: tab.isOn, isGrouped: groups.isOn,
                  listsSoleChat: lines.isOn, marksAgents: marks.isOn, chatWorksWithAgents: supervises.isOn,
                  callsWhenAgentEnds: calls.isOn)
    }
}

/// The folder Orca keeps each bot's own folder in.
let orcaBotsFolder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".orca/bots").path

struct OrcaBot: Equatable {
    /// What Orca's `orca://bot/<id>` links take.
    let id: String
    let name: String
    let folder: String
    /// `mascot:<one of Orca's>`, or `upload:…` for a picture in the bot's folder.
    var avatar = ""
    /// The color behind it, as `#rrggbb`; empty when the bot has none.
    var color = ""
    /// Goes up with each picture uploaded.
    var revision = 0

    var link: URL? { URL(string: "orca://bot/\(id)") }
}

/// The Orca bot whose own folder this is, as the bot.json Orca keeps there says. None for a folder that is no
/// bot's, nor for a bot.json with no name or with an id no link can take.
func orcaBot(in folder: String) -> OrcaBot? {
    let file = URL(fileURLWithPath: folder).appendingPathComponent("bot.json")
    guard !folder.isEmpty, FileManager.default.fileExists(atPath: file.path),
          let fields = orNil("reading \(file.path)", {
              try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
          }) ?? nil,
          let id = fields["id"] as? String,
          id.range(of: #"^[A-Za-z0-9_-]{1,128}$"#, options: .regularExpression) != nil,
          let name = fields["name"] as? String, !name.isEmpty else { return nil }
    let color = fields["avatarColor"] as? String ?? ""
    let isColor = color.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil
    return OrcaBot(id: id, name: name, folder: folder, avatar: fields["avatar"] as? String ?? "",
                   color: isColor ? color : "", revision: fields["avatarRevision"] as? Int ?? 0)
}

/// One of Orca's mascots, whose drawing leaves what is behind it and its glow to the page, in the bot's color.
func tinted(mascot svg: String, color: String) -> String {
    var svg = svg.replacingOccurrences(of: "var(--avatar-rim,0)", with: color.isEmpty ? "0" : "1")
    if !color.isEmpty { svg = svg.replacingOccurrences(of: "var(--avatar-bg,#b3dbf4)", with: color) }
    return svg.replacingOccurrences(of: "var(--avatar-bg,#b3dbf4)", with: "#b3dbf4")
}

/// The bots' pictures, each read once, so the same one stays the same image and the bubble is not redrawn.
final class OrcaBotPictures {
    private var images: [String: NSImage] = [:]
    private let assets: URL?

    /// `assets` is where Orca keeps its mascots' drawings.
    init(assets: URL? = orcaAssets()) { self.assets = assets }

    /// The bot's picture, with its corners cut round, or its initial on its color where there is none to show.
    func picture(of bot: OrcaBot) -> NSImage {
        let key = [bot.folder, bot.avatar, bot.color, String(bot.revision), bot.name].joined(separator: "\n")
        if let image = images[key] { return image }
        let image = rounded(upload(of: bot) ?? mascot(of: bot) ?? initial(of: bot))
        images[key] = image
        return image
    }

    private func upload(of bot: OrcaBot) -> NSImage? {
        guard bot.avatar.hasPrefix("upload:") else { return nil }
        let file = URL(fileURLWithPath: bot.folder).appendingPathComponent("avatar.png")
        return orNil("reading \(file.path)") { try Data(contentsOf: file) }.flatMap(NSImage.init(data:))
    }

    private func mascot(of bot: OrcaBot) -> NSImage? {
        guard bot.avatar.hasPrefix("mascot:"), let assets else { return nil }
        let prefix = bot.avatar.dropFirst("mascot:".count) + "-"
        let svg = orNil("reading the mascot \(bot.avatar)") {
            try FileManager.default.contentsOfDirectory(at: assets, includingPropertiesForKeys: nil)
                .first { $0.pathExtension == "svg" && $0.lastPathComponent.hasPrefix(prefix) }
                .map { try String(contentsOf: $0, encoding: .utf8) }
        } ?? nil
        return svg.flatMap { NSImage(data: Data(tinted(mascot: $0, color: bot.color).utf8)) }
    }

    private func initial(of bot: OrcaBot) -> NSImage {
        let letter = bot.name.prefix(1).uppercased() as NSString
        let color = Int(bot.color.dropFirst(), radix: 16).map { rgb in
            NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                    blue: CGFloat(rgb & 255) / 255, alpha: 1)
        } ?? .systemGray
        return NSImage(size: NSSize(width: 56, height: 56), flipped: false) { box in
            color.setFill()
            box.fill()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 30, weight: .medium), .foregroundColor: NSColor.white,
            ]
            let size = letter.size(withAttributes: attributes)
            letter.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2),
                        withAttributes: attributes)
            return true
        }
    }

    /// The image filling a square with round corners, whatever its shape.
    private func rounded(_ image: NSImage) -> NSImage {
        NSImage(size: NSSize(width: 56, height: 56), flipped: false) { box in
            NSBezierPath(roundedRect: box, xRadius: 13, yRadius: 13).addClip()
            let scale = max(box.width / max(image.size.width, 1), box.height / max(image.size.height, 1))
            let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: NSRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width,
                                  height: size.height))
            return true
        }
    }
}
