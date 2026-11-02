//
//  SidebarActionRowButton.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единая переиспользуемая кнопка-строка навигации и общий модификатор хрома интерактивной строки сайдбара (DRY / KISS / Zero Layout Jump)
//  Навигация для ИИ (Related Files):
//  - Иконочная кнопка и слот 24×24pt: Core/Components/AppIconButton.swift
//  - Строки проектов, разговоров и архива: Features/Sidebar/Components/SidebarProjectRowView.swift, Features/Sidebar/Components/SidebarConversationRowView.swift, Features/Sidebar/Components/SidebarArchivedGroupView.swift
//

import SwiftUI

/// Общий модификатор геометрии и ховер-окаёмки интерактивной строки сайдбара (`rowContentHeight = 24pt`, единые отступы и `surfaceHover`).
private struct SidebarInteractiveRowChromeModifier: ViewModifier {
    let isHighlighted: Bool

    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .frame(height: theme.dimensions.sidebar.rowContentHeight)
            .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
            .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
            .background(
                RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                    .fill(isHighlighted ? theme.surfaceHover : Color.clear)
            )
            .contentShape(Rectangle())
    }
}

extension View {
    /// Применяет фиксированную высоту и ховер-фон строки сайдбара (`100% DRY` между всеми типами строк `Sidebar` и `Settings`).
    func sidebarInteractiveRowChrome(isHighlighted: Bool) -> some View {
        modifier(SidebarInteractiveRowChromeModifier(isHighlighted: isHighlighted))
    }
}

/// Универсальная адаптивная кнопка-строка навигации без стеклянной обводки (`DRY`):
/// - В развёрнутом режиме (`isCompact == false`) занимает всю ширину колонки с поддержкой `isSelected` и `isHovered`.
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
                        AppSidebarIconSlotView(
                            systemImage: systemImage,
                            foregroundStyle: isHighlighted ? theme.textPrimary : theme.textSecondary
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
                .frame(maxWidth: .infinity, alignment: .leading)
                .sidebarInteractiveRowChrome(isHighlighted: isHighlighted)
            }
            .buttonStyle(.plain)
            .controlSize(.large)
            .help(explicitShortcutTooltip)
            .onHover { isHovered = $0 }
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
