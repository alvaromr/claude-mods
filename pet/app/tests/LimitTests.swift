// The tests of the usage limits at the foot of the bubble: what each gauge tells, read as bar-limits
// reads it, which ones show, and the files they are read from.

import AppKit

/// A reset `seconds` from `now`, as the engine and the usage endpoint write it.
private func reset(in seconds: TimeInterval, from now: Date) -> String {
    ISO8601DateFormatter().string(from: now.addingTimeInterval(seconds))
}

private let moment = Date(timeIntervalSince1970: 1_800_000_000)

func gaugeTests() {
    test("a window's gauge tells its share used, how much of it has gone by, its pace and its reset") {
        // 3h36m of the session's 5 h gone: 72 %, and 36 % used is half the fair pace
        let gauge = Gauge(Limit(kind: "five_hour", name: nil, percentUsed: 36.7,
                                resetsAt: reset(in: 5040, from: moment)), at: moment)
        expect(gauge.label, Text.limitSession)
        expect(gauge.percent, 36)
        expectNear(CGFloat(gauge.elapsed ?? -1), 0.72)
        expect(gauge.pace, 50)
        expect(gauge.isFast, false)
        expect(gauge.resetsIn, 5040)
        expect(gauge.runsOutIn, nil)
        expect(gauge.tier, .low)
    }

    test("a gauge spent fast tells when it runs out at that pace") {
        // half the week gone and 90 % used: at 180 % of the fair pace, out in 33h36m
        let gauge = Gauge(Limit(kind: "seven_day", name: nil, percentUsed: 90,
                                resetsAt: reset(in: 302_400, from: moment)), at: moment)
        expect(gauge.label, Text.limitWeek)
        expect(gauge.pace, 180)
        expect(gauge.isFast, true)
        expect(gauge.runsOutIn, 33_600)
        expect(gauge.tier, .high)
    }

    test("a gauge takes its tier from the pace thresholds Ajustes keep") {
        func tier(_ percent: Double) -> Tier {
            // a fifth of the window gone: the pace is five times the whole share used
            Gauge(Limit(kind: "five_hour", name: nil, percentUsed: percent,
                        resetsAt: reset(in: 14_400, from: moment)), at: moment).tier
        }
        Settings.store.set(90, forKey: "paceMidFrom")
        Settings.store.set(120, forKey: "paceHighAbove")
        expect([17.9, 18, 24.9, 25].map(tier), [.low, .mid, .mid, .high])
        // reset, the defaults again: 95 % and 105 %
        Settings.reset()
        expect([18, 19].map(tier), [.low, .mid])
    }

    test("a gauge takes its tier from its pace where bar-limits' colors change: from 95 %, and above 105 %") {
        func gauge(_ percent: Double, elapsed: TimeInterval) -> Gauge {
            Gauge(Limit(kind: "five_hour", name: nil, percentUsed: percent,
                        resetsAt: reset(in: 18_000 - elapsed, from: moment)), at: moment)
        }
        // a fifth of the window gone: the pace is five times the whole share used
        expect([18.9, 19, 21.9, 22].map { gauge($0, elapsed: 3600).tier }, [.low, .mid, .mid, .high])
        expect([21.9, 22].map { gauge($0, elapsed: 3600).isFast }, [false, true])
        // with half the window gone, twice: 104 % and 106 %
        expect([52.9, 53].map { gauge($0, elapsed: 9000).isFast }, [false, true])
        // a high share spent slowly: 80 % with nine tenths gone is 88 %, no color
        expect(gauge(80, elapsed: 16_200).tier, .low)
        // a fifth of the window gone and a quarter used: 125 %, fast
        expect(gauge(25, elapsed: 3600).pace, 125)
        expect(gauge(25, elapsed: 3600).isFast, true)
        // a reset more than a window away: none of it gone yet
        expect(gauge(25, elapsed: -2000).elapsed, 0)
        expect(gauge(25, elapsed: -2000).pace, nil)
    }
}

func gaugeTimeTests() {
    test("a pace is not judged before 2 % of the window has gone by, nor with nothing used") {
        func gauge(_ percent: Double, elapsed: TimeInterval) -> Gauge {
            Gauge(Limit(kind: "five_hour", name: nil, percentUsed: percent,
                        resetsAt: reset(in: 18_000 - elapsed, from: moment)), at: moment)
        }
        // 1 % gone: the pace is told, never judged fast
        expect(gauge(30, elapsed: 180).pace, 3000)
        expect(gauge(30, elapsed: 180).isFast, false)
        expect(gauge(30, elapsed: 180).tier, .low)
        expect(gauge(30, elapsed: 360).isFast, true)
        expect(gauge(0, elapsed: 9000).pace, 0)
        expect(gauge(0, elapsed: 9000).isFast, false)
        // none gone: no pace at all
        expect(gauge(30, elapsed: 0).pace, nil)
    }

    test("a window past its reset counts as unused until a response tells the new one") {
        let gauge = Gauge(Limit(kind: "five_hour", name: nil, percentUsed: 80,
                                resetsAt: reset(in: -60, from: moment)), at: moment)
        expect(gauge.percent, 0)
        expect(gauge.elapsed, nil)
        expect(gauge.pace, nil)
        expect(gauge.resetsIn, nil)
    }

    test("a model's gauge is its name over its week, and one with no reset tells only its share") {
        let model = Gauge(Limit(kind: "model", name: "Fable", percentUsed: 7,
                                resetsAt: reset(in: 604_800 / 2, from: moment)), at: moment)
        expect(model.label, "Fable")
        expectNear(CGFloat(model.elapsed ?? -1), 0.5)
        let unknown = Gauge(Limit(kind: "model", name: "Fable", percentUsed: 7.9, resetsAt: nil), at: moment)
        expect(unknown.percent, 7)
        expect(unknown.elapsed, nil)
        expect(Gauge(Limit(kind: "model", name: "Fable", percentUsed: 90, resetsAt: nil), at: moment).tier, .low)
        expect(unknown.resetsIn, nil)
        // a reset with its fraction of a second, as the endpoint writes it
        let precise = Gauge(Limit(kind: "model", name: "Fable", percentUsed: 7,
                                  resetsAt: "2027-01-16T08:00:00.142083+00:00"), at: moment)
        expect(precise.resetsIn, 86_400)
    }

    test("a time to reset reads in days and hours, hours and minutes, or minutes") {
        expect([Text.span(254_520), Text.span(5040), Text.span(3600), Text.span(59), Text.span(0)],
               ["2 d 22 h", "1 h 24 min", "1 h 0 min", "<1 min", "<1 min"])
    }

    test("a gauge says in words its share, its pace, when it runs out if spent fast and when it resets") {
        let fast = Gauge(Limit(kind: "seven_day", name: nil, percentUsed: 90,
                               resetsAt: reset(in: 302_400, from: moment)), at: moment)
        expect(fast.inWords, "Semana: llevas el 90 % del límite, al 180 % del ritmo justo, "
            + "a este ritmo se agota en 9 h 20 min, se reinicia en 3 d 12 h")
        let unknown = Gauge(Limit(kind: "five_hour", name: nil, percentUsed: 7, resetsAt: nil), at: moment)
        expect(unknown.inWords, "Sesión: llevas el 7 % del límite")
    }
}

func limitFileTests() {
    let folder = "Library/Application Support/claude-pet"

    test("the gauges are read from the files the mod leaves, the session's and the week's first") {
        try! FileManager.default.createDirectory(at: home.appendingPathComponent(folder),
                                                 withIntermediateDirectories: true)
        let windows = """
            [{"kind":"seven_day","percentUsed":43,"resetsAt":"\(reset(in: 3600, from: now))"},
             {"kind":"five_hour","percentUsed":36,"resetsAt":"\(reset(in: 3600, from: now))"}]
            """
        let models = #"[{"kind":"model","name":"Fable","percentUsed":0}]"#
        try! windows.write(to: home.appendingPathComponent("\(folder)/limits.json"), atomically: true, encoding: .utf8)
        try! models.write(to: home.appendingPathComponent("\(folder)/model-limits.json"), atomically: true,
                          encoding: .utf8)
        expect(shownGauges(at: now).map(\.label), [Text.limitSession, Text.limitWeek, "Fable"])
    }

    test("each gauge shows as Ajustes keeps it, and none when every one is hidden") {
        Settings.store.set(false, forKey: "limitsWeek")
        expect(shownGauges(at: now).map(\.label), [Text.limitSession, "Fable"])
        Settings.store.set(false, forKey: "limitsSession")
        Settings.store.set(false, forKey: "limitsModels")
        expect(shownGauges(at: now), [])
        Settings.reset()
        expect(shownGauges(at: now).count, 3)
    }

    test("a file not there yet shows no gauge, and one that cannot be read tells why once") {
        var told: [String] = []
        report = { told.append($0) }
        try! FileManager.default.removeItem(at: home.appendingPathComponent("\(folder)/model-limits.json"))
        expect(shownGauges(at: now).map(\.label), [Text.limitSession, Text.limitWeek])
        expect(told, [])
        try! "[{".write(to: home.appendingPathComponent("\(folder)/limits.json"), atomically: true, encoding: .utf8)
        expect(shownGauges(at: now), [])
        expect(shownGauges(at: now), [])
        expect(told.count, 1, "lines told")
        expect(told.first?.hasPrefix("reading limits.json failed: ") ?? false, true, told.first ?? "nothing told")
        try! FileManager.default.removeItem(at: home.appendingPathComponent("\(folder)/limits.json"))
    }
}

func limitFoldTests() {
    let gauges = [
        Gauge(Limit(kind: "five_hour", name: nil, percentUsed: 36, resetsAt: nil), at: moment),
        Gauge(Limit(kind: "model", name: "Fable", percentUsed: 0, resetsAt: nil), at: moment),
    ]

    test("folded, the limits are one line with each gauge's share, and a click folds and unfolds them for good") {
        expect(gauges.map(\.short), ["\(Text.limitSession) 36 %", "Fable 0 %"])
        expect(Settings.areLimitsFolded, false)
        let view = LimitsView()
        view.gauges = gauges
        let unfolded = LimitsView.height(of: gauges)
        view.toggle()
        expect(Settings.areLimitsFolded, true)
        expect(LimitsView.height(of: gauges) < unfolded, true, "folded is shorter:")
        expect(LimitsView.height(of: gauges), LimitsView.height(of: [gauges[0]]), "one line, however many:")
        view.toggle()
        expect(Settings.areLimitsFolded, false)
        expect(LimitsView.height(of: []), 0)
    }

    test("resetting Ajustes leaves the limits folded or not, as the person left them") {
        Settings.store.set(true, forKey: "limitsFolded")
        Settings.reset()
        expect(Settings.areLimitsFolded, true)
        Settings.store.removeObject(forKey: "limitsFolded")
    }
}

func bubbleOpensTests() {
    test("the bubble opens by itself when told something, unless Ajustes leave it to a click") {
        let told = BubbleLook(isTold: true, isFirstLook: false, waiting: 1, isKeptOpen: false)
        expect(told.change(opens: .byItself), .open)
        expect(told.change(opens: .onClick), nil)
        let first = BubbleLook(isTold: false, isFirstLook: true, waiting: 1, isKeptOpen: false)
        expect(first.change(opens: .byItself), .open)
        expect(first.change(opens: .onClick), nil)
        let calm = BubbleLook(isTold: false, isFirstLook: true, waiting: 0, isKeptOpen: false)
        expect(calm.change(opens: .byItself), .close)
    }

    test("the bubble closes by itself once nothing waits, unless opened with nothing waiting or by a click") {
        expect(BubbleLook(isTold: false, isFirstLook: false, waiting: 0, isKeptOpen: false).change(opens: .byItself),
               .close)
        expect(BubbleLook(isTold: false, isFirstLook: false, waiting: 0, isKeptOpen: true).change(opens: .byItself),
               nil)
        expect(BubbleLook(isTold: false, isFirstLook: false, waiting: 0, isKeptOpen: false).change(opens: .onClick),
               nil)
        expect(BubbleLook(isTold: false, isFirstLook: false, waiting: 2, isKeptOpen: false).change(opens: .byItself),
               nil)
    }
}
