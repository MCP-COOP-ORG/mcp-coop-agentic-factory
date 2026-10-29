//
//  AppIconButton.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальная переиспользуемая иконочная кнопка на базе нативных системных размеров macOS (ControlSize + Image.Scale)
//

import SwiftUI

/// Варианты визуального оформления иконочной кнопки.
public enum AppIconButtonVariant: Sendable, Equatable {
    /// Минималистичная кнопка для заголовков секций, списков и компактной панели.
    case minimal
    /// Нативная круглая кнопка в стиле Liquid Glass стандартного размера тулбара macOS.
    case glass
}

/// Единый нативный атом для всех иконочных кнопок приложения (тулбар, шапки секций, закрытие окон).
/// Не содержит захардкоженных размеров или строк — всё управляется через `ControlSize`, `Image.Scale` и `ThemeDimensions`.
struct AppIconButton: View {
    let systemImage: String
    let tooltip: String
    var variant: AppIconButtonVariant = .minimal
    var controlSize: ControlSize? = nil
    var imageScale: Image.Scale? = nil
    var isActive: Bool = false
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    /// Нативный размер контрола из коробки (`.extraLarge` для главных стеклянных кнопок, `.regular` для секций).
    private var resolvedControlSize: ControlSize {
        if let controlSize {
            return controlSize
        }
        return variant == .glass ? .extraLarge : .regular
    }

    /// Нативный масштаб SF-символа из коробки (`.large` для стеклянных кнопок, `.medium` для секций).
    private var resolvedImageScale: Image.Scale {
        if let imageScale {
            return imageScale
        }
        return variant == .glass ? .large : .medium
    }

    var body: some View {
        switch variant {
        case .glass:
            nativeGlassButton
        case .minimal:
            minimalButton
        }
    }

    /// Нативная круглая кнопка SwiftUI в стиле `.buttonStyle(.glass)` + `.buttonBorderShape(.circle)`
    /// со стандартным системным размером macOS без хардкода фреймов.
    @ViewBuilder
    private var nativeGlassButton: some View {
        if #available(macOS 26.0, iOS 26.0, *) {
            Button(action: action) {
                Label(tooltip, systemImage: systemImage)
                    .labelStyle(.iconOnly)
                    .imageScale(resolvedImageScale)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(resolvedControlSize)
            .help(tooltip)
        } else {
            Button(action: action) {
                Label(tooltip, systemImage: systemImage)
                    .labelStyle(.iconOnly)
                    .imageScale(resolvedImageScale)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .controlSize(resolvedControlSize)
            .help(tooltip)
        }
    }

    /// Нативная минималистичная кнопка с компактным ховером на базе единого токена `theme.dimensions.iconButtonHoverPadding`.
    private var minimalButton: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .imageScale(resolvedImageScale)
                .foregroundStyle(isHovered || isActive ? theme.textPrimary : theme.textSecondary)
                .contentTransition(.symbolEffect(.replace))
                .padding(theme.dimensions.iconButtonHoverPadding)
                .background(
                    RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                        .fill(isHovered || isActive ? theme.surfaceHover : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .controlSize(resolvedControlSize)
        .help(tooltip)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return HStack(spacing: theme.dimensions.sidebarBlockSpacing) {
        AppIconButton(
            systemImage: AppSymbols.newConversation,
            tooltip: AppStrings.newConversationTooltip,
            variant: .glass,
            action: {}
        )
        AppIconButton(
            systemImage: AppSymbols.search,
            tooltip: AppStrings.searchTooltip,
            variant: .glass,
            isActive: true,
            action: {}
        )
        AppIconButton(
            systemImage: AppSymbols.plus,
            tooltip: AppStrings.newConversationTooltip,
            variant: .minimal,
            action: {}
        )
    }
    .padding()
    .appTheme(theme)
}
