//
//  SidebarSectionHeader.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Components
//  Универсальный переиспользуемый заголовок секции сайдбара (Projects / Conversations)
//  Навигация для ИИ (Related Files):
//  - Корневое представление сайдбара: Features/Sidebar/Views/SidebarView.swift
//  - Иконочные кнопки действий секции: Core/Components/AppIconButton.swift
//

import SwiftUI

/// Единый нативный заголовок секции с названием, шевроном раскрытия `>` сразу после текста
/// и произвольным набором кнопок действий справа (`DRY` / `SRP`).
struct SidebarSectionHeader<TrailingActions: View>: View {
    let title: String
    @Binding var isExpanded: Bool
    var headerAccessibilityID: String = ""
    var onHeaderTap: (() -> Void)? = nil
    @ViewBuilder let trailingActions: () -> TrailingActions

    @Environment(\.theme) private var theme
    @State private var isHeaderHovered = false

    var body: some View {
        HStack(spacing: theme.dimensions.sidebarSectionContentSpacing) {
            Button {
                onHeaderTap?()
                withAnimation(AppAnimations.sidebarTransition) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: theme.dimensions.sectionHeaderChevronSpacing) {
                    Text(title)
                        .font(theme.typography.sectionHeader)
                        .foregroundStyle(isHeaderHovered ? theme.textPrimary : theme.textSecondary)

                    Image(systemName: AppSymbols.chevronRight)
                        .font(theme.typography.chevron)
                        .foregroundStyle(isHeaderHovered ? theme.textSecondary : theme.textMuted)
                        .rotationEffect(
                            .degrees(
                                isExpanded
                                    ? AppAnimations.chevronExpandedDegrees
                                    : AppAnimations.chevronCollapsedDegrees
                            )
                        )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(headerAccessibilityID)
            .onHover { isHeaderHovered = $0 }

            Spacer(minLength: theme.dimensions.sidebarSectionContentSpacing)

            HStack(spacing: theme.dimensions.iconGroupSpacing) {
                trailingActions()
            }
        }
        .frame(height: theme.dimensions.sidebar.rowContentHeight)
        .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
        .padding(.vertical, theme.dimensions.sectionHeaderVerticalPadding)
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return VStack(spacing: theme.dimensions.sidebarBlockSpacing) {
        SidebarSectionHeader(title: AppStrings.projectsSectionTitle, isExpanded: .constant(false)) {
            AppIconButton(
                systemImage: AppSymbols.filter,
                tooltip: AppStrings.filterProjectsTooltip,
                action: {}
            )
            AppIconButton(
                systemImage: AppSymbols.newFolder,
                tooltip: AppStrings.newProjectTooltip,
                action: {}
            )
        }

        SidebarSectionHeader(title: AppStrings.conversationsSectionTitle, isExpanded: .constant(true)) {
            AppIconButton(
                systemImage: AppSymbols.plus,
                tooltip: AppStrings.newConversationTooltip,
                action: {}
            )
        }
    }
    .padding()
    .frame(width: theme.dimensions.sidebarIdealWidth)
    .background(theme.surfaceSidebar)
    .appTheme(theme)
}
