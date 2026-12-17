// The agents Orca runs, in its chats and its terminals, as its list of workspaces tells them, and the bots
// they are of.

import Foundation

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
    let homes = worktrees.filter { $0["botHome"] as? Bool == true }

    func role(of agent: [String: Any], in worktree: [String: Any], chat: String?) -> OrcaBotRole? {
        if worktree["botHome"] as? Bool == true {
            return chat == nil ? nil : (worktree["path"] as? String).map(OrcaBotRole.chat(folder:))
        }
        guard var parent = agent["parentPaneKey"] as? String else { return nil }
        // as many steps as there are agents, so one that came round to itself would end
        for _ in placed.indices {
            guard let above = byPane[parent] else { break }
            if above.worktree["botHome"] as? Bool == true {
                return (above.worktree["path"] as? String).map { folder in
                    .worker(folder: folder, chat: orcaAgentID(above.agent).map(\.id) ?? "")
                }
            }
            guard let next = above.agent["parentPaneKey"] as? String else { break }
            parent = next
        }
        // Orca keeps the workspace with a bot by the bot's name alone, which two may share
        let named = homes.filter { $0["bot"] as? String == worktree["bot"] as? String }
        return named.count == 1 ? (named[0]["path"] as? String).map { .worker(folder: $0, chat: "") } : nil
    }

    var agents: [String: OrcaAgent] = [:]
    for (agent, worktree) in placed {
        guard let (id, isChat) = orcaAgentID(agent), agents[id] == nil,
              let place = worktree["worktreeId"] as? String else { continue }
        // a folder's workspace, as a bot's, is of no repo, and its project is the workspace
        let project = worktree[place.hasPrefix("folder:") ? "displayName" : "repo"] as? String ?? ""
        let title = ["displayName", "taskTitle", "conversationName"].lazy
            .compactMap { agent[$0] as? String }.first { !$0.isEmpty }
        agents[id] = OrcaAgent(id: id, worktree: place, title: title ?? "", project: project,
                               bot: role(of: agent, in: worktree, chat: isChat ? id : nil))
    }
    return agents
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

/// The agents Orca runs, as it last said, asked again every 10 s off the main thread while there is one to ask
/// of, and at once for one not asked of before. One Orca lists no more keeps what it said last, as a worker
/// whose workspace is being removed, so it does not call the person as it goes.
final class OrcaChats {
    private var agents: [String: OrcaAgent] = [:]
    private var askedOf: Set<String> = []
    private var asked = Date.distantPast
    private(set) var isAsking = false
    private let ask: () -> [[String: Any]]?

    /// `ask` has Orca tell its workspaces, nil when it does not answer.
    init(ask: @escaping () -> [[String: Any]]? = {
        askOrca(["worktree", "ps"])?["worktrees"] as? [[String: Any]]
    }) { self.ask = ask }

    /// The agent by that id, if Orca lists it.
    func agent(_ id: String) -> OrcaAgent? {
        let isNew = agents[id] == nil && !askedOf.contains(id)
        if !isAsking, isNew || Date().timeIntervalSince(asked) > 10 {
            askedOf.insert(id)
            asked = Date()
            isAsking = true
            DispatchQueue.global(qos: .utility).async { [self] in
                // nil when Orca does not answer: what it said before still holds
                let told = ask().map(orcaAgents(in:))
                DispatchQueue.main.async { [self] in
                    isAsking = false
                    agents.merge(told ?? [:]) { $1 }
                }
            }
        }
        return agents[id]
    }
}

/// The command, for `/usr/bin/env`, that brings the chat's tab forward in Orca, the app at `orca`:
/// the script that asks Orca's runtime for it (orca-reveal.mjs), run by Orca's own Node. A bot's
/// chat is told its bot, whose link shows the bot's folder.
func revealCommand(_ chat: OrcaAgent, bot: String, orca: URL, script: URL) -> [String] {
    [
        "ELECTRON_RUN_AS_NODE=1", orca.appendingPathComponent("Contents/MacOS/Orca").path, script.path,
        orca.appendingPathComponent("Contents/Resources/app.asar.unpacked/out/cli").path, chat.worktree, chat.id,
    ] + (bot.isEmpty ? [] : [bot])
}
