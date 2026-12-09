//
//  GlassPadApp.swift
//  GlassPad
//
//  Created by David Bockhorn on 8/13/25.
//

import SwiftUI

@main
struct GlassPadApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 800, minHeight: 600)
        }
        .windowStyle(.hiddenTitleBar)
    }
}
