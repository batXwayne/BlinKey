import Testing
@testable import BlinKeyCore

private let app = "net.whatsapp.WhatsApp"

/// Start times of every burst played in the given span, checked ten times a second.
private func bursts(_ engine: inout RuleEngine, _ rules: [Rule], from start: Int = 0, to end: Int) -> [(name: String, time: Double)] {
    (start * 10..<end * 10).compactMap { tick in
        let time = Double(tick) / 10
        return engine.next(from: rules, at: time).map { ($0.appName, time) }
    }
}

@Test func steadyRuleRepeatsWhileUnread() {
    let rule = Rule(bundleID: app, appName: "WhatsApp", stopMode: .untilRead)
    var engine = RuleEngine()
    engine.update(badges: [app: "2"], rules: [rule])
    let count = bursts(&engine, [rule], to: 400).count
    #expect((81...84).contains(count)) // About every 4.84 seconds
    engine.update(badges: [:], rules: [rule])
    #expect(bursts(&engine, [rule], from: 400, to: 500).isEmpty)
}

@Test func fadingRuleLosesInterestAndPerksUp() {
    let rule = Rule(bundleID: app, appName: "WhatsApp")
    var engine = RuleEngine()
    engine.update(badges: [app: "1"], rules: [rule])
    let times = bursts(&engine, [rule], to: 1500).map(\.time)
    let gaps = zip(times.dropFirst(), times).map(-)
    #expect(gaps.prefix(4).allSatisfy { $0 < 5 })
    #expect(gaps[4...9].allSatisfy { (11...12).contains($0) })
    #expect(gaps[10...14].allSatisfy { (61...62).contains($0) })
    #expect(gaps[15...].allSatisfy { $0 > 300 })
    engine.update(badges: [app: "2"], rules: [rule])
    #expect(bursts(&engine, [rule], from: 1500, to: 1510).map(\.time).first == 1500)
}

@Test func roundsPlayOncePerNewMessage() {
    let rule = Rule(bundleID: app, appName: "WhatsApp", stopMode: .rounds, rounds: 2)
    var engine = RuleEngine()
    engine.update(badges: [app: "1"], rules: [rule]) // Unread from before launch is not new.
    #expect(bursts(&engine, [rule], to: 50).isEmpty)
    engine.update(badges: [app: "2"], rules: [rule])
    #expect(bursts(&engine, [rule], from: 50, to: 100).count == 2)
    engine.update(badges: [app: "1"], rules: [rule])
    #expect(bursts(&engine, [rule], from: 100, to: 150).isEmpty)
}

@Test func disabledRuleStaysDark() {
    let rule = Rule(bundleID: app, appName: "WhatsApp", isEnabled: false)
    var engine = RuleEngine()
    engine.update(badges: [app: "1"], rules: [rule])
    #expect(bursts(&engine, [rule], to: 50).isEmpty)
}

@Test func activeRulesTakeTurnsWithAGap() {
    let rules = ["a", "b", "c"].map { Rule(bundleID: $0, appName: $0, stopMode: .untilRead) }
    var engine = RuleEngine()
    engine.update(badges: ["a": "1", "c": "•"], rules: rules)
    let played = bursts(&engine, rules, to: 12)
    #expect(played.map(\.name).prefix(4) == ["a", "c", "a", "c"])
    #expect(zip(played.dropFirst(), played).allSatisfy { $0.time - $1.time >= rules[0].pattern.duration + 1 })
}

@Test func hushLastsUntilSomethingNew() {
    let a = Rule(bundleID: "a", appName: "A"), b = Rule(bundleID: "b", appName: "B")
    var engine = RuleEngine()
    engine.update(badges: ["a": "1"], rules: [a, b])
    engine.hush([a, b])
    #expect(engine.isHushed(a) && !engine.isHushed(b))
    engine.update(badges: ["a": "1"], rules: [a, b])
    #expect(bursts(&engine, [a, b], to: 50).isEmpty)
    engine.update(badges: ["a": "1", "b": "1"], rules: [a, b])
    #expect(bursts(&engine, [a, b], from: 50, to: 60).allSatisfy { $0.name == "B" })
    engine.update(badges: ["a": "2"], rules: [a, b])
    #expect(engine.isActive(a))
}

@Test func welcomeBackBlinksRightAway() {
    let rule = Rule(bundleID: app, appName: "WhatsApp")
    var engine = RuleEngine()
    engine.update(badges: [app: "1"], rules: [rule])
    _ = bursts(&engine, [rule], to: 1000)
    #expect(engine.next(from: [rule], at: 1000) == nil)
    engine.welcomeBack()
    #expect(engine.next(from: [rule], at: 1000) != nil)
}

@Test func waitsForAGoodMoment() {
    #expect(Moment(sinceKeyPress: 0.5, sinceAnyInput: 0.5) == .typing)
    #expect(Moment(sinceKeyPress: 3, sinceAnyInput: 0.1) == .good)
    #expect(Moment(sinceKeyPress: 900, sinceAnyInput: 301) == .away)
}

@Test func spotsDoubleTaps() {
    func fires(_ changes: [(Bool, Double)], sinceKeyPress: Double = 60) -> Int {
        var detector = DoubleTapDetector()
        return changes.filter { detector.update(isOn: $0.0, at: $0.1, sinceKeyPress: sinceKeyPress) }.count
    }
    #expect(fires([(false, 0), (true, 1), (false, 1.4)]) == 1)
    #expect(fires([(true, 0), (false, 1), (true, 1.4)]) == 1)
    #expect(fires([(false, 0), (true, 1), (false, 3)]) == 0) // Too slow
    #expect(fires([(false, 0), (true, 1), (false, 1.8)], sinceKeyPress: 0.3) == 0) // Typed a capital
    #expect(fires([(false, 0), (true, 1), (false, 1.4), (true, 1.8)]) == 1) // Third tap starts over
}

@Test func nonNumericBadges() {
    #expect(RuleEngine.isNewer("•", than: nil))
    #expect(!RuleEngine.isNewer("•", than: "•"))
    #expect(RuleEngine.isNewer("1", than: "•"))
    #expect(RuleEngine.isNewer("10", than: "9"))
}

@Test func parsesBadgeLogLines() {
    let prefix = "2026-12-30 18:10:56.638 Df WhatsApp[37697:227d47] [com.apple.UserNotifications:Connections] [net.whatsapp.WhatsApp] "
    #expect(BadgeLogLine(prefix + "Setting badge number to 2")?.count == 2)
    #expect(BadgeLogLine(prefix + "Setting badge count to 0")?.count == 0)
    #expect(BadgeLogLine(prefix + "Setting badge count to 13")?.bundleID == app)
    #expect(BadgeLogLine(prefix + "Set badge number [ hasCompletionHandler: 0 hasError: 0 ]") == nil)
    #expect(BadgeLogLine("Timestamp               Ty Process[PID:TID]") == nil)
}

@Test func tracksPlayedBurstCountForMood() {
    let rule = Rule(bundleID: app, appName: "WhatsApp")
    var engine = RuleEngine()
    engine.update(badges: [app: "1"], rules: [rule])
    #expect(engine.burstCount(for: rule) == 0)
    _ = engine.next(from: [rule], at: 0)
    #expect(engine.burstCount(for: rule) == 1)
    engine.update(badges: [app: "2"], rules: [rule])
    #expect(engine.burstCount(for: rule) == 0)
}

@Test func formatsAndValidatesShortcuts() {
    let shortcut = KeyShortcut(
        keyCode: 1,
        modifiers: KeyShortcut.controlMask | KeyShortcut.optionMask
    )
    #expect(shortcut.displayString == "⌃⌥S")
    #expect(shortcut.hasPrimaryModifier)

    let shiftOnly = KeyShortcut(keyCode: 1, modifiers: KeyShortcut.shiftMask)
    #expect(!shiftOnly.hasPrimaryModifier)

    var bindings = ShortcutBindings()
    bindings[.shush] = shortcut
    #expect(bindings[.shush] == shortcut)
    #expect(bindings[.toggleCompanion] == nil)
}

@Test func computesBlinkerColorContrastAndClamping() {
    let clamped = BlinkerColor(red: 1.5, green: -0.2, blue: 0.5)
    #expect(clamped.red == 1.0 && clamped.green == 0.0 && clamped.blue == 0.5)
    #expect(BlinkerColor.lime.prefersDarkForeground)
    #expect(!BlinkerColor(red: 0.1, green: 0.2, blue: 0.8).prefersDarkForeground)
    #expect(CompanionStyle.allCases == [.icon, .dot])
}
