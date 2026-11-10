//
//  AppStrings+ModelsRateLimit.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Типизированные локализованные строки для редактирования моделей в Settings -> Models и единого режима работы с лимитами API (Rate-Limit Mode — SDD AC-12, AC-13 / Zero Magic Strings / SRP)
//

import Foundation

@MainActor
public extension AppStrings {
    // MARK: - Переключатель режима лимитов API (Settings -> Models — AC-13)

    static var settingsModelsRateLimitModeFieldLabel: String {
        LanguageManager.shared.localized(
            "settings.models.rateLimitMode.label",
            defaultValue: "API Rate Limits (RPM / TPM)",
            comment: "Label for the unified API rate-limit strategy picker in Settings -> Models"
        )
    }

    static var settingsModelsRateLimitModeUnlimited: String {
        LanguageManager.shared.localized(
            "settings.models.rateLimitMode.unlimited",
            defaultValue: "Unlimited",
            comment: "Segment title for unlimited (standard) API request mode"
        )
    }

    static var settingsModelsRateLimitModeLimited: String {
        LanguageManager.shared.localized(
            "settings.models.rateLimitMode.rateLimited",
            defaultValue: "Rate-Limited",
            comment: "Segment title for rate-limited (free-tier / quota-protected) API request mode"
        )
    }

    // MARK: - Редактирование существующих моделей в Settings -> Models (AC-12)

    static var settingsModelsEditSectionTitle: String {
        LanguageManager.shared.localized(
            "settings.models.editSection.title",
            defaultValue: "Edit Model",
            comment: "Section header when editing an existing LLM model in Settings -> Models"
        )
    }

    static var settingsModelsEditTooltip: String {
        LanguageManager.shared.localized(
            "settings.models.row.editTooltip",
            defaultValue: "Edit Model",
            comment: "Tooltip for the edit button on a model row in Settings -> Models"
        )
    }

    static var settingsModelsFieldAPIKeyEditPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.models.field.apiKey.editPlaceholder",
            defaultValue: "Leave empty to keep existing Keychain key",
            comment: "Placeholder for the API key SecureField when editing an existing model"
        )
    }

    static var settingsModelsUpdateButton: String {
        LanguageManager.shared.localized(
            "settings.models.updateButton",
            defaultValue: "Update Model",
            comment: "Button title to save changes to an edited LLM model"
        )
    }

    static var settingsModelsCancelEditButton: String {
        LanguageManager.shared.localized(
            "settings.models.cancelEditButton",
            defaultValue: "Cancel",
            comment: "Button title to cancel editing an LLM model and reset the form"
        )
    }

    // MARK: - Диагностические логи единой стратегии Rate-Limit Mode в Inspector -> Logs (AC-13)

    static func runtimeLLMRateLimitPacingWait(modelTitle: String, seconds: Int) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.llm.rateLimit.pacingWait",
            defaultValue: "Rate-Limit Mode: pacing request to \"%@\" (%d s window pause)...",
            comment: "Log message when delaying an LLM request to respect RPM/TPM sliding window"
        )
        return String(format: format, modelTitle, seconds)
    }

    static func runtimeLLMRateLimitChainRotated(throttledModel: String, readyModel: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.llm.rateLimit.chainRotated",
            defaultValue: "Rate-Limit Mode: \"%@\" is in quota window, rotating immediately to ready model \"%@\".",
            comment: "Log message when rotating from a rate-limited model to an available model in the module chain"
        )
        return String(format: format, throttledModel, readyModel)
    }

    static func runtimeLLMRateLimitCooldownRetry(
        modelTitle: String,
        waitSeconds: Int,
        attempt: Int,
        maxAttempts: Int
    ) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.llm.rateLimit.cooldownRetry",
            defaultValue: "Rate-Limit Mode: quota reached for \"%@\" (429). Waiting %d s for window reset (retry %d/%d)...",
            comment: "Log message when waiting for quota cooldown before retrying a 429 rate-limited request"
        )
        return String(format: format, modelTitle, waitSeconds, attempt, maxAttempts)
    }
}
