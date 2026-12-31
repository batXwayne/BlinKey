import AppKit
import BlinKeyCore
import os
import ServiceManagement

enum SidebarSelection: Hashable {
    case rule(UUID)
    case companion
}

@MainActor
final class AppModel: ObservableObject {
    @Published var rules: [Rule] { didSet { if rules != oldValue { save(); poll() } } }
    @Published var isPaused: Bool {
        didSet { UserDefaults.standard.set(isPaused, forKey: "isPaused"); isPaused ? stop() : play(); syncUnreadItems() }
    }
    @Published var companionEnabled: Bool {
        didSet {
            UserDefaults.standard.set(companionEnabled, forKey: "companionEnabled")
            companion.setEnabled(companionEnabled)
        }
    }
    @Published var companionStyle: CompanionStyle {
        didSet { UserDefaults.standard.set(companionStyle.rawValue, forKey: "companionStyle") }
    }
    @Published var blinkerColor: BlinkerColor {
        didSet { if blinkerColor != oldValue { saveBlinkerColor() } }
    }
    @Published var shortcuts: ShortcutBindings {
        didSet { if shortcuts != oldValue { saveShortcuts(); applyShortcuts() } }
    }
    @Published private(set) var badges: [String: String] = [:]
    @Published private(set) var running: Set<String> = []
    @Published private(set) var isLit = false
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var errorMessage: String?
    /// Lives here rather than in @State, which needs full Xcode to compile with recent SDKs.
    @Published var selection: SidebarSelection?
    var onOpenWindow: (() -> Void)?

    let isFirstLaunch: Bool
    private let light = CapsLockLight()
    private let reader = BadgeReader()
    private let logWatcher = BadgeLogWatcher()
    private let hotKeys = HotKeyManager()
    private lazy var companion = CompanionController(model: self)
    private var engine = RuleEngine()
    private var player: Task<Void, Never>?
    private var tapWatcher: Task<Void, Never>?
    private var lastMoment = Moment.good
    private let log = Logger(subsystem: "local.blinky.app", category: "behavior")
    private var timer: Timer?
    private var activity: NSObjectProtocol?

    init() {
        let defaults = UserDefaults.standard
        isPaused = defaults.bool(forKey: "isPaused")
        if defaults.object(forKey: "companionEnabled") == nil {
            companionEnabled = true
        } else {
            companionEnabled = defaults.bool(forKey: "companionEnabled")
        }
        if let rawStyle = defaults.string(forKey: "companionStyle"),
           let savedStyle = CompanionStyle(rawValue: rawStyle) {
            companionStyle = savedStyle
        } else {
            companionStyle = .icon
        }
        if let colorData = defaults.data(forKey: "blinkerColor"),
           let savedColor = try? JSONDecoder().decode(BlinkerColor.self, from: colorData) {
            blinkerColor = savedColor
        } else {
            blinkerColor = .lime
        }
        if let shortcutData = defaults.data(forKey: "shortcuts"),
           let savedShortcuts = try? JSONDecoder().decode(ShortcutBindings.self, from: shortcutData) {
            shortcuts = savedShortcuts
        } else {
            shortcuts = ShortcutBindings()
        }
        if let data = defaults.data(forKey: "rules"), let saved = try? JSONDecoder().decode([Rule].self, from: data) {
            // Version 0.1 repeated steadily by default. Move those rules to the gentler default once.
            let isUpgrade = !defaults.bool(forKey: "hasFadingDefault")
            rules = saved.map { rule in
                var rule = rule
                if isUpgrade, rule.stopMode == .untilRead { rule.stopMode = .fading }
                return rule
            }
            isFirstLaunch = false
            if isUpgrade { save() }
        } else {
            rules = [Rule(bundleID: "net.whatsapp.WhatsApp", appName: "WhatsApp")]
            isFirstLaunch = true
            save()
        }
        defaults.set(true, forKey: "hasFadingDefault")
        light.set(.automatic) // Clears anything left behind by a crash.

        // Without this, App Nap would stretch the blink timing while BlinKey is in the background.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Watching badges and timing blinks")
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.light.reconnect() }
        }
        logWatcher.onChange = { [weak self] in self?.poll() }
        logWatcher.start()
        hotKeys.onTrigger = { [weak self] action in
            self?.handleShortcut(action)
        }
        applyShortcuts()
        poll()
    }

    var problem: String? {
        if !light.isAvailable { return "BlinKey can't find a keyboard with a Caps Lock light it can control." }
        if !reader.isAvailable { return "This version of macOS doesn't let BlinKey read app badges." }
        return nil
    }

    func isActive(_ rule: Rule) -> Bool { !isPaused && engine.isActive(rule) }

    func status(of rule: Rule) -> String {
        guard rule.isEnabled else { return "Off" }
        guard running.contains(rule.bundleID) else { return "\(rule.appName) isn't open" }
        guard let badge = badges[rule.bundleID] else { return "Nothing unread" }
        let text = Int(badge) == nil ? "Unread" : "\(badge) unread"
        return engine.isHushed(rule) ? text + ", shushed" : text
    }

    // MARK: Watching

    private func poll() {
        guard logWatcher.isCaughtUp else { return }
        let ids = Set(rules.map(\.bundleID))
        var found: [String: String] = [:]
        let open = ids.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
        for id in ids {
            guard open.contains(id) else { logWatcher.forget(id); continue }
            if let label = reader.badge(for: id) {
                found[id] = label
            } else if let count = logWatcher.counts[id], count > 0 {
                found[id] = String(count)
            }
        }
        engine.update(badges: found, rules: rules)
        if found != badges { badges = found }
        if open != running { running = open }
        syncUnreadItems()
        play()
    }

    private func syncUnreadItems() {
        let items = rules.compactMap { rule -> CompanionState.UnreadItem? in
            guard rule.isEnabled, let badge = badges[rule.bundleID] else { return nil }
            return CompanionState.UnreadItem(
                id: rule.bundleID,
                appName: rule.appName,
                badge: badge,
                isActive: isActive(rule)
            )
        }
        companion.updateUnread(items)
    }

    // MARK: Blinking

    private func play() {
        guard !isPaused, player == nil, rules.contains(where: engine.isActive) else { return }
        player = Task {
            var wasAway = false
            while !Task.isCancelled, rules.contains(where: engine.isActive) {
                let moment = Moment(sinceKeyPress: InputActivity.sinceKeyPress, sinceAnyInput: InputActivity.sinceAnyInput)
                if moment != lastMoment {
                    log.debug("moment \(moment.rawValue, privacy: .public)")
                    lastMoment = moment
                }
                if moment == .away { wasAway = true }
                if moment == .good {
                    if wasAway { engine.welcomeBack(); wasAway = false }
                    if let rule = engine.next(from: rules, at: now) {
                        let mood: CompanionMood = engine.burstCount(for: rule) >= 5 ? .sleepy : .alert
                        companion.showBurst(duration: rule.pattern.duration, mood: mood)
                        await burst(rule.pattern)
                    }
                }
                try? await Task.sleep(for: .seconds(0.2))
            }
            if !Task.isCancelled { player = nil }
        }
        watchForDoubleTap()
    }

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    /// Checks Caps Lock only while something is unread, so BlinKey is idle the rest of the time.
    private func watchForDoubleTap() {
        guard tapWatcher == nil else { return }
        tapWatcher = Task {
            var detector = DoubleTapDetector()
            while !isPaused, rules.contains(where: engine.isActive) {
                if detector.update(isOn: InputActivity.isCapsLockOn, at: now, sinceKeyPress: InputActivity.sinceKeyPress) {
                    hush()
                }
                try? await Task.sleep(for: .seconds(0.05))
            }
            tapWatcher = nil
        }
    }

    var canHush: Bool { rules.contains(where: isActive) }

    /// Quiets the light until something new arrives.
    func hush() {
        log.debug("hush")
        objectWillChange.send()
        engine.hush(rules)
        syncUnreadItems()
        companion.showShushed()
        stop()
    }

    func toggleCompanion() { companion.togglePeek() }

    func toggleUnreadApps() { companion.toggleExpanded() }

    func previewCompanion() { companion.preview() }

    func openSettingsWindow() {
        selection = .companion
        onOpenWindow?()
    }

    func setShortcut(_ shortcut: KeyShortcut?, for action: ShortcutAction) {
        if let shortcut,
           let conflict = ShortcutAction.allCases.first(where: { $0 != action && shortcuts[$0] == shortcut }) {
            errorMessage = "\(shortcut.displayString) is already used for “\(conflict.title)”."
            return
        }
        shortcuts[action] = shortcut
    }

    private func handleShortcut(_ action: ShortcutAction) {
        switch action {
        case .shush: hush()
        case .toggleCompanion: toggleCompanion()
        case .toggleUnreadApps: toggleUnreadApps()
        }
    }

    private func applyShortcuts() {
        if let message = hotKeys.apply(shortcuts) {
            errorMessage = message
        }
    }

    private func stop() {
        player?.cancel()
        player = nil
        show(.automatic)
    }

    /// Plays one burst now, then goes back to whatever the rules call for.
    func preview(_ pattern: BlinkPattern) {
        stop()
        companion.showBurst(duration: pattern.duration, mood: .alert)
        player = Task {
            await burst(pattern)
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { player = nil; play() }
        }
    }

    private func burst(_ pattern: BlinkPattern) async {
        do {
            // A short dark gap makes the first blink visible even when Caps Lock is on.
            show(.off)
            try await Task.sleep(for: .seconds(pattern.offTime))
            for _ in 0..<pattern.blinks {
                show(.on)
                try await Task.sleep(for: .seconds(pattern.onTime))
                show(.off)
                try await Task.sleep(for: .seconds(pattern.offTime))
            }
            show(.automatic) // Between bursts the light shows the real Caps Lock state.
        } catch {} // Cancelled: whoever cancelled has already set the light.
    }

    private func show(_ state: CapsLockLight.State) {
        light.set(state)
        isLit = state == .on
    }

    func shutDown() {
        timer?.invalidate()
        logWatcher.stop()
        hotKeys.stop()
        companion.shutDown()
        stop()
    }

    // MARK: Settings

    private func save() {
        if let data = try? JSONEncoder().encode(rules) { UserDefaults.standard.set(data, forKey: "rules") }
    }

    private func saveShortcuts() {
        if let data = try? JSONEncoder().encode(shortcuts) { UserDefaults.standard.set(data, forKey: "shortcuts") }
    }

    private func saveBlinkerColor() {
        if let data = try? JSONEncoder().encode(blinkerColor) { UserDefaults.standard.set(data, forKey: "blinkerColor") }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            errorMessage = "Couldn't change the login setting: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
