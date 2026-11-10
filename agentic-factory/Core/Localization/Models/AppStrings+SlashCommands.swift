//
//  AppStrings+SlashCommands.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Типизированные локализованные строки (`RU` / `EN`) для подсистемы Slash-команд (`/`), чипа `Sticky Read-Only`, интерактивного интервью `/grill-me`, кнопки `Proceed` для `/plan`, чекпоинтов `/compact` и баннера сохранения `/learn` (SDD AC-1..AC-11 / Zero Magic Strings / SRP)
//

import Foundation

@MainActor
public extension AppStrings {
    // MARK: - Палитра Slash-команд и чип активного режима в PromptComposer (AC-3, AC-5)

    static var slashPaletteHeaderHint: String {
        LanguageManager.shared.localized(
            "workspace.slash.palette.headerHint",
            defaultValue: "Commands & Skills — ↑↓ navigate · ↵ select · Esc close",
            comment: "Subtle keyboard navigation hint header inside the / slash command palette"
        )
    }

    static func slashStickyModeChipTitle(commandSlug: String) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.slash.stickyMode.chipTitle",
            defaultValue: "/%@ · Read-Only",
            comment: "Compact chip label shown in the prompt composer when sticky Read-Only mode is active"
        )
        return String(format: format, commandSlug)
    }

    static var slashStickyModeDismissTooltip: String {
        LanguageManager.shared.localized(
            "workspace.slash.stickyMode.dismissTooltip",
            defaultValue: "Exit Read-Only mode",
            comment: "Tooltip for the x button on the sticky Read-Only mode chip in PromptComposer"
        )
    }

    // MARK: - Интерактивная карточка вопроса /grill-me и CTA плана /plan в AgentOutput (AC-6, AC-7)

    static var slashGrillCardHeaderTitle: String {
        LanguageManager.shared.localized(
            "workspace.slash.grillCard.header",
            defaultValue: "Alignment Question",
            comment: "Header title on the interactive /grill-me single-question card in AgentOutput"
        )
    }

    static var slashGrillRecommendedBadge: String {
        LanguageManager.shared.localized(
            "workspace.slash.grillCard.recommended",
            defaultValue: "Recommended",
            comment: "Badge shown next to the recommended option in a /grill-me interactive card"
        )
    }

    static var slashPlanProceedButtonTitle: String {
        LanguageManager.shared.localized(
            "workspace.slash.plan.proceedButton",
            defaultValue: "Implement Plan",
            comment: "Primary CTA button below an approved /plan response to exit Read-Only mode and execute the plan"
        )
    }

    static var slashPlanProceedButtonTooltip: String {
        LanguageManager.shared.localized(
            "workspace.slash.plan.proceedTooltip",
            defaultValue: "Exit Read-Only mode and start implementing this plan",
            comment: "Tooltip for the Implement Plan (Proceed) CTA button in AgentOutput"
        )
    }

    static var slashPlanProceedPromptText: String {
        LanguageManager.shared.localized(
            "workspace.slash.plan.proceedPrompt",
            defaultValue: "Proceed with implementing the approved plan step by step.",
            comment: "User prompt automatically submitted when clicking Implement Plan (Proceed)"
        )
    }

    // MARK: - Разделитель семантического сжатия /compact в AgentOutput (AC-10)

    static func slashCompactionDividerTitle(beforeTokens: Int, afterTokens: Int) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.slash.compact.dividerTitle",
            defaultValue: "Context Compacted (%lld tok → %lld tok)",
            comment: "Inline timeline divider title showing token reduction after /compact"
        )
        return String(format: format, Int64(beforeTokens), Int64(afterTokens))
    }

    static var slashCompactionShowSummaryTooltip: String {
        LanguageManager.shared.localized(
            "workspace.slash.compact.showSummaryTooltip",
            defaultValue: "Show or hide compacted context summary",
            comment: "Tooltip for toggling the semantic summary accordion on a /compact divider"
        )
    }

    // MARK: - Баннер подтверждения сохранения навыка или правила /learn (AC-9)

    static func slashLearnBannerTitle(kind: HarnessLearnArtifactKind, slug: String) -> String {
        switch kind {
        case .skill:
            let format = LanguageManager.shared.localized(
                "workspace.slash.learn.bannerTitle.skill",
                defaultValue: "Save Learned Skill: /%@",
                comment: "Banner header when /learn proposes saving a reusable SKILL.md"
            )
            return String(format: format, slug)
        case .rule:
            let format = LanguageManager.shared.localized(
                "workspace.slash.learn.bannerTitle.rule",
                defaultValue: "Save Learned Rule: %@",
                comment: "Banner header when /learn proposes saving a project or global rule"
            )
            return String(format: format, slug)
        }
    }

    static var slashLearnScopeLocalLabel: String {
        LanguageManager.shared.localized(
            "workspace.slash.learn.scope.local",
            defaultValue: "Local (.agents/)",
            comment: "Scope option in /learn review banner to save into the current project's .agents folder"
        )
    }

    static var slashLearnScopeGlobalLabel: String {
        LanguageManager.shared.localized(
            "workspace.slash.learn.scope.global",
            defaultValue: "Global (~/.mcp-coop/)",
            comment: "Scope option in /learn review banner to save into the user's global ~/.mcp-coop/config folder"
        )
    }

    static var slashLearnPreviewButtonTitle: String {
        LanguageManager.shared.localized(
            "workspace.slash.learn.previewButton",
            defaultValue: "Preview",
            comment: "Button title in /learn banner to expand or collapse Markdown preview"
        )
    }

    static var slashLearnDismissButtonTitle: String {
        LanguageManager.shared.localized(
            "workspace.slash.learn.dismissButton",
            defaultValue: "Dismiss",
            comment: "Button title to dismiss a /learn proposal without saving"
        )
    }

    static var slashLearnSaveButtonTitle: String {
        LanguageManager.shared.localized(
            "workspace.slash.learn.saveButton",
            defaultValue: "Save",
            comment: "Primary button title to atomically write a /learn proposal to disk"
        )
    }

    // MARK: - Шаги рантайма и диагностические логи Slash-команд (AC-4, AC-5, AC-9, AC-10)

    static func slashProcessStepActivated(_ commandText: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.slash.step.activated",
            defaultValue: "Command %@",
            comment: "Process step title in Worked group when a slash command directive is active"
        )
        return String(format: format, commandText)
    }

    static var slashProcessStepReadOnlyBlockedTitle: String {
        LanguageManager.shared.localized(
            "runtime.slash.step.readOnlyBlocked",
            defaultValue: "Blocked mutating tool (Read-Only Mode)",
            comment: "Process step title when SlashCommandExecutionGate blocks a mutating tool in Read-Only mode"
        )
    }

    static func runtimeSlashCompactionCompletedLog(beforeTokens: Int, afterTokens: Int) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.slash.compact.completedLog",
            defaultValue: "Compacted session context (%lld tok → %lld tok) and reset branch prefix cache.",
            comment: "Success log emitted in Inspector -> Logs after /compact completes"
        )
        return String(format: format, Int64(beforeTokens), Int64(afterTokens))
    }

    static var runtimeSlashCompactionNothingToCompactLog: String {
        LanguageManager.shared.localized(
            "runtime.slash.compact.emptyLog",
            defaultValue: "Nothing to compact yet — conversation history is empty.",
            comment: "Info log emitted when /compact is invoked on an empty session"
        )
    }

    static func runtimeSlashLearnSavedLog(slug: String, path: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.slash.learn.savedLog",
            defaultValue: "Saved learned harness item \"%@\" to %@.",
            comment: "Success log emitted when user approves saving a /learn skill or rule"
        )
        return String(format: format, slug, path)
    }

    static func runtimeSlashLearnFailedLog(reason: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.slash.learn.failedLog",
            defaultValue: "Failed to save /learn item: %@",
            comment: "Error log emitted if writing a /learn proposal fails"
        )
        return String(format: format, reason)
    }

    // MARK: - Секция встроенных команд [SYS] в паспорте агента [MA] (AC-1)

    nonisolated static let agentPassportBuiltInSlashHeader = "System Slash Commands [SYS]:"
}
