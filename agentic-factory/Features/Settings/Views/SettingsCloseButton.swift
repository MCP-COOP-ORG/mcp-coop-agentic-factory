//
//  SettingsCloseButton.swift
//  MCP Coop: Agentic Factory
//  Features/Settings
//

import SwiftUI

struct SettingsCloseButton: View {
    let action: () -> Void
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isHovered ? theme.textPrimary : theme.textSecondary)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isHovered ? theme.surfaceHover : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

#Preview {
    SettingsCloseButton(action: {})
        .appTheme(WarmGraphiteTheme())
        .padding()
}
