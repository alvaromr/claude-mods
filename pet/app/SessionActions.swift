// What pressing a session's row or its Cerrar sesión item does: going to the session, or ending it.

import AppKit

extension Controller {
    /// Where the session lives, as far as is known yet.
    func knownPlace(of session: Session) -> Place {
        session.kept.map(Place.hosted) ?? places[session.pid]?.place ?? .nowhere
    }

    /// Whether the person already has every one of those sessions in front of them, so the bubble
    /// has nothing to tell them. Known of a place in a host alone: of another app's window, only
    /// that it is at the front, not which of its tabs.
    func isInFront(_ pids: [Int32]) -> Bool {
        let hosted = pids.compactMap { places[$0]?.place.hosted }
        guard let host = hosted.first?.app, hosted.count == pids.count else { return false }
        return host.isShowing(hosted)
    }

    /// Takes the person to the session, wherever it lives.
    func open(_ session: Session) {
        switch knownPlace(of: session) {
        case .hosted(let place):
            guard show(session, at: place) else { return refuse(session) }
        case .desktop(let id):
            guard let url = Place.desktopLink(id), NSWorkspace.shared.open(url) else { return refuse(session) }
        case .app(let pid):
            guard NSRunningApplication(processIdentifier: pid)?.activate() == true else { return refuse(session) }
        case .nowhere:
            return
        }
        opened(isWaiting: session.group(at: Date()) == .waiting)
    }

    /// Takes the person to the team, for one whose row stands for no one chat of its.
    func open(_ team: Team) {
        guard let link = team.link, NSWorkspace.shared.open(link) else { return NSSound.beep() }
        opened(isWaiting: false)
    }

    /// The person was taken to what they pressed: the bubble closes where Ajustes ask for it.
    private func opened(isWaiting: Bool) {
        petView.react(to: .opened)
        let isOnlyWaiting = isWaiting && petView.waiting.count == 1
        let close = Settings.closeOnPress
        if close == .always || close == .onlyWaiting && isOnlyWaiting { hideBubble() }
    }

    /// Ends the session's Claude Code, which keeps its conversation to be resumed. One at work is
    /// asked about first, as is one with a server: the turn it is on, the task it had still to
    /// run or the command, subagents or server it left running are lost.
    func close(_ session: Session) {
        if session.phase == .busy || !session.ports.isEmpty {
            let alert = NSAlert()
            alert.messageText = Text.closeTitle(session.name)
            alert.informativeText = Mark.of(session)?.loss
                ?? (session.supervised > 0 ? Text.lossSupervising(session.supervised)
                    : session.ports.isEmpty ? Text.closeWorking : Text.lossServer)
            alert.addButton(withTitle: Text.closeSession).hasDestructiveAction = true
            alert.addButton(withTitle: Text.cancel).keyEquivalent = "\u{1b}"
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        // it leaves the bubble at the next look, once it is gone
        guard isEndable(session), kill(session.pid, SIGTERM) == 0 else { return NSSound.beep() }
    }

    /// Has its host show the session, as far as can be told at once: a command may fail later.
    private func show(_ session: Session, at place: HostedPlace) -> Bool {
        switch place.app?.opening(session, at: place) {
        case .command(let command, let app):
            bringForward(session, by: command, in: app)
            return true
        case .link(let url): return NSWorkspace.shared.open(url)
        case nil: return false
        }
    }

    /// Runs its host's command that shows the session, off the main thread, and brings the host forward.
    private func bringForward(_ session: Session, by command: [String], in app: URL) {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            // a host can take some seconds to show a place that is out of its sight
            if run(command[0], Array(command.dropFirst()), timeout: 10) == nil {
                DispatchQueue.main.async { self.refuse(session) }
            } else {
                NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
            }
        }
    }

    /// The session's place did not take the person there, as a tab closed under it or its host
    /// restarting: the row dims until the next look finds where it lives again.
    private func refuse(_ session: Session) {
        // a chat with no process may have no tab either: its team is as near as the host takes the person
        if session.kept != nil { return session.team.map { open($0.team) } ?? NSSound.beep() }
        places[session.pid] = nil
        render()
    }
}
