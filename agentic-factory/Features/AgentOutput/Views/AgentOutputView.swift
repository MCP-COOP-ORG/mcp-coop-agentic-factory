//
//  AgentOutputView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/Views
//  Безрамочная интерактивная область вывода диалога агента (AC-1..AC-10 / Clean Architecture / DRY / Zero Magic)
//

import SwiftUI

/// Безрамочная интерактивная область вывода диалога (`Features.AgentOutput`) на всю область
/// между верхней секцией `Workspace` и нижним `PromptComposerView` (AC-1..AC-10).
public struct AgentOutputView: View {
    @Bindable var viewModel: AgentOutputViewModel

    @Environment(\.theme) private var theme

    public init(viewModel: AgentOutputViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let dimensions = theme.dimensions

        GeometryReader { geometry in
            let availableWidth = geometry.size.width
            let availableHeight = geometry.size.height

            ZStack {
                ScrollViewReader { scrollProxy in
                    HStack(alignment: .center, spacing: dimensions.workspace.outputStepRowHorizontalPadding) {
                        if !viewModel.userPromptAnchors.isEmpty {
                            AgentOutputPromptAnchorRailView(
                                anchors: viewModel.userPromptAnchors,
                                activeMessageID: viewModel.activeVisibleUserMessageID,
                                onSelectAnchor: { targetID in
                                    withAnimation(AppAnimations.sidebarTransition) {
                                        viewModel.selectUserPromptAnchor(targetID)
                                        scrollProxy.scrollTo(targetID, anchor: .top)
                                    }
                                }
                            )
                        }

                        ScrollView(.vertical) {
                            if viewModel.isEmpty {
                                emptyPlaceholder(dimensions: dimensions)
                            } else {
                                messageStream(
                                    availableWidth: availableWidth,
                                    availableHeight: availableHeight,
                                    dimensions: dimensions
                                )
                            }
                        }
                        .coordinateSpace(name: AppAccessibilityIDs.workspaceOutputScrollView)
                        .scrollIndicators(.automatic)
                        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputScrollView)
                        .appScrollEdgeFadeTracking(
                            state: viewModel.scrollFadeState,
                            fadeHeight: dimensions.workspaceOutputScrollFadeHeight,
                            threshold: dimensions.layoutSubpixelThreshold,
                            onStateChange: viewModel.updateScrollFadeState
                        )
                        .onChange(of: viewModel.lastMessageID) { _, newLastID in
                            guard let newLastID else { return }
                            withAnimation(AppAnimations.sidebarTransition) {
                                scrollProxy.scrollTo(newLastID, anchor: .bottom)
                            }
                        }
                    }
                }

                if let undoState = viewModel.activeUndoConfirmation {
                    confirmUndoBackdrop(state: undoState)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.vertical, dimensions.workspaceOutputVerticalSpacing)
    }

    // MARK: - Subviews

    @ViewBuilder
    private func emptyPlaceholder(dimensions: ThemeDimensions) -> some View {
        Text(AppStrings.workspaceOutputEmptyPlaceholder)
            .font(theme.typography.body)
            .foregroundStyle(theme.textMuted)
            .lineSpacing(dimensions.workspaceOutputLineSpacing)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputEmptyState)
    }

    @ViewBuilder
    private func messageStream(
        availableWidth: CGFloat,
        availableHeight: CGFloat,
        dimensions: ThemeDimensions
    ) -> some View {
        LazyVStack(alignment: .leading, spacing: dimensions.workspaceOutputMessageSpacing) {
            ForEach(viewModel.messages) { message in
                messageRow(
                    for: message,
                    availableWidth: availableWidth,
                    availableHeight: availableHeight
                )
                .id(message.id)
            }
        }
        .padding(.trailing, dimensions.workspace.outputScrollerClearance)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputMessageList)
    }

    @ViewBuilder
    private func messageRow(
        for message: ConversationMessage,
        availableWidth: CGFloat,
        availableHeight: CGFloat
    ) -> some View {
        switch message.role {
        case .user:
            AgentOutputUserTurnBubbleView(
                message: message,
                availableWidth: availableWidth,
                isExpanded: viewModel.isUserMessageExpanded(message.id),
                isCopied: viewModel.copiedMessageID == message.id,
                onToggleExpand: { withAnimation(AppAnimations.sidebarTransition) { viewModel.toggleUserMessageExpansion(message.id) } },
                onCopy: { viewModel.copyUserMessage(message) },
                onRequestUndo: { viewModel.requestUndo(for: message) },
                onRevealAttachmentInFinder: { path in viewModel.onRevealInFinderRequested?(path) },
                onCopyAttachmentPath: { path in viewModel.onCopyTextRequested?(path) }
            )
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .named(AppAccessibilityIDs.workspaceOutputScrollView)).minY
            } action: { newMinY in
                viewModel.updateUserPromptScrollOffset(
                    newMinY,
                    for: message.id,
                    viewportHeight: availableHeight
                )
            }

        case .agent:
            let isLastTurn = viewModel.lastMessageID == message.id
            AgentOutputTurnTimelineView(
                message: message,
                isWorkedGroupCollapsed: viewModel.isWorkedGroupCollapsed(for: message.id),
                isStepExpanded: { stepID in viewModel.isStepExpanded(stepID) },
                onToggleWorkedGroup: { withAnimation(AppAnimations.sidebarTransition) { viewModel.toggleWorkedGroup(for: message.id) } },
                onToggleStep: { stepID in withAnimation(AppAnimations.sidebarTransition) { viewModel.toggleStepExpansion(stepID) } },
                copiedCodeBlockKey: viewModel.copiedCodeBlockKey,
                isLastTurn: isLastTurn,
                onCopyCode: { code, blockKey in viewModel.copyCodeBlock(code: code, blockKey: blockKey) },
                onRevealInFinder: { path in viewModel.onRevealInFinderRequested?(path) },
                onCopyPath: { path in viewModel.onCopyTextRequested?(path) },
                onSelectGrillOption: { option in viewModel.selectGrillOption(option, forMessageID: message.id) },
                onProceedWithPlan: { viewModel.proceedWithPlan(forMessageID: message.id) },
                onOpenLiveBrowser: viewModel.onOpenLiveBrowserRequested
            )
        }
    }

    @ViewBuilder
    private func confirmUndoBackdrop(state: ConversationUndoConfirmationState) -> some View {
        ZStack {
            Color.black.opacity(AppAnimations.tileActivityTrackOpacity)
                .ignoresSafeArea()
                .onTapGesture { viewModel.cancelUndoConfirmation() }

            AgentOutputConfirmUndoModalView(
                state: state,
                onToggleRevertFiles: { revert in viewModel.setUndoRevertFileChanges(revert) },
                onCancel: { viewModel.cancelUndoConfirmation() },
                onConfirm: { _ = viewModel.confirmUndo() }
            )
        }
        .transition(.opacity)
    }
}
