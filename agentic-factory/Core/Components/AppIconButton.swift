//
//  AppIconButton.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальная переиспользуемая иконочная кнопка, иконочное меню и центрированный слот иконки сайдбара 24×24pt (Zero Layout Jump / 100% DRY)
//  Навигация для ИИ (Related Files):
//  - Строка навигации и хром строки сайдбара: Core/Components/SidebarActionRowButton.swift
//  - Шапка секции сайдбара: Features/Sidebar/Components/SidebarSectionHeader.swift
//  - Строки проектов, разговоров и архива: Features/Sidebar/Components/SidebarProjectRowView.swift, Features/Sidebar/Components/SidebarConversationRowView.swift, Features/Sidebar/Components/SidebarArchivedGroupView.swift
//

import SwiftUI

/// Варианты визуального оформления иконочной кнопки.
public enum AppIconButtonVariant: Sendable, Equatable {
    /// Минималистичная кнопка для заголовков секций, списков и компактной панели.
    case minimal
    /// Нативная круглая кнопка в стиле Liquid Glass стандартного размера тулбара macOS.
    case glass
}

/// Единый центрированный квадратный слот иконки сайдбара (`iconSlotSize = 24×24pt`),
/// используемый во всех кнопках, меню и строках (`New Conversation`, `Settings`, `Projects`, `Conversations`, `Pin`, `Archived`).
struct AppSidebarIconSlotView: View {
    let systemImage: String
    var imageScale: Image.Scale = .medium
    var foregroundStyle: Color
    var rotationDegrees: Double = .zero
    var isHovered: Bool = false

    @Environment(\.theme) private var theme

    var body: some View {
        Image(systemName: systemImage)
            .font(theme.typography.body)
            .imageScale(imageScale)
            .rotationEffect(.degrees(rotationDegrees))
            .foregroundStyle(foregroundStyle)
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
        controlSize ?? (variant == .glass ? .extraLarge : .regular)
    }

    private var resolvedImageScale: Image.Scale {
        imageScale ?? (variant == .glass ? .large : .medium)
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
            baseCircularIconButton.buttonStyle(.glass)
        } else {
            baseCircularIconButton.buttonStyle(.bordered)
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

    private var minimalButton: some View {
        Button(action: action) {
            AppSidebarIconSlotView(
                systemImage: systemImage,
                imageScale: resolvedImageScale,
                foregroundStyle: isHovered || isActive ? theme.textPrimary : theme.textSecondary,
                rotationDegrees: symbolRotationDegrees,
                isHovered: isHovered
            )
        }
        .buttonStyle(.plain)
        .controlSize(resolvedControlSize)
        .help(tooltip)
        .onHover { isHovered = $0 }
    }
}

/// Нативная минималистичная иконочная кнопка-меню (`NSMenu`) на базе общего `AppSidebarIconSlotView` (`100% DRY`).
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
            AppSidebarIconSlotView(
                systemImage: systemImage,
                imageScale: imageScale,
                foregroundStyle: isHovered || isActive ? theme.textPrimary : theme.textSecondary,
                isHovered: isHovered
            )
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .controlSize(controlSize)
        .help(tooltip)
        .onHover { isHovered = $0 }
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
