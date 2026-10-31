//
//  AgentOutputView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/Views
//  Безрамочная область вывода текста диалога агента на всю доступную область между верхней секцией Workspace и PromptComposer (Clean Architecture / DRY / Zero Magic Numbers)
//

import SwiftUI

/// Классическое безрамочное окно вывода текста диалога (`Features.AgentOutput`) на всю оставшуюся область
/// между верхней секцией `Workspace` и нижним `PromptComposerView`, как в Antigravity и Cursor:
/// - Отсутствуют любые внешние обводки и карточки вокруг области вывода (прямой рендер на `theme.surfaceContent`).
/// - Вертикальный отступ сверху и снизу от соседних компонентов составляет `30pt` (`theme.dimensions.workspaceOutputVerticalSpacing`).
/// - При появлении вертикального скролла верхний и нижний края текста мягко растворяются под тонкой градиентной маской (`.appScrollEdgeFade(...)`).
/// - Поддерживается нативное выделение и копирование текста (`.textSelection(.enabled)`), а также авто-скролл к новым сообщениям.
public struct AgentOutputView: View {
    @Bindable var viewModel: AgentOutputViewModel

    @Environment(\.theme) private var theme

    public init(viewModel: AgentOutputViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let dimensions = theme.dimensions

        ScrollViewReader { scrollProxy in
            ScrollView(.vertical) {
                if viewModel.isEmpty {
                    emptyOutputPlaceholder(dimensions: dimensions)
                } else {
                    messageStreamContent(dimensions: dimensions)
                }
            }
            .scrollIndicators(.automatic)
            .textSelection(.enabled)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputScrollView)
            .onScrollGeometryChange(
                for: ScrollEdgeFadeState.self,
                of: { geometry in
                    ScrollEdgeFadeState.calculate(
                        contentOffsetY: max(0, geometry.contentOffset.y + geometry.contentInsets.top),
                        contentHeight: geometry.contentSize.height,
                        viewportHeight: geometry.containerSize.height,
                        threshold: dimensions.layoutSubpixelThreshold
                    )
                },
                action: { _, newState in
                    viewModel.updateScrollFadeState(newState)
                }
            )
            .appScrollEdgeFade(
                state: viewModel.scrollFadeState,
                fadeHeight: dimensions.workspaceOutputScrollFadeHeight
            )
            .onChange(of: viewModel.lastMessageID) { _, newLastID in
                guard let newLastID else { return }
                withAnimation(AppAnimations.sidebarTransition) {
                    scrollProxy.scrollTo(newLastID, anchor: .bottom)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.vertical, dimensions.workspaceOutputVerticalSpacing)
    }

    // MARK: - Subviews

    @ViewBuilder
    private func emptyOutputPlaceholder(dimensions: ThemeDimensions) -> some View {
        Text(AppStrings.workspaceOutputEmptyPlaceholder)
            .font(theme.typography.body)
            .foregroundStyle(theme.textMuted)
            .lineSpacing(dimensions.workspaceOutputLineSpacing)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputEmptyState)
    }

    @ViewBuilder
    private func messageStreamContent(dimensions: ThemeDimensions) -> some View {
        LazyVStack(alignment: .leading, spacing: dimensions.workspaceOutputMessageSpacing) {
            ForEach(viewModel.messages) { message in
                messageRow(for: message, dimensions: dimensions)
                    .id(message.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputMessageList)
    }

    @ViewBuilder
    private func messageRow(
        for message: ConversationMessage,
        dimensions: ThemeDimensions
    ) -> some View {
        let baseMessageText = Text(message.text)
            .font(theme.typography.body)
            .foregroundStyle(theme.textPrimary)
            .lineSpacing(dimensions.workspaceOutputLineSpacing)

        switch message.role {
        case .user:
            baseMessageText
                .padding(.horizontal, dimensions.workspaceOutputUserBubbleHorizontalPadding)
                .padding(.vertical, dimensions.workspaceOutputUserBubbleVerticalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(
                        cornerRadius: dimensions.workspaceOutputUserBubbleCornerRadius,
                        style: .continuous
                    )
                    .fill(theme.surfaceSidebar)
                )
                .accessibilityIdentifier(
                    AppAccessibilityIDs.workspaceOutputMessagePrefix + message.id.uuidString
                )

        case .agent:
            baseMessageText
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(
                    AppAccessibilityIDs.workspaceOutputMessagePrefix + message.id.uuidString
                )
        }
    }
}
