//
//  AppCollectionItem.swift
//  GlassPad
//
//  Created by David Bockhorn on 10/19/25.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var model = AppLauncherModel() // new model
    
    var body: some View {
        VStack(spacing: 0) {
            // MARK: - Top Bar (Search + Settings)
            HStack {
                TextField("Search", text: $model.searchQuery)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .frame(minWidth: 300)
                
                Spacer()
                
                Button(action: {
                    // Keep your existing settings/menu sheet action here
                    // Example:
                    // showSettingsSheet = true
                }) {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Settings")
            }
            .padding(.horizontal)
            .padding(.top, 8)
            
            // MARK: - Most Used Label
            HStack {
                Text("Most Used")
                    .font(.headline)
                Spacer()
            }
            .padding(.horizontal)
            .padding(.top, 6)
            
            // MARK: - App Grid (new NSCollectionView wrapper)
            AppGridRepresentable(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(.clear)
        .onAppear {
            // remove any keyboard shortcut registration from before
            // since we’re keeping arrow/Enter navigation only
        }
    }
}
