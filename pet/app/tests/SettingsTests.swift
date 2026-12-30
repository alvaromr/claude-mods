// The tests of Ajustes: what they start from, and what resetting them leaves.

import AppKit

func settingsTests() {
    test("Ajustes start from their defaults") {
        expect(Settings.inactiveAfter, 30 * 60)
        expect(Settings.hasSound, true)
        expect(Settings.hasNeedSound, true)
        expect(Settings.bubbleSize, .normal)
        expect(Settings.bubbleSide, .above)
        expect(Settings.closeOnPress, .onlyWaiting)
        expect(Settings.headline, .session)
        expect(Settings.petScale, 1)
        expect(Settings.bubbleOpens, .byItself)
        expect([Settings.showsSessionLimit, Settings.showsWeekLimit, Settings.showsModelLimits], [true, true, true])
        expect(Settings.plateShows, .always)
        expect([Settings.showsPlateSession, Settings.showsPlateWeek, Settings.hasPlateLines], [true, true, true])
        expect([Settings.paceMidFrom, Settings.paceHighAbove], [95, 105])
        expect(Mood.allCases.compactMap(\.animation) + Event.allCases.compactMap(\.animation), [])
    }

    test("resetting Ajustes puts every setting back, and leaves where the pet stands") {
        Settings.store.set(2.0, forKey: "petScale")
        Settings.store.set(false, forKey: "sound")
        Settings.store.set(Animation.spin.rawValue, forKey: Mood.working.animationKey)
        Settings.store.set(80, forKey: "paceMidFrom")
        Settings.store.set(150, forKey: "paceHighAbove")
        Settings.store.set("{10, 20}", forKey: "origin")
        Settings.reset()
        expect(Settings.petScale, 1)
        expect(Settings.hasSound, true)
        expect([Settings.paceMidFrom, Settings.paceHighAbove], [95, 105])
        expect(Mood.working.animation, nil)
        expect(Settings.store.string(forKey: "origin"), "{10, 20}")
        Settings.store.removeObject(forKey: "origin")
    }

    test("the pace thresholds keep within bar-limits' bounds: mid 0 to 1000, high 100 to 1000") {
        for (key, value) in [("paceMidFrom", -5), ("paceHighAbove", 40)] { Settings.store.set(value, forKey: key) }
        expect([Settings.paceMidFrom, Settings.paceHighAbove], [0, 100])
        for key in ["paceMidFrom", "paceHighAbove"] { Settings.store.set(5000, forKey: key) }
        expect([Settings.paceMidFrom, Settings.paceHighAbove], [1000, 1000])
        for key in ["paceMidFrom", "paceHighAbove"] { Settings.store.set(100, forKey: key) }
        expect([Settings.paceMidFrom, Settings.paceHighAbove], [100, 100])
        Settings.reset()
    }

    test("a state or an event plays the animation Ajustes keeps for it") {
        expect(Mood.blocked.animationKey, "blockedAnimation")
        Settings.store.set("Giro", forKey: Event.clicked.animationKey)
        expect(Event.clicked.animation, .spin)
        Settings.store.set("one that is gone", forKey: Event.clicked.animationKey)
        expect(Event.clicked.animation, nil)
        Settings.store.removeObject(forKey: Event.clicked.animationKey)
    }
}
