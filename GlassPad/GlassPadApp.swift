import SwiftUI

@main
struct GlassPadApp: App {
    @NSApplicationDelegateAdaptor(LauncherDelegate.self) private var delegate
    private var model: AppLauncherModel { delegate.model }

    var body: some Scene {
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
