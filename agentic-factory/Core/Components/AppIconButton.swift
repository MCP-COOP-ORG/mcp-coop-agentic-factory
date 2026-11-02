//
//  AppIconButton.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальная переиспользуемая иконочная кнопка и иконочное меню с фиксированным квадратным слотом иконки по центру (Zero Layout Jump / DRY)
//  Навигация для ИИ (Related Files):
//  - Строка навигации сайдбара: Core/Components/SidebarActionRowButton.swift
//  - Шапка секции сайдбара: Features/Sidebar/Components/SidebarSectionHeader.swift
//  - Строки проектов и разговоров: Features/Sidebar/Components/SidebarProjectRowView.swift, Features/Sidebar/Components/SidebarConversationRowView.swift
//

import SwiftUI

/// Варианты визуального оформления иконочной кнопки.
public enum AppIconButtonVariant: Sendable, Equatable {
    /// Минималистичная кнопка для заголовков секций, списков и компактной панели.
    case minimal
    /// Нативная круглая кнопка в стиле Liquid Glass стандартного размера тулбара macOS.
    case glass
}

/// Единый нативный атом для всех иконочных кнопок приложения (тулбар, шапки секций, закрытие окон, быстрые действия в строках).
struct AppIconButton: View {
    let systemImage: String
    let tooltip: String
    var variant: AppIconButtonVariant = .minimal
    var controlSize: ControlSize? = nil
    var imageScale: Image.Scale? = nil
    var symbolRotationDegrees: Double = .zero
    var isActive: Bool = false
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private var resolvedControlSize: ControlSize {
        if let controlSize {
            return controlSize
        }
        return variant == .glass ? .extraLarge : .regular
    }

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

    @ViewBuilder
    private var nativeGlassButton: some View {
        if #available(macOS 26.0, iOS 26.0, *) {
            baseCircularIconButton
                .buttonStyle(.glass)
        } else {
            baseCircularIconButton
                .buttonStyle(.bordered)
        }
    }

    private var baseCircularIconButton: some View {
        Button(action: action) {
            Label(tooltip, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .imageScale(resolvedImageScale)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonBorderShape(.circle)
        .controlSize(resolvedControlSize)
        .help(tooltip)
    }

    /// Минималистичная кнопка с фиксированным квадратным слотом `iconSlotSize` (`24x24pt`),
    /// центрированной иконкой `theme.typography.body` и окаёмкой (`surfaceHover`) строго только при наведении на саму кнопку.
    private var minimalButton: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(theme.typography.body)
                .imageScale(resolvedImageScale)
                .rotationEffect(.degrees(symbolRotationDegrees))
                .foregroundStyle(isHovered || isActive ? theme.textPrimary : theme.textSecondary)
                .frame(
                    width: theme.dimensions.sidebar.iconSlotSize,
                    height: theme.dimensions.sidebar.iconSlotSize,
                    alignment: .center
                )
                .background(
                    RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                        .fill(isHovered ? theme.surfaceHover : Color.clear)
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

/// Нативная минималистичная иконочная кнопка-меню (`NSMenu`) в том же фиксированном квадратном слоте `iconSlotSize` (`24x24pt`), что и `AppIconButton` (`100% DRY`).
struct AppIconMenu<MenuContent: View>: View {
    let systemImage: String
    let tooltip: String
    var controlSize: ControlSize = .regular
    var imageScale: Image.Scale = .medium
    var isActive: Bool = false
    @ViewBuilder let content: () -> MenuContent

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    var body: some View {
        Menu {
            content()
        } label: {
            Image(systemName: systemImage)
                .font(theme.typography.body)
                .imageScale(imageScale)
                .foregroundStyle(isHovered || isActive ? theme.textPrimary : theme.textSecondary)
                .frame(
                    width: theme.dimensions.sidebar.iconSlotSize,
                    height: theme.dimensions.sidebar.iconSlotSize,
                    alignment: .center
                )
                .background(
                    RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                        .fill(isHovered ? theme.surfaceHover : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .controlSize(controlSize)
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
            systemImage: AppSymbols.plus,
            tooltip: AppStrings.newConversationTooltip,
            variant: .minimal,
            action: {}
        )
    }
    .padding()
    .appTheme(theme)
}
