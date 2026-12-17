// The apps that host sessions: terminals or editors that know more of the sessions they run than Claude Code
// tells, such as the tab each is in. The pet knows them only by this file's interface: what is particular to one
// lives in a folder of its own, and main.swift registers it on a line. With none registered, the pet asks no app
// for anything, and its settings and help name none.

import AppKit

/// A place in an app that hosts sessions, in that app's own terms.
struct HostedPlace: Equatable {
    /// The app's `name`.
    let host: String
    /// Which of the app's kinds of place it is.
    let kind: String
    let id: String
}

/// What takes the person to a place in the app that hosts it.
enum Opening: Equatable {
    case link(URL)
    /// A command to run, which fails when the place is gone, and the app to bring forward once it is done.
    case command([String], app: URL)
}

/// A checkbox a host adds to Ajustes, kept in the app's defaults by its key.
struct HostSetting {
    let title: String
    let key: String
    /// Whether it starts on.
    let isOn: Bool
}

protocol SessionHost: AnyObject {
    /// The app's name, as the pet says it.
    var name: String { get }
    var icon: NSImage? { get }
    /// What it adds to Ajustes under what the bubble highlights.
    var headlineSettings: [HostSetting] { get }
    /// What it adds to Ajustes about its teams, under their name, and to Ayuda, each with what it is of.
    var teamSettings: (title: String, settings: [HostSetting]) { get }
    var teamHelp: [(name: String, meaning: String)] { get }
    /// The bubble's tab its teams are in, apart from the other sessions; nil where Ajustes ask for none.
    var teamTab: TeamTab? { get }
    var tabHelp: (name: String, meaning: String) { get }
    /// One place of each kind it has, with what pressing its row does, for the Ayuda window.
    var placesHelp: [(place: HostedPlace, meaning: String)] { get }
    /// The project of a session by what its file says, where the app names it better than its folder does.
    func project(of cwd: String, entrypoint: String) -> String?
    /// Where the session lives in the app, by the environment its process has, as `ps eww` says it.
    func place(of session: Session, environment: String) -> HostedPlace?
    /// Whether the app is done with the session, whose process only waits to be closed: the bubble leaves it out.
    func hasLeft(_ session: Session, at place: HostedPlace) -> Bool
    /// The session by the names the app shows it with.
    func named(_ session: Session, at place: HostedPlace) -> Session
    /// The team the app keeps the session in, and what it is there; nil for one in none.
    func team(of session: Session, at place: HostedPlace) -> Membership?
    /// The sessions of its teams that the pet knows no process of, as their host keeps them: named, in their
    /// team and with `kept` set. `places` are those of the sessions alive.
    func kept(besides places: [HostedPlace]) -> [Session]
    /// Whether it is still finding out what it was first asked of a session.
    var isAsking: Bool { get }
    /// The folders whose sessions open the pet as they start, though they are in no terminal.
    var openingFolders: [String] { get }
    /// The icon the app gives the session's project, when its settings ask for it.
    func projectIcon(of session: Session, at place: HostedPlace) -> NSImage?
    /// The same, for the line of an agent under its team.
    func agentIcon(of session: Session) -> NSImage?
    /// What takes the person to the place; nil when the app does not know it.
    func opening(_ session: Session, at place: HostedPlace) -> Opening?
    /// Whether the person has every one of the places in front of them now.
    func isShowing(_ places: [HostedPlace]) -> Bool
}

/// The hosts the pet asks, as main.swift registers them.
var hosts: [any SessionHost] = []

/// Leaves the mod's hooks the folders whose sessions open the pet as they start (hooks/openers.ts), as they run
/// in each session and know no host: none leaves no file.
func leaveOpeners(_ folders: [String]) {
    let file = appFolder.appendingPathComponent("openers.json")
    let left = FileManager.default.fileExists(atPath: file.path)
        ? orNil("reading openers.json") { try JSONDecoder().decode([String].self, from: Data(contentsOf: file)) } : []
    guard left != folders else { return }
    _ = orNil("writing openers.json") {
        if folders.isEmpty { return try FileManager.default.removeItem(at: file) }
        try FileManager.default.createDirectory(at: appFolder, withIntermediateDirectories: true)
        try JSONEncoder().encode(folders).write(to: file, options: .atomic)
    }
}

extension HostedPlace {
    /// The app it is a place of, while it is registered.
    var app: (any SessionHost)? { hosts.first { $0.name == host } }
}
