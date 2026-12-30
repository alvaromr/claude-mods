// The sessions a host keeps together: a team, such as a bot, is its chats and the agents they set to work. What
// follows from being in one: when a session is at work or waits for the person, and the rows the bubble has for it.

import AppKit

struct Team: Equatable {
    let id: String
    let name: String
    /// Nil when Ajustes ask for none.
    let picture: NSImage?
    /// What takes the person to the team in its host, whichever of its chats.
    let link: URL?
    let rules: TeamRules
    /// Where its host puts it among its teams, from the first; the same for all where it does not tell.
    var rank = 0
}

/// What Ajustes ask of a host's teams.
struct TeamRules: Equatable {
    var showsChats = true
    var showsAgents = true
    /// Its sessions are in the teams' tab, and in none of the others.
    var hasOwnTab = true
    /// Its sessions go together under its name; each goes by itself otherwise.
    var isGrouped = true
    /// A team with one chat alone has a line for it too, and not only for its agents.
    var listsSoleChat = true
    /// An agent's own row has the team's picture.
    var marksAgents = true
    /// A chat done with its turn is at work while an agent of its own is.
    var chatWorksWithAgents = true
    /// An agent that ends waits for the person, as any other session, though it tells its chat.
    var callsWhenAgentEnds = false
    /// A chat that ends its turn waits for the person only while its host says it asks something of them.
    var chatWaitsOnlyToAsk = false
    /// The line of a chat at rest says how long ago it changed, and nothing else.
    var isBriefAtRest = false
}

/// What a session is in its team.
struct Membership: Equatable {
    enum Role: Equatable {
        /// A chat of the team's own, by its id.
        case chat(String)
        /// An agent set to work by the chat of that id; empty when its chat is not known.
        case agent(chat: String)
    }

    let team: Team
    let role: Role
    /// The chat the team always has, which goes before the others.
    var isMain = false
    /// Where its host puts the chat among its team's, as `Team.rank` does the team.
    var rank = 0
    /// The chat ended with something the person has not read, as its host tells.
    var isUnread = false
    /// The chat asks something of the person, as its host tells.
    var needsYou = false
}

extension Session {
    var isAgent: Bool {
        if case .agent? = team?.role { return true }
        return false
    }

    /// Whether that chat of its team set it to work.
    func isAgent(of chat: Session) -> Bool {
        guard let team, case .chat(let id)? = chat.team?.role else { return false }
        return chat.team?.team.id == team.team.id && team.role == .agent(chat: id)
    }

    /// Done with its turn, which it tells the chat that set it to work, so it calls nobody. One that ended on
    /// an API error tells nobody, and calls the person.
    var tellsItsChat: Bool {
        guard isAgent, let rules = team?.team.rules, !rules.callsWhenAgentEnds else { return false }
        return phase == .idle && failure.isEmpty
    }

    /// Done with its turn, it calls nobody: an agent that tells its chat, or a chat that ended well and asks nothing,
    /// where its team's rules say so.
    var endsQuietly: Bool {
        guard let team, !isAgent, team.team.rules.chatWaitsOnlyToAsk else { return tellsItsChat }
        return phase == .idle && failure.isEmpty && !team.needsYou
    }

    /// The picture its own row has: its team's, where an agent's is asked for.
    var picture: NSImage? {
        guard let team = team?.team, !isAgent || team.rules.marksAgents else { return nil }
        return team.picture
    }

    var hasOwnTab: Bool { team?.team.rules.hasOwnTab == true }

    /// How a team's session is, as the teams' tab does not say it.
    func briefState(at now: Date) -> String {
        if phase == .blocked { return Text.reasonNeeded }
        if isClosed && isAgent { return Text.closed }
        if tellsItsChat { return Text.done }
        switch group(at: now) {
        case .working: return Text.atWork
        case .waiting: return Text.waitsForYou
        case .inactive: return Text.inactive
        }
    }

    /// The same with more detail: what its mark says, or whom it supervises.
    func state(at now: Date) -> String {
        if supervised > 0 && phase == .busy { return Text.supervises(supervised) }
        guard let mark = Mark.of(self)?.label(for: self) else { return briefState(at: now) }
        return phase == .idle ? "\(briefState(at: now)) · \(mark)" : mark
    }

    /// Whether Ajustes have the bubble list it.
    var isListed: Bool {
        guard let rules = team?.team.rules else { return true }
        return isAgent ? rules.showsAgents : rules.showsChats
    }
}

/// The sessions, each chat with agents at work counting as at work too, where its team's rules say so.
func supervising(_ sessions: [Session]) -> [Session] {
    sessions.map { session in
        guard session.team?.team.rules.chatWorksWithAgents == true else { return session }
        let agents = sessions.filter { $0.isAgent(of: session) && !$0.isClosed }
        guard agents.contains(where: { $0.phase == .busy }) else { return session }
        var session = session
        session.supervised = agents.count
        if session.phase == .idle { session.phase = .busy }
        return session
    }
}

/// What the bubble lists, and the tabs and the pet count, as one.
enum Entry: Equatable {
    case session(Session)
    case team(Team, [Session])

    private var sessions: [Session] {
        switch self {
        case .session(let session): return [session]
        case .team(_, let members): return members
        }
    }

    /// The first tab any of its sessions would be in.
    func group(at now: Date) -> Group {
        let groups = Set(sessions.map { $0.group(at: now) })
        return Group.allCases.first(where: groups.contains) ?? .inactive
    }

    /// Where its host puts its team, as `Team.rank`.
    var rank: Int { sessions.first?.team?.team.rank ?? 0 }

    var isBlocked: Bool { sessions.contains { $0.phase == .blocked } }
    var hasOwnTab: Bool { sessions.contains(where: \.hasOwnTab) }
}

/// The tab a host has for its teams.
struct TeamTab {
    let title: String
    /// What it says when no team has a session.
    let empty: String
}

/// A tab of the bubble.
struct BubbleTab: Equatable {
    /// What its segment shows: its name with how many it holds and, for the teams' tab, the color of a dot that
    /// says one of them waits for the person, the same as the pet's badge.
    struct Label: Equatable {
        let title: String
        let dot: NSColor?
    }

    let label: Label
    let empty: String
    let entries: [Entry]
}

/// The elements by their rank, those of the same one as they were.
private func ranked<Element>(_ elements: [Element], by rank: (Element) -> Int) -> [Element] {
    elements.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
}

/// The bubble's tabs: the sessions by how they are and, where a host has a tab for its teams, those apart, the
/// ones that wait for the person first and then as the host has them.
func bubbleTabs(of entries: [Entry], teams: TeamTab?, at now: Date) -> [BubbleTab] {
    let apart = teams == nil ? [] : entries.filter(\.hasOwnTab)
    let groups = Dictionary(grouping: teams == nil ? entries : entries.filter { !$0.hasOwnTab }) { $0.group(at: now) }
    var tabs = Group.allCases.map { group in
        let held = groups[group] ?? []
        return BubbleTab(label: .init(title: "\(group.title) \(held.count)", dot: nil), empty: group.empty,
                         entries: held)
    }
    if let teams {
        let held = Dictionary(grouping: apart) { $0.group(at: now) }
        let waiting = ranked(held[.waiting] ?? [], by: \.rank)
        let others = ranked((held[.working] ?? []) + (held[.inactive] ?? []), by: \.rank)
        let dot = waiting.isEmpty ? nil : PetView.badgeColor(isAnyBlocked: waiting.contains(where: \.isBlocked))
        tabs.append(BubbleTab(label: .init(title: "\(teams.title) \(apart.count)", dot: dot), empty: teams.empty,
                              entries: waiting + others))
    }
    return tabs
}

/// The tab to show when the bubble opens for what waits: the waiting sessions', or the teams' when only there one
/// waits.
func tabWaiting(in tabs: [BubbleTab]) -> Int {
    tabs[0].entries.isEmpty ? tabs.firstIndex { $0.label.dot != nil } ?? 0 : 0
}

/// The sessions, with those of each grouped team as one where the first of them was.
func entries(of sessions: [Session]) -> [Entry] {
    func grouped(_ session: Session) -> Team? { session.team.flatMap { $0.team.rules.isGrouped ? $0.team : nil } }
    var listed: Set<String> = []
    return sessions.compactMap { session in
        guard let team = grouped(session) else { return .session(session) }
        guard listed.insert(team.id).inserted else { return nil }
        return .team(team, sessions.filter { grouped($0)?.id == team.id })
    }
}

/// The heading of a team in the bubble.
struct TeamRow: Equatable {
    let team: Team
    /// Its chat, which the row stands for; nil with several open, or none.
    let chat: Session?
    /// Whose mark it has: its most pressing chat, or an agent that folding hides and needs the person.
    let marked: Session?
    /// How its chats are and, folded, its agents, and how long since the chat last changed.
    let detail: String
    let ago: String
    /// Nil when it has nothing to fold.
    let isFolded: Bool?
    /// Its chat's, or any of its sessions' when it stands for no one chat, as all are in the same host.
    let place: Place
    let message: String
}

/// What the bubble finds out of each session for its row: where it lives, its last message, and the icon of an
/// agent's project.
struct RowLook {
    let place: (Session) -> Place
    let message: (Session) -> String
    let icon: (Session) -> NSImage?
}

/// A session under its team's heading: an agent or a chat.
struct MemberRow: Equatable {
    let session: Session
    let ago: String
    let place: Place
    /// An agent's project's, at the end of its line; nil for a chat, whose project is its team.
    let icon: NSImage?
    /// 1 right under the heading, 2 under one of its chats.
    let depth: Int
    /// The last of its team, which leaves room before the next row.
    let isLast: Bool
}

/// How an agent is, as its line's dot tells it.
enum Dot {
    /// `background` is at work only by what goes on by itself, as a command it left running.
    case working, background, done, needsYou, closed

    init(of session: Session) {
        self = session.isClosed ? .closed : session.phase == .busy ? session.isOnItsOwn ? .background : .working
            : session.phase == .blocked || !session.failure.isEmpty ? .needsYou : .done
    }

    var color: NSColor {
        switch self {
        case .working: return .systemOrange
        case .background: return .systemYellow
        case .done: return .systemGreen
        case .needsYou: return .systemRed
        case .closed: return .tertiaryLabelColor
        }
    }

    /// A drawing in place of the dot: always for one, and for each where the color alone must not tell them apart.
    func symbol(besidesColor: Bool) -> String? {
        switch self {
        case .background: return "waveform.path.ecg"
        case .working: return besidesColor ? "play.fill" : nil
        case .done: return besidesColor ? "checkmark" : nil
        case .needsYou: return besidesColor ? "exclamationmark" : nil
        case .closed: return besidesColor ? "xmark" : nil
        }
    }

    /// The same in words, for who does not see the color.
    var label: String {
        switch self {
        case .working, .background: return Text.atWork
        case .done: return Text.done
        case .needsYou: return Text.reasonNeeded
        case .closed: return Text.closed
        }
    }
}

/// The rows of a team: its heading and, unfolded, its chats, each with the agents it set to work under it.
func teamRows(of team: Team, _ members: [Session], at now: Date, look: RowLook) -> [Row] {
    let chats = members.filter { !$0.isAgent }, agents = members.filter(\.isAgent)
    let sole = chats.count == 1 ? chats[0] : nil
    let listsChats = chats.count > 1 || sole != nil && team.rules.listsSoleChat
    let under = listsChats ? lines(of: chats, agents) : agents.map { (session: $0, depth: 1) }
    let isFolded = under.isEmpty ? nil : Settings.foldedTeams.contains(team.id)
    let chief = chiefChat(of: chats, at: now)
    let hidden = isFolded == true ? agents.first { $0.phase == .blocked } : nil
    let detail = listsChats && isFolded == false ? tally(of: members, at: now)
        : headingDetail(chief: chief, supervised: chats.reduce(0) { $0 + $1.supervised }, agents: agents,
                        isFolded: isFolded == true, at: now)
    let heading = TeamRow(team: team, chat: sole, marked: chief?.phase == .blocked ? chief : hidden ?? chief,
                          detail: detail, ago: chief.map { ago($0.updated, from: now) } ?? "", isFolded: isFolded,
                          place: (sole ?? members.first).map(look.place) ?? .nowhere,
                          message: sole.map(look.message) ?? "")
    guard isFolded == false else { return [.team(heading)] }
    return [.team(heading)] + under.enumerated().map { index, member in
        let (session, depth) = member
        return .member(MemberRow(session: session, ago: ago(session.updated, from: now), place: look.place(session),
                                 icon: session.isAgent ? look.icon(session) : nil, depth: depth,
                                 isLast: index == under.count - 1))
    }
}

/// The chats, the main one first and the others as their host has them, each with its agents under it. An agent
/// whose chat is closed goes under the main one, or before them all where there is none.
private func lines(of chats: [Session], _ agents: [Session]) -> [(session: Session, depth: Int)] {
    let main = chats.first { $0.team?.isMain == true }
    let strays = agents.filter { agent in !chats.contains(where: agent.isAgent(of:)) }
    let ordered = chats.filter { $0 == main } + ranked(chats.filter { $0 != main }) { $0.team?.rank ?? 0 }
    return (main == nil ? strays.map { ($0, 1) } : []) + ordered.flatMap { chat in
        [(chat, 1)] + (agents.filter { $0.isAgent(of: chat) } + (chat == main ? strays : [])).map { ($0, 2) }
    }
}

/// How many of the team need the person, wait for them or are at work, for a heading whose chats say the rest.
private func tally(of members: [Session], at now: Date) -> String {
    let needing = members.filter { $0.phase == .blocked || $0.isAgent && Dot(of: $0) == .needsYou }
    let waiting = members.filter { $0.group(at: now) == .waiting && !needing.contains($0) }
    let working = members.filter { $0.phase == .busy && $0.supervised == 0 }
    let parts = [
        needing.isEmpty ? nil : Text.needing(needing.count), waiting.isEmpty ? nil : Text.waiting(waiting.count),
        working.isEmpty ? nil : Text.working(working.count),
    ].compactMap { $0 }
    return parts.isEmpty ? Text.inactive : parts.joined(separator: " · ")
}

/// The chat that says how its team is: the first that is stopped on the person, or else waits for them, or is
/// at work.
private func chiefChat(of chats: [Session], at now: Date) -> Session? {
    chats.first { $0.phase == .blocked }
        ?? Group.allCases.lazy.compactMap { group in chats.first { $0.group(at: now) == group } }.first
}

/// How the chief chat is, with the agents all the chats supervise, and folded how the agents are.
private func headingDetail(chief: Session?, supervised: Int, agents: [Session], isFolded: Bool,
                           at now: Date) -> String {
    var parts: [String] = []
    let isSupervising = chief?.phase == .busy && supervised > 0
    if let chief { parts = [isSupervising ? Text.supervises(supervised) : chief.state(at: now)] }
    if chief == nil || isFolded && !isSupervising && !agents.isEmpty { parts.append(Text.agents(agents.count)) }
    if isFolded {
        let needing = agents.filter { Dot(of: $0) == .needsYou }.count
        let working = agents.filter { $0.phase == .busy }.count
        if needing > 0 { parts.append(Text.needing(needing)) }
        if working > 0 { parts.append(Text.working(working)) }
    }
    if let chief, !isSupervising { parts.append(ago(chief.updated, from: now)) }
    return parts.joined(separator: " · ")
}
