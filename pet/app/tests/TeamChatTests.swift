// The tests of a team's chats: the lines they have under its heading, and those its host keeps with no process.

import AppKit

/// One of the team its host keeps with no process.
private func kept(_ team: Team, _ role: Membership.Role, _ phase: Phase = .idle, isMain: Bool = false) -> Session {
    var session = member(0, team, role, phase)
    session.kept = HostedPlace(host: "host", kind: "chat", id: "k")
    session.team?.isMain = isMain
    return session
}

func teamChatTests() {
    test("a team's main chat comes first, with the agents whose chat is closed") {
        let nemo = team()
        var main = member(2, nemo, .chat("b"))
        main.team?.isMain = true
        let shown = rows([
            member(1, nemo, .chat("a")), main, member(3, nemo, .agent(chat: "a")), member(4, nemo, .agent(chat: "")),
            member(5, nemo, .agent(chat: "b")),
        ])
        expect(Array(told(shown).dropFirst()), ["1 2", "2 5", "2 4", "1 1", "2 3 last"])
        let icons = shown.map { row -> Bool? in
            if case .member(let row) = row { return row.icon != nil }
            return nil
        }
        expect(icons, [nil, false, true, true, false, true], "an agent has its project's icon:")
    }

    test("a team's heading over its chats counts those that need the person, wait for them or work") {
        let nemo = team(), stuck = member(3, nemo, .agent(chat: "a"), .blocked)
        func detail(_ sessions: Session...) -> String { told(rows(supervising(sessions)))[0] }
        let chat = member(1, nemo, .chat("a")), busy = member(2, nemo, .agent(chat: "a"), .busy)
        expect(detail(chat, stuck), "Nemo: 1 te necesita · 1 te espera")
        expect(detail(chat, busy, stuck), "Nemo: 1 te necesita · 1 trabajando", "not the chat that supervises:")
        expect(detail(member(1, nemo, .chat("a"), .busy), member(4, nemo, .chat("b"), .busy)), "Nemo: 2 trabajando")
        expect(detail(member(1, nemo, .chat("a"), minutesAgo: 90), member(3, nemo, .agent(chat: "a"))),
               "Nemo: en reposo")
    }
}

func quietChatTests() {
    let nemo = team { ($0.chatWaitsOnlyToAsk, $0.isBriefAtRest) = (true, true) }, role = Membership.Role.chat("c")

    test("a chat that ends waits for the person only while it asks something, where its team's rules say so") {
        var asks = member(1, nemo, role, minutesAgo: 90)
        asks.team?.needsYou = true
        expect(member(1, nemo, role).group(at: now), .inactive)
        expect(member(1, nemo, role, .blocked).group(at: now), .waiting, "stopped on the person:")
        expect(asks.group(at: now), .waiting, "however long ago:")
        expect(asks.state(at: now), "te espera")
        asks.kept = HostedPlace(host: "host", kind: "chat", id: "k")
        expect(asks.group(at: now), .waiting, "with no process:")
        asks.isSeen = true
        expect(asks.group(at: now), .inactive, "once the person has seen it:")
        asks.phase = .busy
        expect(asks.group(at: now), .working, "in a turn since:")
        var failed = member(1, nemo, role)
        failed.failure = "Rate limited"
        expect(failed.group(at: now), .waiting, "ended on an API error:")
    }

    test("a chat that ends asking nothing does not call the person, where its team's rules say so") {
        func calls(_ session: Session) -> [Int32] { changes(to: [session], from: [1: .busy]).calling }
        var asks = member(1, nemo, role)
        asks.team?.needsYou = true
        expect(calls(member(1, nemo, role)), [])
        expect(changes(to: [member(1, nemo, role)], from: [1: .busy]).events, [])
        expect(calls(asks), [1])
        expect(calls(member(1, team(), role)), [1])
    }
}

func chatLineTests() {
    let nemo = team { ($0.chatWaitsOnlyToAsk, $0.isBriefAtRest) = (true, true) }, role = Membership.Role.chat("c")

    test("the line of a chat at rest says only how long ago, and one with news is bold, and says so in words") {
        var news = member(2, nemo, .chat("d"))
        news.team?.isUnread = true
        let shown = rows([member(1, nemo, role), news, member(3, nemo, .chat("e"), .busy)])
        expect(shown.dropFirst().map { RowView($0, isFirst: false).accessibilityLabel() },
               ["name 1, ahora", "name 2, con novedades sin leer, ahora", "name 3, trabajando · ahora"])
        let isBold = shown.dropFirst().map { row -> Bool in
            guard case .member(let member) = row else { return false }
            return RowView(row, isFirst: false).nameFont(of: member).fontDescriptor.symbolicTraits.contains(.bold)
        }
        expect(isBold, [false, true, false])
        expect(member(1, nemo, role).lineEnd("hace 2 min", at: now), "hace 2 min", "in the compact bubble:")
        expect(told(shown)[0], "Nemo: 1 trabajando")
    }

    test("the teams and their chats go as their host has them, but for those that wait for the person") {
        func ranked(_ pid: Int32, _ id: String, _ rank: Int, _ phase: Phase) -> Session {
            var team = nemo.renamed(id)
            team.rank = rank
            return member(pid, team, role, phase)
        }
        let sessions = [
            ranked(1, "x", 3, .blocked), ranked(2, "y", 2, .busy),
            ranked(3, "z", 1, .idle), ranked(4, "w", 0, .blocked),
        ]
        let shown = bubbleTabs(of: entries(of: sessions), teams: TeamTab(title: "Teams", empty: ""), at: now)
        expect(shown.last?.entries, [3, 0, 2, 1].flatMap { entries(of: [sessions[$0]]) })
        func placed(_ pid: Int32, _ rank: Int) -> Session {
            var session = member(pid, nemo, .chat("\(pid)"))
            session.team?.rank = rank
            return session
        }
        expect(told(rows([placed(1, 2), placed(2, 1), placed(3, 2)])).dropFirst(), ["1 2", "1 1", "1 3 last"])
    }
}

private extension Team {
    func renamed(_ id: String) -> Team { Team(id: id, name: name, picture: picture, link: link, rules: rules) }
}

func keptTests() {
    test("one its host keeps with no process calls nobody, and says it rests or is closed") {
        let nemo = team(), chat = kept(nemo, .chat("c")), agent = kept(nemo, .agent(chat: "c"))
        expect(chat.group(at: now), .inactive)
        expect(chat.state(at: now), "en reposo")
        expect(agent.state(at: now), "cerrado")
        let calls = team { $0.callsWhenAgentEnds = true }
        expect(kept(calls, .agent(chat: "c")).group(at: now), .inactive, "though its end would call:")
        expect(Dot(of: agent), .closed)
        // of another kind than the pet can follow, at work or stopped as its host tells
        expect(Dot(of: kept(nemo, .agent(chat: "c"), .busy)), .working)
        expect(kept(nemo, .agent(chat: "c"), .blocked).group(at: now), .waiting)
    }

    test("an agent's dot is told by its color, or by a drawing for who asks macOS for more than color") {
        let dots: [Dot] = [.working, .background, .done, .needsYou, .closed]
        expect(dots.map { $0.symbol(besidesColor: false) != nil }, [false, true, false, false, false])
        let drawn = dots.compactMap { $0.symbol(besidesColor: true) }
        expect(Set(drawn).count, 5, "one for each:")
        expect(drawn.allSatisfy { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }, true)
    }

    test("a chat kept with no process supervises its agents at work, and counts none that is closed") {
        let nemo = team(), busy = member(2, nemo, .agent(chat: "c"), .busy)
        let told = supervising([kept(nemo, .chat("c")), busy, kept(nemo, .agent(chat: "c"))])
        expect(told[0].phase, .busy)
        expect(told[0].supervised, 1)
    }

    test("one kept with no process has no session to close, and one alive has") {
        let nemo = team(), shown = rows([kept(nemo, .chat("c"), isMain: true), member(2, nemo, .agent(chat: "c"))])
        expect(shown.map { RowView($0, isFirst: false).menu?.items.last?.title }, [nil, nil, Text.closeSession])
        expect(shown[1].isPressable, true, "and it opens:")
        expect(isEndable(kept(nemo, .chat("c"))), false)
    }
}
