// The tests of the letters Orca draws for a project with no icon of its own.

import AppKit

/// A repo as Orca tells it, added at that time.
private func repo(_ name: String, at added: Double, color: String = "#737373", icon: [String: Any]? = nil)
-> [String: Any] {
    ["id": name, "displayName": name, "addedAt": added, "badgeColor": color, "repoIcon": icon as Any]
}

func orcaLettersTests() {
    test("a project with no icon goes by two letters of its name, none by those of another where it can") {
        func letters(_ name: String, _ taken: Set<String> = []) -> String { projectLetters(of: name, besides: taken) }
        expect(letters("reef-edge"), "RE")
        expect(letters("reefEdge"), "RE")
        expect(letters("atlas8"), "A8")
        expect(letters("shells"), "SH")
        expect(letters("reef-edge", ["RE"]), "RF", "its first consonant left:")
        expect(letters("x"), "X")
        expect(letters("x", ["X"]), "X", "with no other to take:")
        expect(letters("--"), "?")
    }

    test("the projects with letters take Orca's colors in the order they were added, but for one of their own") {
        let given = lettered(repos: [
            repo("shells", at: 3), repo("reef-edge", at: 1), repo("atlas", at: 2, color: "#EC4899"),
            repo("shop", at: 0, icon: ["type": "emoji", "emoji": "🐚"]),
            repo("own", at: 4, icon: ["type": "letters", "text": "sh"]),
        ])
        expect(given["reef-edge"], OrcaLetters(text: "RE", color: "#8b5cf6"))
        expect(given["atlas"], OrcaLetters(text: "AT", color: "#EC4899"))
        expect(given["shells"], OrcaLetters(text: "SL", color: "#ef4444"), "the color and the letters left:")
        expect(given["own"], OrcaLetters(text: "SH", color: "#f97316"), "letters the person gave it:")
        expect(given["shop"], nil)
    }

    test("the letters are drawn in their color over a tile of it") {
        let drawn = NSBitmapImageRep(data: OrcaLetters(text: "I", color: "#ff0000").image().tiffRepresentation!)!
        func at(_ x: Double, _ y: Double) -> NSColor {
            drawn.colorAt(x: Int(Double(drawn.pixelsWide) * x), y: Int(Double(drawn.pixelsHigh) * y))!
                .usingColorSpace(.sRGB)!
        }
        expect(at(0.15, 0.5).alphaComponent < 0.5 && at(0.15, 0.5).alphaComponent > 0.1, true, "the tile:")
        expect(at(0.5, 0.5).alphaComponent > 0.6, true, "the letter:")
        expect(at(0.5, 0.5).redComponent > 0.9, true)
    }
}
