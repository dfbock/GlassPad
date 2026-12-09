//
//  AppGridRepresentable.swift
//  GlassPad
//
//  Created by David Bockhorn on 10/19/25.
//

import SwiftUI
import AppKit
import Combine  // FIXED: Added missing import

struct AppGridRepresentable: NSViewRepresentable {
    @ObservedObject var model: AppLauncherModel
    
    func makeNSView(context: Context) -> NSScrollView {  // FIXED: Changed return type to NSScrollView
        let collectionView = NSCollectionView()
        // Layout: a flow layout configured for 7 columns using available width.
        let layout = NSCollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 12
        layout.minimumLineSpacing = 12
        layout.sectionInset = NSEdgeInsets(top: 12, left: 16, bottom: 16, right: 16)
        collectionView.collectionViewLayout = layout
        
        collectionView.register(AppCollectionItem.self, forItemWithIdentifier: NSUserInterfaceItemIdentifier("AppCollectionItem"))
        
        collectionView.dataSource = context.coordinator
        collectionView.delegate = context.coordinator
        
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = false
        
        collectionView.setDraggingSourceOperationMask(.move, forLocal: true)
        
        // Enable keyboard navigation and forward key events for Enter
        context.coordinator.attachKeyMonitoring(to: collectionView)
        
        // Wrap in scroll view
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.documentView = collectionView
        scrollView.drawsBackground = false
        // ensure the view resizes with container
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        
        return scrollView  // FIXED: Return the scroll view instead of collection view
    }
    
    func updateNSView(_ nsView: NSScrollView, context: Context) {  // FIXED: Changed parameter type to NSScrollView
        guard let collectionView = nsView.documentView as? NSCollectionView else { return }
        
        context.coordinator.model = model
        // Recalculate layout item size for 7 columns
        if let layout = collectionView.collectionViewLayout as? NSCollectionViewFlowLayout {
            let totalSpacing = layout.sectionInset.left + layout.sectionInset.right + (layout.minimumInteritemSpacing * CGFloat(6))
            let availableWidth = nsView.bounds.width - totalSpacing
            let itemWidth = max(64, floor(availableWidth / 7.0))
            layout.itemSize = NSSize(width: itemWidth, height: itemWidth + 22) // label height
            collectionView.collectionViewLayout = layout
        }
        // Reload data in a controlled way
        collectionView.reloadData()
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }
    
    // MARK: - Coordinator (data source / delegate / drag)
    class Coordinator: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate, AppCollectionItemDelegate {
        
        // FIXED: Implemented the delegate method
        func collectionItem(_ item: AppCollectionItem, requestedHide app: AppIcon) {
            model.hideApp(app.id)
            collectionView?.reloadData()
        }
        
        weak var collectionView: NSCollectionView?
        var model: AppLauncherModel
        private var keyMonitor: Any?
        
        enum Section: Int {
            case mostUsed = 0
            case main = 1
        }
        
        init(model: AppLauncherModel) {
            self.model = model
            super.init()
            // listen for model updates to refresh collectionView smoothly
            model.$apps
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.collectionView?.reloadData() }
                .store(in: &cancellables)
            model.$mostUsedIDs
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.collectionView?.reloadSections(IndexSet(integer: Section.mostUsed.rawValue)) }
                .store(in: &cancellables)
            model.$searchQuery
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.collectionView?.reloadData() }
                .store(in: &cancellables)
        }
        
        private var cancellables = Set<AnyCancellable>()
        
        func attachKeyMonitoring(to cv: NSCollectionView) {
            self.collectionView = cv
            // Observe keyDown on window via local monitor to capture Enter key for launching
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event -> NSEvent? in
                guard let self = self else { return event }
                if event.keyCode == 36 || event.keyCode == 76 { // Return / Enter keycodes
                    // Launch currently selected item
                    if let idx = cv.selectionIndexPaths.first {
                        self.handleActivate(indexPath: idx)
                        return nil
                    }
                }
                return event
            }
        }
        
        deinit {
            if let mon = keyMonitor {
                NSEvent.removeMonitor(mon)
            }
        }
        
        // MARK: Data Source
        
        func numberOfSections(in collectionView: NSCollectionView) -> Int { 2 }
        
        func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
            guard let s = Section(rawValue: section) else { return 0 }
            switch s {
            case .mostUsed:
                return model.mostUsedApps().count
            case .main:
                return model.visibleAppsFilteredAndSorted().count
            }
        }
        
        func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
            let item = collectionView.makeItem(withIdentifier: NSUserInterfaceItemIdentifier("AppCollectionItem"), for: indexPath) as! AppCollectionItem
            let app: AppIcon
            if indexPath.section == Section.mostUsed.rawValue {
                app = model.mostUsedApps()[indexPath.item]
            } else {
                app = model.visibleAppsFilteredAndSorted()[indexPath.item]
            }
            item.hostAppIcon = app
            item.delegate = self
            return item
        }
        
        // MARK: Selection handling
        func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
            // selection is automatically visible; do any accessibility announcements here if necessary
        }
        
        // MARK: Activation (double click / keyboard)
        func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>) {
            if let first = indexPaths.first { handleActivate(indexPath: first) }
        }
        
        func handleActivate(indexPath: IndexPath) {
            guard let c = collectionView, indexPath.section < 2 else { return }
            let app: AppIcon
            if indexPath.section == Section.mostUsed.rawValue {
                let mostUsed = model.mostUsedApps()
                guard mostUsed.indices.contains(indexPath.item) else { return }  // FIXED: Added bounds check
                app = mostUsed[indexPath.item]
            } else {
                let visible = model.visibleAppsFilteredAndSorted()
                guard visible.indices.contains(indexPath.item) else { return }  // FIXED: Added bounds check
                app = visible[indexPath.item]
            }
            model.launch(app: app)
        }
        
        // MARK: Drag & Drop - basic local reordering + cross-section move
        func collectionView(_ collectionView: NSCollectionView, pasteboardWriterForItemAt indexPath: IndexPath) -> NSPasteboardWriting? {
            // pack section and item into pasteboard string
            let payload = "\(indexPath.section):\(indexPath.item)"
            let pb = NSPasteboardItem()
            pb.setString(payload, forType: .string)
            return pb
        }
        
        func collectionView(_ collectionView: NSCollectionView, validateDrop info: NSDraggingInfo, proposedIndexPath: AutoreleasingUnsafeMutablePointer<NSIndexPath>, dropOperation: UnsafeMutablePointer<NSCollectionView.DropOperation>) -> NSDragOperation {
            // Allow moving into either section
            dropOperation.pointee = .before
            return .move
        }
        
        func collectionView(_ collectionView: NSCollectionView, acceptDrop info: NSDraggingInfo, indexPath: IndexPath, dropOperation: NSCollectionView.DropOperation) -> Bool {
            guard let pbItem = info.draggingPasteboard.pasteboardItems?.first,
                  let payload = pbItem.string(forType: .string) else { return false }
            let comps = payload.split(separator: ":")
            guard comps.count == 2, let s = Int(comps[0]), let i = Int(comps[1]) else { return false }
            let sourceIndexPath = IndexPath(item: i, section: s)
            
            // Fetch source app id
            let sourceApp: AppIcon
            if sourceIndexPath.section == Section.mostUsed.rawValue {
                let arr = model.mostUsedApps()
                guard arr.indices.contains(sourceIndexPath.item) else { return false }
                sourceApp = arr[sourceIndexPath.item]
            } else {
                let arr = model.visibleAppsFilteredAndSorted()
                guard arr.indices.contains(sourceIndexPath.item) else { return false }
                sourceApp = arr[sourceIndexPath.item]
            }
            
            // If dropped into mostUsed section -> addToMostUsed and reposition within that section
            if indexPath.section == Section.mostUsed.rawValue {
                // Delegate internal reordering to the model to respect its access control
                model.moveMostUsed(sourceApp.id, to: indexPath.item)
                collectionView.reloadData()
                return true
            } else {
                // Drop into main (alphabetical) list: nothing to do except (optionally) remove from mostUsed if was moved out
                if sourceIndexPath.section == Section.mostUsed.rawValue {
                    model.removeFromMostUsed(sourceApp.id)
                    collectionView.reloadData()
                    return true
                } else {
                    // Reordering within main section: find global indices in model.apps and move accordingly.
                    let visible = model.visibleAppsFilteredAndSorted()
                    guard let sourceAppIndexInVisible = visible.firstIndex(where: { $0.id == sourceApp.id }) else { return false }
                    // FIXED: Removed invalid optional unwrapping - indexPath.item is not optional
                    let destAppIndexInVisible = indexPath.item
                    guard destAppIndexInVisible < visible.count else { return false }  // FIXED: Added bounds check
                    
                    // Convert visible indices to model.apps positions conservatively:
                    // We'll compute new apps ordering by removing source and inserting before destination item
                    var currentVisible = visible
                    let moved = currentVisible.remove(at: sourceAppIndexInVisible)
                    currentVisible.insert(moved, at: destAppIndexInVisible)
                    // Now create a new apps array by merging hidden apps and the reordered visible list
                    var newApps: [AppIcon] = []
                    // keep hidden ones in their original relative positions at the end—this is a simple approach
                    let hidden = model.apps.filter { $0.isHidden }
                    newApps.append(contentsOf: currentVisible)
                    newApps.append(contentsOf: hidden)
                    model.replaceApps(with: newApps)
                    collectionView.reloadData()
                    return true
                }
            }
        }
    }
}
