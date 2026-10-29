//
//  SidebarActionRowButton.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Components
//  Единая переиспользуемая кнопка-строка сайдбара (New Conversation сверху и Settings снизу)
//

import SwiftUI

/// Универсальная адаптивная кнопка сайдбара без стеклянной обводки (DRY):
/// - В развёрнутом режиме (`isCompact == false`) занимает всю ширину колонки с выравниванием по левому и правому краям
///   наравне с полем поиска и заголовками секций.
/// - В компактной полоске (`isCompact == true`) отображает только иконку с тултипом.
struct SidebarActionRowButton: View {
    let title: String
    let systemImage: String
    let tooltip: String
    var isCompact: Bool = false
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    var body: some View {
        if isCompact {
            AppIconButton(
                systemImage: systemImage,
                tooltip: tooltip,
                variant: .minimal,
                controlSize: .large,
                imageScale: .large,
                action: action
            )
        } else {
            Button(action: action) {
                HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
                    Image(systemName: systemImage)
                        .imageScale(.medium)
                    Text(title)
                        .font(theme.typography.body)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
                .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                        .fill(isHovered ? theme.surfaceHover : Color.clear)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .controlSize(.large)
            .help(tooltip)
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
