// ABOUTME: DesignSystem/Localization/AppStrings+PipelineSlots.swift
// ROLE: Типизированные строки локализации для слотов моделей и прав субагентов в карте-пульте Pipeline.
// BOUNDARIES: Чистый слой локализации DesignSystem поверх AppStrings.tr/trFormat без доменной логики и импортов Engine*.
// CONTEXT: Выделяет локализацию карточек субагентов и слотов пайплайна из AppStrings+Orchestration.

import Foundation

package extension AppStrings.Orchestration {
    static func pipelineSubagentPinTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentPinTooltip, manager: manager)
    }

    static func pipelineSubagentSleepShort(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentSleepShort, manager: manager)
    }

    static func pipelineSubagentPermissionsTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentPermissionsTitle, manager: manager)
    }

    static func pipelineSubagentReadOnly(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentReadOnly, manager: manager)
    }

    static func pipelineSubagentWriteAllowed(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentWriteAllowed, manager: manager)
    }

    static func pipelineSubagentMCPInherited(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentMCPInherited, manager: manager)
    }

    static func pipelineSubagentMCPReadOnly(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentMCPReadOnly, manager: manager)
    }

    static func pipelineSubagentMCPDisabled(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentMCPDisabled, manager: manager)
    }

    static func pipelineSubagentWarmMemoryTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentWarmMemoryTitle, manager: manager)
    }

    static func pipelineSubagentWarmMemoryEmpty(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSubagentWarmMemoryEmpty, manager: manager)
    }

    static func pipelineSlotSessionOverride(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotSessionOverride, manager: manager)
    }

    static func pipelineSlotResetToGlobal(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotResetToGlobal, manager: manager)
    }

    static func pipelineSlotDefaultBadge(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotDefaultBadge, manager: manager)
    }

    static func pipelineSlotDecisionSkipped(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotDecisionSkipped, manager: manager)
    }

    static func pipelineSlotExecutionHandledByThinking(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotExecutionHandledByThinking, manager: manager)
    }

    static func pipelineSlotThinkingDisconnected(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotThinkingDisconnected, manager: manager)
    }

    static func pipelineSlotModelsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
        AppStrings.trFormat(Keys.pipelineSlotModelsCountFormat, manager: manager, count)
    }

    static func pipelineSlotMoveUp(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotMoveUp, manager: manager)
    }

    static func pipelineSlotMoveDown(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(Keys.pipelineSlotMoveDown, manager: manager)
    }
}
