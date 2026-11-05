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
    public let onCopyCode: ((String, String) -> Void)?
    public let onRevealInFinder: ((String) -> Void)?
    public let onCopyPath: ((String) -> Void)?

    @Environment(\.theme) private var theme

    public init(
        message: ConversationMessage,
        isWorkedGroupCollapsed: Bool,
        isStepExpanded: @escaping (UUID) -> Bool,
        onToggleWorkedGroup: @escaping () -> Void,
        onToggleStep: @escaping (UUID) -> Void,
        copiedCodeBlockKey: String? = nil,
        onCopyCode: ((String, String) -> Void)? = nil,
        onRevealInFinder: ((String) -> Void)? = nil,
        onCopyPath: ((String) -> Void)? = nil
    ) {
        self.message = message; self.isWorkedGroupCollapsed = isWorkedGroupCollapsed
        self.isStepExpanded = isStepExpanded; self.onToggleWorkedGroup = onToggleWorkedGroup
        self.onToggleStep = onToggleStep; self.copiedCodeBlockKey = copiedCodeBlockKey
        self.onCopyCode = onCopyCode; self.onRevealInFinder = onRevealInFinder; self.onCopyPath = onCopyPath
    }

    public var body: some View {
        let workspace = theme.dimensions.workspace
        VStack(alignment: .leading, spacing: workspace.outputStepRowVerticalSpacing * 2) {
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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var shouldShowWorkedGroup: Bool { !message.executionSteps.isEmpty || (message.isStreaming && message.text.isEmpty) }
    private var isWorking: Bool { message.isStreaming && (message.text.isEmpty || message.executionSteps.contains(where: { $0.status == .running })) }
    private var durationString: String {
        let totalMs = message.totalWorkedDurationMilliseconds ?? message.executionSteps.compactMap(\.durationMilliseconds).reduce(0, +)
        return AppRelativeTimeFormatter.formatDuration(milliseconds: totalMs)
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
                            .font(.system(size: workspace.outputStepChevronSize, weight: .semibold))
                            .foregroundStyle(theme.textMuted)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: workspace.outputStepRowHeight)
                .padding(.horizontal, workspace.outputStepRowHorizontalPadding)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputWorkedGroupPrefix + message.id.uuidString)

            if !isWorkedGroupCollapsed && !message.executionSteps.isEmpty {
                HStack(alignment: .top, spacing: 0) {
                    Rectangle().fill(theme.borderSubtle).frame(width: theme.dimensions.dividerThickness)
                        .padding(.horizontal, workspace.outputStepChildrenIndent / 2)

                    VStack(alignment: .leading, spacing: workspace.outputStepRowVerticalSpacing) {
                        ForEach(message.executionSteps) { step in
                            AgentOutputProcessAccordionRowView(
                                step: step,
                                isExpanded: isStepExpanded(step.id),
                                onToggle: { onToggleStep(step.id) },
                                onRevealInFinder: onRevealInFinder,
                                onCopyPath: onCopyPath
                            )
                        }
                    }
                }
                .padding(.leading, workspace.outputStepChildrenIndent / 2)
            }
        }
    }

    @ViewBuilder
    private func markdownResponseContent(workspace: ThemeDimensions.Workspace) -> some View {
        let blocks = ConversationContentParser.parseMarkdownBlocks(from: message.text)
        VStack(alignment: .leading, spacing: workspace.outputLineSpacing * 2) {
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
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputCodeCopyButtonPrefix + blockKey)
            }
            .padding(.horizontal, workspace.outputCodeBlockHeaderHorizontalPadding)
            .padding(.vertical, workspace.outputCodeBlockHeaderVerticalPadding)
            .background(theme.surfaceSidebar)

            Divider().overlay(theme.borderSubtle)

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
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputCodeBlockPrefix + blockKey)
    }
}
