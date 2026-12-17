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
