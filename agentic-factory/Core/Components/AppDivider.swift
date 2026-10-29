//
//  AppDivider.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальный переиспользуемый разделитель интерфейса на базе дизайн-токенов темы (DRY / KISS)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import SwiftUI

/// Единый атом для всех горизонтальных и вертикальных разделительных линий (1pt) в приложении.
struct AppDivider: View {
    let axis: Axis
    var length: CGFloat? = nil

    @Environment(\.theme) private var theme

    init(_ axis: Axis = .horizontal, length: CGFloat? = nil) {
        self.axis = axis
        self.length = length
    }

    var body: some View {
        Rectangle()
            .fill(theme.divider)
            .frame(
                width: axis == .vertical ? theme.dimensions.dividerThickness : length,
                height: axis == .horizontal ? theme.dimensions.dividerThickness : length
            )
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return VStack(spacing: theme.dimensions.sidebarBlockSpacing) {
        AppDivider(.horizontal)
        AppDivider(.vertical, length: theme.dimensions.compactRailDividerWidth)
    }
    .padding()
    .background(theme.surfaceSidebar)
    .appTheme(theme)
}
