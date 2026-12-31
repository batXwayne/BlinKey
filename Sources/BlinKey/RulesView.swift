import BlinKeyCore
import SwiftUI
import UniformTypeIdentifiers

struct RulesView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selection) {
                Section("Apps") {
                    ForEach(model.rules) { rule in
                        RuleRow(rule: rule, status: model.status(of: rule), isActive: model.isActive(rule))
                            .tag(SidebarSelection.rule(rule.id))
                    }
                }
                Section("General") {
                    Label("Settings & Shortcuts", systemImage: "gearshape")
                        .tag(SidebarSelection.companion)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
            .onDeleteCommand(perform: deleteSelected)
            .toolbar {
                AddRuleMenu(existing: Set(model.rules.map(\.bundleID)), add: add)
            }
        } detail: {
            switch model.selection {
            case .rule(let id):
                if let index = model.rules.firstIndex(where: { $0.id == id }) {
                    RuleEditor(rule: binding(for: model.rules[index]), model: model, delete: deleteSelected)
                } else {
                    emptyDetail
                }
            case .companion:
                CompanionSettingsView(model: model)
            case nil:
                emptyDetail
            }
        }
        .frame(minWidth: 640, minHeight: 460)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .padding(10).frame(maxWidth: .infinity).background(.bar)
            }
        }
        .onAppear {
            if model.selection == nil {
                model.selection = model.rules.first.map { .rule($0.id) } ?? .companion
            }
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
        } message: { Text(model.errorMessage ?? "") }
    }

    private var emptyDetail: some View {
        ContentUnavailableView("No rule selected", systemImage: "capslock",
                               description: Text("Add an app with the + button, then choose how the light should blink."))
    }

    /// Looks the rule up by id, so a view that outlives a deleted rule can't index out of range.
    private func binding(for rule: Rule) -> Binding<Rule> {
        Binding(
            get: { model.rules.first { $0.id == rule.id } ?? rule },
            set: { new in
                if let index = model.rules.firstIndex(where: { $0.id == rule.id }) { model.rules[index] = new }
            })
    }

    private func add(bundleID: String, name: String) {
        if let existing = model.rules.first(where: { $0.bundleID == bundleID }) {
            model.selection = .rule(existing.id)
            return
        }
        let rule = Rule(bundleID: bundleID, appName: name)
        model.rules.append(rule)
        model.selection = .rule(rule.id)
    }

    private func deleteSelected() {
        guard case .rule(let id) = model.selection,
              let index = model.rules.firstIndex(where: { $0.id == id }) else { return }
        model.rules.remove(at: index)
        model.selection = model.rules.isEmpty ? .companion : .rule(model.rules[min(index, model.rules.count - 1)].id)
    }
}

private struct AppIcon: View {
    let bundleID: String

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
        } else {
            Image(systemName: "app.dashed").resizable()
        }
    }
}

private struct RuleRow: View {
    let rule: Rule
    let status: String
    let isActive: Bool

    var body: some View {
        HStack {
            AppIcon(bundleID: rule.bundleID).frame(width: 28, height: 28)
            VStack(alignment: .leading) {
                Text(rule.appName)
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if isActive {
                Circle().fill(.green).frame(width: 7, height: 7).accessibilityLabel("Blinking")
            }
        }
        .opacity(rule.isEnabled ? 1 : 0.5)
    }
}

private struct AddRuleMenu: View {
    let existing: Set<String>
    let add: (String, String) -> Void

    var body: some View {
        Menu {
            ForEach(candidates, id: \.bundleIdentifier) { app in
                Button(app.localizedName ?? app.bundleIdentifier!) {
                    add(app.bundleIdentifier!, app.localizedName ?? app.bundleIdentifier!)
                }
            }
            Divider()
            Button("Choose Another App…", action: choose)
        } label: {
            Label("Add App", systemImage: "plus")
        }
        .help("Add an app to watch")
    }

    private var candidates: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier.map { !existing.contains($0) } == true }
            .sorted { ($0.localizedName ?? "").localizedCaseInsensitiveCompare($1.localizedName ?? "") == .orderedAscending }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        add(id, FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
    }
}

private struct RuleEditor: View {
    @Binding var rule: Rule
    @ObservedObject var model: AppModel
    let delete: () -> Void

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    AppIcon(bundleID: rule.bundleID).frame(width: 40, height: 40)
                    VStack(alignment: .leading) {
                        Text(rule.appName).font(.title2.bold())
                        Text(model.status(of: rule)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    KeyPreview(isLit: model.isLit, dotColor: model.blinkerColor)
                    Toggle("Enabled", isOn: $rule.isEnabled).labelsHidden().toggleStyle(.switch)
                }
            }
            Section("Pattern") {
                Stepper(value: $rule.pattern.blinks, in: 1...10) {
                    LabeledContent("Blinks", value: "\(rule.pattern.blinks)")
                }
                slider("Light on", value: $rule.pattern.onTime, in: 0.05...1, step: 0.05)
                slider("Light off", value: $rule.pattern.offTime, in: 0.05...1, step: 0.05)
                slider("Pause before repeating", value: $rule.pattern.pause, in: 0.5...30, step: 0.5)
                Button("Try It on the Keyboard") { model.preview(rule.pattern) }
            }
            Section {
                Picker("Keep blinking", selection: $rule.stopMode) {
                    Text("Less and less until I read it").tag(StopMode.fading)
                    Text("Steadily until I read it").tag(StopMode.untilRead)
                    Text("A set number of times").tag(StopMode.rounds)
                }
                if rule.stopMode == .rounds {
                    Stepper(value: $rule.rounds, in: 1...50) {
                        LabeledContent("Repeats per notification", value: "\(rule.rounds)")
                    }
                }
            } footer: {
                Text("BlinKey watches \(rule.appName)'s unread count, the number on its Dock icon. \(rule.appName) must be open.\n\nDouble-tap Caps Lock to quiet the light until something new arrives.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button("Delete Rule", role: .destructive, action: delete)
        }
        .formStyle(.grouped)
    }

    private func slider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double) -> some View {
        LabeledContent(title) {
            HStack {
                // Snapping by hand avoids the tick marks SwiftUI draws for a stepped slider.
                Slider(value: Binding(get: { value.wrappedValue },
                                      set: { value.wrappedValue = ($0 / step).rounded() * step }), in: range)
                    .accessibilityLabel(title)
                Text("\(value.wrappedValue.formatted(.number.precision(.fractionLength(step < 0.1 ? 2 : 1)))) s")
                    .monospacedDigit().frame(width: 52, alignment: .trailing)
            }
            .frame(width: 240)
        }
    }
}

/// A small Caps Lock key whose light mirrors the real one while BlinKey is blinking it.
private struct KeyPreview: View {
    let isLit: Bool
    let dotColor: BlinkerColor

    private var activeColor: Color {
        Color(red: dotColor.red, green: dotColor.green, blue: dotColor.blue)
    }

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color(white: 0.13))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.primary.opacity(0.2), lineWidth: 0.75)
            )
            .frame(width: 66, height: 36)
            .overlay(alignment: .topLeading) {
                Circle().fill(isLit ? activeColor : Color(white: 0.3))
                    .shadow(color: isLit ? activeColor : .clear, radius: 4)
                    .frame(width: 5, height: 5).padding(6)
            }
            .overlay(alignment: .bottomLeading) {
                Text("caps lock").font(.system(size: 9)).foregroundStyle(.white).padding(5)
            }
            .accessibilityHidden(true)
    }
}

private struct CompanionSettingsView: View {
    @ObservedObject var model: AppModel

    private var colorBinding: Binding<Color> {
        Binding(
            get: {
                Color(red: model.blinkerColor.red, green: model.blinkerColor.green, blue: model.blinkerColor.blue)
            },
            set: { newColor in
                if let rgb = NSColor(newColor).usingColorSpace(.sRGB) {
                    model.blinkerColor = BlinkerColor(
                        red: Double(rgb.redComponent),
                        green: Double(rgb.greenComponent),
                        blue: Double(rgb.blueComponent)
                    )
                }
            }
        )
    }

    var body: some View {
        Form {
            Section("Companion") {
                Toggle("Show companion on blink", isOn: $model.companionEnabled)
                Picker("Style", selection: $model.companionStyle) {
                    ForEach(CompanionStyle.allCases, id: \.self) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                LabeledContent("Blinker dot color") {
                    HStack(spacing: 8) {
                        ForEach(BlinkerColor.presets, id: \.name) { preset in
                            let swatch = Color(red: preset.color.red, green: preset.color.green, blue: preset.color.blue)
                            let isSelected = model.blinkerColor == preset.color
                            Button {
                                model.blinkerColor = preset.color
                            } label: {
                                Circle()
                                    .fill(swatch)
                                    .frame(width: 18, height: 18)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.primary.opacity(isSelected ? 0.85 : 0.18), lineWidth: isSelected ? 2 : 0.75)
                                            .padding(isSelected ? -2 : 0)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(preset.name)
                            .accessibilityLabel(preset.name)
                        }
                        ColorPicker("", selection: colorBinding, supportsOpacity: false)
                            .labelsHidden()
                            .help("Choose custom color")
                        if model.blinkerColor != .lime {
                            Button("Reset") { model.blinkerColor = .lime }
                                .buttonStyle(.link)
                        }
                    }
                }
                HStack(spacing: 10) {
                    Button("Preview Companion") { model.previewCompanion() }
                    Button("Show Unread Apps") { model.toggleUnreadApps() }
                }
            }
            Section {
                ForEach(ShortcutAction.allCases, id: \.self) { action in
                    LabeledContent(action.title) {
                        ShortcutRecorder(
                            shortcut: Binding(
                                get: { model.shortcuts[action] },
                                set: { model.setShortcut($0, for: action) }
                            ),
                            onInvalid: { model.errorMessage = $0 }
                        )
                    }
                }
            } header: {
                Text("Keyboard Shortcuts")
            } footer: {
                Text("Click Record and press a key combination including Control (⌃), Option (⌥), or Command (⌘). Press Esc to cancel or Delete to clear. Shortcuts work globally without Accessibility permission.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("App") {
                Toggle("Pause Blinking", isOn: $model.isPaused)
                Toggle("Open at Login", isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))
                HStack(spacing: 10) {
                    Button("Shh Until Something New", action: model.hush).disabled(!model.canHush)
                    Button("Quit BlinKey", role: .destructive) { NSApp.terminate(nil) }
                }
            }
        }
        .formStyle(.grouped)
    }
}
