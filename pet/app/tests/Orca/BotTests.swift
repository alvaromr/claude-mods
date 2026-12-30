// The tests of Orca's bots: which chats and workers are each one's, what the pet makes of them, and their pictures.

import AppKit

private func agent(_ id: String, by parent: String? = nil, terminal: Bool = false, task: String = "") -> [String: Any] {
    [
        "paneKey": "pane-\(id)", "parentPaneKey": parent.map { "pane-\($0)" } as Any,
        "address": terminal ? "term_\(id)" : "orca_session_id:\(id)", "taskTitle": task,
    ]
}

private func home(_ bot: String, at path: String, _ agents: [String: Any]...) -> [String: Any] {
    [
        "worktreeId": "folder:\(bot)", "repo": "Bots", "displayName": bot, "bot": bot, "botHome": true, "path": path,
        "agents": agents,
    ]
}

private func workspace(_ repo: String, bot: String? = nil, _ agents: [String: Any]...) -> [String: Any] {
    ["worktreeId": "r::/\(repo)", "repo": repo, "bot": bot as Any, "path": "/\(repo)", "agents": agents]
}

func botRoleTests() {
    test("a worker is of the bot whose chat started it, however far up, or else of its workspace's") {
        let told = orcaAgents(in: [
            home("Nemo", at: "/bots/nemo", agent("c1"), agent("c2"), agent("shell", terminal: true)),
            home("Dory", at: "/bots/dory", agent("d1")),
            workspace("shop", agent("w1", by: "c1"), agent("w2", by: "w1"), agent("w3", by: "d1", terminal: true)),
            workspace("site", bot: "Dory", agent("gone", by: "closed"), agent("w4", by: "c2"), agent("own")),
            workspace("app", agent("stray", by: "closed"), agent("ring", by: "ring")),
        ]).mapValues(\.bot)
        expect(told["c1"], .chat(folder: "/bots/nemo"))
        expect(told["c2"], .chat(folder: "/bots/nemo"))
        expect(told["w1"], .worker(folder: "/bots/nemo", chat: "c1"))
        expect(told["w2"], .worker(folder: "/bots/nemo", chat: "c1"), "one a worker started:")
        expect(told["term_w3"], .worker(folder: "/bots/dory", chat: "d1"), "one in a terminal:")
        expect(told["w4"], .worker(folder: "/bots/nemo", chat: "c2"), "in another bot's workspace:")
        expect(told["gone"], .worker(folder: "/bots/dory", chat: ""), "its chat is closed:")
        expect(told["own"] ?? nil, nil, "the person's own, in a bot's workspace:")
        expect(told["term_shell"] ?? nil, nil, "a terminal in a bot's folder:")
        expect(told["stray"] ?? nil, nil, "its chat is closed, in no bot's workspace:")
        expect(told["ring"] ?? nil, nil, "one that comes round to itself:")
    }

    test("a workspace kept with a name two bots share is of neither") {
        let told = orcaAgents(in: [
            home("Nemo", at: "/bots/nemo"), home("Nemo", at: "/bots/nemo-2"),
            workspace("site", bot: "Nemo", agent("gone", by: "closed")),
        ])
        expect(told["gone"]?.bot, nil)
    }
}

/// Orca as it tells these workspaces, once it has answered.
private func answered(_ worktrees: [[String: Any]]) -> Orca {
    let chats = OrcaChats(ask: { worktrees }, isRunning: { true }), orca = Orca(chats: chats)
    _ = chats.agent("first")
    expect(orca.isAsking, true, "asked:")
    wait(for: orca)
    return orca
}

private func wait(for orca: Orca) {
    let deadline = Date().addingTimeInterval(5)
    while orca.isAsking && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
}

private let folder = home.appendingPathComponent("bots/nemo").path
private let told = [
    home("Nemo", at: folder, agent("c1")),
    workspace("shop", agent("w1", by: "c1", terminal: true, task: "Fix the cart"), agent("own", terminal: true)),
]

func botTeamTests() {
    write(["id": "b-1", "name": "Nemo", "avatarColor": "#1f2126"], to: "bots/nemo/bot.json")

    test("a bot's chats and workers are its team, by its id, its name and its settings") {
        let orca = answered(told)
        var chat = session(.idle)
        chat.cwd = folder
        chat.entrypoint = "orca"
        let lead = orca.team(of: chat, at: Orca.place(.chat, "c1"))
        expect(lead?.role, .chat("c1"))
        expect(lead?.team.id, "b-1")
        expect(lead?.team.name, "Nemo")
        expect(lead?.team.link, URL(string: "orca://bot/b-1"))
        expect(lead?.team.rules, TeamRules(chatWaitsOnlyToAsk: true, isBriefAtRest: true), "as it starts:")
        let worker = orca.team(of: session(.idle), at: Orca.place(.terminal, "term_w1"))
        expect(worker?.role, .agent(chat: "c1"))
        expect(worker?.team, lead?.team, "the same team, picture and all:")
        expect(orca.team(of: session(.idle), at: Orca.place(.terminal, "term_own")), nil)
        expect(orca.named(session(.idle), at: Orca.place(.terminal, "term_w1")).name, "Fix the cart")
        expect(orca.named(session(.idle), at: Orca.place(.terminal, "term_own")).project, "project", "its own name:")

        let keys = OrcaBotSetting.allCases.map(\.rawValue)
        for key in keys { Settings.store.set(!Settings.store.bool(forKey: key), forKey: key) }
        let changed = orca.team(of: chat, at: Orca.place(.chat, "c1"))?.team
        expect(changed?.rules, TeamRules(showsChats: false, showsAgents: false, hasOwnTab: false, isGrouped: false,
                                         listsSoleChat: false, marksAgents: false, chatWorksWithAgents: false,
                                         callsWhenAgentEnds: true))
        expect(orca.teamTab?.title, nil, "no tab either:")
        expect(changed?.picture, nil)
        expect(orca.openingFolders, [home.appendingPathComponent(".orca/bots").path])
        keys.forEach(Settings.store.removeObject(forKey:))
        expect(orca.openingFolders, [])
        expect(orca.teamTab?.title, "Bots")
    }

}

/// An agent as Orca's sidebar shows it: the title it gives it, the chat it puts it under, and since when.
private func shown(_ agent: [String: Any], _ title: String = "", under chat: String? = nil,
                   since: Double = 0, more: [String: Any] = [:]) -> [String: Any] {
    let activity = ["title": title, "childOf": chat.map { "pane-\($0)" } as Any, "listed": true]
    return agent.merging(["activity": activity, "stateStartedAt": since * 1000]) { $1 }.merging(more) { $1 }
}

/// A bot with two chats, a worker of one in a folder that is there, and a chat of the person's own beside it.
private func worktreesKept() -> [[String: Any]] {
    write(["id": "b-1", "name": "Nemo"], to: "bots/nemo/bot.json")
    let shop = home.appendingPathComponent("shop")
    try! FileManager.default.createDirectory(at: shop, withIntermediateDirectories: true)
    let worker = shown(agent("w1", task: "Fix the cart"), "Fix it", under: "c1", since: 70)
    let own = shown(agent("own"), "My own")
    return [
        home("Nemo", at: folder, shown(agent("old"), "Trip to the reef", since: 50),
             shown(agent("c1"), "Home", since: 90)),
        ["worktreeId": "r::/shop", "repo": "shop", "bot": "Nemo", "path": shop.path, "agents": [worker, own]],
    ]
}

func botKeptTests() {
    let worktrees = worktreesKept()

    test("a bot's chats and workers with no process are kept as Orca lists them, its Home Chat by that name") {
        let orca = answered(worktrees), all = orca.kept(besides: [])
        expect(all.map(\.id), ["c1", "w1", "old"], "the latest first:")
        expect(all.map(\.name), ["Home Chat", "Fix the cart", "Trip to the reef"])
        expect(all.map(\.project), ["Nemo", "shop", "Nemo"])
        expect(all.map(\.kept), [Orca.place(.chat, "c1"), Orca.place(.chat, "w1"), Orca.place(.chat, "old")])
        expect(all.map { $0.team?.role }, [.chat("c1"), .agent(chat: "c1"), .chat("old")])
        expect(all.map { $0.team?.isMain }, [true, false, false])
        expect(all[0].updated, Date(timeIntervalSince1970: 90))
        expect(orca.kept(besides: [Orca.place(.chat, "c1")]).map(\.id), ["w1", "old"], "one alive is not:")
        expect(orca.kept(besides: [Orca.place(.bot, "b-1")]).map(\.id), ["w1"], "nor a chat alive with no id told:")
        Settings.store.set(false, forKey: OrcaBotSetting.closed.rawValue)
        expect(orca.kept(besides: []), [], "where Ajustes leave them out:")
        Settings.store.removeObject(forKey: OrcaBotSetting.closed.rawValue)
    }

    test("a bot's agent the pet cannot follow is at work or stopped as Orca says, and one Orca hides is left out") {
        func phases(_ more: [String: Any]) -> [Phase] {
            answered([home("Nemo", at: folder, shown(agent("c1"), more: more))]).kept(besides: []).map(\.phase)
        }
        expect(phases(["state": "working", "structuredHostOwned": true]), [.busy])
        expect(phases(["state": "blocked", "hasLivePty": true]), [.blocked])
        expect(phases(["state": "waiting", "hasLivePty": true]), [.blocked])
        expect(phases(["state": "done", "hasLivePty": true]), [.idle])
        expect(phases(["state": "working"]), [.idle], "with nothing running it:")
        expect(phases(["activity": ["listed": false]]), [])
        let gone = ["worktreeId": "r::/x", "path": "/gone", "agents": [shown(agent("w"), under: "c1")]] as [String: Any]
        expect(answered([home("Nemo", at: folder, agent("c1")), gone]).kept(besides: []).map(\.id), ["c1"],
               "one whose folder is gone:")
    }
}

func botKeptAskingTests() {
    let worktrees = worktreesKept()

    test("what Orca keeps is asked again every 10 s, dropped as it goes, and not asked while Orca is closed") {
        var asked = 0, isRunning = false, told = worktrees
        let chats = OrcaChats(ask: {
            asked += 1
            return told
        }, isRunning: { isRunning })
        let orca = Orca(chats: chats)
        expect(orca.kept(besides: []), [])
        expect(asked == 0 && !orca.isAsking, true, "Orca closed:")
        isRunning = true
        _ = orca.kept(besides: [])
        wait(for: orca)
        expect(orca.kept(besides: []).count, 3)
        expect(asked, 1)
        told = []
        _ = chats.agent("new")
        wait(for: orca)
        expect(orca.kept(besides: []), [], "Orca lists them no more:")
        told = worktrees
        _ = chats.agent("newer")
        wait(for: orca)
        isRunning = false
        expect(orca.kept(besides: []), [], "Orca closed again:")
    }

    test("a bot's agent has its project's icon while Ajustes ask for it, whatever they ask of the others") {
        let icon = NSImage(size: NSSize(width: 1, height: 1))
        var asked: [String] = []
        let orca = Orca(icon: { cwd in
            asked.append(cwd)
            return icon
        })
        var agent = session(.idle)
        agent.cwd = "/shop"
        let place = Orca.place(.terminal, "term_1")
        expect(orca.agentIcon(of: agent), icon)
        expect(orca.projectIcon(of: agent, at: place), nil, "its project is highlighted with none:")
        Settings.store.set(false, forKey: OrcaBotSetting.icons.rawValue)
        expect(orca.agentIcon(of: agent), nil)
        Settings.store.removeObject(forKey: OrcaBotSetting.icons.rawValue)
        Settings.store.set(true, forKey: "orcaIcons")
        expect(orca.projectIcon(of: agent, at: place), icon)
        Settings.store.removeObject(forKey: "orcaIcons")
        expect(asked, ["/shop", "/shop"])
    }
}

func orcaAskingTests() {
    test("Orca is asked at once of an agent it has not told of, then every 10 s, and keeps one it lists no more") {
        var asked = 0, worktrees: [[String: Any]]? = told
        let chats = OrcaChats {
            asked += 1
            return worktrees
        }
        let orca = Orca(chats: chats)
        func agent(_ id: String) -> String? {
            _ = chats.agent(id)
            wait(for: orca)
            return chats.agent(id)?.id
        }
        expect(agent("c1"), "c1")
        expect(agent("term_w1"), "term_w1")
        expect(asked, 1, "both told at once:")
        worktrees = []
        expect(agent("new"), nil)
        expect(asked, 2, "asked of the new one:")
        expect(agent("new"), nil)
        expect(agent("c1"), "c1", "one gone from Orca:")
        expect(asked, 2, "and no more until it is time:")
    }
}

func botPictureTests() {
    test("a bot's picture is the one uploaded, its mascot in its color, or its initial, and is read once") {
        let assets = home.appendingPathComponent("assets"), folder = home.appendingPathComponent("bots/pic").path
        for path in [assets.path, folder] {
            try! FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        }
        let drawing = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"><rect width="8" height="8" "#
            + #"fill="var(--avatar-bg,#b3dbf4)"/><rect x="6" width="2" height="8" fill="red"/></svg>"#
        try! drawing.write(to: assets.appendingPathComponent("H2-abc.svg"), atomically: true, encoding: .utf8)
        let red = NSImage(size: NSSize(width: 8, height: 4), flipped: false) { box in
            NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).setFill()
            box.fill()
            return true
        }
        let png = NSBitmapImageRep(data: red.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        try! png.write(to: URL(fileURLWithPath: folder + "/avatar.png"))

        let pictures = OrcaBotPictures(assets: assets)
        /// The color that far across, by default clear of an initial, and whether the corner is cut.
        func look(_ avatar: String, color: String = "#00ff00", across: Double = 0.1) -> [String] {
            let bot = OrcaBot(id: "b", name: "Nemo", folder: folder, avatar: avatar, color: color)
            let picture = pictures.picture(of: bot)
            expect(picture === pictures.picture(of: bot), true, "the same image:")
            let drawn = NSBitmapImageRep(data: picture.tiffRepresentation!)!
            let there = drawn.colorAt(x: Int(Double(drawn.pixelsWide) * across), y: drawn.pixelsHigh / 2)!
                .usingColorSpace(.sRGB)!
            let corner = drawn.colorAt(x: 0, y: 0)!
            let main = [("red", there.redComponent), ("green", there.greenComponent), ("blue", there.blueComponent)]
                .max { $0.1 < $1.1 }!.0
            return [main, corner.alphaComponent < 0.1 ? "cut" : "square"]
        }
        expect(look("upload:1"), ["red", "cut"])
        expect(look("mascot:H2"), ["green", "cut"])
        expect(look("mascot:H2", across: 0.9), ["red", "cut"], "its drawing, over the color:")
        expect(look("mascot:H2", color: ""), ["blue", "cut"], "with no color, the mascot's own:")
        expect(look("mascot:Z9"), ["green", "cut"], "a mascot Orca no longer has:")
        expect(look(""), ["green", "cut"], "its initial:")
    }

    test("a mascot glows only over a color of the bot's") {
        let svg = "<a o=\"var(--avatar-rim,0)\" f=\"var(--avatar-bg,#b3dbf4)\"/>"
        expect(tinted(mascot: svg, color: "#1f2126"), "<a o=\"1\" f=\"#1f2126\"/>")
        expect(tinted(mascot: svg, color: ""), "<a o=\"0\" f=\"#b3dbf4\"/>")
    }

    test("a bot's bot.json tells its picture, and a color that is none is left out") {
        write(["id": "b", "name": "Nemo", "avatar": "mascot:H2", "avatarColor": "#1f2126", "avatarRevision": 6],
              to: "bots/told/bot.json")
        let folder = home.appendingPathComponent("bots/told").path
        expect(orcaBot(in: folder), OrcaBot(id: "b", name: "Nemo", folder: folder, avatar: "mascot:H2",
                                            color: "#1f2126", revision: 6))
        write(["id": "b", "name": "Nemo", "avatarColor": "red\"/>"], to: "bots/told/bot.json")
        expect(orcaBot(in: folder)?.color, "")
    }
}
