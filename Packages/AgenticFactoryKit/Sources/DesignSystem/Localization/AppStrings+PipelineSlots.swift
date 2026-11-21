// ABOUTME: DesignSystem/Localization/AppStrings+PipelineSlots.swift
// ROLE: Типизированные строки локализации для слотов моделей и прав субагентов в карте-пульте Pipeline.
// BOUNDARIES: Чистый слой локализации DesignSystem поверх AppStrings.tr/trFormat без доменной логики и импортов Engine*.
// CONTEXT: Выделяет локализацию карточек субагентов и слотов пайплайна из AppStrings+Orchestration.

import Foundation

package extension AppStrings.Orchestration {
    static func pipelineSubagentPinTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentPinTooltip, default: "Pin subagent to top", manager: manager)
    }

    static func pipelineSubagentSleepShort(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentSleepShort, default: "Sleep", manager: manager)
    }

    static func pipelineSubagentPermissionsTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentPermissionsTitle, default: "Role Permissions", manager: manager)
    }

    static func pipelineSubagentReadOnly(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentReadOnly, default: "Read-Only FS", manager: manager)
    }

    static func pipelineSubagentWriteAllowed(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentWriteAllowed, default: "Write FS", manager: manager)
    }

    static func pipelineSubagentMCPInherited(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentMCPInherited, default: "MCP: Inherited", manager: manager)
    }

    static func pipelineSubagentMCPReadOnly(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentMCPReadOnly, default: "MCP: Read-Only", manager: manager)
    }

    static func pipelineSubagentMCPDisabled(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentMCPDisabled, default: "MCP: Disabled", manager: manager)
    }

    static func pipelineSubagentWarmMemoryTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentWarmMemoryTitle, default: "Warm Memory (KV-Cache)", manager: manager)
    }

    static func pipelineSubagentWarmMemoryEmpty(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentWarmMemoryEmpty, default: "Cold (0 tok)", manager: manager)
    }

    static func pipelineSlotSessionOverride(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotSessionOverride, default: "Session", manager: manager)
    }

    static func pipelineSlotResetToGlobal(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotResetToGlobal, default: "Reset to Global", manager: manager)
    }

    static func pipelineSlotDefaultBadge(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotDefaultBadge, default: "Default", manager: manager)
    }

    static func pipelineSlotDecisionSkipped(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotDecisionSkipped, default: "Skipped in Graph", manager: manager)
    }

    static func pipelineSlotExecutionHandledByThinking(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotExecutionHandledByThinking, default: "Handled by [THK]", manager: manager)
    }

    static func pipelineSlotThinkingDisconnected(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotThinkingDisconnected, default: "No active model", manager: manager)
    }

    static func pipelineSlotModelsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
        AppStrings.trFormat(Keys.pipelineSlotModelsCountFormat, default: "Models (%d)", manager: manager, count)
    }

    static func pipelineSlotMoveUp(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotMoveUp, default: "Move priority up", manager: manager)
    }

    static func pipelineSlotMoveDown(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotMoveDown, default: "Move priority down", manager: manager)
    }
}
