import SwiftUI
import AppKit
import Combine

struct ContentView: View {
    @ObservedObject var model: AppLauncherModel
    @FocusState private var searchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let apps = model.visibleApps
        let page = model.currentPage(in: apps)
        let count = LauncherGrid.pageCount(for: apps.count)
        VStack(spacing: 12) {
            searchBar
            GeometryReader { geometry in
                let width = geometry.size.width / CGFloat(LauncherGrid.columns)
                let height = geometry.size.height / CGFloat(LauncherGrid.rows)
                let size = max(24, min(128, width * 0.76, height - 36))
                if apps.isEmpty {
                    ContentUnavailableView("No Apps Found", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: 0),
                                             count: LauncherGrid.columns), spacing: 0) {
                        ForEach(LauncherGrid.page(page, in: apps)) { app in
                            tile(app, size: size)
                                .frame(width: width, height: height)
                        }
                    }
                    .id(page)
                    .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: page)
            HStack(spacing: 0) {
                if count > 1 {
                    ForEach(0..<count, id: \.self) { index in
                        Button { model.changePage(by: index - page) } label: {
                            Circle().fill(.white.opacity(index == page ? 1 : 0.4))
                                .frame(width: 7, height: 7)
                                .frame(width: 22, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Page \(index + 1) of \(count)")
                        .accessibilityAddTraits(index == page ? .isSelected : [])
                    }
                }
            }
            .frame(height: 24)
        }
        .frame(maxWidth: 1540)
        .padding(.horizontal, 48)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        .preferredColorScheme(.dark)
        .onAppear { searchFocused = true }
    }

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search", text: $model.searchQuery)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .accessibilityIdentifier("launcher-search")
            if !model.searchQuery.isEmpty {
                Button { model.searchQuery = ""; searchFocused = true } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 13)
        .frame(width: 240, height: 32)
        .glassEffect(.regular.interactive(), in: Capsule())
    }

    private func tile(_ app: AppIcon, size: CGFloat) -> some View {
        Button { model.launch(app) } label: {
            AppIconView(app: app, iconSize: size)
                .background(.white.opacity(model.selectedAppID == app.id ? 0.16 : 0),
                            in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("app-\(app.bundleIdentifier ?? app.name)")
        .contextMenu {
            Button("Hide App") { model.setHidden(app.id, hidden: true) }
        }
        .draggable(app.id.uuidString)
        .dropDestination(for: String.self) { values, _ in
            guard let raw = values.first, let source = UUID(uuidString: raw) else { return false }
            model.move(sourceID: source, before: app.id, inMostUsed: false)
            return true
        }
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
                let modifiers = NSEvent.ModifierFlags(rawValue: UInt(press.modifiers.rawValue))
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
