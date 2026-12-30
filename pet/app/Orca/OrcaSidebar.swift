// What Orca's sidebar shows of its bots: which of their chats and in what order, what each needs or has new, and
// the workspaces each put agents to work in. Orca tells it to orca-sidebar.mjs, and the rules here are the
// sidebar's own.

import AppKit

struct OrcaSidebar: Equatable {
    struct Chat: Equatable {
        /// Its id and, for one gone on in another session, that session's.
        let ids: [String]
        /// Where it goes among its bot's chats, from the first.
        var rank = 0
        let title: String
        let isHome: Bool
        let updated: Date
        /// The sidebar has a line for it.
        let isShown: Bool
        /// It ended with something the person has not read.
        let isUnread: Bool
        /// It asks the person something, or keeps an item in Needs you, which stays until they answer it.
        var needsYou: Bool
    }

    struct Bot: Equatable {
        /// Where it goes among the bots, from the first.
        let rank: Int
        /// The workspace its chats are in.
        let home: String
        let chats: [Chat]
    }

    /// By their ids.
    private(set) var bots: [String: Bot] = [:]
    /// The chats of every bot, by each of their ids.
    private(set) var chats: [String: Chat] = [:]
    /// What each workspace was last given to do, and the chat it goes under, by the workspace's id.
    private(set) var tasks: [String: String] = [:]
    private(set) var starters: [String: String] = [:]

    init() {}

    /// `told` is what orca-sidebar.mjs prints.
    init(_ told: [[String: Any]]) {
        // those the person has not placed go before those they have, the newest first
        let placed = told.sorted { one, other in
            let places = [one, other].map { $0["order"] as? Int ?? -1 }
            return (places[0], orcaDate(other["created"])) < (places[1], orcaDate(one["created"]))
        }
        for (rank, bot) in placed.enumerated() {
            guard let id = bot["id"] as? String else { continue }
            let chats = orcaChats(in: bot)
            bots[id] = Bot(rank: rank, home: bot["home"] as? String ?? "", chats: chats)
            for chat in chats { chat.ids.forEach { self.chats[$0] = chat } }
            starters.merge(bot["workspaceChats"] as? [String: String] ?? [:]) { first, _ in first }
            for (key, task) in bot["workspaceTasks"] as? [String: [String: Any]] ?? [:] {
                // `<host>\0<workspace>`: the pet knows this Mac's alone
                let parts = key.split(separator: "\0", maxSplits: 1)
                guard parts.count == 2, parts[0] == "local" else { continue }
                tasks[String(parts[1])] = task["title"] as? String
            }
        }
    }

    /// What it has a line for that Orca tells no agent of: the chats whose agent is not open, and the workspaces
    /// of the bots where none of theirs is.
    func lines(besides agents: [String: OrcaAgent], in worktrees: [[String: Any]]) -> [OrcaAgent] {
        let homes = Dictionary(worktrees.compactMap { worktree in
            (worktree["worktreeId"] as? String).map { ($0, worktree) }
        }, uniquingKeysWith: { first, _ in first })
        let unopened = bots.values.flatMap { bot -> [OrcaAgent] in
            guard let home = homes[bot.home], let folder = home["path"] as? String else { return [] }
            return bot.chats.filter { chat in chat.isShown && !chat.ids.contains { agents[$0] != nil } }.map { chat in
                OrcaAgent(id: chat.ids[0], worktree: bot.home, title: chat.isHome ? Text.botHomeChat : chat.title,
                          project: home["displayName"] as? String ?? "", bot: .chat(folder: folder),
                          isHome: chat.isHome, folder: folder, updated: chat.updated, isListed: false)
            }
        }
        let busy = Set(agents.values.filter { $0.bot != nil && $0.isListed }.map(\.worktree))
        return unopened + worktrees.compactMap { worktree in
            guard let id = worktree["worktreeId"] as? String, !busy.contains(id) else { return nil }
            return workspace(id, worktree, in: worktrees)
        }
    }

    /// The line of a bot's workspace; nil for one of no bot, and for one a chat that is gone made for itself.
    private func workspace(_ id: String, _ worktree: [String: Any], in worktrees: [[String: Any]]) -> OrcaAgent? {
        guard worktree["botHome"] as? Bool != true, worktree["isArchived"] as? Bool != true,
              let folder = orcaBotFolder(of: worktree, in: worktrees) else { return nil }
        let chat = starters[id] ?? "", owner = worktree["botOwner"] as? [String: Any]
        let isOwn = owner?["how"] as? String == "created" && worktree["isPinned"] as? Bool != true
        if isOwn, chats[chat]?.isShown == false { return nil }
        return OrcaAgent(id: id, worktree: id, title: tasks[id] ?? worktree["displayName"] as? String ?? "",
                         project: worktree["repo"] as? String ?? "", bot: .worker(folder: folder, chat: chat),
                         folder: worktree["path"] as? String ?? "", updated: orcaDate(worktree["lastActivityAt"]))
    }
}

/// The bot's chats in the sidebar's order: its Home Chat, those that ask something, those at work and the rest,
/// each group from the last active. What a chat with no line needs is asked in the Home Chat's.
private func orcaChats(in bot: [String: Any]) -> [OrcaSidebar.Chat] {
    let needs = Set(bot["needs"] as? [String] ?? [])
    var chats = (bot["chats"] as? [[String: Any]] ?? []).compactMap { chat -> (urgency: Int, chat: OrcaSidebar.Chat)? in
        guard let id = chat["id"] as? String else { return nil }
        let ids = [id, chat["liveId"] as? String].compactMap { $0 }
        let running = chat["running"] as? [[String: Any]] ?? [], live = chat["live"] as? String
        let isHome = chat["origin"] as? String == "home", asks = live == "needs-you"
        let urgency = isHome ? 0 : asks || running.contains { $0["state"] as? String == "needs-you" } ? 1
            : live == "replying" || !running.isEmpty ? 2 : 3
        return (urgency, OrcaSidebar.Chat(
            ids: ids, title: chat["title"] as? String ?? "", isHome: isHome, updated: orcaDate(chat["lastActiveAt"]),
            isShown: isShown(chat, running: running), isUnread: chat["unread"] as? Bool == true,
            needsYou: asks || !needs.isDisjoint(with: ids)))
    }.sorted { ($0.urgency, $1.chat.updated) < ($1.urgency, $0.chat.updated) }.map(\.chat)
    let shown = Set(chats.filter(\.isShown).flatMap(\.ids))
    let isLeftOver = !needs.isSubset(of: shown) || chats.contains { $0.needsYou && !$0.isShown }
    for index in chats.indices {
        chats[index].rank = index
        if chats[index].isHome && chats[index].isShown && isLeftOver { chats[index].needsYou = true }
    }
    return chats
}

/// Whether the sidebar has a line for the chat: its bot's main one, one with a tab, or one the person closed the
/// tab of while an agent it set to work goes on.
private func isShown(_ chat: [String: Any], running: [[String: Any]]) -> Bool {
    if chat["closed"] as? Bool == true { return false }
    let origin = chat["origin"] as? String
    return origin == "home" || chat["tab"] as? Bool != false || origin == "side" && running.contains { agent in
        agent["dispatchId"] is String && agent["idle"] as? Bool != true && agent["state"] as? String != "unreachable"
    }
}

/// A time as Orca writes it, in milliseconds.
func orcaDate(_ value: Any?) -> Date { Date(timeIntervalSince1970: (value as? Double ?? 0) / 1000) }

/// The folder of the bot Orca keeps the workspace with; nil for one of none, or kept by a name two bots share, as
/// Orca tells the bot by its name alone.
func orcaBotFolder(of worktree: [String: Any], in worktrees: [[String: Any]]) -> String? {
    guard let bot = worktree["bot"] as? String else { return nil }
    let named = worktrees.filter { $0["botHome"] as? Bool == true && $0["bot"] as? String == bot }
    return named.count == 1 ? named[0]["path"] as? String : nil
}

/// What orca-sidebar.mjs prints, run by Orca's own Node; nil when Orca is not installed or does not answer.
func askOrcaSidebar() -> [[String: Any]]? {
    guard let orca = orcaApp(),
          let script = Bundle.main.url(forResource: "orca-sidebar", withExtension: "mjs"),
          let output = run("/usr/bin/env", orcaScript(script, in: orca)) else { return nil }
    return orNil("reading orca-sidebar.mjs") {
        try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [[String: Any]]
    } ?? nil
}
