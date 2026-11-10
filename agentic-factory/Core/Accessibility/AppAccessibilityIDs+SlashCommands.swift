//
//  AppAccessibilityIDs+SlashCommands.swift
//  MCP Coop: Agentic Factory
//  Core/Accessibility
//  Идентификаторы доступности (Accessibility IDs) для палитры Slash-команд `/`, чипа `Sticky Read-Only`, интерактивной карточки `/grill-me`, кнопки `Proceed`, разделителя `/compact` и баннера подтверждения `/learn` (SDD AC-3..AC-11 / Zero Magic Strings / SRP)
//

import Foundation

nonisolated public extension AppAccessibilityIDs {
    // MARK: - Палитра Slash-команд и чип Sticky Read-Only в PromptComposer (AC-3, AC-5)
    static let workspacePromptSlashPalette = "workspace.prompt.slashPalette"
    private static let workspacePromptSlashPaletteRowPrefix = "workspace.prompt.slashPalette.row."
    static let workspacePromptStickyModeChip = "workspace.prompt.stickyModeChip"
    static let workspacePromptStickyModeDismissButton = "workspace.prompt.stickyModeChip.dismiss"

    static func workspacePromptSlashPaletteRow(slug: String) -> String {
        "\(workspacePromptSlashPaletteRowPrefix)\(slug)"
    }

    // MARK: - Бейдж /команды, карточка /grill-me, CTA /plan и разделитель /compact в AgentOutput (AC-6, AC-7, AC-10, AC-11)
    private static let workspaceOutputUserSlashBadgePrefix = "workspace.output.userSlashBadge."
    private static let workspaceOutputGrillCardPrefix = "workspace.output.grillCard."
    private static let workspaceOutputGrillOptionPrefix = "workspace.output.grillOption."
    private static let workspaceOutputPlanProceedButtonPrefix = "workspace.output.planProceed."
    private static let workspaceOutputCompactionDividerPrefix = "workspace.output.compactionDivider."
    private static let workspaceOutputCompactionTogglePrefix = "workspace.output.compactionToggle."

    static func workspaceOutputUserSlashBadge(id: String) -> String {
        "\(workspaceOutputUserSlashBadgePrefix)\(id)"
    }

    static func workspaceOutputGrillCard(messageID: String) -> String {
        "\(workspaceOutputGrillCardPrefix)\(messageID)"
    }

    static func workspaceOutputGrillOption(messageID: String, optionID: String) -> String {
        "\(workspaceOutputGrillOptionPrefix)\(messageID).\(optionID)"
    }

    static func workspaceOutputPlanProceedButton(messageID: String) -> String {
        "\(workspaceOutputPlanProceedButtonPrefix)\(messageID)"
    }

    static func workspaceOutputCompactionDivider(messageID: String) -> String {
        "\(workspaceOutputCompactionDividerPrefix)\(messageID)"
    }

    static func workspaceOutputCompactionToggle(messageID: String) -> String {
        "\(workspaceOutputCompactionTogglePrefix)\(messageID)"
    }

    // MARK: - Неблокирующий баннер подтверждения /learn в Workspace (AC-9)
    static let workspaceLearnProposalBanner = "workspace.learnProposal.banner"
    static let workspaceLearnProposalScopePicker = "workspace.learnProposal.scopePicker"
    private static let workspaceLearnProposalScopeSegmentPrefix = "workspace.learnProposal.scope."
    static let workspaceLearnProposalPreviewToggle = "workspace.learnProposal.previewToggle"
    static let workspaceLearnProposalCancelButton = "workspace.learnProposal.cancel"
    static let workspaceLearnProposalSaveButton = "workspace.learnProposal.save"

    static func workspaceLearnProposalScopeSegment(id: String) -> String {
        "\(workspaceLearnProposalScopeSegmentPrefix)\(id)"
    }
}
