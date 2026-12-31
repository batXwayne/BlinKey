import Foundation

/// Decides which rule should blink, and when, given the unread badges of the watched apps.
/// Times are seconds on any steadily increasing clock.
public struct RuleEngine {
    private var badges: [String: String] = [:]
    private var seen: Set<String> = []
    private var remaining: [UUID: Int] = [:]
    /// Bursts played since the last new notification.
    private var played: [UUID: Int] = [:]
    /// Earliest time each rule may blink again.
    private var due: [UUID: Double] = [:]
    private var hushed: Set<UUID> = []
    private var lastPlayed: UUID?
    private var quietUntil = 0.0

    public init() {}

    /// Feed in the current badges. An app that is missing has no badge.
    public mutating func update(badges new: [String: String], rules: [Rule]) {
        for rule in rules {
            let label = new[rule.bundleID]
            if label == nil {
                forget(rule.id)
            } else if seen.contains(rule.bundleID), Self.isNewer(label, than: badges[rule.bundleID]) {
                forget(rule.id)
                remaining[rule.id] = rule.rounds
            }
        }
        badges = new
        seen = Set(rules.map(\.bundleID))
        for id in Set(remaining.keys).union(played.keys).union(hushed).subtracting(rules.map(\.id)) { forget(id) }
    }

    private mutating func forget(_ id: UUID) {
        remaining[id] = nil
        played[id] = nil
        due[id] = nil
        hushed.remove(id)
    }

    public func isActive(_ rule: Rule) -> Bool {
        guard rule.isEnabled, !hushed.contains(rule.id), badges[rule.bundleID] != nil else { return false }
        switch rule.stopMode {
        case .fading, .untilRead: return true
        case .rounds: return (remaining[rule.id] ?? 0) > 0
        }
    }

    /// Quiets every rule that is blinking now, until its app gets something new.
    public mutating func hush(_ rules: [Rule]) {
        hushed.formUnion(rules.filter(isActive).map(\.id))
    }

    public func isHushed(_ rule: Rule) -> Bool { hushed.contains(rule.id) }

    public func burstCount(for rule: Rule) -> Int { played[rule.id] ?? 0 }

    /// Makes every waiting rule due now, for when the user comes back to the Mac.
    public mutating func welcomeBack() { due = [:] }

    /// Picks the next rule to play now, if one is due. Rules that are due together take turns.
    public mutating func next(from rules: [Rule], at now: Double) -> Rule? {
        guard now >= quietUntil else { return nil }
        let start = rules.firstIndex { $0.id == lastPlayed }.map { $0 + 1 } ?? 0
        let ordered = rules[start...] + rules[..<start]
        guard let rule = ordered.first(where: { isActive($0) && now >= due[$0.id] ?? 0 }) else { return nil }
        lastPlayed = rule.id
        if let left = remaining[rule.id] { remaining[rule.id] = max(0, left - 1) }
        let count = (played[rule.id] ?? 0) + 1
        played[rule.id] = count
        let end = now + rule.pattern.duration
        let pause = Self.pause(after: count, rule: rule)
        due[rule.id] = end + pause
        quietUntil = end + min(1, pause) // Keeps two apps' patterns from running together.
        return rule
    }

    /// How long to wait after the given number of bursts. Fading rules lose interest over time.
    public static func pause(after bursts: Int, rule: Rule) -> Double {
        guard rule.stopMode == .fading else { return rule.pattern.pause }
        let slowest: Double = switch bursts {
        case ..<5: 0
        case ..<11: 10
        case ..<16: 60
        default: 300
        }
        return max(rule.pattern.pause, slowest)
    }

    /// A count that went up is new. So is any change to or from a non-numeric badge such as "•".
    static func isNewer(_ label: String?, than old: String?) -> Bool {
        guard let label else { return false }
        guard let old else { return true }
        if let a = Int(label), let b = Int(old) { return a > b }
        return label != old
    }
}
