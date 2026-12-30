// The tests of Orca's sidebar: which chats and workspaces of its bots it has a line for, in what order, and what
// the pet makes of them.

import AppKit

/// A chat as orca-sidebar.mjs prints it, last active that many seconds after the epoch.
private func chat(_ id: String, _ more: [String: Any] = [:], origin: String = "side",
                  at seconds: Double = 0) -> [String: Any] {
    [
        "id": id, "title": "Title \(id)", "origin": origin, "closed": false, "tab": true, "live": "idle",
        "unread": false, "lastActiveAt": seconds * 1000, "running": [],
    ].merging(more) { $1 }
}

private func bot(_ id: String, _ chats: [[String: Any]], _ more: [String: Any] = [:]) -> [String: Any] {
    ["id": id, "home": "folder:\(id)", "chats": chats, "needs": []].merging(more) { $1 }
}

private func worker(_ state: String = "running", _ more: [String: Any] = [:]) -> [String: Any] {
    ["running": [["dispatchId": "ctx_1", "state": state].merging(more) { $1 }], "tab": false]
}

func sidebarRuleTests() {
    test("the sidebar has a line for a bot's chat with a tab, for its Home Chat, and while an agent of one works") {
        func isShown(_ chat: [String: Any]) -> Bool? { OrcaSidebar([bot("b", [chat])]).chats["c"]?.isShown }
        expect(isShown(chat("c")), true)
        expect(isShown(chat("c", ["tab": false])), false, "its tab closed:")
        expect(isShown(chat("c", ["tab": false], origin: "home")), true, "the Home Chat:")
        expect(isShown(chat("c", ["closed": true], origin: "home")), false, "an earlier Home Chat:")
        expect(isShown(chat("c", ["closed": true])), false)
        expect(isShown(chat("c", worker())), true, "an agent of its at work:")
        expect(isShown(chat("c", worker("running", ["idle": true]))), false)
        expect(isShown(chat("c", worker("unreachable"))), false)
        expect(isShown(chat("c", ["running": [["state": "running"]], "tab": false])), false, "one nobody sent:")
        expect(isShown(chat("c", worker(), origin: "automation")), false, "an automation's run:")
    }

    test("a bot's chats go as in the sidebar: the Home Chat, those that ask, those at work, and the last active") {
        let chats = [
            chat("old", at: 1), chat("new", at: 5), chat("works", ["live": "replying"], at: 2),
            chat("sent", worker(), at: 3), chat("asks", ["live": "needs-you"], at: 1),
            chat("stuck", worker("needs-you"), at: 2), chat("home", origin: "home"),
        ]
        let told = OrcaSidebar([bot("b", chats)])
        expect(told.bots["b"]?.chats.flatMap(\.ids), ["home", "stuck", "asks", "sent", "works", "new", "old"])
        expect(told.chats["works"]?.rank, 4)
    }

    test("the bots go as the person placed them, and those not placed before, the newest first") {
        let told = OrcaSidebar([
            bot("a", [], ["order": 2, "created": 9.0]), bot("b", [], ["order": 1, "created": 1.0]),
            bot("c", [], ["created": 3.0]), bot("d", [], ["created": 5.0]), ["home": "none"],
        ])
        expect(told.bots.sorted { $0.value.rank < $1.value.rank }.map(\.key), ["d", "c", "b", "a"])
    }

    test("a chat needs the person while it asks something or has an item in Needs you, and not for its news") {
        func needing(_ needs: [String], _ chats: [String: Any]...) -> [String] {
            let told = OrcaSidebar([bot("b", chats, ["needs": needs])])
            return told.chats.filter(\.value.needsYou).keys.sorted()
        }
        let main = chat("home", origin: "home"), side = chat("c", ["unread": true])
        expect(needing([], main, side), [])
        expect(needing(["c"], main, side), ["c"])
        expect(needing([], main, chat("c", ["live": "needs-you"])), ["c"])
        expect(needing(["c"], main, chat("c", ["liveId": "c2"])), ["c", "c2"], "one gone on in another session:")
        let hidden = chat("c", ["tab": false])
        expect(needing(["c"], main, hidden), ["c", "home"], "one with no line, in the Home Chat's:")
        expect(needing(["gone"], main, side), ["home"])
        expect(needing([], main, chat("c", ["tab": false, "live": "needs-you"])), ["c", "home"])
        expect(OrcaSidebar([bot("b", [side, main])]).chats.filter(\.value.isUnread).map(\.key), ["c"])
    }
}

private let folder = home.appendingPathComponent("bots/nemo").path

/// An agent as Orca tells it, the chat's or the workspace's, which Orca lists unless told.
private func agent(_ id: String, by parent: String? = nil, isListed: Bool = true) -> [String: Any] {
    [
        "paneKey": "pane-\(id)", "parentPaneKey": parent.map { "pane-\($0)" } as Any, "stateStartedAt": 1000.0,
        "address": "orca_session_id:\(id)", "activity": ["listed": isListed, "title": "Title \(id)"],
    ]
}

private func workspace(_ name: String, _ agents: [String: Any]..., at seconds: Double = 0,
                       more: [String: Any] = [:]) -> [String: Any] {
    [
        "worktreeId": "r::/\(name)", "repo": name, "displayName": "main of \(name)", "bot": "Nemo", "path": home.path,
        "lastActivityAt": seconds * 1000, "agents": agents,
    ].merging(more) { $1 }
}

/// Bot b-1's own folder, with those agents in it.
private func nemo(_ agents: [String: Any]...) -> [String: Any] {
    write(["id": "b-1", "name": "Nemo"], to: "bots/nemo/bot.json")
    return [
        "worktreeId": "folder:b-1", "displayName": "Nemo", "bot": "Nemo", "botHome": true, "path": folder,
        "agents": agents,
    ]
}

/// Orca as it tells these workspaces and bots, once it has answered.
private func answered(_ worktrees: [[String: Any]], _ bots: [[String: Any]]?) -> Orca {
    let chats = OrcaChats(ask: { worktrees }, askSidebar: { bots }, isRunning: { true }), orca = Orca(chats: chats)
    _ = chats.agent("first")
    let deadline = Date().addingTimeInterval(5)
    while orca.isAsking && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    return orca
}

private func without<Result>(_ settings: OrcaBotSetting..., told: () -> Result) -> Result {
    settings.forEach { Settings.store.set(false, forKey: $0.rawValue) }
    defer { settings.forEach { Settings.store.removeObject(forKey: $0.rawValue) } }
    return told()
}

func sidebarChatTests() {
    test("a bot's chat whose tab the person closed leaves the bubble, unless it is stopped on them") {
        let orca = answered([nemo(agent("c1"), agent("c2", isListed: false))], [
            bot("b-1", [chat("c1", origin: "home"), chat("c2", ["tab": false])]),
        ])
        var alive = session(.idle)
        alive.cwd = folder
        func hasLeft(_ id: String, _ phase: Phase = .idle) -> Bool {
            alive.phase = phase
            return orca.hasLeft(alive, at: Orca.place(.chat, id))
        }
        expect(hasLeft("c1"), false)
        expect(hasLeft("c2"), true)
        expect(hasLeft("c2", .busy), true, "though it is at work, as in the sidebar:")
        expect(hasLeft("c2", .blocked), false)
        expect(hasLeft("unknown"), false)
        expect(without(.sidebar) { hasLeft("c2") }, false, "where Ajustes ask for every chat:")
    }

    test("the chats with no process are those of the sidebar, though Orca lists others as its agents") {
        let worktrees = [nemo(agent("c1"), agent("cleared", isListed: false), agent("closed"))]
        let chats = [
            chat("c1", origin: "home"), chat("cleared"), chat("closed", ["tab": false]), chat("unopened", at: 9),
        ]
        let bots = [bot("b-1", chats)]
        func kept(_ orca: Orca) -> [String] { orca.kept(besides: []).map(\.id).sorted() }
        let orca = answered(worktrees, bots)
        expect(kept(orca), ["c1", "cleared", "unopened"])
        expect(without(.sidebar) { kept(orca) }, ["c1", "closed"], "where Ajustes ask for those it lists:")
        expect(kept(answered(worktrees, nil)), ["c1", "closed"], "or it does not tell its sidebar:")
        let unopened = orca.kept(besides: []).first { $0.id == "unopened" }
        expect([unopened?.name, unopened?.project], ["Title unopened", "Nemo"])
        expect(unopened?.updated, Date(timeIntervalSince1970: 9))
        expect(unopened?.team?.role, .chat("unopened"))
        expect(kept(answered([], bots)), [], "a bot with no folder:")
        expect(OrcaSidebar(bots).lines(besides: [:], in: worktrees).map(\.id), ["c1", "unopened", "cleared"])
    }

    test("a bot's chat has its place, its news and what it asks, each where Ajustes ask for it") {
        let orca = answered([nemo(agent("c1"), agent("c2"))], [
            bot("other", []),
            bot("b-1", [chat("c1", origin: "home"), chat("c2", ["unread": true])], ["needs": ["c2"]]),
        ])
        func membership() -> Membership? { orca.kept(besides: []).first { $0.id == "c2" }?.team }
        func told() -> [Int?] {
            let team = membership()
            return [team?.team.rank, team?.rank, team?.isUnread == true ? 1 : 0, team?.needsYou == true ? 1 : 0]
        }
        expect(told(), [1, 1, 1, 1])
        expect(without(.sidebar, told: told), [0, 0, 1, 1])
        expect(without(.unread, told: told), [1, 1, 0, 1])
        expect(without(.asks, told: told), [1, 1, 1, 0])
    }
}

func sidebarWorkspaceTests() {
    test("a bot's workspace where none of its agents is open has a line, by the task it was last given") {
        let tasks = ["local\0r::/shop": ["title": "Fix the cart"], "far\0r::/site": ["title": "Elsewhere"]]
        let starters = ["r::/shop": "c1", "r::/own": "gone", "r::/pinned": "gone"]
        let own = ["botOwner": ["how": "created"]] as [String: Any]
        let worktrees = [
            nemo(agent("c1")), workspace("shop", at: 70), workspace("site", agent("closed", isListed: false), at: 60),
            workspace("busy", agent("w1", by: "c1")), workspace("mine", agent("person"), at: 50),
            workspace("own", more: own), workspace("pinned", at: 40, more: own.merging(["isPinned": true]) { $1 }),
            workspace("archived", more: ["isArchived": true]), workspace("nobody", more: ["bot": "Dory"]),
        ]
        let orca = answered(worktrees, [
            bot("b-1", [chat("c1", origin: "home"), chat("gone", ["tab": false])],
                ["workspaceTasks": tasks, "workspaceChats": starters]),
        ])
        let lines = orca.kept(besides: []).filter { $0.kept?.kind == "workspace" }
        expect(lines.map(\.id), ["r::/shop", "r::/site", "r::/mine", "r::/pinned"])
        expect(lines.map(\.name), ["Fix the cart", "main of site", "main of mine", "main of pinned"])
        expect(lines.map(\.project), ["shop", "site", "mine", "pinned"])
        expect(lines.map { $0.team?.role }, ["c1", "", "", "gone"].map { .agent(chat: $0) })
        expect(lines.first?.updated, Date(timeIntervalSince1970: 70))
        expect(lines.first?.isClosed, true)
        func ids(_ places: HostedPlace...) -> [String] { orca.kept(besides: places).map(\.id) }
        expect(ids(Orca.place(.chat, "closed")).contains("r::/site"), true, "beside one that is no agent of the bot:")
        expect(without(.workspaces) { ids() }, ["w1", "c1"], "where Ajustes leave them out:")
    }

    test("a workspace with an agent of the bot alive has that one's line alone, though Orca lists it no more") {
        let orca = answered([
            nemo(agent("c1")), workspace("shop", agent("w1", by: "c1", isListed: false)),
        ], [bot("b-1", [chat("c1", origin: "home")])])
        expect(orca.kept(besides: []).map(\.id), ["c1", "r::/shop"])
        expect(orca.kept(besides: [Orca.place(.chat, "w1")]).map(\.id), ["c1"])
    }

    test("a workspace's line opens the workspace, with no chat to bring forward") {
        let orca = URL(fileURLWithPath: "/Applications/Orca.app"), script = URL(fileURLWithPath: "/pet/orca-reveal.mjs")
        let shop = OrcaAgent(id: "r::/shop", worktree: "r::/shop", title: "", project: "")
        expect(revealCommand(shop, bot: "", orca: orca, script: script),
               orcaScript(script, in: orca) + ["r::/shop", ""])
    }
}

/// What the sidebar's script prints, run against a stand-in for Orca's CLI, and the calls it made; nil when it fails.
private func printed(refusing method: String = "") -> (output: String?, calls: Set<String>) {
    let cli = home.appendingPathComponent("sidebar-cli"), calls = home.appendingPathComponent("sidebar.jsonl").path
    try! FileManager.default.createDirectory(at: cli.appendingPathComponent("runtime/profile"),
                                             withIntermediateDirectories: true)
    try! """
        const { appendFileSync } = require('node:fs')
        const chat = { chatId: 'c1', liveSessionId: 'c2', title: 'Home', origin: 'home', closed: false, tab: true,
          live: 'idle', unread: true, lastActiveAt: 5, preview: 'long',
          running: [{ dispatchId: 'd', idle: false, state: 'running', title: 'long' }] }
        const answers = {
          'bots.list': { bots: [{ id: 'b1', folderWorkspaceId: 'f1', sidebarOrder: 3, createdAt: 7 }] },
          'bots.chatTree': { chats: [chat], workspaceChats: { w: 'c1' }, workspaceTasks: { k: { title: 't' } } },
          'bots.items.list': { items: [
            { chat: { id: 'c1' }, snoozedUntil: null }, { chat: { id: 'later' }, snoozedUntil: Date.now() + 60000 },
            { chat: { id: 'awake' }, snoozedUntil: 1 }, { snoozedUntil: null },
          ] },
        }
        exports.RuntimeClient = class {
          constructor(...args) { appendFileSync(process.env.CALLS, JSON.stringify(args) + '\\n') }
          async call(method, params) {
            appendFileSync(process.env.CALLS, JSON.stringify({ method, params }) + '\\n')
            if (method === process.env.REFUSED) throw new Error('refused')
            setInterval(() => {}, 1000)
            return { result: answers[method] }
          }
        }
        """.write(to: cli.appendingPathComponent("runtime/client.js"), atomically: true, encoding: .utf8)
    try! "exports.getDefaultUserDataPath = () => '/data'"
        .write(to: cli.appendingPathComponent("runtime/profile/metadata.js"), atomically: true, encoding: .utf8)
    try? FileManager.default.removeItem(atPath: calls)
    let script = URL(fileURLWithPath: #filePath + "/../../../Orca/orca-sidebar.mjs").standardized.path
    let output = run("/usr/bin/env", ["CALLS=\(calls)", "REFUSED=\(method)", "node", script, cli.path], timeout: 10)
    let lines = (try? String(contentsOfFile: calls, encoding: .utf8)) ?? ""
    return (output, Set(lines.split(separator: "\n").map(String.init)))
}

func sidebarScriptTests() {
    test("the script prints each bot's chats and what waits in Needs you, asking Orca to change nothing") {
        let (output, calls) = printed()
        let told = output.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [[String: Any]] }
        let home: [String: Any] = [
            "id": "c1", "liveId": "c2", "title": "Home", "origin": "home", "closed": false, "tab": true,
            "live": "idle", "unread": true, "lastActiveAt": 5,
            "running": [["dispatchId": "d", "idle": false, "state": "running"]],
        ]
        let wanted: [String: Any] = [
            "id": "b1", "order": 3, "created": 7, "home": "folder:f1", "workspaceChats": ["w": "c1"],
            "workspaceTasks": ["k": ["title": "t"]], "needs": ["c1", "awake", ""], "chats": [home],
        ]
        expect(told as NSArray?, [wanted] as NSArray)
        expect(calls, [
            #"["/data",null,null,null]"#, #"{"method":"bots.list","params":{}}"#,
            #"{"method":"bots.chatTree","params":{"botId":"b1"}}"#,
            #"{"method":"bots.items.list","params":{"botId":"b1","statuses":["needs_you"],"limit":100}}"#,
        ])
    }

    test("the script fails when Orca does not answer one of its questions") {
        for method in ["bots.list", "bots.chatTree", "bots.items.list"] {
            expect(printed(refusing: method).output, nil, method)
        }
    }
}
