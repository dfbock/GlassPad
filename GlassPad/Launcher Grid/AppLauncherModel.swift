import AppKit
import Combine
import SwiftUI
import ApplicationServices

enum LauncherGrid {
    static let columns = 7
    static let rows = 5
    static let capacity = columns * rows

    static func pageCount(for count: Int) -> Int {
        (count + capacity - 1) / capacity
    }

    static func page<T>(_ number: Int, in items: [T]) -> ArraySlice<T> {
        items.dropFirst(number * capacity).prefix(capacity)
    }
}

struct AppIcon: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var bundleIdentifier: String?
    var bundleURL: URL
    var isHidden: Bool

    init(id: UUID = UUID(), name: String, bundleIdentifier: String?, bundleURL: URL, isHidden: Bool = false) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.bundleURL = bundleURL
        self.isHidden = isHidden
    }
}

private struct LauncherStore: Codable {
    var apps: [AppIcon] = []
    var mostUsedIDs: [UUID] = []
    var version = 2
}

@MainActor
final class AppLauncherModel: ObservableObject {
    @Published private(set) var apps: [AppIcon] = []
    @Published private(set) var mostUsedIDs: [UUID] = []
    weak var panel: LauncherPanel?
    @Published var searchQuery = "" {
        didSet { resetSelection() }
    }
    @Published var searchUserApplications = true
    @Published private(set) var selectedAppID: UUID?
    @Published private(set) var hasAccessibilityPermission = AXIsProcessTrusted()
    @Published private(set) var shortcutKeyCode: UInt16 = UserDefaults.standard.object(forKey: "shortcutKeyCode") as? UInt16 ?? 37
    @Published private(set) var shortcutModifiersRaw: UInt = UserDefaults.standard.object(forKey: "shortcutModifiersRaw") as? UInt ?? NSEvent.ModifierFlags.option.rawValue

    let mostUsedCapacity = 7
    private let persistenceURL: URL
    private var refreshTimer: Timer?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var permissionTimer: Timer?

    var visibleApps: [AppIcon] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return apps.filter { !$0.isHidden && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || ($0.bundleIdentifier?.localizedCaseInsensitiveContains(query) ?? false)) }
    }

    var mostUsedApps: [AppIcon] {
        mostUsedIDs.compactMap { id in apps.first { $0.id == id && !$0.isHidden } }
    }

    init(appSupportFolderName: String = "GlassPad") {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let folder = support.appendingPathComponent(appSupportFolderName, isDirectory: true)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        persistenceURL = folder.appendingPathComponent("launcher_store.json")
        if let data = try? Data(contentsOf: persistenceURL), let store = try? JSONDecoder().decode(LauncherStore.self, from: data) {
            apps = store.apps
            mostUsedIDs = store.mostUsedIDs
        }
        refresh()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in Task { @MainActor in self?.refresh() } }
        installShortcutMonitor()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in Task { @MainActor in self?.refreshAccessibilityPermission() } }
    }

    deinit {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }

    func refresh() {
        let includeUser = searchUserApplications
        let priorOrder = apps.map(\.id)
        Task.detached(priority: .utility) { [weak self] in
            let roots = [URL(fileURLWithPath: "/Applications"), URL(fileURLWithPath: "/System/Applications")] + (includeUser ? [FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")] : [])
            var found: [AppIcon] = []
            var visited = Set<String>()
            for root in roots where FileManager.default.fileExists(atPath: root.path) {
                guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
                while let url = enumerator.nextObject() as? URL {
                    guard url.pathExtension == "app" else { continue }
                    enumerator.skipDescendants()
                    guard let bundle = Bundle(url: url),
                          (bundle.object(forInfoDictionaryKey: "LSUIElement") as? Bool) != true,
                          (bundle.object(forInfoDictionaryKey: "LSBackgroundOnly") as? Bool) != true else { continue }
                    let key = bundle.bundleIdentifier ?? url.standardizedFileURL.path
                    guard visited.insert(key).inserted else { continue }
                    let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String ?? url.deletingPathExtension().lastPathComponent
                    found.append(AppIcon(name: name, bundleIdentifier: bundle.bundleIdentifier, bundleURL: url))
                }
            }
            await self?.merge(found, preservingOrder: priorOrder)
        }
    }

    private func merge(_ discovered: [AppIcon], preservingOrder order: [UUID]) {
        let old = Dictionary(apps.map { ($0.bundleURL.standardizedFileURL.path, $0) }, uniquingKeysWith: { first, _ in first })
        apps = discovered.map { candidate in
            guard let saved = old[candidate.bundleURL.standardizedFileURL.path] else { return candidate }
            var result = candidate
            result.id = saved.id
            result.isHidden = saved.isHidden
            return result
        }.sorted { lhs, rhs in
            let li = order.firstIndex(of: lhs.id)
            let ri = order.firstIndex(of: rhs.id)
            if let li, let ri { return li < ri }
            if li != nil { return true }
            if ri != nil { return false }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        let ids = Set(apps.map(\.id))
        mostUsedIDs = mostUsedIDs.filter { ids.contains($0) }
        if !visibleApps.contains(where: { $0.id == selectedAppID }) { resetSelection() }
        persist()
    }

    func setHidden(_ id: UUID, hidden: Bool) {
        guard let i = apps.firstIndex(where: { $0.id == id }) else { return }
        let previousIndex = visibleApps.firstIndex { $0.id == selectedAppID } ?? 0
        apps[i].isHidden = hidden
        if hidden && selectedAppID == id {
            let remaining = visibleApps
            selectedAppID = remaining.isEmpty ? nil : remaining[min(previousIndex, remaining.count - 1)].id
        }
        if hidden { mostUsedIDs.removeAll { $0 == id } }
        persist()
    }

    func removeFromMostUsed(_ id: UUID) { mostUsedIDs.removeAll { $0 == id }; persist() }

    func updateShortcut(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) {
        shortcutKeyCode = keyCode
        shortcutModifiersRaw = modifiers.intersection(.deviceIndependentFlagsMask).rawValue
        UserDefaults.standard.set(Int(keyCode), forKey: "shortcutKeyCode")
        UserDefaults.standard.set(Int(shortcutModifiersRaw), forKey: "shortcutModifiersRaw")
    }

    func refreshAccessibilityPermission() { hasAccessibilityPermission = AXIsProcessTrusted() }

    func move(sourceID: UUID, before destinationID: UUID, inMostUsed: Bool) {
        if inMostUsed {
            mostUsedIDs.removeAll { $0 == sourceID }
            guard let index = mostUsedIDs.firstIndex(of: destinationID) else { mostUsedIDs.insert(sourceID, at: 0); persist(); return }
            mostUsedIDs.insert(sourceID, at: index)
        } else {
            guard let source = apps.firstIndex(where: { $0.id == sourceID }), let destination = apps.firstIndex(where: { $0.id == destinationID }) else { return }
            let app = apps.remove(at: source)
            let adjusted = source < destination ? destination - 1 : destination
            apps.insert(app, at: adjusted)
        }
        persist()
    }

    private func resetSelection() { selectedAppID = visibleApps.first?.id }

    func currentPage(in items: [AppIcon]) -> Int {
        (items.firstIndex { $0.id == selectedAppID } ?? 0) / LauncherGrid.capacity
    }

    func changePage(by offset: Int) {
        let items = visibleApps
        let page = currentPage(in: items) + offset
        guard (0..<LauncherGrid.pageCount(for: items.count)).contains(page) else { return }
        selectedAppID = items[page * LauncherGrid.capacity].id
    }

    func moveSelection(_ direction: MoveCommandDirection) {
        let items = visibleApps
        guard !items.isEmpty else { return }
        let current = items.firstIndex { $0.id == selectedAppID } ?? 0
        let columns = LauncherGrid.columns
        let next: Int
        switch direction {
        case .left: next = max(0, current - 1)
        case .right: next = min(items.count - 1, current + 1)
        case .up: next = max(0, current - columns)
        case .down: next = min(items.count - 1, current + columns)
        default: return
        }
        selectedAppID = items[next].id
    }

    func launchSelected() { if let app = visibleApps.first(where: { $0.id == selectedAppID }) ?? visibleApps.first { launch(app) } }

    func launch(_ app: AppIcon) {
        let configuration = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.openApplication(at: app.bundleURL, configuration: configuration) { [weak self] _, error in
            guard error == nil else { NSWorkspace.shared.open(app.bundleURL); return }
            Task { @MainActor in self?.addMostUsed(app.id); self?.hideLauncher() }
        }
    }

    private func addMostUsed(_ id: UUID) {
        mostUsedIDs.removeAll { $0 == id }
        mostUsedIDs.insert(id, at: 0)
        mostUsedIDs = Array(mostUsedIDs.prefix(mostUsedCapacity))
        persist()
    }

    func showLauncher() {
        searchQuery = ""
        panel?.present()
    }

    func hideLauncher() { panel?.orderOut(nil) }

    private func toggleLauncher() {
        if panel?.isVisible == true { hideLauncher() } else { showLauncher() }
    }

    private func installShortcutMonitor() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.keyCode == self.shortcutKeyCode, event.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue == self.shortcutModifiersRaw else { return }
            if !event.isARepeat { Task { @MainActor in self.toggleLauncher() } }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.keyCode == self.shortcutKeyCode, event.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue == self.shortcutModifiersRaw else { return event }
            if !event.isARepeat { Task { @MainActor in self.toggleLauncher() } }
            return nil
        }
    }

    private func persist() {
        let store = LauncherStore(apps: apps, mostUsedIDs: mostUsedIDs)
        guard let data = try? JSONEncoder().encode(store) else { return }
        try? data.write(to: persistenceURL, options: .atomic)
    }
}
