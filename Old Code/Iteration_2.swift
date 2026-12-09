//
//  ContentView.swift
//  GlassPad
//
//  Updated for macOS 26 SDK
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
        Window("GlassPad", id: "main") {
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
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .windowBackgroundDragBehavior(.enabled)
        
        Settings {
            SettingsView(settings: settings, shortcutManager: shortcutManager)
        }
        .windowResizability(.contentSize)
        
        MenuBarExtra("GlassPad", systemImage: "square.grid.3x3.fill") {
            MenuBarContentView(settings: settings, windowManager: windowManager)
                .environmentObject(appManager)
        }
        .menuBarExtraStyle(.window) // New macOS 26 floating panel style
    }
}

// MARK: - Menu Bar Content
struct MenuBarContentView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var windowManager: WindowManager
    @EnvironmentObject var appManager: AppDiscoveryManager
    @Environment(\.openSettings) private var openSettings
    
    var body: some View {
        VStack(spacing: 0) {
            Button(action: { windowManager.showWindow() }) {
                Label("Show Launcher", systemImage: "macwindow")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.menuBarExtra)
            
            Divider()
                .padding(.vertical, 4)
            
            Button(action: {
                appManager.manualRefresh(useExtendedSearch: settings.useExtendedSearch)
            }) {
                Label("Refresh Apps", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.menuBarExtra)
            
            Button(action: { openSettings() }) {
                Label("Settings…", systemImage: "gear")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.menuBarExtra)
            
            Button(action: { NSApplication.shared.terminate(nil) }) {
                Label("Quit", systemImage: "power")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.menuBarExtra)
        }
        .padding(8)
        .frame(width: 200)
        .background(.regularMaterial)
    }
}

// MARK: - Custom Button Style for Menu Bar
struct MenuBarExtraButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(configuration.isPressed ? Color.accentColor.opacity(0.1) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

extension ButtonStyle where Self == MenuBarExtraButtonStyle {
    static var menuBarExtra: MenuBarExtraButtonStyle { MenuBarExtraButtonStyle() }
}

// MARK: - Window Manager (unchanged)
class WindowManager: ObservableObject {
    private var window: NSWindow?
    
    func setMainWindow(_ window: NSWindow) {
        self.window = window
    }
    
    func showWindow() {
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.window else { return }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
    
    func hideWindow() {
        DispatchQueue.main.async { [weak self] in
            self?.window?.orderOut(nil)
        }
    }
    
    func toggleWindow() {
        if window?.isVisible == true {
            withAnimation(.easeIn(duration: 0.25)) {
                hideWindow()
            }
        } else {
            withAnimation(.easeOut(duration: 0.25)) {
                showWindow()
            }
        }
    }
}

// MARK: - Global Shortcut Manager (unchanged)
class GlobalShortcutManager: ObservableObject {
    @Published var shortcut: KeyEquivalent {
        didSet {
            UserDefaults.standard.set(String(shortcut.character), forKey: "shortcutKey")
        }
    }
    @Published var modifiers: NSEvent.ModifierFlags {
        didSet {
            UserDefaults.standard.set(modifiers.rawValue, forKey: "shortcutModifiers")
        }
    }
    
    @Published var hasAccessibilityPermission = false
    private var monitor: Any?
    private var permissionCheckTimer: Timer?
    
    init() {
        let key = UserDefaults.standard.string(forKey: "shortcutKey") ?? "l"
        self.shortcut = KeyEquivalent(Character(key))
        let rawModifiers = UserDefaults.standard.object(forKey: "shortcutModifiers") as? UInt ?? NSEvent.ModifierFlags.option.rawValue
        self.modifiers = NSEvent.ModifierFlags(rawValue: rawModifiers)
        
        startPermissionChecking()
    }
    
    deinit {
        permissionCheckTimer?.invalidate()
        stopListening()
    }
    
    private func startPermissionChecking() {
        permissionCheckTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.checkPermission()
        }
    }
    
    func checkPermission() {
        let newPermission = AXIsProcessTrusted()
        if newPermission != hasAccessibilityPermission {
            hasAccessibilityPermission = newPermission
            if newPermission {
                if monitor == nil {
                    startListening {}
                }
            }
        }
    }
    
    func startListening(launchAction: @escaping () -> Void) {
        stopListening()
        guard hasAccessibilityPermission else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return }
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

// MARK: - KeyEquivalent Extension (unchanged)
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

// MARK: - App Settings (unchanged)
class AppSettings: ObservableObject {
    @Published var useExtendedSearch: Bool {
        didSet {
            UserDefaults.standard.set(useExtendedSearch, forKey: "useExtendedSearch")
        }
    }
    
    init() {
        self.useExtendedSearch = UserDefaults.standard.bool(forKey: "useExtendedSearch")
    }
}

// MARK: - Settings UI (Updated for macOS 26)
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var shortcutManager: GlobalShortcutManager
    
    var body: some View {
        Form {
            Section {
                Toggle("Use Extended App Search", isOn: $settings.useExtendedSearch)
                    .toggleStyle(.switch) // New macOS 26 toggle style
                Text("Includes ~/Applications and subfolders.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Section("Keyboard Shortcut") {
                HStack {
                    Text("Current:")
                    Spacer()
                    KeyboardShortcutView(
                        modifiers: shortcutManager.modifiers,
                        key: shortcutManager.shortcut
                    )
                }
                
                if !shortcutManager.hasAccessibilityPermission {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Accessibility Permission Required")
                                .font(.caption)
                            Button("Open Accessibility Settings") {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .buttonStyle(.link)
                        }
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.yellow)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .formStyle(.grouped) // New macOS 26 grouped form style
        .frame(width: 400, height: 300)
    }
}

// MARK: - Keyboard Shortcut View
struct KeyboardShortcutView: View {
    let modifiers: NSEvent.ModifierFlags
    let key: KeyEquivalent
    
    var body: some View {
        HStack(spacing: 2) {
            ForEach(modifierSymbols, id: \.self) { symbol in
                Text(symbol)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(.quaternary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            Text(key.character.uppercased())
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.quaternary)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
    }
    
    private var modifierSymbols: [String] {
        var symbols: [String] = []
        if modifiers.contains(.command) { symbols.append("⌘") }
        if modifiers.contains(.option) { symbols.append("⌥") }
        if modifiers.contains(.shift) { symbols.append("⇧") }
        if modifiers.contains(.control) { symbols.append("⌃") }
        return symbols
    }
}

// MARK: - App Discovery (unchanged)
class AppDiscoveryManager: ObservableObject {
    @Published var apps: [AppInfo] = []
    private let cacheURL: URL
    private var refreshTimer: Timer?

    init() {
        let supportDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = supportDir.appendingPathComponent("GlassPad", isDirectory: true)
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        self.cacheURL = appDir.appendingPathComponent("apps.json")

        loadCache()
        scheduleBackgroundRefresh()
    }

    // MARK: - Public API
    func discoverApps(useExtendedSearch: Bool) {
        DispatchQueue.global(qos: .userInitiated).async {
            let results = self.performAppScan(useExtendedSearch: useExtendedSearch)
            DispatchQueue.main.async {
                self.apps = results.sorted(by: { $0.name < $1.name })
                self.saveCache()
            }
        }
    }

    func manualRefresh(useExtendedSearch: Bool) {
        discoverApps(useExtendedSearch: useExtendedSearch)
    }

    // MARK: - Cache
    private func loadCache() {
        guard let data = try? Data(contentsOf: cacheURL) else { return }
        if let decoded = try? JSONDecoder().decode([AppInfo].self, from: data) {
            self.apps = decoded
        }
    }

    private func saveCache() {
        guard let data = try? JSONEncoder().encode(apps) else { return }
        try? data.write(to: cacheURL)
    }

    // MARK: - Background Timer
    private func scheduleBackgroundRefresh() {
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.discoverApps(useExtendedSearch: UserDefaults.standard.bool(forKey: "useExtendedSearch"))
        }
    }

    // MARK: - Actual Scan (your existing logic moved here)
    private func performAppScan(useExtendedSearch: Bool) -> [AppInfo] {
        var searchPaths: [URL] = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: "/System/Applications")
        ]
        if useExtendedSearch {
            let homeDir = FileManager.default.homeDirectoryForCurrentUser
            searchPaths.append(homeDir.appendingPathComponent("Applications"))
        }

        var foundApps: [AppInfo] = []
        for path in searchPaths {
            if let enumerator = FileManager.default.enumerator(at: path, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for case let fileURL as URL in enumerator {
                    if fileURL.pathExtension == "app" {
                        let appName = fileURL.deletingPathExtension().lastPathComponent

                        let excludedKeywords = [
                            "uninstall", "installer", "helper", "update", "updater", "agent",
                            "daemon", "service", "setup", "processor", "reporter", "indexer",
                            "runner", "reporting", "transporter", "transport", "core", "iterm", "mashup", "info.plist"
                        ]
                        if excludedKeywords.contains(where: { appName.lowercased().contains($0) }) {
                            continue
                        }

                        if let infoPlist = NSDictionary(contentsOf: fileURL.appendingPathComponent("Contents/Info.plist")) {
                            if let uiElement = infoPlist["LSUIElement"] as? Bool, uiElement { continue }
                            if let backgroundOnly = infoPlist["LSBackgroundOnly"] as? Bool, backgroundOnly { continue }
                        }

                        _ = NSWorkspace.shared.icon(forFile: fileURL.path)
                        foundApps.append(AppInfo(name: appName, url: fileURL))
                    }
                }
            }
        }
        return foundApps
    }
}

// MARK: - App Info (unchanged)
// MARK: - App Info (Codable for caching)
struct AppInfo: Identifiable, Codable {
    let id: UUID
    let name: String
    let url: URL
    
    // Not codable directly, so we rebuild it at decode-time
    var icon: NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }
    
    init(id: UUID = UUID(), name: String, url: URL) {
        self.id = id
        self.name = name
        self.url = url
    }
}

// MARK: - Launchpad Content (Updated for macOS 26)
struct ContentView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var appManager: AppDiscoveryManager
    @EnvironmentObject var windowManager: WindowManager
    @State private var searchQuery = ""
    @State private var currentPage = 0
    @State private var selectedIndex: Int = 0
    @State private var scrollOffset: CGFloat = 0
    @State private var isDragging = false
    @FocusState private var searchFieldFocused: Bool
    
    private let appsPerPage = 35
    private let columns = 7
    
    var filteredApps: [AppInfo] {
        if searchQuery.isEmpty {
            return appManager.apps
        }
        return appManager.apps.filter {
            $0.name.localizedCaseInsensitiveContains(searchQuery)
        }
    }
    
    var pages: [[AppInfo]] {
        stride(from: 0, to: filteredApps.count, by: appsPerPage).map { start in
            Array(filteredApps[start..<min(start + appsPerPage, filteredApps.count)])
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Native macOS Search Field
            SearchFieldRepresentable(text: $searchQuery, onSubmit: {
                selectedIndex = 0
                currentPage = 0
            })
            .frame(maxWidth: 300)
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)
            
            // App Grid
            // Replace the entire GeometryReader { ... } block with this:

            // App Grid
            GeometryReader { geometry in
                let pageWidth = geometry.size.width

                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                            ForEach(pages.indices, id: \.self) { pageIndex in
                                VStack(spacing: 0) {
                                    LazyVGrid(
                                        columns: Array(repeating: GridItem(.fixed(100), spacing: 20), count: columns),
                                        spacing: 20
                                    ) {
                                        ForEach(pages[pageIndex].indices, id: \.self) { index in
                                            let globalIndex = pageIndex * appsPerPage + index
                                            AppIconCell(
                                                app: pages[pageIndex][index],
                                                isSelected: globalIndex == selectedIndex
                                            )
                                            .id(globalIndex)
                                            .onTapGesture {
                                                selectedIndex = globalIndex
                                                openSelectedApp()
                                            }
                                        }
                                    }
                                    .padding()
                                }
                                .frame(width: pageWidth) // make each page exactly the viewport width
                                .id(pageIdentifier(pageIndex)) // page identifier used for scrolling
                            }
                        }
                    }
                    // Drag gesture used to detect end-of-drag and snap
                    .gesture(
                        DragGesture()
                            .onEnded { value in
                                guard pages.count > 0 else { return }
                                let drag = value.translation.width
                                let threshold = pageWidth * 0.33 // require ~1/3 width to change page
                                var target = currentPage

                                if drag < -threshold {
                                    // dragged left → next page
                                    target = min(currentPage + 1, pages.count - 1)
                                } else if drag > threshold {
                                    // dragged right → previous page
                                    target = max(currentPage - 1, 0)
                                } else {
                                    // small drag → remain on current page
                                    target = currentPage
                                }

                                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                    currentPage = target
                                    proxy.scrollTo(pageIdentifier(currentPage), anchor: .leading)
                                }
                            }
                    )
                    // Ensure programmatic changes to currentPage cause scroll
                    .onChange(of: currentPage) { _, newPage in
                        guard pages.indices.contains(newPage) else { return }
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            proxy.scrollTo(pageIdentifier(newPage), anchor: .leading)
                        }
                    }
                    // If selection changes (keyboard nav), ensure page updates and scrolls
                    .onChange(of: selectedIndex) { _, newIndex in
                        guard newIndex >= 0 else { return }
                        let newPage = newIndex / appsPerPage
                        if newPage != currentPage && pages.indices.contains(newPage) {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                currentPage = newPage
                                proxy.scrollTo(pageIdentifier(newPage), anchor: .leading)
                            }
                        }
                    }
                    .onAppear {
                        // initial scroll to current page (defensive)
                        DispatchQueue.main.async {
                            if pages.count > 0 {
                                proxy.scrollTo(pageIdentifier(currentPage), anchor: .leading)
                            }
                        }
                    }
                } // ScrollViewReader
            } // GeometryReader
            .frame(height:  /* keep the same inherited sizing; no explicit height needed */ nil)
            .clipped()
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: currentPage)

            // small helper to create consistent page id strings
            
            
            
        }
        .frame(minWidth: 800, minHeight: 600)
        .background(GlassMorphismBackground())
        .background(WindowAccessor(onWindowCreated: { window in
            windowManager.setMainWindow(window)
            configureWindow(window)
        }))
        .onKeyDown(handleKey)
        .onChange(of: settings.useExtendedSearch) { _, newValue in
            appManager.discoverApps(useExtendedSearch: newValue)
        }
        .onAppear {
            searchFieldFocused = false
        }
    }
    func pageIdentifier(_ index: Int) -> String {
        "page-\(index)"
    }
    //Controls window appearance/behavior
    private func configureWindow(_ window: NSWindow) {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .floating
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isMovableByWindowBackground = false
        window.setFrame(NSRect(x: 0, y: 0, width: 900, height: 750), display: true)
        window.center()
    }
    
    private func handleKey(_ event: NSEvent) {
        guard !filteredApps.isEmpty else { return }
        let key = event.keyCode
        
        switch key {
        case 123: // Left
            if event.modifierFlags.contains(.command) {
                if currentPage > 0 {
                    currentPage -= 1
                    selectedIndex = min(currentPage * appsPerPage, filteredApps.count - 1)
                }
            } else if selectedIndex % columns > 0 {
                selectedIndex -= 1
            } else if currentPage > 0 {
                currentPage -= 1
                let newPageLastIndex = min((currentPage + 1) * appsPerPage - 1, filteredApps.count - 1)
                let targetColumn = columns - 1
                selectedIndex = newPageLastIndex - (newPageLastIndex % columns) + targetColumn
                if selectedIndex > newPageLastIndex {
                    selectedIndex = newPageLastIndex
                }
            }
            
        case 124: // Right
            if event.modifierFlags.contains(.command) {
                if currentPage < pages.count - 1 {
                    currentPage += 1
                    selectedIndex = min(currentPage * appsPerPage, filteredApps.count - 1)
                }
            } else if selectedIndex % columns < columns - 1 && selectedIndex + 1 < filteredApps.count {
                selectedIndex += 1
            } else if currentPage < pages.count - 1 {
                currentPage += 1
                selectedIndex = min(currentPage * appsPerPage, filteredApps.count - 1)
            }
            
        case 125: // Down
            let nextIndex = selectedIndex + columns
            if nextIndex < filteredApps.count {
                selectedIndex = nextIndex
            } else if currentPage < pages.count - 1 {
                currentPage += 1
                let columnIndex = selectedIndex % columns
                selectedIndex = min(currentPage * appsPerPage + columnIndex, filteredApps.count - 1)
            }
            
        case 126: // Up
            let prevIndex = selectedIndex - columns
            if prevIndex >= currentPage * appsPerPage {
                selectedIndex = prevIndex
            } else if currentPage > 0 {
                currentPage -= 1
                let columnIndex = selectedIndex % columns
                let pageStart = currentPage * appsPerPage
                let pageEnd = min((currentPage + 1) * appsPerPage, filteredApps.count)
                let lastRowStart = pageEnd - columns
                selectedIndex = max(lastRowStart + columnIndex, pageStart)
                if selectedIndex >= pageEnd {
                    selectedIndex = pageEnd - 1
                }
            }
            
        case 36, 76: // Enter / Return
            openSelectedApp()
            
        case 53: // Escape
            closeMainWindow()
            
        default:
            break
        }
        
        // Ensure currentPage always matches the selectedIndex
        let newPage = selectedIndex / appsPerPage
        if newPage != currentPage && newPage < pages.count {
            currentPage = newPage
        }
    }
    
    private func openSelectedApp() {
        guard filteredApps.indices.contains(selectedIndex) else { return }
        let app = filteredApps[selectedIndex]
        NSWorkspace.shared.open(app.url)
        closeMainWindow()
    }
    
    private func closeMainWindow() {
        windowManager.hideWindow()
    }
}

// MARK: - Glass Morphism Background (New for macOS 26)
struct GlassMorphismBackground: View {
    @Environment(\.colorScheme) var colorScheme
    
    var body: some View {
        ZStack {
            // Base gradient
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color.black.opacity(0.6), Color.black.opacity(0.8)]
                    : [Color.white.opacity(0.5), Color.white.opacity(0.7)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            
            // Glass effect layer
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .opacity(0.95)
            
            // Subtle noise texture
            Rectangle()
                .fill(.regularMaterial)
                .opacity(0.02)
                .blendMode(.plusLighter)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Visual Effect View
struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }
    
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

// MARK: - Page Indicator (New Design)
struct PageIndicator: View {
    let currentPage: Int
    let totalPages: Int
    
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<totalPages, id: \.self) { index in
                Capsule()
                    .fill(index == currentPage ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: index == currentPage ? 20 : 8, height: 8)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: currentPage)
            }
        }
    }
}

// MARK: - App Icon Cell (Updated for macOS 26)
struct AppIconCell: View {
    let app: AppInfo
    var isSelected: Bool = false
    @State private var isHovered = false
    @State private var isPressed = false
    
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                // Shadow and glow effect
                if isSelected || isHovered {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.accentColor.opacity(0.3))
                        .blur(radius: 10)
                        .scaleEffect(1.1)
                }
                
                Image(nsImage: app.icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(
                                LinearGradient(
                                    colors: isSelected
                                        ? [Color.accentColor, Color.accentColor.opacity(0.6)]
                                        : [Color.clear, Color.clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 2
                            )
                    )
                    .shadow(color: .black.opacity(0.2), radius: 4, x: 0, y: 2)
                    .scaleEffect(isPressed ? 0.85 : (isHovered ? 1.05 : 1.0))
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHovered)
            }
            
            Text(app.name)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 80, height: 30)
                .opacity(isSelected || isHovered ? 1.0 : 0.85)
                .animation(.easeInOut(duration: 0.2), value: isSelected || isHovered)
        }
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                // Trigger haptic feedback
                NSHapticFeedbackManager.defaultPerformer.perform(
                    .alignment,
                    performanceTime: .now
                )
            }
        }
        .onTapGesture {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                isPressed = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                isPressed = false
                NSWorkspace.shared.open(app.url)
                NSApp.keyWindow?.close()
            }
        }
    }
}

// MARK: - Window Access Helper (Updated)
struct WindowAccessor: NSViewRepresentable {
    var onWindowCreated: (NSWindow) -> Void
    
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                onWindowCreated(window)
            }
        }
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - KeyDown Event Handling (unchanged)
struct KeyDownHandling: NSViewRepresentable {
    var onKeyDown: (NSEvent) -> Void
    
    func makeNSView(context: Context) -> KeyEventView {
        let view = KeyEventView()
        view.onKeyDown = onKeyDown
        return view
    }
    
    func updateNSView(_ nsView: KeyEventView, context: Context) {
        nsView.onKeyDown = onKeyDown
    }
    
    class KeyEventView: NSView {
        var onKeyDown: ((NSEvent) -> Void)?
        
        override var acceptsFirstResponder: Bool { true }
        
        override func keyDown(with event: NSEvent) {
            onKeyDown?(event)
        }
    }
}
// MARK: - Native macOS Search Field Wrapper
struct SearchFieldRepresentable: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String = "Search Apps"
    var onSubmit: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onSubmit: onSubmit)
    }

    func makeNSView(context: Context) -> NSSearchField {
        let searchField = NSSearchField()
        searchField.placeholderString = placeholder
        searchField.delegate = context.coordinator
        searchField.target = context.coordinator
        searchField.action = #selector(Coordinator.textChanged(_:))
        searchField.sendsSearchStringImmediately = true
        searchField.sendsWholeSearchString = true
        return searchField
    }

    func updateNSView(_ nsView: NSSearchField, context: Context) {
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    class Coordinator: NSObject, NSSearchFieldDelegate {
        @Binding var text: String
        var onSubmit: (() -> Void)?

        init(text: Binding<String>, onSubmit: (() -> Void)?) {
            _text = text
            self.onSubmit = onSubmit
        }

        @objc func textChanged(_ sender: NSSearchField) {
            text = sender.stringValue
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            onSubmit?()
        }
    }
}
extension View {
    func onKeyDown(_ handler: @escaping (NSEvent) -> Void) -> some View {
        self.background(KeyDownHandling(onKeyDown: handler))
    }
}

