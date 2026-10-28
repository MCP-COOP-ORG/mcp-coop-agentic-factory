//
//  SettingsModalView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings
//  Dynamic responsive Settings Modal powered by ThemePalette tokens
//

import SwiftUI

struct SettingsModalView: View {
    @Binding var isPresented: Bool
    let parentSize: CGSize
    @Environment(\.theme) private var theme

    private var targetWidth: CGFloat {
        max(theme.dimensions.settingsMinWidth, parentSize.width * theme.dimensions.settingsParentScale)
    }

    private var targetHeight: CGFloat {
        max(theme.dimensions.settingsMinHeight, parentSize.height * theme.dimensions.settingsParentScale)
    }

    var body: some View {
        GeometryReader { modalGeo in
            let totalWidth = modalGeo.size.width
            let leftWidth = totalWidth * theme.dimensions.settingsLeftColumnRatio
            let rightWidth = totalWidth - leftWidth

            HStack(spacing: 0) {
                // Left Column (20% - Theme Sidebar Surface)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Settings")
                            .font(theme.typography.sectionHeader)
                            .foregroundColor(theme.textSecondary)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 12)

                    Spacer()
                }
                .frame(width: leftWidth)
                .background(theme.surfaceSidebar)

                // 1px Vertical Border
                Rectangle()
                    .fill(theme.divider)
                    .frame(width: 1)

                // Right Column (80% - Theme Content Surface with scrollable container)
                VStack(spacing: 0) {
                    // Top Bar with Close Button
                    HStack {
                        Spacer()
                        SettingsCloseButton {
                            isPresented = false
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 12)

                    // Scrollable container
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 16) {
                            Color.clear
                                .frame(height: 1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: rightWidth)
                .background(theme.surfaceContent)
            }
        }
        .frame(width: targetWidth, height: targetHeight)
        .background(theme.surfaceContent)
        .clipShape(RoundedRectangle(cornerRadius: theme.dimensions.settingsCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: theme.dimensions.settingsCornerRadius, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: 1)
        )
    }
}

#Preview {
    SettingsModalView(
        isPresented: .constant(true),
        parentSize: CGSize(width: 1000, height: 700)
    )
    .appTheme(WarmGraphiteTheme())
}
