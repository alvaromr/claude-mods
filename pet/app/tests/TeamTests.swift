// The tests of the teams: when a chat or its agents call the person, and how the bubble lists them together.

import AppKit

private let picture = NSImage(size: NSSize(width: 1, height: 1))

func team(_ id: String = "t", _ change: (inout TeamRules) -> Void = { _ in }) -> Team {
    var rules = TeamRules()
    change(&rules)
    return Team(id: id, name: "Nemo", picture: picture, link: URL(string: "host://\(id)"), rules: rules)
}

/// A session of the team, with a pid and an id of its own.
func member(_ pid: Int32, _ team: Team, _ role: Membership.Role, _ phase: Phase = .idle, minutesAgo: Double = 0,
            reason: String = "") -> Session {
    Session(pid: pid, id: "s\(pid)", name: "name \(pid)", project: "project \(pid)", phase: phase, reason: reason,
            desktopID: "", updated: now.addingTimeInterval(-minutesAgo * 60),
            team: Membership(team: team, role: role))
}

private func alone(_ pid: Int32, _ phase: Phase = .idle) -> Session {
    Session(pid: pid, id: "s\(pid)", name: "name", project: "project", phase: phase, reason: "", desktopID: "",
            updated: now)
}

/// The rows the bubble has for the sessions, each session's place being a window of some app.
func rows(_ sessions: [Session], folded: Set<String> = []) -> [Row] {
    folded.forEach(Settings.toggleFold(of:))
    defer { folded.forEach(Settings.toggleFold(of:)) }
    return entries(of: sessions).flatMap { entry -> [Row] in
        guard case .team(let team, let members) = entry else { return [] }
        let look = RowLook(place: { _ in .app(0) }, message: { $0.name }, icon: { _ in picture })
        return teamRows(of: team, members, at: now, look: look)
    }
}

/// What each row says: the team's heading and its detail, or a member by its pid and how deep it is.
func told(_ rows: [Row]) -> [String] {
    rows.map { row in
        switch row {
        case .team(let row): return "\(row.team.name): \(row.detail)"
        case .member(let row): return "\(row.depth) \(row.session.pid)\(row.isLast ? " last" : "")"
        case .session, .note: return "other"
        }
    }
}

func teamTests() {
    test("a chat whose agents are at work is at work itself, until the last of them ends") {
        let nemo = team()
        func chat(_ agents: [Session], _ phase: Phase = .idle) -> Session {
            supervising([member(1, nemo, .chat("c"), phase)] + agents)[0]
        }
        let working = member(2, nemo, .agent(chat: "c"), .busy), done = member(3, nemo, .agent(chat: "c"))
        expect(chat([working, done]).phase, .busy)
        expect(chat([working, done]).supervised, 2, "all it keeps an eye on:")
        expect(chat([working], .busy).supervised, 1, "in a turn of its own:")
        expect(chat([done]).phase, .idle, "all ended:")
        expect(chat([done]).supervised, 0)
        expect(chat([working], .blocked).phase, .blocked, "stopped on the person:")
        expect(chat([member(2, nemo, .agent(chat: "other"), .busy)]).phase, .idle, "another chat's agent:")
        expect(chat([member(2, team("u"), .agent(chat: "c"), .busy)]).phase, .idle, "another team's agent:")
        expect(supervising([working])[0], working, "an agent alone:")
        let strict = team { $0.chatWorksWithAgents = false }
        let left = supervising([member(1, strict, .chat("c")), member(2, strict, .agent(chat: "c"), .busy)])[0]
        expect(left.phase, .idle, "where the rules say it waits:")
        expect(left.supervised, 0)
    }

    test("an agent that ends well tells its chat and calls nobody, unless the rules ask for it") {
        let nemo = team(), agent = Membership.Role.agent(chat: "c")
        expect(member(1, nemo, agent).group(at: now), .inactive)
        expect(member(1, nemo, agent).tellsItsChat, true)
        expect(member(1, nemo, agent, .blocked).group(at: now), .waiting, "stopped on the person:")
        var failed = member(1, nemo, agent)
        failed.failure = "Rate limited"
        expect(failed.group(at: now), .waiting, "ended on an API error, with nobody told:")
        expect(failed.tellsItsChat, false)
        expect(member(1, nemo, agent, .busy).tellsItsChat, false, "still at work:")
        expect(member(1, team { $0.callsWhenAgentEnds = true }, agent).group(at: now), .waiting, "asked for:")
        expect(member(1, nemo, .chat("c")).group(at: now), .waiting, "the chat itself:")
        expect(alone(1).tellsItsChat, false)
    }

    test("the rules leave a team's chats or its agents out") {
        let chat = Membership.Role.chat("c"), agent = Membership.Role.agent(chat: "c")
        expect([member(1, team(), chat), member(1, team(), agent), alone(1)].map(\.isListed), [true, true, true])
        let noChats = team { $0.showsChats = false }, noAgents = team { $0.showsAgents = false }
        expect([chat, agent].map { member(1, noChats, $0).isListed }, [false, true])
        expect([chat, agent].map { member(1, noAgents, $0).isListed }, [true, false])
    }
}

func teamEntryTests() {
    test("a team's sessions are one entry, where the first of them was, in the most pressing of their tabs") {
        let nemo = team(), flat = team("flat") { $0.isGrouped = false }
        let chat = member(1, nemo, .chat("c"), .busy), agent = member(3, nemo, .agent(chat: "c"))
        let loose = member(4, flat, .chat("f"))
        expect(entries(of: [chat, alone(2), agent, loose]), [
            .team(nemo, [chat, agent]), .session(alone(2)), .session(loose),
        ])
        func group(_ members: Session...) -> Group { Entry.team(nemo, members).group(at: now) }
        expect(group(chat, agent), .working)
        expect(group(chat, member(5, nemo, .agent(chat: "c"), .blocked)), .waiting)
        expect(group(agent), .inactive)
        expect(Entry.team(nemo, [chat, member(5, nemo, .agent(chat: "c"), .blocked)]).isBlocked, true)
        expect(Entry.session(alone(2)).isBlocked, false)
        expect(Entry.session(alone(2)).group(at: now), .waiting)
    }

    test("a team with one chat shows it and its agents under it, or the agents alone where the rules say so") {
        func sessions(_ team: Team) -> [Session] {
            supervising([
                member(1, team, .chat("c")), member(2, team, .agent(chat: "c"), .busy),
                member(3, team, .agent(chat: "gone")),
            ])
        }
        expect(told(rows(sessions(team()))), ["Nemo: 1 trabajando", "1 3", "1 1", "2 2 last"])
        let shown = rows(sessions(team { $0.listsSoleChat = false }))
        expect(told(shown), ["Nemo: supervisa a 1 agente", "1 2", "1 3 last"])
        guard case .team(let heading) = shown[0] else { return expect(true, false, "a heading") }
        expect(heading.chat?.pid, 1)
        expect(heading.message, "name 1")
        expect(heading.isFolded, false)
        expect(shown[0].isPressable, true)
        expect(shown[0].session?.pid, 1, "what its menu closes:")
    }

    test("a team with several chats shows each with its agents, after those whose chat is closed") {
        let nemo = team()
        let shown = rows([
            member(1, nemo, .chat("a"), minutesAgo: 3), member(2, nemo, .chat("b"), minutesAgo: 50),
            member(3, nemo, .agent(chat: "b")), member(4, nemo, .agent(chat: "a")), member(5, nemo, .agent(chat: "")),
        ])
        expect(told(shown), ["Nemo: 1 te espera", "1 5", "1 1", "2 4", "1 2", "2 3 last"])
        expect(shown[0].session, nil, "the heading is no one session:")
        expect(shown[0].isPressable, true, "and opens the team:")
        expect(rows([member(1, nemo, .agent(chat: "c"), .busy)]).first?.session, nil, "a team with no chat open:")
    }
}

private let tab = TeamTab(title: "Teams", empty: "none")

private func tabs(_ sessions: [Session], _ teams: TeamTab?) -> [BubbleTab] {
    bubbleTabs(of: entries(of: sessions), teams: teams, at: now)
}

func teamTabTests() {
    func titles(_ tabs: [BubbleTab]) -> [String] { tabs.map(\.label.title) }

    test("the teams are in a tab of their own, those that wait first, and in none of the others") {
        let idle = member(1, team("idle"), .chat("a"), minutesAgo: 90)
        let busy = member(2, team("busy"), .chat("b"), .busy), waiting = member(3, team("waits"), .chat("c"))
        let shown = tabs([idle, alone(4), busy, waiting], tab)
        expect(titles(shown), ["Esperan 1", "Trabajando 0", "Inactivas 0", "Teams 3"])
        expect(shown[0].entries, [.session(alone(4))])
        expect(shown[3].entries, entries(of: [waiting, busy, idle]))
        expect(shown.map(\.empty), Group.allCases.map(\.empty) + ["none"])
        expect(titles(tabs([], tab)), ["Esperan 0", "Trabajando 0", "Inactivas 0", "Teams 0"], "with no team:")
    }

    test("the teams go among the other sessions with no tab for them, or where their rules ask for it") {
        let sessions = [alone(4), member(1, team("idle"), .chat("a"), minutesAgo: 90), member(3, team(), .chat("c"))]
        expect(titles(tabs(sessions, nil)), ["Esperan 2", "Trabajando 0", "Inactivas 1"])
        let among = member(5, team("among") { $0.hasOwnTab = false }, .chat("d"), .busy)
        expect(titles(tabs([among], tab)), ["Esperan 0", "Trabajando 1", "Inactivas 0", "Teams 0"])
    }

    test("a dot in the badge's color tells that a team waits, and the bubble opens on its tab if nothing else does") {
        let nemo = team(), waiting = member(1, nemo, .chat("a")), busy = member(2, team("u"), .chat("b"), .busy)
        let stuck = member(3, nemo, .agent(chat: "a"), .blocked)
        func dots(_ sessions: [Session]) -> [NSColor?] { tabs(sessions, tab).map(\.label.dot) }
        expect(dots([alone(4), busy]), [nil, nil, nil, nil])
        expect(dots([waiting, busy]), [nil, nil, nil, PetView.badgeColor(isAnyBlocked: false)])
        expect(dots([waiting, stuck]), [nil, nil, nil, PetView.badgeColor(isAnyBlocked: true)])
        expect(tabWaiting(in: tabs([busy], tab)), 0, "nothing waits:")
        expect(tabWaiting(in: tabs([waiting, alone(4, .busy)], tab)), 3)
        expect(tabWaiting(in: tabs([waiting, alone(4)], tab)), 0, "another session waits too:")
        expect(tabWaiting(in: tabs([waiting], nil)), 0)
    }
}

func teamStateTests() {
    test("a team's session says how it is, as its tab does not") {
        let nemo = team(), chat = Membership.Role.chat("c"), agent = Membership.Role.agent(chat: "c")
        func state(_ session: Session) -> String { session.state(at: now) }
        expect(state(member(1, nemo, chat, .busy)), "trabajando")
        expect(state(member(1, nemo, chat)), "te espera")
        expect(state(member(1, nemo, chat, minutesAgo: 90)), "en reposo")
        expect(state(member(1, nemo, chat, .blocked, reason: "aprobar Bash")), "aprobar Bash")
        expect(state(member(1, nemo, agent)), "terminado")
        expect(state(member(1, nemo, agent, minutesAgo: 90)), "terminado", "long ago:")
        expect(supervising([member(1, nemo, chat), member(2, nemo, agent, .busy)]).map(state),
               ["supervisa a 1 agente", "trabajando"])
        var serving = member(1, nemo, agent)
        serving.ports = [3000]
        expect(state(serving), "terminado · servidor en marcha · puerto 3000")
    }

    test("the compact bubble's one line ends with how a team's session is, where its tab does not say it") {
        let nemo = team(), chat = Membership.Role.chat("c"), agent = Membership.Role.agent(chat: "c")
        func end(_ session: Session) -> String { session.lineEnd("hace 2 min", at: now) }
        expect(end(member(1, nemo, chat, .busy)), "trabajando · hace 2 min")
        expect(end(member(1, nemo, chat)), "te espera · hace 2 min")
        expect(end(member(1, nemo, chat, minutesAgo: 90)), "en reposo · hace 2 min")
        expect(end(member(1, nemo, chat, .blocked, reason: "aprobar Bash")), "te necesita · hace 2 min")
        expect(end(member(1, nemo, agent)), "terminado · hace 2 min")
        expect(end(member(1, team { $0.hasOwnTab = false }, chat)), "hace 2 min")
        expect(end(alone(1)), "hace 2 min")
    }

    test("the bubble has a segment for each tab, with its dot, and grows to fit them all") {
        let view = BubbleView()
        func control() -> NSSegmentedControl? {
            view.subviews.first?.subviews.compactMap { $0 as? NSSegmentedControl }.first
        }
        Settings.store.set(BubbleSize.compact.rawValue, forKey: "bubbleSize")
        defer { Settings.store.removeObject(forKey: "bubbleSize") }
        let shown = tabs([member(1, team(), .chat("a"))], tab)
        view.show(tabs: shown.map(\.label), selected: 3, rows: [.note("none")], gauges: [])
        expect(control()?.segmentCount, 4)
        expect((0..<4).map { control()?.image(forSegment: $0)?.accessibilityDescription }, [nil, nil, nil, "te espera"])
        let segments = control()?.frame.width ?? 0
        control()?.sizeToFit()
        expect(segments > 0 && segments >= control()?.frame.width ?? 0, true, "none is cut:")
        expect(view.size(on: .above).width, segments + 16)
        view.show(tabs: tabs([], nil).map(\.label), selected: 0, rows: [.note("none")], gauges: [])
        expect(control()?.segmentCount, 3)
        expect(control()?.image(forSegment: 2), nil)
    }
}

func teamHeadingTests() {
    test("folded, a team is one row that sums up its agents; with nothing under it, it does not fold") {
        let nemo = team(), chat = member(1, nemo, .chat("c"), minutesAgo: 2)
        let busy = member(2, nemo, .agent(chat: "c"), .busy), done = member(3, nemo, .agent(chat: "c"))
        let stuck = member(4, nemo, .agent(chat: "c"), .blocked, reason: "aprobar Bash")
        func folded(_ sessions: [Session]) -> [String] { told(rows(supervising(sessions), folded: ["t"])) }
        expect(folded([chat, busy, done]), ["Nemo: supervisa a 2 agentes · 1 trabajando"])
        let other = [member(5, nemo, .chat("d")), member(6, nemo, .agent(chat: "d"), .busy)]
        expect(folded([chat, busy, done] + other), ["Nemo: supervisa a 3 agentes · 2 trabajando"], "by two chats:")
        expect(folded([chat, done]), ["Nemo: te espera · 1 agente · hace 2 min"])
        expect(folded([chat, stuck, done]), ["Nemo: te espera · 2 agentes · 1 te necesita · hace 2 min"])
        expect(folded([busy, done]), ["Nemo: 2 agentes · 1 trabajando"], "with no chat open:")
        expect(folded([chat, member(5, nemo, .chat("d"), minutesAgo: 9)]), ["Nemo: te espera · hace 2 min"],
               "with no agent:")
        let bare = member(1, team { $0.listsSoleChat = false }, .chat("c"))
        guard case .team(let sole)? = rows([bare], folded: ["t"]).first else { return expect(true, false, "a heading") }
        expect(sole.isFolded, nil)
        expect(sole.marked.flatMap(Mark.of), nil)
        guard case .team(let row)? = rows([chat, stuck], folded: ["t"]).first else { return }
        expect(row.marked.flatMap(Mark.of), .blocked, "an agent out of sight that needs the person is marked:")
    }

    test("a team's heading with no chat under it says how its most pressing chat is") {
        let nemo = team { $0.listsSoleChat = false }
        func detail(_ sessions: Session...) -> String { told(rows(sessions, folded: ["t"]))[0] }
        let stuck = member(1, nemo, .chat("a"), .blocked, minutesAgo: 1, reason: "aprobar Bash")
        expect(detail(member(2, nemo, .chat("b")), stuck), "Nemo: aprobar Bash · hace 1 min")
        expect(detail(member(1, nemo, .chat("a"), .busy, minutesAgo: 1)), "Nemo: trabajando · hace 1 min")
        expect(detail(member(1, nemo, .chat("a"), minutesAgo: 90)), "Nemo: en reposo · hace 1 h")
        var serving = member(1, nemo, .chat("a"))
        serving.ports = [3000]
        expect(detail(serving), "Nemo: te espera · servidor en marcha · puerto 3000 · ahora")
    }
}

func teamRowTests() {
    test("an agent's dot tells whether it works, ended or needs the person") {
        let nemo = team(), agent = Membership.Role.agent(chat: "c")
        func dot(_ session: Session) -> Dot { Dot(of: session) }
        expect(dot(member(1, nemo, agent, .busy)), .working)
        expect(dot(member(1, nemo, agent)), .done)
        expect(dot(member(1, nemo, agent, .blocked)), .needsYou)
        var failed = member(1, nemo, agent)
        failed.failure = "Rate limited"
        expect(dot(failed), .needsYou)
        var alone = member(1, nemo, agent, .busy)
        alone.isOnItsOwn = true
        expect(dot(alone), .background, "done with its turn, with a command still running:")
        expect([Dot.working, .background, .done, .needsYou, .closed].map(\.color),
               [.systemOrange, .systemYellow, .systemGreen, .systemRed, .tertiaryLabelColor])
        expect([Dot.working, .background, .done, .needsYou, .closed].map(\.label),
               ["trabajando", "trabajando", "terminado", "te necesita", "cerrado"])
    }

    test("the teams folded are remembered, and resetting Ajustes leaves them so") {
        expect(Settings.foldedTeams, [])
        Settings.toggleFold(of: "a")
        Settings.toggleFold(of: "b")
        Settings.reset()
        expect(Settings.foldedTeams, ["a", "b"])
        Settings.toggleFold(of: "a")
        expect(Settings.foldedTeams, ["b"])
        Settings.toggleFold(of: "b")
    }

    test("a row says in words what its dot and its picture show") {
        let nemo = team(), agent = member(2, nemo, .agent(chat: "c"), .busy)
        let shown = rows([member(1, nemo, .chat("c")), agent])
        expect(RowView(shown[2], isFirst: false).accessibilityLabel(), "name 2, trabajando, project 2 · ahora")
        Settings.store.set(Headline.project.rawValue, forKey: "headline")
        let chats = rows([member(1, nemo, .chat("c")), member(3, nemo, .chat("d")), agent])
        expect(chats.dropFirst().map { RowView($0, isFirst: false).accessibilityLabel() },
               ["name 1, te espera · ahora", "project 2, trabajando, name 2 · ahora", "name 3, te espera · ahora"],
               "a chat by its name, as its project is its team:")
        Settings.store.removeObject(forKey: "headline")
        let flat = member(2, team { $0.isGrouped = false }, .agent(chat: "c"))
        expect(RowView(flatRow(flat), isFirst: true).accessibilityLabel(),
               "name 2, terminado · agente de Nemo · project 2 · ahora. ")
        let among = member(2, team { ($0.isGrouped, $0.hasOwnTab) = (false, false) }, .agent(chat: "c"))
        expect(RowView(flatRow(among), isFirst: true).accessibilityLabel(),
               "name 2, agente de Nemo · project 2 · ahora. ", "in a tab that says how it is:")
        expect(flat.picture, picture)
        expect(member(2, team { $0.marksAgents = false }, .agent(chat: "c")).picture, nil, "an agent not marked:")
        expect(member(1, team { $0.marksAgents = false }, .chat("c")).picture, picture, "a chat is, all the same:")
    }
}

func teamDrawingTests() {
    test("a team's rows draw in every size, and its arrow folds it") {
        let nemo = team()
        let sessions = supervising([1, 2, 3].map {
            member($0, nemo, $0 == 1 ? .chat("c") : .agent(chat: "c"), $0 == 1 ? .idle : .busy)
        })
        for size in [BubbleSize.compact, .normal, .large] {
            Settings.store.set(size.rawValue, forKey: "bubbleSize")
            let heights = rows(sessions).map { RowView($0, isFirst: true).height }
            expect(heights[0], RowView(flatRow(alone(1), message: "name 1"), isFirst: true).height, "\(size) heading:")
            expect(heights[1] < heights[0], true, "\(size) agent:")
        }
        Settings.store.removeObject(forKey: "bubbleSize")
        let view = RowView(rows(sessions)[0], isFirst: true)
        view.frame = NSRect(x: 0, y: 0, width: 280, height: view.height)
        view.layoutSubtreeIfNeeded()
        let arrow = view.subviews.compactMap { $0 as? NSButton }.first
        expect(arrow?.accessibilityLabel(), "Plegar Nemo")
        _ = NSApplication.shared  // which sends a button's action
        arrow?.performClick(nil)
        expect(Settings.foldedTeams, ["t"])
        // an assistive app sees the heading as one button, so the arrow is an action of its
        let action = view.accessibilityCustomActions()?.first
        expect(action?.name, "Plegar Nemo")
        expect(action?.handler?(), true)
        expect(Settings.foldedTeams, [])
        let bare = rows([member(1, team { $0.listsSoleChat = false }, .chat("c"))])[0]
        expect(RowView(bare, isFirst: true).accessibilityCustomActions()?.count ?? 0, 0)
        expect(RowView(bare, isFirst: true).subviews.isEmpty, true, "nothing to fold:")
    }
}

func changeTests() {
    test("a session that ends its turn or stops on a dialog calls the person, and an agent that ends does not") {
        let nemo = team()
        func told(_ session: Session, was: Phase?) -> String {
            let (events, calling) = changes(to: [session], from: was.map { [1: $0] } ?? [:])
            return events.map(\.rawValue).joined(separator: ",") + (calling.isEmpty ? "" : " calls")
        }
        let finished = Event.finished.rawValue, needed = Event.needed.rawValue
        expect(told(alone(1), was: .busy), finished + " calls")
        expect(told(alone(1), was: .blocked), finished + " calls")
        expect(told(alone(1), was: .idle), "")
        expect(told(alone(1, .blocked), was: .busy), needed + " calls")
        expect(told(alone(1, .busy), was: .idle), Event.started.rawValue)
        expect(told(alone(1, .busy), was: .blocked), "", "going on after an answer:")
        expect(told(alone(1), was: nil), Event.appeared.rawValue)
        expect(changes(to: [], from: [1: .idle]).events, [.closed])
        let agent = Membership.Role.agent(chat: "c")
        expect(told(member(1, nemo, agent), was: .busy), "")
        expect(told(member(1, nemo, agent, .blocked), was: .busy), needed + " calls")
        expect(told(member(1, team { $0.callsWhenAgentEnds = true }, agent), was: .busy), finished + " calls")
    }
}

func openerTests() {
    test("the folders whose sessions open the pet are left for the hooks, and none leaves no file") {
        let file = home.appendingPathComponent("Library/Application Support/claude-pet/openers.json")
        leaveOpeners([])
        expect(FileManager.default.fileExists(atPath: file.path), false)
        leaveOpeners(["/work/bots"])
        expect(try? JSONDecoder().decode([String].self, from: Data(contentsOf: file)), ["/work/bots"])
        leaveOpeners([])
        expect(FileManager.default.fileExists(atPath: file.path), false, "asked for no more:")
        // one that cannot be read is written again
        try! "[".write(to: file, atomically: true, encoding: .utf8)
        leaveOpeners(["/work/bots"])
        expect(try? JSONDecoder().decode([String].self, from: Data(contentsOf: file)), ["/work/bots"])
        leaveOpeners([])
    }
}

private func flatRow(_ session: Session, message: String = "") -> Row {
    .session(session, ago: "ahora", place: .app(0), message: message, icon: nil)
}
