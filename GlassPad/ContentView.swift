import SwiftUI
import AppKit

struct ContentView: View {
    @ObservedObject var model: AppLauncherModel
    @FocusState private var searchFocused: Bool

    private let columns = [GridItem(.adaptive(minimum: 90, maximum: 120), spacing: 20)]

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                TextField("Search Apps", text: $model.searchQuery)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 420)
                    .focused($searchFocused)
                    .onChange(of: model.searchQuery) { _, _ in model.resetSelection() }
                Button { model.refresh() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                SettingsLink { Image(systemName: "gearshape") }
                    .help("Settings")
            }
            .padding(.top, 16)

            if !model.mostUsedApps.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Most Used").font(.headline)
                    appGrid(model.mostUsedApps, section: .mostUsed)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(model.searchQuery.isEmpty ? "All Apps" : "Search Results")
                    .font(.headline)
                if model.visibleApps.isEmpty {
                    ContentUnavailableView("No Apps Found", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    appGrid(model.visibleApps, section: .main)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 20)
        .background(.ultraThinMaterial)
        .onAppear { searchFocused = true }
        .onMoveCommand { direction in model.moveSelection(direction) }
        .onKeyPress(.return) { model.launchSelected(); return .handled }
        .onKeyPress(.escape) { if model.searchQuery.isEmpty { model.hideLauncher() } else { model.searchQuery = "" }; return .handled }
    }

    private func appGrid(_ apps: [AppIcon], section: LauncherSection) -> some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                Button { model.launch(app) } label: {
                    AppIconView(app: app)
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(model.selectedAppID == app.id ? Color.accentColor.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("app-\(app.bundleIdentifier ?? app.name)")
                .contextMenu {
                    Button(app.isHidden ? "Unhide App" : "Hide App") { model.setHidden(app.id, hidden: !app.isHidden) }
                    if section == .mostUsed { Button("Remove from Most Used") { model.removeFromMostUsed(app.id) } }
                }
                .draggable(app.id.uuidString)
                .dropDestination(for: String.self) { values, _ in
                    guard let raw = values.first, let source = UUID(uuidString: raw) else { return false }
                    model.move(sourceID: source, before: app.id, inMostUsed: section == .mostUsed)
                    return true
                }
                .onHover { hovering in if hovering { model.select(app, at: index) } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppLauncherModel

    var body: some View {
        Form {
            Toggle("Search inside ~/Applications", isOn: $model.searchUserApplications)
            HStack {
                Text("Global shortcut")
                Spacer()
                ShortcutRecorder(model: model)
            }
            if !model.hasAccessibilityPermission {
                Text("Enable GlassPad in System Settings → Privacy & Security → Accessibility to use the global shortcut.")
                    .font(.caption)
                Button("Open Accessibility Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
            } else {
                Label("Global shortcut is active", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
            Button("Refresh Apps") { model.refresh() }
        }
        .padding(20)
        .onChange(of: model.searchUserApplications) { _, _ in model.refresh() }
        .onAppear { model.refreshAccessibilityPermission() }
    }
}

private struct ShortcutRecorder: View {
    @ObservedObject var model: AppLauncherModel
    @StateObject private var state = ShortcutRecorderState()

    var body: some View {
        Button(state.recording ? "Press shortcut…" : shortcutDescription) { state.recording = true }
            .buttonStyle(.bordered)
            .focusable(state.recording)
            .onKeyPress { press in
                guard state.recording else { return .ignored }
                guard let character = press.characters.lowercased().first,
                      let keyCode = Self.keyCode(for: character),
                      !press.modifiers.intersection([.command, .option, .control, .shift]).isEmpty else { return .handled }
                let modifiers = NSEvent.ModifierFlags(rawValue: UInt(UInt(press.modifiers.raw)Value))
                model.updateShortcut(keyCode: keyCode, modifiers: modifiers)
                state.recording = false
                return .handled
            }
            .accessibilityLabel(state.recording ? "Press a key with one or more modifiers" : "Global keyboard shortcut, \(shortcutDescription)")
    }

    private var shortcutDescription: String {
        let modifiers = NSEvent.ModifierFlags(rawValue: model.shortcutModifiersRaw).intersection(.deviceIndependentFlagsMask)
        let key = Self.keyName(for: model.shortcutKeyCode)
        return "\(modifiers.contains(.control) ? "⌃" : "")\(modifiers.contains(.option) ? "⌥" : "")\(modifiers.contains(.shift) ? "⇧" : "")\(modifiers.contains(.command) ? "⌘" : "")\(key)"
    }

    private static func keyCode(for character: Character) -> UInt16? {
        let keys: [Character: UInt16] = ["a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46]
        return keys[character]
    }

    private static func keyName(for code: UInt16) -> String {
        let keys: [UInt16: String] = [0:"A", 1:"S", 2:"D", 3:"F", 4:"H", 5:"G", 6:"Z", 7:"X", 8:"C", 9:"V", 11:"B", 12:"Q", 13:"W", 14:"E", 15:"R", 16:"Y", 17:"T", 18:"1", 19:"2", 20:"3", 21:"4", 22:"6", 23:"5", 24:"=", 25:"9", 26:"7", 27:"-", 28:"8", 29:"0", 31:"O", 32:"U", 34:"I", 35:"P", 37:"L", 38:"J", 40:"K", 45:"N", 46:"M"]
        return keys[code] ?? "?"
    }
}

private final class ShortcutRecorderState: ObservableObject {
    @Published var recording = false
}
