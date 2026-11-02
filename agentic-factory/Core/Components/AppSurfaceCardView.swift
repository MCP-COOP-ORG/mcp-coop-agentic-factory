//
//  AppSurfaceCardView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальная скруглённая обёртка-контейнер поверхности с тонкой рамкой темы (DRY / Zero Magic Numbers)
//

import SwiftUI

/// Переиспользуемый скруглённый контейнер поверхности с рамкой `theme.borderSubtle`.
/// Используется как для карточек настроек (`surfaceContent`), так и для выделенных колонок рабочей области (`surfaceSidebar`).
struct AppSurfaceCardView<Content: View>: View {
    var surfaceColor: Color? = nil
    var cornerRadius: CGFloat? = nil
    var expandsVertically: Bool = false
    @ViewBuilder let content: () -> Content

    @Environment(\.theme) private var theme

    var body: some View {
        let resolvedCornerRadius = cornerRadius ?? theme.dimensions.settingsCardCornerRadius
        let cardShape = RoundedRectangle(cornerRadius: resolvedCornerRadius, style: .continuous)

        VStack(alignment: .leading, spacing: .zero) {
            content()
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: expandsVertically ? .infinity : nil,
            alignment: expandsVertically ? .topLeading : .leading
        )
        .background(
            cardShape
                .fill(surfaceColor ?? theme.surfaceContent)
        )
        .overlay(
            cardShape
                .stroke(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
    }
}
