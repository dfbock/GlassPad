//
//  AppCollectionItem.swift
//  GlassPad
//
//  Created by David Bockhorn on 10/19/25.
//

import Cocoa
import SwiftUI

protocol AppCollectionItemDelegate: AnyObject {
    // for context menu actions / hide/unhide
    func collectionItem(_ item: AppCollectionItem, requestedHide app: AppIcon)
}

class AppCollectionItem: NSCollectionViewItem {
    var hostingView: NSHostingView<AppIconView>?
    var hostAppIcon: AppIcon! {
        didSet { updateContent() }
    }
    weak var delegate: AppCollectionItemDelegate?
    
    override func loadView() {
        view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
    }
    
    private func updateContent() {
        guard let app = hostAppIcon else { return }
        if hostingView == nil {
            hostingView = NSHostingView(rootView: AppIconView(app: app))
            hostingView!.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(hostingView!)
            NSLayoutConstraint.activate([
                hostingView!.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                hostingView!.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                hostingView!.topAnchor.constraint(equalTo: view.topAnchor),
                hostingView!.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        } else {
            // Replace rootView to update content efficiently
            hostingView?.rootView = AppIconView(app: app)
        }
        // Context menu for hide/unhide
        view.menu = contextMenu(for: app)
    }
    
    private func contextMenu(for app: AppIcon) -> NSMenu {
        let menu = NSMenu()
        let hideTitle = app.isHidden ? "Unhide" : "Hide"
        let hideItem = NSMenuItem(title: hideTitle, action: #selector(toggleHide(_:)), keyEquivalent: "")
        hideItem.target = self
        menu.addItem(hideItem)
        return menu
    }
    
    @objc private func toggleHide(_ sender: Any?) {
        delegate?.collectionItem(self, requestedHide: hostAppIcon)
    }
}
