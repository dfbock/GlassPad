//
//  AppIconView.swift
//  GlassPad
//
//  Created by David Bockhorn on 10/19/25.
//

import SwiftUI
import AppKit

struct AppIconView: View {
    let app: AppIcon
    let iconSize: CGFloat
    
    var body: some View {
        VStack(spacing: 6) {
            Group {
                if FileManager.default.fileExists(atPath: app.bundleURL.path) {
                    let icon = NSWorkspace.shared.icon(forFile: app.bundleURL.path)
                    Image(nsImage: icon)
                        .resizable()
                        .scaledToFit()
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(.ultraThinMaterial)
                        Text(app.name.prefix(1))
                            .font(.headline)
                    }
                }
            }
            .frame(width: iconSize, height: iconSize)
            .shadow(radius: 2)
            Text(app.name)
                .font(.system(size: iconSize < 80 ? 12 : 14, weight: .medium))
                .lineLimit(1)
                .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
        }
        .padding(4)
        .contentShape(Rectangle())
        .background(.clear)
        .accessibilityElement()
        .accessibilityLabel(Text(app.name))
    }
}
