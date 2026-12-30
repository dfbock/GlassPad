import SwiftUI

// Replace this view to change the entire backdrop independently of panel and grid layout.
struct LauncherBackground: View {
    var body: some View {
        DesktopBlur()
            .overlay(Color.black.opacity(0.26))
    }
}

private struct DesktopBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .fullScreenUI
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
