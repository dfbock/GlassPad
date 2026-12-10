import SwiftUI

@main
struct GlassPadApp: App {
    @StateObject private var model = AppLauncherModel()

    var body: some Scene {
        WindowGroup("GlassPad") {
            ContentView(model: model)
                .frame(minWidth: 720, minHeight: 540)
        }
        .windowStyle(.hiddenTitleBar)

        MenuBarExtra("GlassPad", systemImage: "square.grid.3x3.fill") {
            Button("Show GlassPad") { model.showLauncher() }
            Button("Refresh Apps") { model.refresh() }
            Divider()
            SettingsLink { Text("Settings…") }
            Button("Quit GlassPad") { NSApplication.shared.terminate(nil) }
        }

        Settings {
            SettingsView(model: model)
                .frame(width: 360)
        }
    }
}
