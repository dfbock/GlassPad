import AppKit
import SwiftUI

@MainActor
final class LauncherDelegate: NSObject, NSApplicationDelegate {
    let model = AppLauncherModel()
    private lazy var panel = LauncherPanel(model: model)

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.panel = panel
        model.showLauncher()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        model.showLauncher()
        return false
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if panel.isVisible { panel.present(on: panel.screen) }
    }
}

final class LauncherPanel: NSPanel {
    private let model: AppLauncherModel
    private var scrollDistance: CGFloat = 0
    private var changedPage = false
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(model: AppLauncherModel) {
        self.model = model
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .ignoresCycle]
    }

    func present(on display: NSScreen? = nil) {
        guard let screen = display ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                ?? NSScreen.main else { return }
        let frame = screen.frame
        let visible = screen.visibleFrame
        // Only the controls avoid the menu bar and Dock. The backdrop fills the display.
        let insets = EdgeInsets(top: frame.maxY - visible.maxY, leading: visible.minX - frame.minX,
                                bottom: visible.minY - frame.minY, trailing: frame.maxX - visible.maxX)
        let root = ContentView(model: model)
            .padding(insets)
            .background {
                LauncherBackground()
                    .allowsHitTesting(false)
                    .overlay {
                        Color.clear.contentShape(Rectangle()).onTapGesture { [weak self] in
                            self?.orderOut(nil)
                        }
                    }
                    .ignoresSafeArea()
            }
            .ignoresSafeArea()
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        contentView = host
        setFrame(frame, display: true)
        makeKeyAndOrderFront(nil)
    }

    override func resignKey() {
        super.resignKey()
        orderOut(nil)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) {
            guard event.momentumPhase.isEmpty else { return }
            if event.phase.contains(.began) || event.phase.isEmpty {
                scrollDistance = 0
                changedPage = false
            }
            scrollDistance += event.scrollingDeltaX
            if !changedPage && (abs(scrollDistance) >= 35 || !event.hasPreciseScrollingDeltas) {
                model.changePage(by: scrollDistance < 0 ? 1 : -1)
                changedPage = true
            }
            return
        }
        // Handle navigation before the search field's editor consumes the keys.
        if event.type == .keyDown, event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
           (firstResponder as? NSTextView)?.hasMarkedText() != true {
            switch event.keyCode {
            case 53:
                if model.searchQuery.isEmpty { model.hideLauncher() } else { model.searchQuery = "" }
            case 36, 76: model.launchSelected()
            case 116: model.changePage(by: -1)
            case 121: model.changePage(by: 1)
            case 123 where model.searchQuery.isEmpty: model.moveSelection(.left)
            case 124 where model.searchQuery.isEmpty: model.moveSelection(.right)
            case 125: model.moveSelection(.down)
            case 126: model.moveSelection(.up)
            default: super.sendEvent(event)
            }
            return
        }
        super.sendEvent(event)
    }
}
