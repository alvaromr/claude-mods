// The agents Orca runs, in its chats and its terminals, as its list of workspaces tells them, and the bots
// they are of.

import AppKit

/// Orca exports ORCA_AGENT_SESSION_ID to every agent it runs as a chat, a worker's or a bot's, which
/// has a tab of its own and no terminal: the id Orca gives that chat.
func orcaChatID(in environment: String) -> String? {
    guard let match = environment.range(of: #"\bORCA_AGENT_SESSION_ID=[A-Za-z0-9_-]{1,128}(?=\s|$)"#,
                                        options: .regularExpression) else { return nil }
    return String(environment[match].split(separator: "=")[1])
}

/// An agent Orca runs: the workspace it is in, the title Orca shows for it, its project by the name Orca gives
/// it, and what it is to a bot.
struct OrcaAgent: Equatable {
    /// The chat's id, or the terminal's handle.
    let id: String
    let worktree: String
    let title: String
    let project: String
    var bot: OrcaBotRole?
    /// The bot's main chat, its Home Chat.
    var isHome = false
    /// Its workspace's folder.
    var folder = ""
    /// What Orca says it does, for one the pet knows no process of; done where nothing runs it.
    var phase = Phase.idle
    var updated = Date(timeIntervalSince1970: 0)
    /// Orca lists it among its agents, as it does until the person closes its tab or clears it.
    var isListed = true
    /// It is no agent but a workspace of a bot's, which goes by the workspace's id (see OrcaSidebar.swift).
    var isWorkspace: Bool { id == worktree }
}

/// What an agent is to a bot, whose own folder this is: a chat of its, or a worker that chat started, by the
/// chat's id; empty when the chat is gone from Orca.
enum OrcaBotRole: Equatable {
    case chat(folder: String)
    case worker(folder: String, chat: String)
}

/// The agents in Orca's workspaces, by their id, the first place of one open in two. A worker is of the bot
/// whose chat started it, or started the one that did; where that chat is gone, of the bot Orca keeps its
/// workspace with. One nobody started, as the person's own in a bot's workspace, is of no bot.
func orcaAgents(in worktrees: [[String: Any]]) -> [String: OrcaAgent] {
    let placed = worktrees.flatMap { worktree in
        (worktree["agents"] as? [[String: Any]] ?? []).map { (agent: $0, worktree: worktree) }
    }
    let byPane = Dictionary(placed.compactMap { entry in (entry.agent["paneKey"] as? String).map { ($0, entry) } },
                            uniquingKeysWith: { first, _ in first })

    func role(of agent: [String: Any], in worktree: [String: Any], chat: String?) -> OrcaBotRole? {
        if worktree["botHome"] as? Bool == true {
            return chat == nil ? nil : (worktree["path"] as? String).map(OrcaBotRole.chat(folder:))
        }
        guard var parent = parentPane(of: agent) else { return nil }
        // as many steps as there are agents, so one that came round to itself would end
        for _ in placed.indices {
            guard let above = byPane[parent] else { break }
            if above.worktree["botHome"] as? Bool == true {
                return (above.worktree["path"] as? String).map { folder in
                    .worker(folder: folder, chat: orcaAgentID(above.agent).map(\.id) ?? "")
                }
            }
            guard let next = parentPane(of: above.agent) else { break }
            parent = next
        }
        return orcaBotFolder(of: worktree, in: worktrees).map { .worker(folder: $0, chat: "") }
    }

    var agents: [String: OrcaAgent] = [:]
    for (agent, worktree) in placed {
        guard let (id, isChat) = orcaAgentID(agent), agents[id] == nil,
              let place = worktree["worktreeId"] as? String else { continue }
        // a folder's workspace, as a bot's, is of no repo, and its project is the workspace
        let project = worktree[place.hasPrefix("folder:") ? "displayName" : "repo"] as? String ?? ""
        let activity = agent["activity"] as? [String: Any] ?? [:]
        let bot = role(of: agent, in: worktree, chat: isChat ? id : nil)
        var isBotChat = false
        if case .chat? = bot { isBotChat = true }
        let names = ["displayName", "taskTitle", "conversationName"].map { agent[$0] as? String }
        // a bot's chats all go by the bot's name, but for what the sidebar calls each
        let title = ((isBotChat ? [activity["title"] as? String] : []) + names).lazy
            .compactMap { $0 }.first { !$0.isEmpty } ?? ""
        let isHome = isBotChat && title == "Home"
        let isRun = agent["structuredHostOwned"] as? Bool == true || agent["hasLivePty"] as? Bool == true
        agents[id] = OrcaAgent(
            id: id, worktree: place, title: isHome ? Text.botHomeChat : title, project: project, bot: bot,
            isHome: isHome, folder: worktree["path"] as? String ?? "", phase: isRun ? phase(of: agent) : .idle,
            updated: orcaDate(agent["stateStartedAt"]),
            isListed: activity["listed"] as? Bool ?? true)
    }
    return agents
}

/// The agent that started this one: its parent or, for one whose process has ended, the one the sidebar keeps it
/// under.
private func parentPane(of agent: [String: Any]) -> String? {
    agent["parentPaneKey"] as? String ?? (agent["activity"] as? [String: Any])?["childOf"] as? String
}

private func phase(of agent: [String: Any]) -> Phase {
    switch agent["state"] as? String {
    case "working": return .busy
    case "blocked", "waiting": return .blocked
    default: return .idle
    }
}

/// The id of the chat or the handle of the terminal the agent is in, as its address says; nil for one in none.
private func orcaAgentID(_ agent: [String: Any]) -> (id: String, isChat: Bool)? {
    guard let address = agent["address"] as? String else { return nil }
    if address.hasPrefix("orca_session_id:") { return (String(address.dropFirst("orca_session_id:".count)), true) }
    return address.hasPrefix("term_") ? (address, false) : nil
}

extension Session {
    /// The session as Orca shows the agent it is: by Orca's title for it and its project. Its own name
    /// is kept where Orca gives no title, or one that only repeats the project, as a bot's chat has
    /// the bot's name; its own project where Orca gives none.
    func named(by agent: OrcaAgent?) -> Session {
        guard let agent else { return self }
        var named = self
        if !agent.title.isEmpty && agent.title != agent.project { named.name = agent.title }
        if !agent.project.isEmpty { named.project = agent.project }
        return named
    }
}

/// The agents Orca runs, and its bots as its sidebar shows them, as it last said, asked again every 10 s off the
/// main thread while there is one to ask of, and at once for one not asked of before. One Orca lists no more keeps
/// what it said last, as a worker whose workspace is being removed, so it does not call the person as it goes.
final class OrcaChats {
    private var agents: [String: OrcaAgent] = [:]
    private var askedOf: Set<String> = []
    /// Those it listed the last time.
    private var last: [OrcaAgent] = []
    private var asked = Date.distantPast
    private(set) var isAsking = false
    /// Empty with no bots, and until Orca tells it.
    private(set) var sidebar = OrcaSidebar()
    private let ask: () -> [[String: Any]]?
    private let askSidebar: () -> [[String: Any]]?
    private let isRunning: () -> Bool

    /// `ask` has Orca tell its workspaces and `askSidebar` its bots, each nil when it does not answer.
    init(ask: @escaping () -> [[String: Any]]? = { askOrca(["worktree", "ps"])?["worktrees"] as? [[String: Any]] },
         askSidebar: @escaping () -> [[String: Any]]? = askOrcaSidebar,
         isRunning: @escaping () -> Bool = isOrcaRunning) {
        (self.ask, self.askSidebar, self.isRunning) = (ask, askSidebar, isRunning)
    }

    /// The agent by that id, if Orca lists it.
    func agent(_ id: String) -> OrcaAgent? {
        // a new one met while Orca is being asked is asked of once it has answered
        refresh(isDue: !isAsking && agents[id] == nil && askedOf.insert(id).inserted)
        return agents[id]
    }

    /// Every agent it tells of now, and the lines of its sidebar that have none, the latest first; none while Orca
    /// is closed, which is not asked then.
    func listed() -> [OrcaAgent] {
        guard isRunning() else { return [] }
        refresh(isDue: false)
        return last
    }

    private func refresh(isDue: Bool) {
        guard !isAsking, isDue || Date().timeIntervalSince(asked) > 10 else { return }
        asked = Date()
        isAsking = true
        DispatchQueue.global(qos: .utility).async { [self] in
            // nil when Orca does not answer: what it said before still holds
            let worktrees = ask()
            let hasBots = worktrees?.contains { $0["botHome"] as? Bool == true } == true
            let shown = hasBots ? askSidebar().map(OrcaSidebar.init(_:)) : OrcaSidebar()
            DispatchQueue.main.async { [self] in
                isAsking = false
                guard let worktrees else { return }
                sidebar = shown ?? sidebar
                var told = orcaAgents(in: worktrees)
                for line in sidebar.lines(besides: told, in: worktrees) { told[line.id] = line }
                agents.merge(told) { $1 }
                last = told.values.sorted { ($0.updated, $0.id) > ($1.updated, $1.id) }
            }
        }
    }
}

/// The start of a command, for `/usr/bin/env`, that has the Node of Orca, the app at `orca`, run one of this folder's
/// scripts, each told where Orca's CLI is.
func orcaScript(_ script: URL, in orca: URL) -> [String] {
    [
        "ELECTRON_RUN_AS_NODE=1", orca.appendingPathComponent("Contents/MacOS/Orca").path, script.path,
        orca.appendingPathComponent("Contents/Resources/app.asar.unpacked/out/cli").path,
    ]
}

/// The command, for `/usr/bin/env`, that brings the chat's tab, or the bot's workspace, forward in Orca: the
/// script that asks Orca's runtime for it (orca-reveal.mjs). A bot's chat is told its bot, whose link shows the
/// bot's folder.
func revealCommand(_ chat: OrcaAgent, bot: String, orca: URL, script: URL) -> [String] {
    orcaScript(script, in: orca) + [chat.worktree, chat.isWorkspace ? "" : chat.id] + (bot.isEmpty ? [] : [bot])
}
