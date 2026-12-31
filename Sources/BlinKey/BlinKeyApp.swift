import AppKit
import SwiftUI

@main
enum BlinKeyMain {
    @MainActor private static let delegate = AppDelegate()

    @MainActor static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var window: NSWindow?
    private var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.onOpenWindow = { [weak self] in self?.showWindow() }
        // Give the light back to macOS even when BlinKey is stopped from a terminal.
        for number in [SIGTERM, SIGINT] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            signals.append(source)
        }
        if model.isFirstLaunch { showWindow() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { model.shutDown() }

    func showWindow() {
        if window == nil {
            let new = NSWindow(contentViewController: NSHostingController(rootView: RulesView(model: model)))
            new.title = "BlinKey"
            new.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            new.setContentSize(NSSize(width: 720, height: 540))
            new.isReleasedWhenClosed = false
            new.center()
            window = new
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
