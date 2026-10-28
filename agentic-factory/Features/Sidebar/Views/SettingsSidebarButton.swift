//
//  SettingsSidebarButton.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar
//

import SwiftUI

struct SettingsSidebarButton: View {
    let action: () -> Void
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "gearshape")
                    .font(.system(size: 13))
                Text("Settings")
                    .font(theme.typography.body)
            }
            .foregroundColor(isHovered ? theme.textPrimary : theme.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                    .fill(isHovered ? theme.surfaceHover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Settings ⌘,")
        .keyboardShortcut(",", modifiers: .command)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

#Preview {
    SettingsSidebarButton(action: {})
        .appTheme(WarmGraphiteTheme())
        .padding()
}
