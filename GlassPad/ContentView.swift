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
                    appGrid(model.mostUsedApps)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(model.searchQuery.isEmpty ? "All Apps" : "Search Results")
                    .font(.headline)
                if model.visibleApps.isEmpty {
                    ContentUnavailableView("No Apps Found", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    appGrid(model.visibleApps)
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

    private func appGrid(_ apps: [AppIcon]) -> some View {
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
                    if apps == model.mostUsedApps { Button("Remove from Most Used") { model.removeFromMostUsed(app.id) } }
                }
                .draggable(app.id.uuidString)
                .dropDestination(for: String.self) { values, _ in
                    guard let raw = values.first, let source = UUID(uuidString: raw) else { return false }
                    model.move(sourceID: source, before: app.id, inMostUsed: apps == model.mostUsedApps)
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
                Text("Option–L").foregroundStyle(.secondary)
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
    }
}
