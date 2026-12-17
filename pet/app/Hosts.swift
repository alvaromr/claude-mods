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
    /// The icon the app gives the session's project, when its settings ask for it.
    func projectIcon(of session: Session, at place: HostedPlace) -> NSImage?
    /// What takes the person to the place; nil when the app does not know it.
    func opening(_ session: Session, at place: HostedPlace) -> Opening?
    /// Whether the person has every one of the places in front of them now.
    func isShowing(_ places: [HostedPlace]) -> Bool
}

/// The hosts the pet asks, as main.swift registers them.
var hosts: [any SessionHost] = []

extension HostedPlace {
    /// The app it is a place of, while it is registered.
    var app: (any SessionHost)? { hosts.first { $0.name == host } }
}
