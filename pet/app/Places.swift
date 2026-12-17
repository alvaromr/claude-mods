// Where a session lives: a place in an app that hosts it, a desktop app session or the window that clicking
// its row takes the person to.

import AppKit

/// Where a session lives, which is where clicking its row takes the person.
enum Place: Equatable {
    /// A place in an app that hosts sessions and knows its way to it.
    case hosted(HostedPlace)
    /// A session of the Claude desktop app, by the id the app gives it.
    case desktop(String)
    /// A window of some other app, as a terminal's: the app is all that can be brought forward.
    case app(pid_t)
    case nowhere

    /// One of each kind with what clicking the row does, as the Ayuda window shows them: the hosts' first.
    static var help: [(place: Place, meaning: String)] {
        hosts.flatMap(\.placesHelp).map { (.hosted($0.place), $0.meaning) } + [
            (.desktop(""), Text.placeDesktopHelp), (.app(0), Text.placeAppHelp), (.nowhere, Text.placeNowhereHelp),
        ]
    }

    /// The place in the app that hosts it, for one that is.
    var hosted: HostedPlace? {
        if case .hosted(let place) = self { return place }
        return nil
    }

    /// The link that opens a session in the Claude app.
    static func desktopLink(_ id: String) -> URL? {
        var link = URLComponents(string: "claude://code/continue")
        link?.queryItems = [URLQueryItem(name: "session", value: id)]
        return link?.url
    }

    /// The name of the app clicking the row brings forward.
    var appName: String? {
        switch self {
        case .hosted(let place): return place.host
        case .desktop: return Text.claudeApp
        case .app(let pid): return NSRunningApplication(processIdentifier: pid)?.localizedName
        case .nowhere: return nil
        }
    }

    /// The icon of the app clicking the row brings forward.
    var icon: NSImage? {
        let workspace = NSWorkspace.shared
        switch self {
        case .hosted(let place): return place.app?.icon
        case .desktop:
            return URL(string: "claude://").flatMap(workspace.urlForApplication(toOpen:))
                .map { workspace.icon(forFile: $0.path) }
        case .app(let pid): return NSRunningApplication(processIdentifier: pid)?.icon
        case .nowhere: return nil
        }
    }
}

/// Where the session lives; nil when a `ps` did not answer, which says nothing of where it is,
/// where `.nowhere` says it has no window to be taken to.
func place(of session: Session) -> Place? {
    // the app's own links take that id and no other (claude://code/continue?session=local_…)
    if session.desktopID.range(of: #"^local_[A-Za-z0-9-]{1,64}$"#, options: .regularExpression) != nil {
        return .desktop(session.desktopID)
    }
    if !hosts.isEmpty {
        guard let environment = run("/bin/ps", ["eww", "-p", String(session.pid)]) else { return nil }
        for host in hosts {
            if let place = host.place(of: session, environment: environment) { return .hosted(place) }
        }
    }
    // otherwise the first of its ancestors that is an app with windows of its own: its terminal
    var pid = session.pid
    for _ in 0..<16 {
        guard let output = run("/bin/ps", ["-o", "ppid=", "-p", String(pid)]) else { return nil }
        guard let parent = pid_t(output.trimmingCharacters(in: .whitespacesAndNewlines)), parent > 1 else { break }
        if NSRunningApplication(processIdentifier: parent)?.activationPolicy == .regular { return .app(parent) }
        pid = parent
    }
    return .nowhere
}
