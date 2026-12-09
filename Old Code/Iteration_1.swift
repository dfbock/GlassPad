//
//  ContentView.swift
//  GlassPad
//
//  Created by David Bockhorn on 8/13/25.
//

import SwiftUI
import AppKit
import Combine

// MARK: - App Entry
@main
struct LaunchpadGlassApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var appManager = AppDiscoveryManager()
    @StateObject private var windowManager = WindowManager()
    @StateObject private var shortcutManager = GlobalShortcutManager()
    

    var body: some Scene {
        WindowGroup("GlassPad") { // AddItemHere: Set your app window title
            ContentView(settings: settings, appManager: appManager)
                .environmentObject(windowManager)
                .onAppear {
                    appManager.discoverApps(useExtendedSearch: settings.useExtendedSearch)
                    shortcutManager.checkPermission()
                    shortcutManager.startListening {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                            windowManager.toggleWindow()
                        }
                    }
                }
        }
        }

        
    func Settings() {
            SettingsView(settings: settings, shortcutManager: shortcutManager)
        }

    func MenuBarExtra("LaunchpadGlass", systemImage: "rectangle.grid.3x2") { // AddItemHere: Menu bar icon title and systemImage
            Button("Settings…") { // AddItemHere: Menu item text
                NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
            }
            Divider()
            Button("Quit") { // AddItemHere: Menu item text
                NSApplication.shared.terminate(nil)
            }
        }
    }


// MARK: - Window Manager
class WindowManager: ObservableObject {
    private var window: NSWindow?

    func setMainWindow(_ window: NSWindow) { self.window = window }

    func showWindow() {
        DispatchQueue.main.async {
            self.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func hideWindow() {
        DispatchQueue.main.async {
            self.window?.orderOut(nil)
        }
    }
    func toggleWindow() {
        if window?.isVisible == true { withAnimation(.easeIn(duration: 0.25)) { hideWindow() } }
        else { withAnimation(.easeOut(duration: 0.25)) { showWindow() } }
    }
}

// MARK: - Global Shortcut Manager
class GlobalShortcutManager: ObservableObject {
    @Published var shortcut: KeyEquivalent {
        didSet { UserDefaults.standard.set(String(shortcut.character), forKey: "shortcutKey") }
    }
    @Published var modifiers: NSEvent.ModifierFlags {
        didSet { UserDefaults.standard.set(modifiers.rawValue, forKey: "shortcutModifiers") }
    }

    @Published var hasAccessibilityPermission = false
    private var monitor: Any?

    init() {
        let key = UserDefaults.standard.string(forKey: "shortcutKey") ?? "l"
        self.shortcut = KeyEquivalent(Character(key))
        let rawModifiers = UserDefaults.standard.object(forKey: "shortcutModifiers") as? UInt ?? NSEvent.ModifierFlags.option.rawValue
        self.modifiers = NSEvent.ModifierFlags(rawValue: rawModifiers)
    }
     
    //rework acessibility check interval
    func checkPermission() { hasAccessibilityPermission = AXIsProcessTrusted() }

    func startListening(launchAction: @escaping () -> Void) {
        stopListening()
        guard hasAccessibilityPermission else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == self.shortcut.keyCode &&
               event.modifierFlags.intersection(.deviceIndependentFlagsMask) == self.modifiers {
                launchAction()
            }
        }
    }

    func stopListening() {
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}

extension KeyEquivalent {
    var keyCode: UInt16 {
        switch self {
        case "a": return 0
        case "s": return 1
        case "d": return 2
        case "f": return 3
        case "h": return 4
        case "g": return 5
        case "z": return 6
        case "x": return 7
        case "c": return 8
        case "v": return 9
        case "b": return 11
        case "q": return 12
        case "w": return 13
        case "e": return 14
        case "r": return 15
        case "y": return 16
        case "t": return 17
        case "1": return 18
        case "2": return 19
        case "3": return 20
        case "4": return 21
        case "6": return 22
        case "5": return 23
        case "=": return 24
        case "9": return 25
        case "7": return 26
        case "-": return 27
        case "8": return 28
        case "0": return 29
        case "]": return 30
        case "o": return 31
        case "u": return 32
        case "[": return 33
        case "i": return 34
        case "p": return 35
        case "l": return 37
        case "j": return 38
        case "'": return 39
        case "k": return 40
        case ";": return 41
        case "\\": return 42
        case ",": return 43
        case "/": return 44
        case "n": return 45
        case "m": return 46
        case ".": return 47
        case "`": return 50
        default: return 0
        }
    }
}

// MARK: - App Settings
class AppSettings: ObservableObject {
    @Published var useExtendedSearch: Bool {
        didSet { UserDefaults.standard.set(useExtendedSearch, forKey: "useExtendedSearch") }
    }

    init() {
        self.useExtendedSearch = UserDefaults.standard.bool(forKey: "useExtendedSearch")
    }
}

// MARK: - Settings UI
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var shortcutManager: GlobalShortcutManager

    var body: some View {
        Form {
            Toggle("Use Extended App Search", isOn: $settings.useExtendedSearch) // AddItemHere: Label text
            Text("Includes ~/Applications and subfolders.") // AddItemHere: Label text
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Text("Keyboard Shortcut").font(.headline) // AddItemHere: Section title
            HStack {
                Text("Current:") // AddItemHere: Label text
                Spacer()
                Text("\(shortcutManager.modifiers.symbols)\(shortcutManager.shortcut.character.uppercased())") // AddItemHere: Display shortcut
                    .monospaced()
            }

            if !shortcutManager.hasAccessibilityPermission {
                Text("Requires Accessibility Permission in System Settings.") // AddItemHere: Warning text
                    .foregroundColor(.red)
                    .font(.caption)
                Button("Open Accessibility Settings") { // AddItemHere: Button text
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
        .padding()
        .frame(width: 350) // AddItemHere: Settings window width
    }
}

extension NSEvent.ModifierFlags {
    var symbols: String {
        var result = ""
        if contains(.command) { result += "⌘" }
        if contains(.option) { result += "⌥" }
        if contains(.shift) { result += "⇧" }
        if contains(.control) { result += "⌃" }
        return result
    }
}

// MARK: - App Discovery
class AppDiscoveryManager: ObservableObject {
    @Published var apps: [AppInfo] = []
    
    func discoverApps(useExtendedSearch: Bool) {
        var searchPaths: [URL] = [
            URL(fileURLWithPath: "/Applications"), // AddItemHere: Primary app directory
            URL(fileURLWithPath: "/System/Applications") // AddItemHere: System apps directory
        ]
        if useExtendedSearch {
            let homeDir = FileManager.default.homeDirectoryForCurrentUser
            searchPaths.append(homeDir.appendingPathComponent("Applications")) // AddItemHere: Extended search
        }
        
        var foundApps: [AppInfo] = []
        for path in searchPaths {
            do {
                let items = try FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil)
                for item in items where item.pathExtension == "app" {
                    let icon = NSWorkspace.shared.icon(forFile: item.path)
                    foundApps.append(AppInfo(
                        name: item.deletingPathExtension().lastPathComponent,
                        icon: icon,
                        url: item
                    ))
                }
            } catch {
                print("Failed to read directory \(path): \(error)")
                // Continue with other directories
            }
        }
        
        DispatchQueue.main.async {
            self.apps = foundApps.sorted(by: { $0.name < $1.name })
        }
    }
}

    
    // MARK: - App Info
    struct AppInfo: Identifiable {
        let id = UUID()
        let name: String // AddItemHere: App display name
        let icon: NSImage // AddItemHere: App icon
        let url: URL // AddItemHere: App URL for launching
    }
    
    // MARK: - Launchpad Content
struct ContentView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var appManager: AppDiscoveryManager
    @EnvironmentObject var windowManager: WindowManager
    @State private var searchQuery = ""
    @State private var currentPage = 0
    @State private var selectedIndex: Int = 0
    @State private var scrollOffset: CGFloat = 0
    @State private var isDragging = false
    
    private let appsPerPage = 35 // AddItemHere: Number of apps per page
    private let columns = 7 // AddItemHere: Number of columns per page
    
    var filteredApps: [AppInfo] {
        if searchQuery.isEmpty { return appManager.apps }
        return appManager.apps.filter { $0.name.localizedCaseInsensitiveContains(searchQuery) }
    }
    
    var pages: [[AppInfo]] {
        stride(from: 0, to: filteredApps.count, by: appsPerPage).map { start in
            Array(filteredApps[start..<min(start + appsPerPage, filteredApps.count)])
        }
    }
    
    var body: some View {
        VStack {
            TextField("Search Apps", text: $searchQuery) // AddItemHere: Placeholder text
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .padding()
                .onSubmit { selectedIndex = 0; currentPage = 0 }
            
            GeometryReader { geometry in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(pages.indices, id: \.self) { pageIndex in
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: columns), spacing: 20) {
                                ForEach(pages[pageIndex].indices, id: \.self) { index in
                                    let globalIndex = pageIndex * appsPerPage + index
                                    AppIconCell(app: pages[pageIndex][index],
                                                isSelected: globalIndex == selectedIndex)
                                    .id(globalIndex)
                                    .onTapGesture {
                                        selectedIndex = globalIndex
                                        openSelectedApp()
                                    }
                                }
                            }
                            .padding()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                        }
                    }
                    .offset(x: scrollOffset)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                isDragging = true
                                scrollOffset = -CGFloat(currentPage) * geometry.size.width + value.translation.width
                            }
                            .onEnded { value in
                                let predictedPage = -scrollOffset / geometry.size.width
                                let nearestPage = Int(round(predictedPage))
                                currentPage = max(0, min(nearestPage, pages.count - 1))
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                                    scrollOffset = -CGFloat(currentPage) * geometry.size.width
                                }
                                isDragging = false
                            }
                    )
                }
                
                .onChange(of: currentPage) { page in
                    if !isDragging {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                            scrollOffset = -CGFloat(page) * geometry.size.width
                        }
                    }
                }
                
                // Page indicator
                HStack(spacing: 6) {
                    ForEach(pages.indices, id: \.self) { index in
                        Circle()
                            .fill(index == currentPage ? Color.primary : Color.secondary.opacity(0.3))
                            .frame(width: 8, height: 8) // AddItemHere: Page indicator size
                            .animation(.easeInOut, value: currentPage)
                    }
                }
                .padding(.bottom, 12)
            }
            .frame(minWidth: 800, minHeight: 600) // AddItemHere: Launchpad window size
            .background(.ultraThinMaterial)
            .background(WindowAccessor(onWindowCreated: windowManager.setMainWindow))
        }
        .onChange(of: settings.useExtendedSearch) { newValue in
            appManager.discoverApps(useExtendedSearch: newValue)
        }
        
        private func handleKey(_ event: NSEvent) {
            guard !filteredApps.isEmpty else { return }
            let key = event.keyCode
            let rowCount = 5
            
            switch key {
            case 123: // Left
                if event.modifierFlags.contains(.command) {
                    currentPage = max(currentPage - 1, 0)
                    selectedIndex = currentPage * appsPerPage
                } else if selectedIndex % columns > 0 {
                    selectedIndex -= 1
                } else if currentPage > 0 {
                    currentPage -= 1
                    selectedIndex = currentPage * appsPerPage + (columns - 1)
                }
            case 124: // Right
                if event.modifierFlags.contains(.command) {
                    currentPage = min(currentPage + 1, pages.count - 1)
                    selectedIndex = currentPage * appsPerPage
                } else if selectedIndex % columns < columns - 1 && selectedIndex + 1 < filteredApps.count {
                    selectedIndex += 1
                } else if currentPage < pages.count - 1 {
                    currentPage += 1
                    selectedIndex = currentPage * appsPerPage
                }
            case 125: // Down
                if selectedIndex + columns < filteredApps.count { selectedIndex += columns }
                else if currentPage < pages.count - 1 {
                    currentPage += 1
                    selectedIndex = currentPage * appsPerPage + (selectedIndex % columns)
                }
            case 126: // Up
                if selectedIndex - columns >= 0 { selectedIndex -= columns }
                else if currentPage > 0 {
                    currentPage -= 1
                    selectedIndex = currentPage * appsPerPage + (selectedIndex % columns)
                }
            case 36, 76: // Enter / Return
                openSelectedApp()
            default:
                break
            }
            currentPage = selectedIndex / appsPerPage
        }
        
        private func openSelectedApp() {
            guard filteredApps.indices.contains(selectedIndex) else { return }
            let app = filteredApps[selectedIndex]
            NSWorkspace.shared.open(app.url)
        }
    }
    
    
    // MARK: - App Icon Cell
    struct AppIconCell: View {
        let app: AppInfo // AddItemHere: App object
        var isSelected: Bool = false
        @State private var isPressed = false
        
        var body: some View {
            VStack {
                Image(nsImage: app.icon) // AddItemHere: App icon image
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64) // AddItemHere: Icon size
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 3)
                            .animation(.easeInOut, value: isSelected)
                    )
                    .scaleEffect(isPressed ? 0.9 : 1.0)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
                Text(app.name) // AddItemHere: App name label
                    .font(.caption)
                    .lineLimit(1)
            }
            .onTapGesture {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { isPressed = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    isPressed = false
                    NSWorkspace.shared.open(app.url) // AddItemHere: Launch app URL
                }
            }
        }
    }
    
    // MARK: - Window Access Helper
    struct WindowAccessor: NSViewRepresentable {
        var onWindowCreated: (NSWindow) -> Void
        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            DispatchQueue.main.async { if let window = view.window { onWindowCreated(window) } }
            return view
        }
        func updateNSView(_ nsView: NSView, context: Context) {}
    }
    
    // MARK: - KeyDown Event Handling
    struct KeyDownHandling: NSViewRepresentable {
        var onKeyDown: (NSEvent) -> Void
        func makeNSView(context: Context) -> NSView { NSView() }
        func updateNSView(_ nsView: NSView, context: Context) {}
        func makeCoordinator() -> Coordinator { Coordinator(onKeyDown: onKeyDown) }
        class Coordinator: NSObject {
            var onKeyDown: (NSEvent) -> Void
            init(onKeyDown: @escaping (NSEvent) -> Void) { self.onKeyDown = onKeyDown }
            @objc func keyDown(with event: NSEvent) { onKeyDown(event) }
        }
    }
    
    extension View {
        func onKeyDown(_ handler: @escaping (NSEvent) -> Void) -> some View { self.background(KeyDownHandling(onKeyDown: handler)) }
    }
    
    extension NSEvent.ModifierFlags {
        static let deviceIndependentMask = NSEvent.ModifierFlags.deviceIndependentFlagsMask
    }
}

