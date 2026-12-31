import AppKit
import BlinKeyCore
import SwiftUI

struct ShortcutRecorder: NSViewRepresentable {
    @Binding var shortcut: KeyShortcut?
    var onInvalid: (String) -> Void = { _ in }

    func makeNSView(context: Context) -> ShortcutRecorderView {
        let view = ShortcutRecorderView()
        view.onChange = { shortcut = $0 }
        view.onInvalid = onInvalid
        view.shortcut = shortcut
        return view
    }

    func updateNSView(_ view: ShortcutRecorderView, context: Context) {
        view.shortcut = shortcut
        view.onChange = { shortcut = $0 }
        view.onInvalid = onInvalid
    }
}

@MainActor
final class ShortcutRecorderView: NSView {
    var shortcut: KeyShortcut? {
        didSet { if oldValue != shortcut { updateAppearance() } }
    }
    var onChange: ((KeyShortcut?) -> Void)?
    var onInvalid: ((String) -> Void)?

    private let button = NSButton()
    private let clearButton = NSButton()
    private var monitor: Any?
    private var isRecording = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        button.bezelStyle = .rounded
        button.controlSize = .regular
        button.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
        button.target = self
        button.action = #selector(toggleRecording)
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)

        clearButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear shortcut")
        clearButton.isBordered = false
        clearButton.contentTintColor = .secondaryLabelColor
        clearButton.target = self
        clearButton.action = #selector(clearShortcut)
        clearButton.toolTip = "Clear shortcut"

        let stack = NSStackView(views: [button, clearButton])
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 124),
        ])
        updateAppearance()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { stopRecording() }
        super.viewWillMove(toWindow: newWindow)
    }

    @objc private func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    @objc private func clearShortcut() {
        stopRecording()
        shortcut = nil
        onChange?(nil)
    }

    private func startRecording() {
        isRecording = true
        updateAppearance()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 {
                self.stopRecording()
                return nil
            }
            if event.keyCode == 51 || event.keyCode == 117 {
                self.stopRecording()
                self.shortcut = nil
                self.onChange?(nil)
                return nil
            }
            guard let captured = KeyShortcut.from(event: event) else {
                self.onInvalid?("Include Control (⌃), Option (⌥), or Command (⌘) in a global shortcut.")
                return nil
            }
            self.stopRecording()
            self.shortcut = captured
            self.onChange?(captured)
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        updateAppearance()
    }

    private func updateAppearance() {
        if isRecording {
            button.title = "Press keys…"
            button.contentTintColor = .controlAccentColor
            clearButton.isHidden = true
        } else if let shortcut {
            button.title = shortcut.displayString
            button.contentTintColor = .labelColor
            clearButton.isHidden = false
        } else {
            button.title = "Record"
            button.contentTintColor = .secondaryLabelColor
            clearButton.isHidden = true
        }
    }
}
