// What the Ajustes window edits, and the choices it offers.

import AppKit

/// What the Ajustes window edits, kept in the app's defaults.
enum Settings {
    static let store = UserDefaults.standard

    /// Every setting Ajustes shows, as it starts.
    static var defaults: [String: Any] {
        var defaults: [String: Any] = [
            "inactiveMinutes": 30, "sound": true, "needSound": true, "bubbleSize": 1,
            "bubbleSide": 0, "closeOnPress": 1, "headline": 0,
            "petScale": 1.0, "bubbleOpens": 0, "limitsSession": true, "limitsWeek": true, "limitsModels": true,
            "plateShows": 0, "plateSession": true, "plateWeek": true, "plateLines": true,
            // bar-limits' defaults (bar-limits/hooks/preferences.ts), set apart from them
            "paceMidFrom": 95, "paceHighAbove": 105,
        ]
        for key in Mood.allCases.map(\.animationKey) + Event.allCases.map(\.animationKey) {
            defaults[key] = noAnimation
        }
        for setting in hosts.flatMap({ $0.headlineSettings + $0.teamSettings.settings }) {
            defaults[setting.key] = setting.isOn
        }
        return defaults
    }

    static func register() { store.register(defaults: defaults) }

    /// Puts every setting Ajustes shows back as it starts; where the pet stands is no setting, and stays.
    static func reset() { defaults.keys.forEach(store.removeObject(forKey:)) }

    static var inactiveAfter: TimeInterval { max(1, store.double(forKey: "inactiveMinutes")) * 60 }
    static var hasSound: Bool { store.bool(forKey: "sound") }
    static var hasNeedSound: Bool { store.bool(forKey: "needSound") }
    /// What a picker shows for a state or an event the pet stays still in.
    static let noAnimation = "Ninguna"
    static var bubbleSize: BubbleSize { BubbleSize(rawValue: store.integer(forKey: "bubbleSize")) ?? .normal }
    static var bubbleSide: Side { Side(rawValue: store.integer(forKey: "bubbleSide")) ?? .above }
    static var closeOnPress: CloseOnPress {
        CloseOnPress(rawValue: store.integer(forKey: "closeOnPress")) ?? .onlyWaiting
    }
    static var bubbleOpens: BubbleOpens { BubbleOpens(rawValue: store.integer(forKey: "bubbleOpens")) ?? .byItself }
    /// Which usage limits the foot of the bubble shows: the session's, the week's, each model's week.
    static var showsSessionLimit: Bool { store.bool(forKey: "limitsSession") }
    static var showsWeekLimit: Bool { store.bool(forKey: "limitsWeek") }
    static var showsModelLimits: Bool { store.bool(forKey: "limitsModels") }
    /// What the plate under the pet shows, set apart from the bubble: when, which limits and whether with their lines.
    static var plateShows: PlateShows { PlateShows(rawValue: store.integer(forKey: "plateShows")) ?? .always }
    static var showsPlateSession: Bool { store.bool(forKey: "plateSession") }
    static var showsPlateWeek: Bool { store.bool(forKey: "plateWeek") }
    static var hasPlateLines: Bool { store.bool(forKey: "plateLines") }
    /// The pace, in % of the fair one, a gauge turns mid from, and high and fast above, within bar-limits' bounds:
    /// at or under the fair pace a window never runs out before its reset, so it is never fast.
    static var paceMidFrom: Int { min(max(store.integer(forKey: "paceMidFrom"), 0), paceMax) }
    static var paceHighAbove: Int { min(max(store.integer(forKey: "paceHighAbove"), 100), paceMax) }
    static let paceMax = 1000
    /// Whether the limits are folded to one line, by a click on them in the bubble; no Ajustes' setting, so it
    /// stays as the person left it when Ajustes are reset.
    static var areLimitsFolded: Bool {
        get { store.bool(forKey: "limitsFolded") }
        set { store.set(newValue, forKey: "limitsFolded") }
    }
    /// The teams folded to one row, by their ids, by a click on their arrow in the bubble: kept as the limits are.
    static var foldedTeams: [String] { store.stringArray(forKey: "foldedTeams") ?? [] }
    static func toggleFold(of team: String) {
        let folded = foldedTeams
        store.set(folded.contains(team) ? folded.filter { $0 != team } : folded + [team], forKey: "foldedTeams")
    }
    static var headline: Headline { Headline(rawValue: store.integer(forKey: "headline")) ?? .session }
    /// How much larger than as designed the pet is drawn, within what the slider offers.
    static var petScale: CGFloat {
        min(max(store.double(forKey: "petScale"), petScales.lowerBound), petScales.upperBound)
    }
    static let petScales: ClosedRange<CGFloat> = 0.6...2
}

/// When pressing a session's row, which takes the person to it, closes the bubble too.
enum CloseOnPress: Int {
    case always
    /// When the session is the only one that waits: the bubble has no more to tell.
    case onlyWaiting
    case never
}

/// What opens the bubble: what the sessions tell, or only a click on the pet.
enum BubbleOpens: Int {
    /// When a session finishes or needs the person, and at the start when one waits; it closes
    /// by itself too, once nothing waits.
    case byItself
    /// Only a click on the pet, and only a click closes it.
    case onClick
}

/// What the bubble does by itself at a look at the sessions: open or close, or neither (nil).
struct BubbleLook {
    /// A session finished or needs the person, and they do not have it in front of them.
    let isTold: Bool
    /// The pet's first look since it started.
    let isFirstLook: Bool
    /// The sessions that wait.
    let waiting: Int
    /// The person opened the bubble with nothing waiting, so it stays until they close it.
    let isKeptOpen: Bool

    enum Change { case open, close }

    func change(opens: BubbleOpens) -> Change? {
        guard opens == .byItself else { return nil }
        if isTold || isFirstLook && waiting > 0 { return .open }
        return waiting == 0 && !isKeptOpen ? .close : nil
    }
}

/// What a session's row of the bubble shows large, on its first line; the other goes in the detail under it.
enum Headline: Int {
    case session
    case project
}

/// How much a row of the bubble tells about its session; the lettering is the same in all three.
enum BubbleSize: Int {
    /// Its headline and how long ago, on one line.
    case compact
    /// The other of its name and project too, on a second line.
    case normal
    /// And under those, what Claude last said in it or is asking.
    case large

    var width: CGFloat { [236, 280, 380][rawValue] }
}
