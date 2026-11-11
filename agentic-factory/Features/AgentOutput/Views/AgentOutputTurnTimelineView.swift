//
//  AgentOutputTurnTimelineView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/Views
//  Интерактивный ход агента с внешними хуками, группой Worked for Xs, аккордеонами и карточками кода (AC-4, AC-6, AC-7 / SRP / Zero Magic)
//

import Foundation
import SwiftUI

/// Интерактивное отображение хода агента (`AC-4`, `AC-6`, `AC-7`).
/// Включает внешние хуки, группу шагов `Worked for Xs` с аккордеонами и форматированный ответ агента с блоками кода.
public struct AgentOutputTurnTimelineView: View {
    public let message: ConversationMessage
    public let isWorkedGroupCollapsed: Bool
    public let isStepExpanded: (UUID) -> Bool
    public let onToggleWorkedGroup: () -> Void
    public let onToggleStep: (UUID) -> Void
    public let copiedCodeBlockKey: String?
    public let isLastTurn: Bool
    public let onCopyCode: ((String, String) -> Void)?
    public let onRevealInFinder: ((String) -> Void)?
    public let onCopyPath: ((String) -> Void)?
    public let onSelectGrillOption: ((InteractiveGrillOption) -> Void)?
    public let onProceedWithPlan: (() -> Void)?
    public let onOpenLiveBrowser: (() -> Void)?

    @Environment(\.theme) private var theme

    public init(
        message: ConversationMessage,
        isWorkedGroupCollapsed: Bool,
        isStepExpanded: @escaping (UUID) -> Bool,
        onToggleWorkedGroup: @escaping () -> Void,
        onToggleStep: @escaping (UUID) -> Void,
        copiedCodeBlockKey: String? = nil,
        isLastTurn: Bool = false,
        onCopyCode: ((String, String) -> Void)? = nil,
        onRevealInFinder: ((String) -> Void)? = nil,
        onCopyPath: ((String) -> Void)? = nil,
        onSelectGrillOption: ((InteractiveGrillOption) -> Void)? = nil,
        onProceedWithPlan: (() -> Void)? = nil,
        onOpenLiveBrowser: (() -> Void)? = nil
    ) {
        self.message = message
        self.isWorkedGroupCollapsed = isWorkedGroupCollapsed
        self.isStepExpanded = isStepExpanded
        self.onToggleWorkedGroup = onToggleWorkedGroup
        self.onToggleStep = onToggleStep
        self.copiedCodeBlockKey = copiedCodeBlockKey
        self.isLastTurn = isLastTurn
        self.onCopyCode = onCopyCode
        self.onRevealInFinder = onRevealInFinder
        self.onCopyPath = onCopyPath
        self.onSelectGrillOption = onSelectGrillOption
        self.onProceedWithPlan = onProceedWithPlan
        self.onOpenLiveBrowser = onOpenLiveBrowser
    }

    public var body: some View {
        let workspace = theme.dimensions.workspace
        VStack(alignment: .leading, spacing: workspace.outputTurnBlockSpacing) {
            // Разделитель семантического сжатия контекста (/compact — AC-10)
            if let compaction = message.compactionSummary {
                AgentOutputCompactionDividerView(
                    messageID: message.id,
                    summary: compaction
                )
            }

            if !message.externalHookSteps.isEmpty {
                ForEach(message.externalHookSteps) { hookStep in
                    AgentOutputProcessAccordionRowView(
                        step: hookStep,
                        isExpanded: isStepExpanded(hookStep.id),
                        onToggle: { onToggleStep(hookStep.id) },
                        onRevealInFinder: onRevealInFinder,
                        onCopyPath: onCopyPath
                    )
                }
            }

            if shouldShowWorkedGroup {
                workedExecutionGroup(workspace: workspace)
            }

            if !message.text.isEmpty {
                markdownResponseContent(workspace: workspace)
            }

            // Интерактивные элементы завершённого хода агента (AC-6, AC-7)
            if !message.isStreaming {
                if let grillPayload = message.grillQuestionPayload {
                    AgentOutputInteractiveQuestionCardView(
                        messageID: message.id,
                        payload: grillPayload,
                        isInteractive: isLastTurn && grillPayload.selectedOptionID == nil,
                        onSelectOption: { option in
                            onSelectGrillOption?(option)
                        }
                    )
                }

                if isLastTurn && message.hasActionablePlanArtifact {
                    planProceedButton(workspace: workspace)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func planProceedButton(workspace: ThemeDimensions.Workspace) -> some View {
        Button(action: {
            onProceedWithPlan?()
        }) {
            HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
                Image(systemName: AppSymbols.slashPlanProceed)
                    .font(theme.typography.chevron)

                Text(AppStrings.slashPlanProceedButtonTitle)
                    .font(theme.typography.tileTag)
            }
        }
        .buttonStyle(.borderedProminent)
        .help(AppStrings.slashPlanProceedButtonTooltip)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputPlanProceedButton(messageID: message.id.uuidString))
    }

    private var shouldShowWorkedGroup: Bool { !message.executionSteps.isEmpty || (message.isStreaming && message.text.isEmpty) }
    private var isWorking: Bool { message.isStreaming && (message.text.isEmpty || message.executionSteps.contains(where: { $0.status == .running })) }
    private var durationString: String {
        AppRelativeTimeFormatter.formatDuration(milliseconds: message.resolvedWorkedDurationMilliseconds)
    }

    @ViewBuilder
    private func workedExecutionGroup(workspace: ThemeDimensions.Workspace) -> some View {
        VStack(alignment: .leading, spacing: workspace.outputStepRowVerticalSpacing) {
            Button(action: onToggleWorkedGroup) {
                HStack(alignment: .center, spacing: workspace.outputStepRowHorizontalPadding) {
                    if isWorking {
                        Image(systemName: AppSymbols.processThinking)
                            .font(theme.typography.sectionHeader)
                            .foregroundStyle(theme.accentViolet)
                            .frame(width: workspace.outputStepIconSlotWidth, alignment: .center)
                        Text(AppStrings.workspaceOutputWorkingStatus)
                            .font(theme.typography.sectionHeader)
                            .foregroundStyle(theme.textSecondary)
                    } else {
                        Image(systemName: AppSymbols.processThinkingActivity)
                            .font(theme.typography.sectionHeader)
                            .foregroundStyle(theme.textMuted)
                            .frame(width: workspace.outputStepIconSlotWidth, alignment: .center)
                        Text(AppStrings.workspaceOutputWorkedFor(durationString))
                            .font(theme.typography.sectionHeader)
                            .foregroundStyle(theme.textSecondary)
                        Image(systemName: isWorkedGroupCollapsed ? AppSymbols.chevronRight : AppSymbols.chevronDown)
                            .font(theme.typography.outputStepChevron)
                            .foregroundStyle(theme.textMuted)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: workspace.outputStepRowHeight)
                .padding(.horizontal, workspace.outputStepRowHorizontalPadding)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputWorkedGroup(id: message.id.uuidString))

            if !isWorkedGroupCollapsed && !message.executionSteps.isEmpty {
                HStack(alignment: .top, spacing: 0) {
                    Rectangle().fill(theme.borderSubtle).frame(width: theme.dimensions.dividerThickness)
                        .padding(.horizontal, workspace.outputStepChildrenHalfIndent)

                    VStack(alignment: .leading, spacing: workspace.outputStepRowVerticalSpacing) {
                        ForEach(message.executionSteps) { step in
                            AgentOutputProcessAccordionRowView(
                                step: step,
                                isExpanded: isStepExpanded(step.id),
                                onToggle: { onToggleStep(step.id) },
                                onRevealInFinder: onRevealInFinder,
                                onCopyPath: onCopyPath,
                                onOpenLiveBrowser: onOpenLiveBrowser
                            )
                        }
                    }
                }
                .padding(.leading, workspace.outputStepChildrenHalfIndent)
            }
        }
    }

    @ViewBuilder
    private func markdownResponseContent(workspace: ThemeDimensions.Workspace) -> some View {
        let blocks = ConversationContentParser.parseMarkdownBlocks(from: message.text)
        VStack(alignment: .leading, spacing: workspace.outputMarkdownParagraphSpacing) {
            ForEach(blocks) { block in
                switch block {
                case let .textParagraph(_, paragraphText):
                    Text(styledMarkdown(paragraphText))
                        .font(theme.typography.body)
                        .foregroundStyle(theme.textPrimary)
                        .lineSpacing(workspace.outputLineSpacing)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                case let .codeBlock(blockID, language, code):
                    let blockKey = "\(message.id.uuidString).\(blockID)"
                    AgentOutputCodeBlockView(
                        code: code,
                        language: language,
                        blockKey: blockKey,
                        isCopied: copiedCodeBlockKey == blockKey,
                        onCopy: { onCopyCode?(code, blockKey) }
                    )
                }
            }
        }
    }

    private func styledMarkdown(_ rawText: String) -> AttributedString {
        (try? AttributedString(markdown: rawText, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(rawText)
    }
}

// MARK: - Карточка блока кода агента (AC-7)

/// Карточка форматированного блока кода с заголовком языка и кнопкой копирования (`AC-7`).
public struct AgentOutputCodeBlockView: View {
    public let code: String
    public let language: String?
    public let blockKey: String
    public let isCopied: Bool
    public let onCopy: () -> Void

    @Environment(\.theme) private var theme

    public init(code: String, language: String?, blockKey: String, isCopied: Bool, onCopy: @escaping () -> Void) {
        self.code = code
        self.language = language
        self.blockKey = blockKey
        self.isCopied = isCopied
        self.onCopy = onCopy
    }

    public var body: some View {
        let workspace = theme.dimensions.workspace
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: workspace.outputStepRowHorizontalPadding) {
                Image(systemName: AppSymbols.codeBlockIcon)
                    .font(theme.typography.chevron)
                    .foregroundStyle(theme.textMuted)
                Text(language ?? AppStrings.workspaceOutputCodeDefaultLanguage)
                    .font(theme.typography.logActorBadge)
                    .foregroundStyle(theme.textSecondary)
                Spacer(minLength: 0)
                Button(action: onCopy) {
                    Image(systemName: isCopied ? AppSymbols.checkmark : AppSymbols.copy)
                        .font(theme.typography.chevron)
                        .foregroundStyle(isCopied ? theme.statusSuccess : theme.textMuted)
                }
                .buttonStyle(.plain)
                .help(AppStrings.workspaceOutputCopyCodeTooltip)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputCodeCopyButton(key: blockKey))
            }
            .padding(.horizontal, workspace.outputCodeBlockHeaderHorizontalPadding)
            .padding(.vertical, workspace.outputCodeBlockHeaderVerticalPadding)
            .background(theme.surfaceSidebar)

            AppDivider()

            ScrollView(.horizontal) {
                Text(code)
                    .font(theme.typography.logActorBadge)
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(workspace.outputCodeBlockBodyPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(theme.surfaceSidebar)
        .clipShape(RoundedRectangle(cornerRadius: workspace.outputCodeBlockCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: workspace.outputCodeBlockCornerRadius, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputCodeBlock(key: blockKey))
    }
}
