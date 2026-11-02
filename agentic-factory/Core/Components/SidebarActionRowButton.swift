//
//  SidebarActionRowButton.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единая переиспользуемая кнопка-строка навигации для главного сайдбара и бокового меню настроек (DRY / KISS)
//

import SwiftUI

/// Универсальная адаптивная кнопка-строка навигации без стеклянной обводки (DRY):
/// - В развёрнутом режиме (`isCompact == false`) занимает всю ширину колонки с поддержкой `isSelected` и `isHovered`,
///   опциональной иконкой `systemImage` и показом тултипа только если текст строки не помещается (или если задана подсказка с шорткатом, отличная от `title`).
/// - В компактной полоске (`isCompact == true`) отображает только иконку с тултипом.
struct SidebarActionRowButton: View {
    let title: String
    var systemImage: String? = nil
    var tooltip: String = ""
    var isCompact: Bool = false
    var isSelected: Bool = false
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private var isHighlighted: Bool {
        isHovered || isSelected
    }

    /// Если в развёрнутом режиме передан `tooltip` с горячей клавишей (например, `"New Conversation (⌘N)"`), отличный от `title`,
    /// показываем его на кнопке; если `tooltip` совпадает с `title` или пустой — тултип покажется автоматически через `AppTruncatedTextView` только при усечении текста.
    private var explicitShortcutTooltip: String {
        guard !tooltip.isEmpty, tooltip != title else {
            return ""
        }
        return tooltip
    }

    var body: some View {
        if isCompact, let systemImage {
            AppIconButton(
                systemImage: systemImage,
                tooltip: tooltip,
                variant: .minimal,
                controlSize: .large,
                imageScale: .large,
                isActive: isSelected,
                action: action
            )
        } else {
            Button(action: action) {
                HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(theme.typography.body)
                            .imageScale(.medium)
                            .frame(
                                width: theme.dimensions.sidebar.iconSlotSize,
                                height: theme.dimensions.sidebar.iconSlotSize,
                                alignment: .center
                            )
                    }
                    AppTruncatedTextView(
                        title,
                        font: theme.typography.body,
                        foregroundStyle: isHighlighted ? theme.textPrimary : theme.textSecondary,
                        truncationMode: .tail,
                        tooltipText: tooltip.isEmpty ? title : tooltip
                    )
                }
                .frame(height: theme.dimensions.sidebar.rowContentHeight)
                .foregroundStyle(isHighlighted ? theme.textPrimary : theme.textSecondary)
                .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
                .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                        .fill(isHighlighted ? theme.surfaceHover : Color.clear)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .controlSize(.large)
            .help(explicitShortcutTooltip)
            .onHover { hovering in
                isHovered = hovering
            }
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return VStack(alignment: .leading, spacing: theme.dimensions.sidebarBlockSpacing) {
        SidebarActionRowButton(
            title: AppStrings.newConversationTitle,
            systemImage: AppSymbols.newConversation,
            tooltip: AppStrings.newConversationTooltip,
            isCompact: false,
            action: {}
        )
        SidebarActionRowButton(
            title: AppStrings.settingsAppearanceTitle,
            tooltip: AppStrings.settingsAppearanceTitle,
            isSelected: true,
            action: {}
        )
        SidebarActionRowButton(
            title: AppStrings.settingsTitle,
            systemImage: AppSymbols.settings,
            tooltip: AppStrings.settingsTooltip,
            isCompact: false,
            action: {}
        )
    }
    .padding()
    .frame(width: theme.dimensions.sidebarIdealWidth)
    .background(theme.surfaceSidebar)
    .appTheme(theme)
}
