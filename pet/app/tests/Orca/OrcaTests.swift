// The tests of Orca as a host: its terminals, chats and bots, its icons, and what it adds to the pet's windows.

import AppKit

func orcaSuite() {
    orcaWindowTests()
    orcaTests()
    orcaChatTests()
    orcaLeftTests()
    orcaOpenTests()
    orcaRevealTests()
    botTests()
    botRoleTests()
    botTeamTests()
    botKeptTests()
    botKeptAskingTests()
    orcaAskingTests()
    sidebarRuleTests()
    sidebarChatTests()
    sidebarWorkspaceTests()
    sidebarScriptTests()
    botPictureTests()
    orcaLettersTests()
}

/// Every text in the view, whatever draws it.
private func texts(in view: NSView) -> [String] {
    let own = (view as? NSTextField)?.stringValue ?? (view as? NSButton)?.title
    return (own.map { [$0] } ?? []) + view.subviews.flatMap(texts(in:))
}

func orcaWindowTests() {
    test("Ajustes and Ayuda tell of Orca where it is installed, and name it nowhere where it is not") {
        func told() -> [String] {
            [makeSettingsWindow(target: Controller()), makeHelpWindow()].flatMap { texts(in: $0.contentView!) }
        }
        let with = told()
        for text in [
            Text.orcaIcons, Text.placeOrcaHelp, Text.placeOrcaChatHelp, Text.placeBotHelp, Text.botRowHelp,
            Text.botAgentHelp, Text.botTabHelp, Text.placeWorkspaceHelp, Text.bubbleHelp(hosts: ["Orca"]),
        ] + OrcaBotSetting.allCases.map(\.setting.title) {
            expect(with.contains(text), true, text)
        }
        expect(Settings.defaults["orcaIcons"] as? Bool, false)
        let registered = hosts
        expect(Orca.ifInstalled(at: URL(fileURLWithPath: "/Applications/Orca.app")).map(\.name), ["Orca"])
        hosts = Orca.ifInstalled(at: nil)
        defer { hosts = registered }
        let without = told()
        expect(without.filter { $0.localizedCaseInsensitiveContains("orca") }, [])
        expect(without.contains(Text.bubbleHelp(hosts: [])), true, "the rest of the help:")
        expect(Settings.defaults.keys.filter { $0.localizedCaseInsensitiveContains("orca") }, [])
    }
}

func botTests() {
    test("an Orca bot's chat goes by the bot's name, and is opened in Orca, by the bot's id") {
        let pid = Int(getpid()), folder = home.appendingPathComponent("bots/clownfish").path
        write(["id": "b0b1b2b3-1234", "name": "Marlin", "agent": "claude"], to: "bots/clownfish/bot.json")
        write(["id": "../../x", "name": "Bad"], to: "bots/bad/bot.json")
        write([
            "pid": pid, "sessionId": "bot", "name": "Home", "cwd": folder, "entrypoint": "orca", "status": "idle",
        ], to: ".claude/sessions/20.json")
        // a folder that holds a bot.json, worked in from a terminal, and a bot whose id no link can take
        write(["pid": pid, "sessionId": "term", "cwd": folder, "entrypoint": "cli", "status": "idle"],
              to: ".claude/sessions/21.json")
        write([
            "pid": pid, "sessionId": "bad", "cwd": home.appendingPathComponent("bots/bad").path,
            "entrypoint": "orca", "status": "idle",
        ], to: ".claude/sessions/22.json")
        let sessions = Dictionary(liveSessions().map { ($0.id, $0) }) { first, _ in first }
        expect(sessions["bot"]?.project, "Marlin")
        expect(sessions["bot"]?.name, "Home")
        expect(sessions["term"]?.project, "clownfish")
        expect(sessions["bad"]?.project, "bad")
        let orca = Orca(), inBot = Orca.place(.bot, "b0b1b2b3-1234")
        func found(_ id: String) -> HostedPlace? {
            sessions[id].flatMap { orca.place(of: $0, environment: "123 claude TERM=xterm") }
        }
        expect(found("bot"), inBot)
        expect(found("term"), nil)
        expect(found("bad"), nil)
        expect(sessions["bot"].flatMap(place(of:)), .hosted(inBot))
        expect(Place.hosted(inBot).appName, "Orca")
        expect(orca.opening(session(.idle), at: inBot), .link(URL(string: "orca://bot/b0b1b2b3-1234")!))
        for file in ["20", "21", "22"] {
            try? FileManager.default.removeItem(at: home.appendingPathComponent(".claude/sessions/\(file).json"))
        }
    }
}

func orcaChatTests() {
    test("an Orca chat is known by the id Orca exports to it, and found in Orca's workspaces") {
        let environment = "123 ?? S claude TERM=xterm ORCA_TERMINAL_HANDLE=structworker_aa-7f "
            + "ORCA_AGENT_SESSION_ID=c0c1c2c3-5678 HOME=/Users/me"
        expect(orcaChatID(in: environment), "c0c1c2c3-5678")
        expect(orcaChatID(in: "123 claude ORCA_AGENT_SESSION_ID=../x HOME=/"), nil, "an id Orca's CLI cannot take")
        expect(orcaChatID(in: "123 claude TERM=xterm"), nil)
        // a chat worker's handle is no terminal's, which Orca's CLI switches to
        expect(orcaHandle(in: environment), nil)
        expect(orcaHandle(in: "123 claude TERM=xterm ORCA_TERMINAL_HANDLE=term_1f-a2 HOME=/Users/me"), "term_1f-a2")
        expect(orcaHandle(in: "123 claude TERM=xterm HOME=/Users/me"), nil)

        func titled(_ names: [String: Any], address: String = "orca_session_id:w1") -> [String: Any] {
            names.merging(["address": address, "paneKey": "structured-agent-session-w1:l1"]) { $1 }
        }
        let worktrees: [[String: Any]] = [
            [
                "worktreeId": "r1::/work/ondine", "repo": "shop", "displayName": "Improve the cart",
                "agents": [titled(["displayName": "", "taskTitle": "Fix the cart", "conversationName": "Context:"])],
            ],
            // a bot's chat is in a folder workspace, of no repo
            [
                "worktreeId": "folder:f1", "repo": "Bots", "displayName": "Nemo",
                "agents": [titled(["conversationName": "Nemo"], address: "orca_session_id:b1")],
            ],
            // the same chat open in a second place, a terminal, and one that is in neither
            [
                "worktreeId": "r1::/work", "repo": "shop",
                "agents": [
                    titled(["conversationName": "again"]), titled([:], address: "term_1"), ["taskTitle": "nowhere"],
                ],
            ],
        ]
        expect(orcaAgents(in: worktrees), [
            "w1": OrcaAgent(id: "w1", worktree: "r1::/work/ondine", title: "Fix the cart", project: "shop"),
            "b1": OrcaAgent(id: "b1", worktree: "folder:f1", title: "Nemo", project: "Nemo"),
            "term_1": OrcaAgent(id: "term_1", worktree: "r1::/work", title: "", project: "shop"),
        ])
    }

    test("an Orca chat's session goes by Orca's title and project, and keeps its own where Orca gives none") {
        let own = session(.idle)
        func named(_ title: String, _ project: String) -> Session {
            own.named(by: OrcaAgent(id: "c", worktree: "w", title: title, project: project))
        }
        expect(named("pet: Orca chats", "mods").name, "pet: Orca chats")
        expect(named("pet: Orca chats", "mods").project, "mods")
        expect(named("", "mods").name, "name")
        expect(named("", "mods").project, "mods")
        expect(named("pet: Orca chats", "").name, "pet: Orca chats")
        expect(named("pet: Orca chats", "").project, "project")
        // a bot's chat, which Orca titles by the bot's name, its project
        expect(named("Nemo", "Nemo").name, "name")
        expect(named("Nemo", "Nemo").project, "Nemo")
        expect(own.named(by: nil), own, "a chat Orca does not list")
    }
}

func orcaLeftTests() {
    test("an Orca chat whose folder is gone, a finished worker's, is left out; any other session stays") {
        let orca = Orca()
        var worker = session(.idle)
        worker.cwd = home.appendingPathComponent("removed-worktree").path
        expect(orca.hasLeft(worker, at: Orca.place(.chat, "c")), true, "a chat in a folder that is gone")
        expect(orca.hasLeft(worker, at: Orca.place(.terminal, "term_t")), false, "a terminal tab, which still opens")
        expect(orca.hasLeft(worker, at: Orca.place(.bot, "b")), false, "a bot's chat")
        worker.cwd = home.path
        expect(orca.hasLeft(worker, at: Orca.place(.chat, "c")), false, "a chat whose folder is there")
        worker.cwd = ""
        expect(orca.hasLeft(worker, at: Orca.place(.chat, "c")), false, "a chat that tells no folder")
    }
}

func orcaOpenTests() {
    test("an Orca chat's row opens its tab in Orca, rather than the bot whose chat it may be") {
        // a process Orca runs as a chat; node, as `ps` shows no environment of the system's own programs
        let chat = Process()
        chat.executableURL = URL(fileURLWithPath: run("/usr/bin/which", ["node"])!
            .trimmingCharacters(in: .whitespacesAndNewlines))
        chat.arguments = ["-e", "setTimeout(() => {}, 30000)"]
        chat.environment = ["ORCA_AGENT_SESSION_ID": "c0c1c2c3-5678"]
        try! chat.run()
        defer { chat.terminate() }
        let session = Session(pid: chat.processIdentifier, id: "chat", name: "", project: "",
                              cwd: home.appendingPathComponent("bots/clownfish").path, phase: .idle, reason: "",
                              desktopID: "", updated: now, entrypoint: "orca")
        write(["id": "b0b1b2b3-1234", "name": "Marlin", "agent": "claude"], to: "bots/clownfish/bot.json")
        expect(place(of: session), .hosted(Orca.place(.chat, "c0c1c2c3-5678")))
        expect(Orca().opening(session, at: Orca.place(.chat, "c0c1c2c3-5678")), nil, "one Orca does not list")
    }

    test("Orca tells what is in front of the person for its terminals alone") {
        let orca = Orca(), terminal = Orca.place(.terminal, "term_1")
        expect(orca.isShowing([terminal, Orca.place(.chat, "c")]), false)
        expect(orca.isShowing([HostedPlace(host: "other", kind: "terminal", id: "term_1")]), false)
    }

    test("Orca's own Node brings a chat's tab forward, by the script that asks Orca's runtime for it") {
        let chat = OrcaAgent(id: "c1", worktree: "r1::/work", title: "", project: "")
        let orca = URL(fileURLWithPath: "/Applications/Orca.app"), script = URL(fileURLWithPath: "/pet/orca-reveal.mjs")
        let command = [
            "ELECTRON_RUN_AS_NODE=1", "/Applications/Orca.app/Contents/MacOS/Orca", "/pet/orca-reveal.mjs",
            "/Applications/Orca.app/Contents/Resources/app.asar.unpacked/out/cli", "r1::/work", "c1",
        ]
        expect(revealCommand(chat, bot: "", orca: orca, script: script), command)
        expect(revealCommand(chat, bot: "b1", orca: orca, script: script), command + ["b1"], "a bot's chat:")
    }
}

/// Where the stand-ins the reveal script runs against are: Orca's CLI, a folder with `open`, the calls
/// they write down and the workspace Orca shows.
private let standIns = (
    cli: home.appendingPathComponent("orca-cli"), stubs: home.appendingPathComponent("orca-stubs"),
    calls: home.appendingPathComponent("reveal.jsonl").path, shown: home.appendingPathComponent("shown").path
)

/// A stand-in for Orca's CLI, whose runtime client writes down what it was asked, and shows the
/// workspace it is told to, a moment later, when Orca obeys; and one for `open`, which opens a bot's
/// link as Orca does.
private func writeStandIns() {
    let (cli, stubs) = (standIns.cli, standIns.stubs)
    for folder in [cli.appendingPathComponent("runtime/profile"), stubs] {
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    try! """
        const { appendFileSync, readFileSync, writeFileSync } = require('node:fs')
        const { CALLS, SHOWN, OBEYED, REFUSED } = process.env
        const call = value => appendFileSync(CALLS, JSON.stringify(value) + '\\n')
        let showing = null
        exports.RuntimeClient = class {
          constructor(...args) { call(args) }
          async call(method, params) {
            call({ method, params })
            if (method === 'worktree.ps') {
              if (showing && Date.now() >= showing.at) writeFileSync(SHOWN, showing.worktree)
              const shown = readFileSync(SHOWN, 'utf8')
              const worktrees = ['r1::/other', 'r1::/work', 'folder:f1']
              return { result: { worktrees: worktrees.map(id => ({ worktreeId: id, isActive: id === shown })) } }
            }
            if (method === 'worktree.activate' && OBEYED === '1') {
              showing = { worktree: params.worktree.slice(3), at: Date.now() + 300 }
            }
            if (method === 'session.tabs.activate' && REFUSED === '1') throw new Error('tab_not_found')
            return { result: {} }
          }
        }
        """.write(to: cli.appendingPathComponent("runtime/client.js"), atomically: true, encoding: .utf8)
    try! "exports.getDefaultUserDataPath = () => '/data'"
        .write(to: cli.appendingPathComponent("runtime/profile/metadata.js"), atomically: true, encoding: .utf8)
    try! """
        #!/bin/sh
        printf '"open %s"\\n' "$1" >>"$CALLS"
        [ "$OBEYED" != 1 ] || printf folder:f1 >"$SHOWN"
        """.write(to: stubs.appendingPathComponent("open"), atomically: true, encoding: .utf8)
    _ = run("/bin/chmod", ["+x", stubs.appendingPathComponent("open").path])
}

/// Whether the reveal script took the person to the chat of the workspace, with Orca showing the
/// other, and the calls it made, each on a line: the client's arguments first. A deadline, in
/// milliseconds, replaces the 3 s the script waits for Orca to show the workspace.
private func reveal(_ worktree: String, chat: String = "c1", bot: String = "", showing: String, obeyed: Bool = true,
                    refused: Bool = false, deadline: String? = nil) -> (taken: Bool, calls: [String]) {
    let script = URL(fileURLWithPath: #filePath + "/../../../Orca/orca-reveal.mjs").standardized.path
    try? FileManager.default.removeItem(atPath: standIns.calls)
    try! showing.write(toFile: standIns.shown, atomically: true, encoding: .utf8)
    let path = standIns.stubs.path + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "")
    let taken = run("/usr/bin/env", [
        "PATH=\(path)", "CALLS=\(standIns.calls)", "SHOWN=\(standIns.shown)", "OBEYED=\(obeyed ? 1 : 0)",
        "REFUSED=\(refused ? 1 : 0)", "node", script, standIns.cli.path, worktree, chat,
    ] + (deadline.map { [bot, $0] } ?? (bot.isEmpty ? [] : [bot])), timeout: 10) != nil
    let lines = (try? String(contentsOfFile: standIns.calls, encoding: .utf8)) ?? ""
    return (taken, lines.split(separator: "\n").map(String.init))
}

func orcaRevealTests() {
    writeStandIns()
    let client = #"["/data",null,null,null]"#, asked = #"{"method":"worktree.ps","params":{}}"#
    func activated(_ worktree: String) -> String {
        #"{"method":"session.tabs.activate","params":{"worktree":"id:\#(worktree)","tabId":"agent-session:c1","#
            + #""navigation":"host","intent":"user"}}"#
    }

    test("the script activates the chat's tab in the workspace Orca shows, and fails when Orca does not take it") {
        let shownAlready = reveal("r1::/work", showing: "r1::/work")
        expect(shownAlready.taken, true, "taken:")
        expect(shownAlready.calls, [client, asked, activated("r1::/work")])
        expect(reveal("r1::/work", showing: "r1::/work", refused: true).taken, false, "refused:")
    }

    test("the script shows a repo's workspace first, waits for Orca to show it, and fails when it does not") {
        let other = reveal("r1::/work", showing: "r1::/other")
        expect(other.taken, true, "taken:")
        expect(other.calls.filter { $0 != asked }, [
            client, #"{"method":"worktree.activate","params":{"worktree":"id:r1::/work","navigation":"host"}}"#,
            activated("r1::/work"),
        ])
        expect(other.calls.dropFirst().first, asked, "asked first:")
        let began = Date()
        let unshown = reveal("r1::/work", showing: "r1::/other", obeyed: false, deadline: "100")
        expect(unshown.taken, false, "not shown:")
        expect(unshown.calls.contains(activated("r1::/work")), false, "a tab activated where Orca does not show it:")
        expect(Date().timeIntervalSince(began) < 2, true, "it gave up waiting at its deadline:")
        expect(reveal("r1::/work", showing: "r1::/other", deadline: "100").taken, false, "shown after the deadline:")
    }

    test("the script shows a workspace alone where it is told no chat") {
        let work = reveal("r1::/work", chat: "", showing: "r1::/other")
        expect(work.taken, true, "taken:")
        expect(work.calls.filter { $0 != asked }, [
            client, #"{"method":"worktree.activate","params":{"worktree":"id:r1::/work","navigation":"host"}}"#,
        ])
    }

    test("the script fails, asking Orca nothing, for a deadline that is no number of milliseconds") {
        let soon = reveal("r1::/work", showing: "r1::/work", deadline: "soon")
        expect(soon.taken, false, "taken:")
        expect(soon.calls, [])
    }

    test("the script shows a bot's folder by the bot's link, and fails for a folder no bot has") {
        let bot = reveal("folder:f1", bot: "b1", showing: "r1::/other")
        expect(bot.taken, true, "taken:")
        expect(bot.calls, [client, asked, #""open orca://bot/b1""#, asked, activated("folder:f1")])
        let folder = reveal("folder:f1", showing: "r1::/other")
        expect(folder.taken, false, "a folder no bot has:")
        expect(folder.calls, [client, asked])
        expect(reveal("folder:f1", showing: "folder:f1").taken, true, "a folder Orca shows:")
    }
}

func orcaTests() {
    test("the Orca terminals in front are the picked pane of the picked tab, in the workspace shown") {
        func pane(_ handle: String, _ leaf: String) -> [String: Any] {
            ["type": "terminal", "handle": handle, "leafId": leaf]
        }
        func tab(_ id: String, leaf: String, _ panes: Any) -> [String: Any] {
            ["tabId": id, "activeLeafId": leaf, "panes": panes]
        }
        func group(active: String, _ tabs: [[String: Any]]) -> [String: Any] {
            ["type": "group", "activeTabId": active, "tabs": tabs]
        }
        let worktrees: [[String: Any]] = [
            ["worktreeId": "w1", "isActive": false], ["worktreeId": "w2", "isActive": true],
        ]
        let split: [String: Any] = [
            "type": "split",
            "children": [
                // two panes split in the tab picked, the one picked counts
                group(active: "t2", [
                    tab("t2", leaf: "l3", ["type": "split", "children": [pane("beside", "l2"), pane("front", "l3")]]),
                    tab("t3", leaf: "l4", pane("other tab", "l4")),
                ]),
                // a second group of the split shows its own picked tab
                group(active: "t4", [tab("t4", leaf: "l5", pane("second group", "l5"))]),
            ],
        ]
        let layouts: [[String: Any]] = [
            ["worktreeId": "w1", "root": group(active: "t1", [tab("t1", leaf: "l1", pane("hidden", "l1"))])],
            ["worktreeId": "w2", "root": split],
        ]

        expect(focusedHandles(worktrees: worktrees, layouts: layouts), ["front", "second group"])
        expect(focusedHandles(worktrees: [], layouts: layouts), [])
    }

    test("a folder is of the deepest Orca worktree it is in, and of none it only starts like") {
        let folders = ["/home", "/home/app", "/home/app/.claude/worktrees/agent-1"]
        expect(orcaFolder(of: "/home/app", among: folders), "/home/app")
        expect(orcaFolder(of: "/home/app/src", among: folders), "/home/app")
        expect(orcaFolder(of: "/home/app/.claude/worktrees/agent-1/src", among: folders),
               "/home/app/.claude/worktrees/agent-1")
        expect(orcaFolder(of: "/home/apple", among: folders), "/home")
        expect(orcaFolder(of: "/elsewhere", among: folders), nil)
    }

    test("the lucide drawings are read from Orca's script, as SVG elements without React's keys") {
        let script = "x=1,et=A(`gauge`,[[`path`,{d:`m12 14 4-4`,key:`9kzdfg`}],"
            + "[`circle`,{cx:`6`,cy:`6`,r:`3`,key:`a`}]]),"
            + "$e=A(`folder`,[[`path`,{d:`M20 20a2`,key:`b`}]]);u=[{name:`Gauge`,label:O(`k.1`,`Metrics`),icon:et},"
            + "{name:`Folder`,label:O(`k.2`,`Folder`),icon:$e},{name:`Gone`,label:O(`k.3`,`Gone`),icon:zz}]"
        expect(lucideDrawings(in: script), [
            "Gauge": #"<path d="m12 14 4-4"/><circle cx="6" cy="6" r="3"/>"#,
            "Folder": #"<path d="M20 20a2"/>"#,
        ])
    }
}
