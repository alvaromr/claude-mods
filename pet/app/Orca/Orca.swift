// Orca, the terminal app that runs agents in tabs, chats and bots, as a host of sessions (see Hosts.swift). All
// the pet knows of Orca is in this folder.

import AppKit

let orcaBundleID = "com.stablyai.orca"

/// Where Orca is installed, if it is.
func orcaApp() -> URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: orcaBundleID) }

func isOrcaRunning() -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: orcaBundleID).isEmpty
}

/// The folder of Orca's scripts and drawings.
func orcaAssets() -> URL? {
    orcaApp()?.appendingPathComponent("Contents/Resources/app.asar.unpacked/out/renderer/assets")
}

final class Orca: SessionHost {
    /// The kinds of place a session has in Orca.
    enum Kind: String {
        /// A terminal tab, by its handle.
        case terminal
        /// A chat Orca runs, a worker's or a bot's, in a tab of its own, by the id Orca gives the chat.
        case chat
        /// A bot, whose chats Orca shows apart from its terminals, by the bot's id: for a bot's
        /// chat Orca exports no chat id to.
        case bot
        /// A workspace a bot put an agent to work in, with none of its open now, by the workspace's id.
        case workspace
    }

    private static let iconsKey = "orcaIcons"
    private let chats: OrcaChats
    /// The icon of the project a folder is in.
    private let projectIcon: (String) -> NSImage?
    private let pictures = OrcaBotPictures()

    init(chats: OrcaChats = OrcaChats(), icon: @escaping (String) -> NSImage? = OrcaIcons().icon(of:)) {
        (self.chats, projectIcon) = (chats, icon)
    }

    /// Orca as the one host where it is installed, and none where it is not: the pet then runs no command for
    /// it, reads no file of its, and tells of it nowhere.
    static func ifInstalled(at app: URL? = orcaApp()) -> [any SessionHost] { app == nil ? [] : [Orca()] }

    static func place(_ kind: Kind, _ id: String) -> HostedPlace {
        HostedPlace(host: Text.orca, kind: kind.rawValue, id: id)
    }

    let name = Text.orca
    var icon: NSImage? { orcaApp().map { NSWorkspace.shared.icon(forFile: $0.path) } }

    let headlineSettings = [HostSetting(title: Text.orcaIcons, key: Orca.iconsKey, isOn: false)]

    let teamSettings = (title: Text.bots, settings: OrcaBotSetting.allCases.map(\.setting))
    let teamHelp = [
        (name: Text.botRow, meaning: Text.botRowHelp), (name: Text.botAgentHelpName, meaning: Text.botAgentHelp),
    ]

    var teamTab: TeamTab? { OrcaBotSetting.tab.isOn ? TeamTab(title: Text.botTab, empty: Text.botTabEmpty) : nil }
    let tabHelp = (name: Text.botTab, meaning: Text.botTabHelp)

    let placesHelp = [
        (place: Orca.place(.terminal, ""), meaning: Text.placeOrcaHelp),
        (place: Orca.place(.chat, ""), meaning: Text.placeOrcaChatHelp),
        (place: Orca.place(.bot, ""), meaning: Text.placeBotHelp),
        (place: Orca.place(.workspace, ""), meaning: Text.placeWorkspaceHelp),
    ]

    /// Orca starts a bot's chats in the bot's own folder, which its bot.json names.
    private func bot(in cwd: String, entrypoint: String) -> OrcaBot? {
        entrypoint == "orca" ? orcaBot(in: cwd) : nil
    }

    func project(of cwd: String, entrypoint: String) -> String? { bot(in: cwd, entrypoint: entrypoint)?.name }

    func place(of session: Session, environment: String) -> HostedPlace? {
        if let handle = orcaHandle(in: environment) { return Orca.place(.terminal, handle) }
        if let chat = orcaChatID(in: environment) { return Orca.place(.chat, chat) }
        return bot(in: session.cwd, entrypoint: session.entrypoint).map { Orca.place(.bot, $0.id) }
    }

    /// A bot's chat with no line in the sidebar, as one whose tab the person closed: Orca keeps its process for a
    /// while. Not one stopped on the person, which the sidebar tells of on the bot's own line. Or a chat whose
    /// folder is gone: a worker that finished and removed its own worktree, whose process waits only for Orca to
    /// close it. Orca drops the chat with its workspace, so there is nothing to open, and it waits for nobody.
    func hasLeft(_ session: Session, at place: HostedPlace) -> Bool {
        guard place.kind == Kind.chat.rawValue else { return false }
        if session.phase != .blocked, line(of: place.id)?.isShown == false { return true }
        return !session.cwd.isEmpty && !FileManager.default.fileExists(atPath: session.cwd)
    }

    /// The bot's chat as the sidebar has it, where Ajustes ask to list the chats as it does.
    private func line(of chat: String) -> OrcaSidebar.Chat? {
        OrcaBotSetting.sidebar.isOn ? chats.sidebar.chats[chat] : nil
    }

    /// A chat, and a bot's worker in a terminal, go by Orca's names; the person's own terminals keep theirs.
    func named(_ session: Session, at place: HostedPlace) -> Session {
        guard place.kind != Kind.bot.rawValue, let agent = chats.agent(place.id),
              place.kind == Kind.chat.rawValue || agent.bot != nil else { return session }
        return session.named(by: agent)
    }

    /// A bot's chat is known by its folder, before Orca lists it.
    func team(of session: Session, at place: HostedPlace) -> Membership? {
        let agent = chats.agent(place.id), chat = chats.sidebar.chats[place.id]
        func membership(_ bot: OrcaBot?, _ role: Membership.Role) -> Membership? {
            bot.map { bot in
                let picture = OrcaBotSetting.picture.isOn ? pictures.picture(of: bot) : nil
                let rank = OrcaBotSetting.sidebar.isOn ? chats.sidebar.bots[bot.id]?.rank : nil
                return Membership(team: Team(id: bot.id, name: bot.name, picture: picture, link: bot.link,
                                             rules: OrcaBotSetting.rules, rank: rank ?? 0), role: role,
                                  isMain: agent?.isHome == true, rank: line(of: place.id)?.rank ?? 0,
                                  isUnread: OrcaBotSetting.unread.isOn && chat?.isUnread == true,
                                  needsYou: OrcaBotSetting.asks.isOn && chat?.needsYou == true)
            }
        }
        if place.kind != Kind.terminal.rawValue,
           let bot = bot(in: session.cwd, entrypoint: session.entrypoint) { return membership(bot, .chat(place.id)) }
        guard case .worker(let folder, let chat)? = agent?.bot else { return nil }
        return membership(orcaBot(in: folder), .agent(chat: chat))
    }

    /// The chats and workers of its bots that Orca's sidebar shows with no Claude Code of theirs running: those
    /// Orca has closed, which it opens again, or of another agent; and the workspaces where a bot has none open.
    /// Not a chat of a bot with one alive whose own id is not known, as it may be that one.
    func kept(besides places: [HostedPlace]) -> [Session] {
        guard OrcaBotSetting.closed.isOn else { return [] }
        let occupied = places.compactMap { chats.agent($0.id) }.filter { $0.bot != nil }.map(\.worktree)
        return chats.listed().compactMap { agent in
            guard let bot = agent.bot, !places.contains(where: { $0.id == agent.id }),
                  line(of: agent.id)?.isShown ?? agent.isListed else { return nil }
            if agent.isWorkspace, !OrcaBotSetting.workspaces.isOn || occupied.contains(agent.id) { return nil }
            let kind: Kind = agent.isWorkspace ? .workspace : agent.id.hasPrefix("term_") ? .terminal : .chat
            let place = Orca.place(kind, agent.id)
            var session = Session(pid: 0, id: agent.id, name: agent.title, project: agent.project, cwd: agent.folder,
                                  phase: agent.phase, reason: agent.phase == .blocked ? Text.reasonNeeded : "",
                                  desktopID: "", updated: agent.updated, kept: place)
            if case .chat = bot { session.entrypoint = "orca" }
            session.team = team(of: session, at: place)
            guard let team = session.team?.team, !hasLeft(session, at: place),
                  session.isAgent || !places.contains(Orca.place(.bot, team.id)) else { return nil }
            return session
        }
    }

    var isAsking: Bool { chats.isAsking }
    var openingFolders: [String] { OrcaBotSetting.opens.isOn ? [orcaBotsFolder] : [] }

    func projectIcon(of session: Session, at place: HostedPlace) -> NSImage? {
        guard place.kind != Kind.bot.rawValue, Settings.store.bool(forKey: Orca.iconsKey) else { return nil }
        return projectIcon(session.cwd)
    }

    func agentIcon(of session: Session) -> NSImage? {
        OrcaBotSetting.icons.isOn ? projectIcon(session.cwd) : nil
    }

    /// Orca's CLI switches to a terminal; a chat, which it does not take, is shown where Orca last said
    /// it is, and a bot by its link. None for a chat Orca does not list.
    func opening(_ session: Session, at place: HostedPlace) -> Opening? {
        switch Kind(rawValue: place.kind) {
        case .terminal:
            return orcaApp().map { orca in
                let cli = orca.appendingPathComponent("Contents/Resources/bin/orca").path
                return .command([cli, "terminal", "switch", "--terminal", place.id, "--json"], app: orca)
            }
        case .chat, .workspace:
            guard let orca = orcaApp(), let chat = chats.agent(place.id),
                  let script = Bundle.main.url(forResource: "orca-reveal", withExtension: "mjs") else { return nil }
            let bot = bot(in: session.cwd, entrypoint: session.entrypoint)?.id ?? ""
            return .command(["/usr/bin/env"] + revealCommand(chat, bot: bot, orca: orca, script: script), app: orca)
        case .bot: return URL(string: "orca://bot/\(place.id)").map(Opening.link)
        case nil: return nil
        }
    }

    /// Known of its terminals alone.
    func isShowing(_ places: [HostedPlace]) -> Bool {
        guard places.allSatisfy({ $0.host == name && $0.kind == Kind.terminal.rawValue }) else { return false }
        return Set(places.map(\.id)).isSubset(of: focusedOrcaHandles())
    }
}

/// What Orca's CLI answers the command with, its `--json` result; nil when Orca is not installed,
/// fails or does not answer within `timeout` seconds.
func askOrca(_ arguments: [String], timeout: TimeInterval = 5) -> [String: Any]? {
    guard let orca = orcaApp(),
          let output = run(orca.appendingPathComponent("Contents/Resources/bin/orca").path, arguments + ["--json"],
                           timeout: timeout),
          let json = orNil("reading orca \(arguments.joined(separator: " "))", {
              try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any]
          }) ?? nil else { return nil }
    return json["result"] as? [String: Any]
}

/// Orca exports ORCA_TERMINAL_HANDLE to every terminal it manages, so a claude
/// launched there carries the handle of the tab it lives in, in its environment as `ps eww` says it.
func orcaHandle(in environment: String) -> String? {
    guard let match = environment.range(of: #"\bORCA_TERMINAL_HANDLE=term_[0-9a-f-]+"#, options: .regularExpression)
    else { return nil }
    return String(environment[match].split(separator: "=")[1])
}

/// The Orca terminals the person has in front of them: in the workspace Orca shows, the pane picked
/// in the tab picked of each group. Orca does not say which group of a split has the keyboard, so
/// each of them counts.
func focusedHandles(worktrees: [[String: Any]], layouts: [[String: Any]]) -> Set<String> {
    guard let shown = worktrees.first(where: { $0["isActive"] as? Bool == true })?["worktreeId"] as? String,
          let layout = layouts.first(where: { $0["worktreeId"] as? String == shown }) else { return [] }
    var handles: Set<String> = []
    // a node is a group of tabs, a terminal pane, or something that holds nodes (a split)
    func walk(_ node: Any?, leaf: String?) {
        if let nodes = node as? [Any] { return nodes.forEach { walk($0, leaf: leaf) } }
        guard let node = node as? [String: Any] else { return }
        if let tabs = node["tabs"] as? [[String: Any]] {
            for tab in tabs where tab["tabId"] as? String == node["activeTabId"] as? String {
                walk(tab["panes"], leaf: tab["activeLeafId"] as? String)
            }
        } else if node["type"] as? String == "terminal" {
            if node["leafId"] as? String == leaf, let handle = node["handle"] as? String { handles.insert(handle) }
        } else {
            node.values.forEach { walk($0, leaf: leaf) }
        }
    }
    walk(layout["root"], leaf: nil)
    return handles
}

/// The same, asked of Orca's CLI, while Orca is the app at the front; none while another one is.
/// Asked on the main thread, so it waits briefly for an answer.
func focusedOrcaHandles() -> Set<String> {
    guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == orcaBundleID else { return [] }
    let worktrees = askOrca(["worktree", "ps"], timeout: 2)?["worktrees"]
    let layouts = askOrca(["terminal", "list", "--include-visual-layouts"], timeout: 2)?["visualLayouts"]
    return focusedHandles(worktrees: worktrees as? [[String: Any]] ?? [], layouts: layouts as? [[String: Any]] ?? [])
}
