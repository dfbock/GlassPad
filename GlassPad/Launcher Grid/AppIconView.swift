//
//  AppIconView.swift
//  GlassPad
//
//  Created by David Bockhorn on 10/19/25.
//

import SwiftUI
import AppKit

struct AppIconView: View {
    var app: AppIcon
    @State private var isHovering = false
    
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
                            .fill(.ultraThinMaterial) // Tahoe
                        Text(app.name.prefix(1))
                            .font(.headline)
                    }
                }
            }
            .frame(width: 64, height: 64)
            .cornerRadius(12)
            .shadow(radius: isHovering ? 6 : 2)
            Text(app.name)
                .font(.caption2)
                .lineLimit(1)
                .frame(maxWidth: 72)
        }
        .padding(6)
        .contentShape(Rectangle())
        .background(.clear)
        .onHover { hover in
            withAnimation(.easeInOut(duration: 0.14)) {
                isHovering = hover
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(app.name))
    }
}
