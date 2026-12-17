// What Orca draws for a project with no icon of its own: two letters of its name on a tile of a color.

import AppKit

struct OrcaLetters: Equatable {
    let text: String
    /// As `#rrggbb`.
    let color: String

    func image() -> NSImage {
        let color = Int(color.dropFirst(), radix: 16).map { rgb in
            NSColor(srgbRed: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                    blue: CGFloat(rgb & 255) / 255, alpha: 1)
        } ?? .systemGray
        let letters = text as NSString
        return NSImage(size: NSSize(width: 28, height: 28), flipped: false) { box in
            color.withAlphaComponent(0.25).setFill()
            NSBezierPath(roundedRect: box, xRadius: 7, yRadius: 7).fill()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 15, weight: .bold), .foregroundColor: color,
            ]
            let size = letters.size(withAttributes: attributes)
            letters.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2),
                         withAttributes: attributes)
            return true
        }
    }
}

/// The colors Orca gives out, in its order.
private let palette = ["#8b5cf6", "#ec4899", "#ef4444", "#f97316", "#eab308", "#22c55e", "#14b8a6"]
/// The color of a project that was given none.
private let plain = "#737373"

/// The letters of the repos with no icon, or with letters of their own, by the repo's id. As Orca does, in the
/// order they were added, each takes letters that no other has and a color that none was given.
func lettered(repos: [[String: Any]]) -> [String: OrcaLetters] {
    func color(of repo: [String: Any]) -> String? {
        guard let color = repo["badgeColor"] as? String, color != plain,
              color.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil else { return nil }
        return color
    }
    func own(_ repo: [String: Any]) -> String? {
        (repo["repoIcon"] as? [String: Any]).flatMap { $0["text"] as? String }?.uppercased()
    }
    let shown = repos.filter { repo in
        guard let icon = repo["repoIcon"] as? [String: Any] else { return true }
        return icon["type"] as? String == "letters"
    }.sorted { ($0["addedAt"] as? Double ?? 0) < ($1["addedAt"] as? Double ?? 0) }
    let given = Set(shown.compactMap { color(of: $0)?.lowercased() }), free = palette.filter { !given.contains($0) }
    var taken = Set(shown.compactMap(own)), plains = 0, letters: [String: OrcaLetters] = [:]
    for repo in shown {
        guard let id = repo["id"] as? String else { continue }
        let text = own(repo) ?? projectLetters(of: repo["displayName"] as? String ?? "", besides: taken)
        taken.insert(text)
        var tint = color(of: repo)
        if tint == nil && !free.isEmpty {
            tint = free[plains % free.count]
            plains += 1
        }
        letters[id] = OrcaLetters(text: text, color: tint ?? plain)
    }
    return letters
}

/// The first letters of two of the name's words, or two of its only word, the first ones that are not taken.
func projectLetters(of name: String, besides taken: Set<String>) -> String {
    let words = name
        .replacingOccurrences(of: #"([\p{Ll}\p{N}])(\p{Lu})|(\p{L})(\p{N})|(\p{N})(\p{L})"#, with: "$1$3$5 $2$4$6",
                              options: .regularExpression)
        .uppercased().split { !$0.isLetter && !$0.isNumber }.map { $0.map(String.init) }
    guard let word = words.first, let initial = word.first else { return "?" }
    let others = word.dropFirst(), next = words.dropFirst()
    let consonants = others.filter { !"AEIOUY".contains($0) }
    let pairs = next.map { initial + $0[0] } + [initial + (others.first ?? "")] + consonants.map { initial + $0 }
        + others.map { initial + $0 } + next.map { $0.prefix(2).joined() } + [initial]
    return pairs.first { !taken.contains($0) } ?? pairs[0]
}
