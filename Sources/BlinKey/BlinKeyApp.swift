import AppKit
import SwiftUI

@main
struct BlinKeyApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: delegate.model, openWindow: delegate.showWindow)
        } label: {
            MenuIcon(model: delegate.model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var window: NSWindow?
    private var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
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

private struct MenuIcon: View {
    @ObservedObject var model: AppModel

    @MainActor private static let unlitImage = makeMenuIcon(isLit: false)
    @MainActor private static let litImage = makeMenuIcon(isLit: true)

    var body: some View {
        Image(nsImage: model.isLit ? Self.litImage : Self.unlitImage)
            .accessibilityLabel("BlinKey")
    }

    @MainActor private static func makeMenuIcon(isLit: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 24, height: 18), flipped: true) { _ in
            NSColor.black.set()

            let arch = NSBezierPath()
            arch.move(to: NSPoint(x: 4, y: 13.0998))
            arch.line(to: NSPoint(x: 4, y: 11.5498))
            arch.curve(to: NSPoint(x: 5.68414, y: 7.48394), controlPoint1: NSPoint(x: 4, y: 10.0248), controlPoint2: NSPoint(x: 4.6058, y: 8.56227))
            arch.curve(to: NSPoint(x: 9.75, y: 5.7998), controlPoint1: NSPoint(x: 6.76247, y: 6.40561), controlPoint2: NSPoint(x: 8.22501, y: 5.7998))
            arch.curve(to: NSPoint(x: 13.8159, y: 7.48394), controlPoint1: NSPoint(x: 11.275, y: 5.7998), controlPoint2: NSPoint(x: 12.7375, y: 6.40561))
            arch.curve(to: NSPoint(x: 15.5, y: 11.5498), controlPoint1: NSPoint(x: 14.8942, y: 8.56227), controlPoint2: NSPoint(x: 15.5, y: 10.0248))
            arch.line(to: NSPoint(x: 15.5, y: 13.0998))
            arch.line(to: NSPoint(x: 13.7, y: 13.0998))
            arch.line(to: NSPoint(x: 13.7, y: 11.5498))
            arch.curve(to: NSPoint(x: 12.5431, y: 8.75673), controlPoint1: NSPoint(x: 13.7, y: 10.5022), controlPoint2: NSPoint(x: 13.2838, y: 9.4975))
            arch.curve(to: NSPoint(x: 9.75, y: 7.5998), controlPoint1: NSPoint(x: 11.8023, y: 8.01596), controlPoint2: NSPoint(x: 10.7976, y: 7.5998))
            arch.curve(to: NSPoint(x: 6.95693, y: 8.75673), controlPoint1: NSPoint(x: 8.70239, y: 7.5998), controlPoint2: NSPoint(x: 7.6977, y: 8.01596))
            arch.curve(to: NSPoint(x: 5.8, y: 11.5498), controlPoint1: NSPoint(x: 6.21616, y: 9.4975), controlPoint2: NSPoint(x: 5.8, y: 10.5022))
            arch.line(to: NSPoint(x: 5.8, y: 13.0998))
            arch.close()
            arch.fill()

            NSBezierPath(roundedRect: NSRect(x: 1.5, y: 14.5, width: 16.5, height: 2.5), xRadius: 1.25, yRadius: 1.25).fill()

            let dotRect = NSRect(x: 16.1001, y: 5.75, width: 3.6, height: 3.6)
            if isLit {
                NSBezierPath(ovalIn: dotRect).fill()
                NSBezierPath(roundedRect: NSRect(x: 17.3999, y: 1, width: 1, height: 2.95), xRadius: 0.5, yRadius: 0.5).fill()

                let ray = NSBezierPath()
                ray.move(to: NSPoint(x: 20.25, y: 4.8299))
                ray.line(to: NSPoint(x: 21.92, y: 3.3999))
                ray.lineWidth = 1
                ray.lineCapStyle = .round
                ray.stroke()
            } else {
                let ring = NSBezierPath(ovalIn: dotRect.insetBy(dx: 0.45, dy: 0.45))
                ring.lineWidth = 0.9
                ring.stroke()
            }

            return true
        }
        image.isTemplate = true
        return image
    }
}

private struct MenuContent: View {
    @ObservedObject var model: AppModel
    let openWindow: () -> Void

    var body: some View {
        ForEach(model.rules.filter(\.isEnabled)) { rule in
            Text("\(rule.appName): \(model.status(of: rule))")
        }
        Divider()
        Button("Shh Until Something New (Double-Tap Caps Lock)", action: model.hush).disabled(!model.canHush)
        Toggle("Pause Blinking", isOn: $model.isPaused)
        Button("Edit Rules…", action: openWindow)
        Toggle("Open at Login", isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))
        Divider()
        Button("Quit BlinKey") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
