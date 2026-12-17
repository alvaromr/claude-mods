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
}

/// What Ajustes ask of a host's teams.
struct TeamRules: Equatable {
    var showsChats = true
    var showsAgents = true
    /// Its sessions are in the teams' tab, and in none of the others.
    var hasOwnTab = true
    /// Its sessions go together under its name; each goes by itself otherwise.
    var isGrouped = true
    /// An agent's own row has the team's picture.
    var marksAgents = true
    /// A chat done with its turn is at work while an agent of its own is.
    var chatWorksWithAgents = true
    /// An agent that ends waits for the person, as any other session, though it tells its chat.
    var callsWhenAgentEnds = false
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

    /// The picture its own row has: its team's, where an agent's is asked for.
    var picture: NSImage? {
        guard let team = team?.team, !isAgent || team.rules.marksAgents else { return nil }
        return team.picture
    }

    var hasOwnTab: Bool { team?.team.rules.hasOwnTab == true }

    /// How a team's session is, as the teams' tab does not say it.
    func briefState(at now: Date) -> String {
        if phase == .blocked { return Text.reasonNeeded }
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
        let agents = sessions.filter { $0.isAgent(of: session) }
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

/// The bubble's tabs: the sessions by how they are and, where a host has a tab for its teams, those apart, the
/// ones that wait for the person first.
func bubbleTabs(of entries: [Entry], teams: TeamTab?, at now: Date) -> [BubbleTab] {
    let apart = teams == nil ? [] : entries.filter(\.hasOwnTab)
    let groups = Dictionary(grouping: teams == nil ? entries : entries.filter { !$0.hasOwnTab }) { $0.group(at: now) }
    var tabs = Group.allCases.map { group in
        let held = groups[group] ?? []
        return BubbleTab(label: .init(title: "\(group.title) \(held.count)", dot: nil), empty: group.empty,
                         entries: held)
    }
    if let teams {
        let sorted = Group.allCases.flatMap { group in apart.filter { $0.group(at: now) == group } }
        let waiting = apart.filter { $0.group(at: now) == .waiting }
        let dot = waiting.isEmpty ? nil : PetView.badgeColor(isAnyBlocked: waiting.contains(where: \.isBlocked))
        tabs.append(BubbleTab(label: .init(title: "\(teams.title) \(apart.count)", dot: dot), empty: teams.empty,
                              entries: sorted))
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

/// A session under its team's heading: an agent, or a chat of a team with several.
struct MemberRow: Equatable {
    let session: Session
    let ago: String
    let place: Place
    /// 1 right under the heading, 2 under one of its chats.
    let depth: Int
    /// The last of its team, which leaves room before the next row.
    let isLast: Bool
}

/// How an agent is, as its line's dot tells it.
enum Dot {
    case working, done, needsYou

    init(of session: Session) {
        self = session.phase == .busy ? .working
            : session.phase == .blocked || !session.failure.isEmpty ? .needsYou : .done
    }

    var color: NSColor {
        switch self {
        case .working: return .systemOrange
        case .done: return .systemGreen
        case .needsYou: return .systemRed
        }
    }

    /// The same in words, for who does not see the color.
    var label: String {
        switch self {
        case .working: return Text.atWork
        case .done: return Text.done
        case .needsYou: return Text.reasonNeeded
        }
    }
}

/// The rows of a team: its heading and, unfolded, its agents under the chat that set them to work. The chats
/// are told apart only when there are several, and an agent whose chat is closed goes right under the heading.
func teamRows(of team: Team, _ members: [Session], at now: Date, place: (Session) -> Place,
              message: (Session) -> String) -> [Row] {
    let chats = members.filter { !$0.isAgent }, agents = members.filter(\.isAgent)
    let sole = chats.count == 1 ? chats[0] : nil
    var under = agents.map { (session: $0, depth: 1) }
    if chats.count > 1 {
        let byChat = chats.map { chat in (chat, agents.filter { $0.isAgent(of: chat) }) }
        under = agents.filter { agent in !chats.contains(where: agent.isAgent(of:)) }.map { ($0, 1) }
            + byChat.flatMap { chat, agents in [(chat, 1)] + agents.map { ($0, 2) } }
    }
    let isFolded = under.isEmpty ? nil : Settings.foldedTeams.contains(team.id)
    let chief = chiefChat(of: chats, at: now)
    let hidden = isFolded == true ? agents.first { $0.phase == .blocked } : nil
    let heading = TeamRow(team: team, chat: sole, marked: chief?.phase == .blocked ? chief : hidden ?? chief,
                          detail: headingDetail(chief: chief, supervised: chats.reduce(0) { $0 + $1.supervised },
                                                agents: agents, isFolded: isFolded == true, at: now),
                          ago: chief.map { ago($0.updated, from: now) } ?? "", isFolded: isFolded,
                          place: (sole ?? members.first).map(place) ?? .nowhere, message: sole.map(message) ?? "")
    guard isFolded == false else { return [.team(heading)] }
    return [.team(heading)] + under.enumerated().map { index, member in
        .member(MemberRow(session: member.session, ago: ago(member.session.updated, from: now),
                          place: place(member.session), depth: member.depth, isLast: index == under.count - 1))
    }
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
    if chief == nil || isFolded && !isSupervising { parts.append(Text.agents(agents.count)) }
    if isFolded {
        let dots = agents.map(Dot.init(of:))
        let needing = dots.filter { $0 == .needsYou }.count, working = dots.filter { $0 == .working }.count
        if needing > 0 { parts.append(Text.needing(needing)) }
        if working > 0 { parts.append(Text.working(working)) }
    }
    if let chief, !isSupervising { parts.append(ago(chief.updated, from: now)) }
    return parts.joined(separator: " · ")
}
