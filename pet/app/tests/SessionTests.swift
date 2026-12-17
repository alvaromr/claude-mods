// The tests of the sessions: which tab each is in, how they are read, which are alive and where they live.

import AppKit

func groupTests() {
    test("a session waits until it has been idle long enough, or the person has seen it") {
        expect(session(.busy).group(at: now), .working)
        expect(session(.idle).group(at: now), .waiting)
        expect(session(.idle, minutesAgo: 29).group(at: now), .waiting)
        expect(session(.idle, minutesAgo: 31).group(at: now), .inactive)
        expect(session(.idle, isSeen: true).group(at: now), .inactive)
    }

    test("a blocked session waits however long ago it stopped, seen or not") {
        expect(session(.blocked, minutesAgo: 600).group(at: now), .waiting)
        expect(session(.blocked, isSeen: true).group(at: now), .waiting)
    }

    test("what a blocked session waits on is said in Spanish where it is known") {
        expect(reason(""), "te necesita")
        expect(reason("input needed"), "espera tu respuesta")
        expect(reason("dialog open"), "tiene un diálogo abierto")
        expect(reason("sandbox request"), "pide acceso de red")
        expect(reason("goal proposal"), "propone un objetivo")
        expect(reason("approve Bash: ls"), "aprobar Bash: ls")
        expect(reason("something new"), "something new")
    }

    test("a session has one mark, the first that fits, and those that go on by themselves keep it at work") {
        func marked(_ phase: Phase, _ change: (inout Session) -> Void) -> Mark? {
            var marked = session(phase)
            change(&marked)
            return Mark.of(marked)
        }
        expect(marked(.idle) { _ in }, nil)
        expect(marked(.blocked) { $0.isScheduled = true }, .blocked, "blocked with a task to run:")
        expect(marked(.idle) { $0.runningAgents = 1 }, .agents, "one subagent at work:")
        expect(marked(.idle) { $0.failure = "Rate limited" }, .failed)
        expect(marked(.busy) { $0.failure = "Rate limited" }, nil, "an error of a turn it has gone on from:")
        expect(Mark.allCases.filter(\.goesOnByItself), [.scheduled, .command, .agents])
        let losses = [nil, Text.lossScheduled, Text.lossCommand, Text.lossAgents, nil, Text.lossServer]
        expect(Mark.allCases.map(\.loss), losses)
    }

    test("how long ago is said in short, and as now within the minute") {
        expect(ago(now.addingTimeInterval(-59), from: now), "ahora")
        expect(ago(now.addingTimeInterval(-5 * 60), from: now), "hace 5 min")
        expect(ago(now.addingTimeInterval(-3 * 3600), from: now), "hace 3 h")
    }
}

func workTests() {
    test("a session with a shell in the background tells its server, though its transcript's end does not") {
        var shelled = session(.idle)
        shelled.hasShell = true
        let plain = Session(pid: 2, id: "plain", name: "", project: "", phase: .idle, reason: "", desktopID: "",
                            updated: now)
        var asked: [[Int32]] = []
        let told = withWork([shelled, plain], from: Transcripts()) { pids in
            asked.append(pids)
            return [1: Servers(commands: 1, ports: [5173])]
        }
        expect(asked, [[1]], "only the one with a shell is looked into:")
        expect(told.first?.ports, [5173])
        expect(told.first.flatMap(Mark.of), .server)
        expect(told.first?.phase, .idle, "a server does not keep it at work:")
    }

    test("a session done with its turn that goes on by itself is at work, told apart from one in its turn") {
        write(["type": "user", "toolUseResult": ["id": "a", "humanSchedule": "Every 2 minutes", "recurring": true]],
              to: ".claude/projects/project/alone.jsonl")
        func told(_ phase: Phase) -> Session? {
            let alone = Session(pid: 1, id: "alone", name: "", project: "", phase: phase, reason: "", desktopID: "",
                                updated: now)
            return withWork([alone], from: Transcripts()) { _ in [:] }.first
        }
        expect(told(.idle)?.phase, .busy)
        expect(told(.idle)?.isOnItsOwn, true)
        expect(told(.busy)?.isOnItsOwn, false)
    }
}

func liveSessionTests() {
    test("the live sessions are read from Claude Code's registry, the blocked first, then the latest") {
        let pid = Int(getpid()), ms = now.timeIntervalSince1970 * 1000
        write([
            // the status's own time, not the file's, says how recent the session is
            "pid": pid, "sessionId": "a", "name": "older", "cwd": "/work/app", "status": "idle",
            "statusUpdatedAt": ms - 5000, "updatedAt": ms - 20_000,
        ], to: ".claude/sessions/1.json")
        write([
            "pid": pid, "sessionId": "b", "cwd": "/work/site", "status": "busy", "updatedAt": ms,
            "hostSessionId": "local_abc",
        ], to: ".claude/sessions/2.json")
        write([
            "pid": pid, "sessionId": "c", "name": "stuck", "cwd": "/work/app", "status": "waiting",
            "waitingFor": "input needed", "statusUpdatedAt": ms - 9000,
        ], to: ".claude/sessions/3.json")
        write([
            "pid": pid, "sessionId": "d", "name": "in a shell", "cwd": "/work/app", "status": "shell",
            "statusUpdatedAt": ms - 7000,
        ], to: ".claude/sessions/4.json")
        // one whose process is gone, and a file that is not a session's
        write([["pid": 99_999_999, "sessionId": "e", "status": "idle"]], to: ".claude/sessions/5.json")
        write([["pid": pid, "sessionId": "f", "status": "idle"]], to: ".claude/sessions/6.key")
        // pids that are no process's: none, or beyond what a pid can be, which must not crash the pet
        for (file, bad) in [(8, 0), (9, -5), (10, 5_000_000_000), (11, Int(Int32.max) + 1)] {
            write([["pid": bad, "sessionId": "bad", "status": "idle"]], to: ".claude/sessions/\(file).json")
        }

        let sessions = liveSessions()
        expect(sessions.map(\.id), ["c", "b", "a", "d"])
        expect(sessions.map(\.phase), [.blocked, .busy, .idle, .idle])
        expect(sessions.map(\.name), ["stuck", "site", "older", "in a shell"])
        expect(sessions.map(\.project), ["app", "site", "app", "app"])
        expect(sessions.map(\.reason), ["espera tu respuesta", "", "", ""])
        expect(sessions.map(\.desktopID), ["", "local_abc", "", ""])
        expect(sessions.map(\.isSeen), [false, false, false, false])
        expect(sessions.map(\.hasShell), [false, false, false, true])
    }

    test("a session is running while its process is the one that started when Claude Code says") {
        func running(started: String) -> Bool {
            isRunning(Session(pid: getpid(), id: "", name: "", project: "", phase: .idle, reason: "", desktopID: "",
                              updated: now, started: started))
        }
        let started = run("/usr/bin/env", ["TZ=UTC", "LC_ALL=C", "/bin/ps", "-o", "lstart=", "-p", String(getpid())])!
            .trimmingCharacters(in: .whitespacesAndNewlines)
        expect(running(started: started), true)
        // another process that was given its pid, and one Claude Code tells no start of
        expect(running(started: "Thu Jan  1 00:00:00 1970"), false)
        expect(running(started: ""), false)
        write([["pid": Int(getpid()), "sessionId": "g", "status": "idle", "procStart": started]],
              to: ".claude/sessions/7.json")
        expect(liveSessions().first { $0.id == "g" }.map(isRunning), true)
    }
}

func projectTests() {
    test("a session in a git worktree is of the project the worktree was made from, as git says it") {
        let root = home.appendingPathComponent("repos").path
        let git = { (arguments: [String]) in
            _ = run("/usr/bin/git", ["-c", "user.name=pet", "-c", "user.email=pet@example.com"] + arguments)
        }
        git(["init", "-q", "\(root)/shop"])
        git(["-C", "\(root)/shop", "commit", "-q", "--allow-empty", "-m", "start"])
        git(["-C", "\(root)/shop", "worktree", "add", "-q", "\(root)/elsewhere/kelpie"])
        try! FileManager.default.createDirectory(atPath: "\(root)/elsewhere/kelpie/src",
                                                 withIntermediateDirectories: true)
        expect(project(of: "\(root)/elsewhere/kelpie"), "shop", "a worktree:")
        expect(project(of: "\(root)/elsewhere/kelpie/src"), "shop", "a folder in a worktree:")
        expect(project(of: "\(root)/shop"), "shop", "the checkout itself:")
        try! FileManager.default.createDirectory(atPath: "\(root)/shop/docs", withIntermediateDirectories: true)
        expect(project(of: "\(root)/shop/docs"), "docs", "a folder in the checkout, by its own name as ever:")
        // a session there with no name of its own is called by the project too
        write([["pid": Int(getpid()), "sessionId": "worktree", "cwd": "\(root)/elsewhere/kelpie", "status": "idle"]],
              to: ".claude/sessions/15.json")
        let listed = liveSessions().first { $0.id == "worktree" }
        expect(listed?.project, "shop", "its session's project:")
        expect(listed?.name, "shop", "its session's name:")
        try! FileManager.default.removeItem(at: home.appendingPathComponent(".claude/sessions/15.json"))
        git(["clone", "-q", "--bare", "\(root)/shop", "\(root)/store.git"])
        git(["-C", "\(root)/store.git", "worktree", "add", "-q", "\(root)/elsewhere/crinoid"])
        expect(project(of: "\(root)/elsewhere/crinoid"), "store", "a worktree of a bare repository:")
        expect(project(of: "/work/app"), "app", "a folder that is no repository's:")
        // none is the folder the pet runs in, the tests' own worktree, by its own name: git is not asked of it
        expect(project(of: ""), "here", "no folder:")
        // the answer stays with the folder, which the pet asks of again every second
        try! FileManager.default.removeItem(atPath: "\(root)/elsewhere")
        expect(project(of: "\(root)/elsewhere/kelpie"), "shop", "asked again:")
    }
}

func sessionFileTests() {
    test("a file left by a session whose pid another process has since been given is no live session") {
        let pid = Int(getpid())
        write([["pid": pid, "sessionId": "reused", "status": "busy", "procStart": "Thu Jan  1 00:00:00 1970"]],
              to: ".claude/sessions/12.json")
        expect(liveSessions().contains { $0.id == "reused" }, false)
        // the same for a pid `ps` has not been asked of yet
        let other = Process()
        other.executableURL = URL(fileURLWithPath: "/bin/sleep")
        other.arguments = ["30"]
        try! other.run()
        let fresh: [String: Any] = ["pid": Int(other.processIdentifier), "sessionId": "fresh", "status": "busy"]
        write(fresh.merging(["procStart": "Thu Jan  1 00:00:00 1970"]) { $1 }, to: ".claude/sessions/14.json")
        expect(liveSessions().contains { $0.id == "fresh" }, false, "asked for the first time:")
        other.terminate()
        try! FileManager.default.removeItem(at: home.appendingPathComponent(".claude/sessions/14.json"))
        // no start to tell them apart by, and the pid alive, is as it has always been
        write([["pid": pid, "sessionId": "reused", "status": "busy"]], to: ".claude/sessions/12.json")
        expect(liveSessions().contains { $0.id == "reused" }, true)
        try! FileManager.default.removeItem(at: home.appendingPathComponent(".claude/sessions/12.json"))
    }

    test("a session file unreadable for a moment keeps its session for a few seconds, no more") {
        let file = ".claude/sessions/13.json"
        func listed(at later: TimeInterval) -> Bool {
            liveSessions(at: now.addingTimeInterval(later)).contains { $0.id == "moment" }
        }
        write([["pid": Int(getpid()), "sessionId": "moment", "status": "idle"]], to: file)
        expect(listed(at: 0), true)
        // as it is when half written, or replaced
        try! "{\"pid\": ".write(to: home.appendingPathComponent(file), atomically: true, encoding: .utf8)
        expect(listed(at: 5), true, "half written, at once:")
        expect(listed(at: 11), false, "half written, for good:")
        write([["pid": Int(getpid()), "sessionId": "moment", "status": "idle"]], to: file)
        expect(listed(at: 20), true)
        // a file that is gone is a session that ended, with no wait
        try! FileManager.default.removeItem(at: home.appendingPathComponent(file))
        expect(listed(at: 21), false, "gone:")
    }
}

func processTests() {
    test("a session can be ended when its process is the one Claude Code wrote of, or else is Claude Code") {
        expect(isClaude(command: "claude\n"), true)
        expect(isClaude(command: "/Users/me/.local/bin/claude\n"), true)
        expect(isClaude(command: "/Users/me/.local/bin/claude-pet"), false)
        expect(isClaude(command: "/bin/zsh"), false)
        expect(isClaude(command: ""), false)
        func endable(started: String, pid: Int32 = getpid()) -> Bool {
            isEndable(Session(pid: pid, id: "", name: "", project: "", phase: .idle, reason: "", desktopID: "",
                              updated: now, started: started))
        }
        let started = processStart(of: getpid())!
        expect(endable(started: started), true)
        expect(endable(started: "Thu Jan  1 00:00:00 1970"), false)
        // told no start: the process is no claude here, and none at all is not one either
        expect(endable(started: ""), false)
        expect(endable(started: "", pid: 99_999_999), false)
    }

    test("a session of the Claude desktop app is opened there, by the id the app gives it") {
        expect(place(of: session(.idle, desktopID: "local_f61c0690-f9ed")), .desktop("local_f61c0690-f9ed"))
        // an id of another shape is not put in the app's link
        expect(place(of: session(.idle, desktopID: "local_f6&x=1")) == .desktop("local_f6&x=1"), false)
        expect(Place.desktopLink("local_f6")?.absoluteString, "claude://code/continue?session=local_f6")
    }

    test("a place that could not be found out is none, to be asked again, and not a place with no window") {
        // a process `ps` knows nothing of
        expect(place(of: Session(pid: 99_999_999, id: "", name: "", project: "", phase: .idle, reason: "",
                                 desktopID: "", updated: now)), nil)
    }
}

func programTests() {
    test("a program that does not end in time is stopped, and says so once") {
        var told: [String] = []
        report = { told.append($0) }
        let began = Date()
        // no time at all: a program that has not ended by the time it is asked is stopped
        expect(run("/bin/sleep", ["30"], timeout: 0), nil)
        expect(Date().timeIntervalSince(began) < 5, true, "it waited no longer:")
        expect(told.count, 1, "lines told")
        expect(told.first?.contains("took more than") ?? false, true, told.first ?? "nothing told")
        expect(run("/bin/echo", ["hi"]), "hi\n")
        report = { NSLog("%@", $0) }
    }

    test("a program that fails gives nothing and says why, once; one whose status is allowed says nothing") {
        var told: [String] = []
        report = { told.append($0) }
        let failing = ["-c", "echo printed; echo 'the cause' >&2; exit 3"]
        expect(run("/bin/sh", failing), nil)
        expect(run("/bin/sh", failing), nil)
        expect(told, ["running /bin/sh failed: it ended with status 3: the cause"])
        expect(run("/bin/sh", ["-c", "echo printed; echo 'no cause' >&2; exit 1"], allowing: [0, 1]), "printed\n")
        expect(told.count, 1, "lines told")
        report = { NSLog("%@", $0) }
    }

    test("the pet's Salir leaves its word next to the app, where the launcher looks") {
        expect(quitMark(app: URL(fileURLWithPath: "/a/claude-pet/Pet.app")).path, "/a/claude-pet/quit")
    }

    test("a row can be pressed when it has a place to go, and seen when it waits unblocked") {
        func row(_ session: Session, _ place: Place) -> Row {
            .session(session, ago: "ahora", place: place, message: "", icon: nil)
        }
        expect(Row.note("nothing").isPressable, false)
        expect(Row.note("nothing").isDismissible, false)
        expect(row(session(.idle), .nowhere).isPressable, false)
        expect(row(session(.idle), .desktop("local_1")).isPressable, true)
        expect(row(session(.idle), .nowhere).isDismissible, true)
        expect(row(session(.idle, minutesAgo: 31), .nowhere).isDismissible, false)
        expect(row(session(.idle, isSeen: true), .nowhere).isDismissible, false)
        expect(row(session(.blocked), .nowhere).isDismissible, false)
        expect(row(session(.busy), .nowhere).isDismissible, false)
    }
}
