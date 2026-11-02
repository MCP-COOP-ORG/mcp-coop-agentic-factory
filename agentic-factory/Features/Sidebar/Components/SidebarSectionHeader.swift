//
//  SidebarSectionHeader.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Components
//  Универсальный переиспользуемый заголовок секции сайдбара (Projects / Conversations)
//

import SwiftUI

/// Единый нативный заголовок секции с названием, шевроном раскрытия `>` сразу после текста
/// и произвольным набором кнопок действий справа (DRY / SRP).
/// Не зависит от глобального состояния или `FocusedValues` — вся координация передаётся через замыкание `onHeaderTap`.
struct SidebarSectionHeader<TrailingActions: View>: View {
    let title: String
    @Binding var isExpanded: Bool
    var onHeaderTap: (() -> Void)? = nil
    @ViewBuilder let trailingActions: () -> TrailingActions

    @Environment(\.theme) private var theme
    @State private var isHeaderHovered = false

    /// Вычисляемый правый отступ, компенсирующий внутренний ховер-паддинг правой иконочной кнопки.
    private var trailingEdgePadding: CGFloat {
        max(.zero, theme.dimensions.sidebarRowInnerHorizontalPadding - theme.dimensions.iconButtonHoverPadding)
    }

    var body: some View {
        HStack(spacing: theme.dimensions.sidebarSectionContentSpacing) {
            // Левая кнопка: Заголовок секции + шеврон сразу после названия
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
            .onHover { hovering in
                withAnimation(AppAnimations.microInteraction) {
                    isHeaderHovered = hovering
                }
            }

            Spacer(minLength: theme.dimensions.sidebarSectionContentSpacing)

            // Правая группа кнопок действий секции с единым интервалом theme.dimensions.iconGroupSpacing
            HStack(spacing: theme.dimensions.iconGroupSpacing) {
                trailingActions()
            }
        }
        .padding(.leading, theme.dimensions.sidebarRowInnerHorizontalPadding)
        .padding(.trailing, trailingEdgePadding)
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
                controlSize: .small,
                action: {}
            )
            AppIconButton(
                systemImage: AppSymbols.newFolder,
                tooltip: AppStrings.newProjectTooltip,
                controlSize: .small,
                action: {}
            )
        }

        SidebarSectionHeader(title: AppStrings.conversationsSectionTitle, isExpanded: .constant(true)) {
            AppIconButton(
                systemImage: AppSymbols.plus,
                tooltip: AppStrings.newConversationTooltip,
                controlSize: .small,
                action: {}
            )
        }
    }
    .padding()
    .frame(width: theme.dimensions.sidebarIdealWidth)
    .background(theme.surfaceSidebar)
    .appTheme(theme)
}
