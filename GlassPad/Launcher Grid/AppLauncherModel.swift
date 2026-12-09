//
//  AppLauncherModel.swift
//  GlassPad
//
//  Created by David Bockhorn on 10/19/25.
//

import SwiftUI
import Combine
import AppKit

// MARK: - AppIcon model
struct AppIcon: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var bundleIdentifier: String?
    var bundleURL: URL
    var isHidden: Bool = false
    
    // derived metadata not persisted if you prefer; keep minimal for stability
    init(id: UUID = UUID(), name: String, bundleIdentifier: String?, bundleURL: URL, isHidden: Bool = false) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.bundleURL = bundleURL
        self.isHidden = isHidden
    }
}

// MARK: - Container for persistence
struct LauncherStore: Codable {
    var apps: [AppIcon] = []
    var mostUsedIDs: [UUID] = []
    var version: Int = 1
}

// MARK: - ViewModel / Model
final class AppLauncherModel: ObservableObject {
    // Published values observed by SwiftUI parts; NSCollectionView wrapper will read these to sync
    @Published private(set) var apps: [AppIcon] = []
    @Published private(set) var mostUsedIDs: [UUID] = [] // order matters; capacity enforced by UI
    @Published var searchQuery: String = ""
    
    // configuration
    let mostUsedCapacity: Int = 7
    private let persistenceURL: URL
    private var cancellables = Set<AnyCancellable>()
    
    // Background scanning
    private var backgroundTimer: DispatchSourceTimer?
    private let scanIntervalSeconds: TimeInterval = 60 * 60 // hourly; adjust as needed
    
    init(appSupportFolderName: String = "GlassPad") {
        let fm = FileManager.default
        let appSupport = try! fm.url(for: .applicationSupportDirectory,
                                     in: .userDomainMask, appropriateFor: nil, create: true)
        let folder = appSupport.appendingPathComponent(appSupportFolderName, isDirectory: true)
        if !fm.fileExists(atPath: folder.path) {
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        self.persistenceURL = folder.appendingPathComponent("launcher_store.json")
        
        // Load cached store immediately
        loadCachedStore()
        
        // Observe searchQuery for filtering or remote UI if needed (the NSCollectionView wrapper will read searchQuery)
        $searchQuery
            .debounce(for: .milliseconds(150), scheduler: DispatchQueue.main)
            .sink { _ in /* wrapper will pick up changes */ }
            .store(in: &cancellables)
        
        // Start background scanner (quiet)
        startBackgroundScanner()
        
        
    }
    
    deinit {
        backgroundTimer?.cancel()
    }
    
    // MARK: - Public API for manipulating model
    
    func visibleAppsFilteredAndSorted() -> [AppIcon] {
        // Return apps filtered by search query and with hidden removed, sorted alphabetically by name
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = apps.filter { !$0.isHidden }
        let filtered = q.isEmpty ? base : base.filter {
            $0.name.localizedCaseInsensitiveContains(q) || ($0.bundleIdentifier?.localizedCaseInsensitiveContains(q) ?? false)
        }
        return filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    
    // Move a most-used app ID to a specific index within mostUsedIDs.
    // Keeps reordering logic inside the model so callers don't need direct mutation access.
    func moveMostUsed(_ id: UUID, to newIndex: Int) {
        guard let current = mostUsedIDs.firstIndex(of: id) else {
            // If the item isn't present, ensure it exists (optional: add it)
            mostUsedIDs.append(id)
            persistStore()
            return
        }
        // Remove from current position
        mostUsedIDs.remove(at: current)
        // Clamp insert index within bounds
        let insertAt = min(max(0, newIndex), mostUsedIDs.count)
        mostUsedIDs.insert(id, at: insertAt)
        persistStore()
    }
    
    func mostUsedApps(forVisible: Bool = true) -> [AppIcon] {
        // Return mostUsed list (filter out missing / hidden entries)
        var arr: [AppIcon] = []
        for id in mostUsedIDs {
            if let app = apps.first(where: { $0.id == id }), !app.isHidden {
                arr.append(app)
            }
        }
        return arr
    }
    
    func addToMostUsed(_ appID: UUID) {
        // Move to front
        mostUsedIDs.removeAll(where: { $0 == appID })
        mostUsedIDs.insert(appID, at: 0)
        // Trim
        if mostUsedIDs.count > mostUsedCapacity {
            mostUsedIDs = Array(mostUsedIDs.prefix(mostUsedCapacity))
        }
        persistStore()
        objectWillChange.send()
    }
    
    func removeFromMostUsed(_ appID: UUID) {
        mostUsedIDs.removeAll(where: { $0 == appID })
        persistStore()
        objectWillChange.send()
    }
    
    func moveApp(from sourceIndex: Int, to destinationIndex: Int) {
        guard sourceIndex != destinationIndex,
              apps.indices.contains(sourceIndex), apps.indices.contains(destinationIndex) else { return }
        let item = apps.remove(at: sourceIndex)
        apps.insert(item, at: destinationIndex)
        persistStore()
        objectWillChange.send()
    }
    
    func setHidden(_ id: UUID, hidden: Bool) {
        guard let idx = apps.firstIndex(where: { $0.id == id }) else { return }
        apps[idx].isHidden = hidden
        // If hidden, remove from mostUsed
        if hidden { removeFromMostUsed(id) }
        persistStore()
        objectWillChange.send()
    }
    
    // App Hiding logic
    func hideApp(_ id: UUID) {
        guard let index = apps.firstIndex(where: { $0.id == id }) else { return }
        apps[index].isHidden = true
        persistStore() // Call your existing persistence method if you have one
    }
    
    func replaceApps(with newApps: [AppIcon]) {
        // Merge strategy:
        // Keep existing IDs when same bundle URL or bundle identifier; otherwise add new ones.
        // We'll attempt to preserve existing ordering & mostUsed positions for reinstalled apps.
        var preserved: [AppIcon] = []
        var newOnes: [AppIcon] = []
        
        // map by bundleURL
        let oldByURL = Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleURL.path, $0) })
        for app in newApps {
            if let old = oldByURL[app.bundleURL.path] {
                // preserve id and hidden flag
                var copy = app
                copy.id = old.id
                copy.isHidden = old.isHidden
                preserved.append(copy)
            } else {
                newOnes.append(app)
            }
        }
        // Merge: preserved first in their old order, then new ones alphabetically
        let merged = preserved + newOnes.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        apps = merged
        // prune mostUsedIDs that no longer exist
        let existingIDs = Set(apps.map { $0.id })
        mostUsedIDs = mostUsedIDs.filter { existingIDs.contains($0) }
        persistStore()
        objectWillChange.send()
    }
    
    // MARK: - Persistence
    private func loadCachedStore() {
        guard FileManager.default.fileExists(atPath: persistenceURL.path),
              let data = try? Data(contentsOf: persistenceURL),
              let store = try? JSONDecoder().decode(LauncherStore.self, from: data) else {
            // no cache — do an initial fast scan (load visible apps quickly)
            quickInitialScan()
            return
        }
        self.apps = store.apps
        self.mostUsedIDs = store.mostUsedIDs
        // Kick off a background full scan to refresh (quiet)
        DispatchQueue.global(qos: .utility).async {
            self.fullScanAndMerge()
        }
    }
    
    func persistStore() {
        let store = LauncherStore(apps: apps, mostUsedIDs: mostUsedIDs, version: 1)
        DispatchQueue.global(qos: .utility).async {
            if let data = try? JSONEncoder().encode(store) {
                try? data.write(to: self.persistenceURL, options: [.atomic])
            }
        }
    }
    
    // MARK: - File scanning (quick + full)
    private func quickInitialScan() {
        // Fast: enumerate /Applications and ~/Applications quickly and build a small list
        let seeds = scanDirectoriesQuick()
        let icons = seeds.map { AppIcon(name: $0.name, bundleIdentifier: $0.bundleIdentifier, bundleURL: $0.url) }
        DispatchQueue.main.async {
            self.apps = icons.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            self.persistStore()
            // background full scan
            DispatchQueue.global(qos: .utility).async {
                self.fullScanAndMerge()
            }
        }
    }
    
    private struct ScanResult { let name: String; let bundleIdentifier: String?; let url: URL }
    
    private func scanDirectoriesQuick() -> [ScanResult] {
        // Targets: /Applications, /System/Applications, ~/Applications
        var results: [ScanResult] = []
        let candidates: [URL] = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        ]
        for url in candidates {
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            if let contents = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles) {
                for item in contents where item.pathExtension == "app" {
                    if let bundle = Bundle(url: item) {
                        let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
                            ?? item.deletingPathExtension().lastPathComponent
                        let bundleID = bundle.bundleIdentifier
                        results.append(ScanResult(name: name, bundleIdentifier: bundleID, url: item))
                    }
                }
            }
        }
        return results
    }
    
    private func fullScanAndMerge() {
        // More exhaustive: use FileManager enumerator and check nested apps, etc.
        var results: [ScanResult] = []
        let candidateRoots: [URL] = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        ]
        for root in candidateRoots {
            guard FileManager.default.fileExists(atPath: root.path) else { continue }
            let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: nil)
            while let item = enumerator?.nextObject() as? URL {
                if item.pathExtension == "app" {
                    if let bundle = Bundle(url: item) {
                        let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
                            ?? item.deletingPathExtension().lastPathComponent
                        let bundleID = bundle.bundleIdentifier
                        results.append(ScanResult(name: name, bundleIdentifier: bundleID, url: item))
                    }
                }
            }
        }
        // create AppIcon list
        let icons = results.map { AppIcon(name: $0.name, bundleIdentifier: $0.bundleIdentifier, bundleURL: $0.url) }
        DispatchQueue.main.async {
            self.replaceApps(with: icons)
        }
    }
    
    // MARK: - Background scanning timer
    private func startBackgroundScanner() {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .background))
        timer.schedule(deadline: .now() + 30.0, repeating: scanIntervalSeconds) // first run after 30s
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.fullScanAndMerge()
        }
        timer.resume()
        backgroundTimer = timer
    }
    
    // MARK: - Launching apps
    func launch(app: AppIcon) {
        // Use NSWorkspace to launch; if fails, try opening bundle URL
        if let bundleID = app.bundleIdentifier {
            let config = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.openApplication(at: app.bundleURL, configuration: config) { appHandle, error in
                if let err = error {
                    // fallback: try open
                    NSWorkspace.shared.open(app.bundleURL)
                    print("Launch fallback error: \(err.localizedDescription)")
                }
            }
        } else {
            NSWorkspace.shared.open(app.bundleURL)
        }
        // track most used
        addToMostUsed(app.id)
    }
}
