import AppKit
import SwiftUI

@MainActor
final class CompanionController {
    private let state = CompanionState()
    private unowned let model: AppModel
    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?
    private var orderOutWorkItem: DispatchWorkItem?
    private var previewTask: Task<Void, Never>?
    private var isPinned = false
    private var screenObserver: NSObjectProtocol?

    init(model: AppModel) {
        self.model = model
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.repositionPanel() }
        }
    }

    func updateUnread(_ items: [CompanionState.UnreadItem]) {
        state.unreadItems = items
        if state.mode == .tray, state.isExpanded {
            repositionPanel(expanded: true)
        }
    }

    func showBurst(duration: Double, mood: CompanionMood) {
        guard model.companionEnabled else { return }
        if state.mode == .tray && state.isExpanded { return }
        cancelPending()
        state.mood = mood
        ensurePanel()
        state.mode = .peek
        state.isExpanded = false
        repositionPanel(expanded: false)
        panel?.ignoresMouseEvents = false
        panel?.orderFrontRegardless()
        DispatchQueue.main.async { [weak self] in
            withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                self?.state.isShown = true
            }
        }
        scheduleAutoHide(after: max(duration + 1.0, 2.0))
    }

    func showShushed() {
        guard state.isShown || state.isExpanded else { return }
        cancelPending()
        isPinned = false
        state.blinkPulse = false
        state.mood = .shushed
        let item = DispatchWorkItem { [weak self] in
            self?.collapseAndHide()
        }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: item)
    }

    func togglePeek() {
        guard model.companionEnabled else {
            model.companionEnabled = true
            peekPinned()
            return
        }
        if state.isExpanded || (state.isShown && isPinned) {
            isPinned = false
            collapseAndHide()
        } else {
            peekPinned()
        }
    }

    func toggleExpanded() {
        if state.mode == .tray && state.isExpanded {
            isPinned = false
            collapseAndHide()
        } else {
            expandTray()
        }
    }

    func preview() {
        cancelPending()
        isPinned = false
        state.mood = .alert
        ensurePanel()

        let keepTray = state.mode == .tray && state.isExpanded
        if !keepTray {
            state.mode = .peek
            state.isExpanded = false
            repositionPanel(expanded: false)
            panel?.ignoresMouseEvents = false
            panel?.orderFrontRegardless()
            DispatchQueue.main.async { [weak self] in
                withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                    self?.state.isShown = true
                }
            }
        }

        previewTask = Task { @MainActor [weak self] in
            if !keepTray {
                try? await Task.sleep(for: .seconds(0.22))
            }
            for _ in 0..<3 {
                guard !Task.isCancelled, let self else { return }
                self.state.blinkPulse = true
                try? await Task.sleep(for: .seconds(0.32))
                guard !Task.isCancelled else { return }
                self.state.blinkPulse = false
                try? await Task.sleep(for: .seconds(0.22))
            }
            guard !Task.isCancelled, let self else { return }
            self.previewTask = nil
            if !keepTray {
                self.scheduleAutoHide(after: 0.9)
            } else {
                self.state.mood = self.state.unreadItems.isEmpty ? .peeked : .alert
            }
        }
    }

    func setEnabled(_ enabled: Bool) {
        if !enabled {
            isPinned = false
            collapseAndHide()
        }
    }

    func shutDown() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        cancelPending()
        panel?.orderOut(nil)
        panel = nil
    }

    private func cancelPending() {
        previewTask?.cancel()
        previewTask = nil
        hideWorkItem?.cancel()
        hideWorkItem = nil
        orderOutWorkItem?.cancel()
        orderOutWorkItem = nil
        state.blinkPulse = false
    }

    private func peekPinned() {
        cancelPending()
        isPinned = true
        state.mood = state.unreadItems.isEmpty ? .peeked : .alert
        ensurePanel()
        state.mode = .peek
        state.isExpanded = false
        repositionPanel(expanded: false)
        panel?.ignoresMouseEvents = false
        panel?.orderFrontRegardless()
        DispatchQueue.main.async { [weak self] in
            withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                self?.state.isShown = true
            }
        }
    }

    private func expandTray() {
        cancelPending()
        isPinned = true
        state.mood = state.unreadItems.isEmpty ? .peeked : .alert
        ensurePanel()
        state.mode = .tray
        state.isShown = false
        repositionPanel(expanded: true)
        panel?.ignoresMouseEvents = false
        panel?.orderFrontRegardless()
        DispatchQueue.main.async { [weak self] in
            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                self?.state.isExpanded = true
            }
        }
    }

    private func collapseAndHide() {
        cancelPending()
        panel?.ignoresMouseEvents = true

        if state.mode == .tray {
            withAnimation(.easeIn(duration: 0.18)) {
                state.isExpanded = false
            }
            let item = DispatchWorkItem { [weak self] in
                guard let self, !self.state.isExpanded else { return }
                self.panel?.orderOut(nil)
                self.state.mode = .peek
                self.state.isShown = false
            }
            orderOutWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.21, execute: item)
        } else {
            withAnimation(.easeIn(duration: 0.18)) {
                state.isShown = false
            }
            let item = DispatchWorkItem { [weak self] in
                guard let self, !self.state.isShown else { return }
                self.panel?.orderOut(nil)
            }
            orderOutWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.21, execute: item)
        }
    }

    private func scheduleAutoHide(after delay: Double) {
        guard !isPinned, state.mode == .peek else { return }
        hideWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, !self.isPinned, self.state.mode == .peek else { return }
            if self.state.isHovered {
                self.scheduleAutoHide(after: 0.8)
                return
            }
            self.collapseAndHide()
        }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func ensurePanel() {
        guard panel == nil else { return }
        let view = CompanionView(
            state: state,
            model: model,
            onCharacterClick: { [weak self] in self?.toggleExpanded() },
            onOpenApp: { [weak self] bundleID in self?.openApp(bundleID) },
            onShush: { [weak self] in self?.model.hush() },
            onOpenSettings: { [weak self] in
                guard let self else { return }
                self.isPinned = false
                self.collapseAndHide()
                self.model.openSettingsWindow()
            }
        )
        let host = NSHostingController(rootView: view)
        host.view.wantsLayer = true
        host.view.layer?.backgroundColor = .clear

        let newPanel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 66, height: 34),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.contentViewController = host
        newPanel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        newPanel.backgroundColor = .clear
        newPanel.isOpaque = false
        newPanel.hasShadow = false
        newPanel.hidesOnDeactivate = false
        newPanel.ignoresMouseEvents = true
        newPanel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel = newPanel
    }

    private func activeScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    private func repositionPanel(expanded: Bool? = nil) {
        guard let panel, let screen = activeScreen() else { return }
        let isExpanded = expanded ?? (state.mode == .tray)
        let topInset = screen.safeAreaInsets.top
        let hasNotch = topInset > 0 && screen.auxiliaryTopLeftArea != nil && screen.auxiliaryTopRightArea != nil
        state.hasNotch = hasNotch

        if hasNotch, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let notchLeft = screen.frame.minX + left.width
            let notchRight = screen.frame.maxX - right.width
            let notchW = max(notchRight - notchLeft, 160)
            let notchH = max(topInset, 32)
            state.notchWidth = notchW
            state.notchHeight = notchH

            if isExpanded {
                let extraItems = max(0, state.unreadItems.count - 2)
                let width = min(max(notchW + 132 + CGFloat(extraItems * 40), 328), min(492, screen.frame.width - 24))
                let height = notchH + 64
                let centerX = (notchLeft + notchRight) / 2
                let x = min(max(centerX - width / 2, screen.frame.minX + 12), screen.frame.maxX - width - 12)
                panel.setFrame(NSRect(x: x, y: screen.frame.maxY - height, width: width, height: height), display: true)
            } else {
                let width: CGFloat = 66
                let height = max(notchH, 34)
                panel.setFrame(NSRect(x: notchRight - 10, y: screen.frame.maxY - height, width: width, height: height), display: true)
            }
        } else {
            state.notchHeight = 32
            if isExpanded {
                let extraItems = max(0, state.unreadItems.count - 2)
                let width = min(max(328 + CGFloat(extraItems * 40), 328), min(492, screen.frame.width - 24))
                let height: CGFloat = 74
                let x = screen.frame.midX - width / 2
                panel.setFrame(NSRect(x: x, y: screen.frame.maxY - height, width: width, height: height), display: true)
            } else {
                let width: CGFloat = 74
                let height: CGFloat = 40
                panel.setFrame(NSRect(x: screen.frame.midX - width / 2, y: screen.frame.maxY - height, width: width, height: height), display: true)
            }
        }
    }

    private func openApp(_ bundleID: String) {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
        isPinned = false
        collapseAndHide()
    }
}
