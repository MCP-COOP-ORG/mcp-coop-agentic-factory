//
//  AppPopoverPrimitives.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальные переиспользуемые примитивы всплывающих меню-поповеров (AppPopoverHeaderView, AppPopoverOptionRowView, .appActionPopover) для селектора ветки / Worktree и меню + Add Context (Clean Architecture / SOLID / 100% DRY / Zero Magic Numbers)
//

import SwiftUI

/// Унифицированная шапка всплывающего меню-поповера (`Core/Components`).
/// Поддерживает как компактный однострочный режим (иконка + заголовок в цвете `textSecondary`, например папка проекта или `Add Context`),
/// так и двухстрочный режим с подзаголовком (иконка + заголовок в цвете `textPrimary` + описание в цвете `textMuted`, например `Scratch Workspace`).
public struct AppPopoverHeaderView: View {
    public let systemImage: String
    public let title: String
    public let subtitle: String?
    public let accessibilityID: String

    @Environment(\.theme) private var theme

    public init(
        systemImage: String,
        title: String,
        subtitle: String? = nil,
        accessibilityID: String
    ) {
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
        self.accessibilityID = accessibilityID
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace

        HStack(
            alignment: subtitle == nil ? .center : .top,
            spacing: workspaceMetrics.checkoutPillItemSpacing
        ) {
            Image(systemName: systemImage)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.textSecondary)
                .frame(width: workspaceMetrics.checkoutPopoverIconWidth, alignment: .center)
                .accessibilityHidden(true)

            if let subtitle {
                VStack(alignment: .leading, spacing: workspaceMetrics.checkoutPopoverSubtitleSpacing) {
                    Text(title)
                        .font(theme.typography.sectionHeader)
                        .foregroundStyle(theme.textPrimary)

                    Text(subtitle)
                        .font(theme.typography.tileTag)
                        .foregroundStyle(theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                AppTruncatedTextView(
                    title,
                    font: theme.typography.sectionHeader,
                    foregroundStyle: theme.textSecondary
                )
            }
        }
        .padding(.horizontal, workspaceMetrics.checkoutPopoverRowHorizontalPadding)
        .padding(.vertical, workspaceMetrics.checkoutPopoverRowVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(accessibilityID)
    }
}

/// Унифицированная интерактивная строка действия внутри всплывающего поповера (`Core/Components`).
/// Переиспользуется в селекторе ветки / `Worktree` (`WorkspaceCheckoutSelectorView`) и в меню `+ Add Context` (`PromptAddContextMenuButton`) (`100% DRY`).
public struct AppPopoverOptionRowView: View {
    public let systemImage: String
    public let title: String
    public var subtitle: String?
    public var isSelected: Bool
    public let accessibilityID: String
    public let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    public init(
        systemImage: String,
        title: String,
        subtitle: String? = nil,
        isSelected: Bool = false,
        accessibilityID: String,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.accessibilityID = accessibilityID
        self.action = action
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        let rowShape = RoundedRectangle(
            cornerRadius: theme.dimensions.buttonCornerRadius,
            style: .continuous
        )

        Button(action: action) {
            HStack(alignment: .center, spacing: workspaceMetrics.checkoutPillItemSpacing) {
                Image(systemName: systemImage)
                    .font(theme.typography.logMessage)
                    .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                    .frame(width: workspaceMetrics.checkoutPopoverIconWidth, alignment: .center)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: workspaceMetrics.checkoutPopoverSubtitleSpacing) {
                    Text(title)
                        .font(theme.typography.body)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    if let subtitle {
                        Text(subtitle)
                            .font(theme.typography.tileTag)
                            .foregroundStyle(theme.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: .zero)

                if isSelected {
                    Image(systemName: AppSymbols.checkmark)
                        .font(theme.typography.tileTitle)
                        .foregroundStyle(theme.textPrimary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, workspaceMetrics.checkoutPopoverRowHorizontalPadding)
            .padding(.vertical, workspaceMetrics.checkoutPopoverRowVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                rowShape
                    .fill(isHovered ? theme.surfaceHover : Color.clear)
            )
            .contentShape(rowShape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}

/// Модификатор единообразного оформления контейнера всплывающего меню-поповера (`surfaceContent`, отступы и ширина из `ThemeDimensions`).
private struct AppActionPopoverModifier<PopoverContent: View>: ViewModifier {
    @Binding var isPresented: Bool
    let arrowEdge: Edge
    let width: CGFloat?
    let accessibilityID: String
    @ViewBuilder let popoverContent: () -> PopoverContent

    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let workspaceMetrics = theme.dimensions.workspace

        content.popover(isPresented: $isPresented, arrowEdge: arrowEdge) {
            popoverContent()
                .frame(width: width ?? workspaceMetrics.checkoutPopoverWidth)
                .padding(workspaceMetrics.checkoutPopoverPadding)
                .background(theme.surfaceContent)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(accessibilityID)
        }
    }
}

public extension View {
    /// Прикрепляет унифицированный поповер действий в едином дизайн-стиле приложения (`100% DRY`).
    func appActionPopover<PopoverContent: View>(
        isPresented: Binding<Bool>,
        arrowEdge: Edge = .top,
        width: CGFloat? = nil,
        accessibilityID: String,
        @ViewBuilder content: @escaping () -> PopoverContent
    ) -> some View {
        modifier(
            AppActionPopoverModifier(
                isPresented: isPresented,
                arrowEdge: arrowEdge,
                width: width,
                accessibilityID: accessibilityID,
                popoverContent: content
            )
        )
    }
}
