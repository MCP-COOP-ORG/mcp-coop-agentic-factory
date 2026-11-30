// ABOUTME: DesignSystem/Localization/AppStrings+RuntimeDiagnostics.swift
// ROLE: Локализация телеметрии, трассировки шагов, статусов воркеров и диагностических состояний EngineRuntime.
// BOUNDARIES: Запрещены импорты Engine*/PlatformServices и форматирование без учёта активной локали.
// CONTEXT: Предоставляет форматированные описания этапов пайплайна, статусов воркеров и метрик выполнения для UI.

package import Domain
import Foundation

package extension AppStrings {
    private enum DiagnosticTokens {
        static let noModelConfiguredKey = "runtime.llm.noModelConfigured"
        static let rateLimitRotatedKey = "runtime.llm.rateLimit.chainRotated"
        static let rateLimitPacingKey = "runtime.llm.rateLimit.pacingWait"
        static let requestStartedKey = "runtime.llm.requestStarted"
        static let requestSucceededKey = "runtime.llm.requestSucceeded"
        static let requestFailedKey = "runtime.llm.requestFailed"
        static let rateLimitCooldownKey = "runtime.llm.rateLimit.cooldownRetry"
        static let dailyQuotaExhaustedKey = "runtime.llm.rateLimit.dailyQuotaExhausted"
        static let fallbackTriggeredKey = "runtime.llm.fallbackTriggered"
        static let externalHookBlockedKey = "runtime.hook.externalBlockedDigest"
        static let sessionStartScratchKey = "runtime.sessionStart.scratchVerified"
        static let sessionStartProjectKey = "runtime.sessionStart.projectVerified"
        static let worktreeActivatedKey = "runtime.checkout.worktreeActivated"
        static let directRestoredKey = "runtime.checkout.directRestored"
        static let offlinePromptKey = "runtime.prompt.offlineProcessed"
        static let defaultUntitledTitleKey = "runtime.session.defaultUntitledTitle"
        static let gitPushSucceededKey = "runtime.changes.gitPush.succeeded"
        static let gitPushFailedKey = "runtime.changes.gitPush.failed"
        static let fileRevertedKey = "runtime.changes.fileReverted"
        static let allFilesRevertedKey = "runtime.changes.allFilesReverted"
    }

    /// Преобразует структурный код `RuntimeDiagnosticCode` в локализованное диагностическое сообщение для UI и
    /// телеметрии.
    static func diagnosticMessage(_ code: RuntimeDiagnosticCode, manager: LanguageManager? = nil) -> String {
        if let llmMessage = llmDiagnosticMessage(code, manager: manager) {
            return llmMessage
        }
        if let workspaceMessage = workspaceDiagnosticMessage(code, manager: manager) {
            return workspaceMessage
        }
        return activityLogTitle(for: code, manager: manager)
    }

    private static func llmDiagnosticMessage(_ code: RuntimeDiagnosticCode, manager: LanguageManager?) -> String? {
        if let rateLimitMessage = llmRateLimitDiagnosticMessage(code, manager: manager) {
            return rateLimitMessage
        }
        switch code {
        case .llmNoModelConfigured:
            return tr(
                DiagnosticTokens.noModelConfiguredKey,
                manager: manager
            )
        case let .llmRequestStarted(modelTitle, provider, modelID):
            return trFormat(
                DiagnosticTokens.requestStartedKey,
                manager: manager,
                modelTitle,
                provider,
                modelID
            )
        case let .llmRequestSucceeded(modelTitle):
            return trFormat(
                DiagnosticTokens.requestSucceededKey,
                manager: manager,
                modelTitle
            )
        case let .llmRequestFailed(modelTitle, reason):
            return trFormat(
                DiagnosticTokens.requestFailedKey,
                manager: manager,
                modelTitle,
                reason
            )
        case let .llmFallbackTriggered(failedModel, nextModel, reason):
            return trFormat(
                DiagnosticTokens.fallbackTriggeredKey,
                manager: manager,
                failedModel,
                reason,
                nextModel
            )
        default:
            return nil
        }
    }

    private static func llmRateLimitDiagnosticMessage(
        _ code: RuntimeDiagnosticCode,
        manager: LanguageManager?
    ) -> String? {
        switch code {
        case let .llmRateLimitChainRotated(throttledModel, readyModel):
            trFormat(
                DiagnosticTokens.rateLimitRotatedKey,
                manager: manager,
                throttledModel,
                readyModel
            )
        case let .llmRateLimitPacingWait(modelTitle, seconds):
            trFormat(
                DiagnosticTokens.rateLimitPacingKey,
                manager: manager,
                modelTitle,
                seconds
            )
        case let .llmRateLimitCooldownRetry(modelTitle, waitSeconds, attempt, maxAttempts):
            trFormat(
                DiagnosticTokens.rateLimitCooldownKey,
                manager: manager,
                modelTitle,
                waitSeconds,
                attempt,
                maxAttempts
            )
        case let .llmDailyQuotaExhausted(modelTitle, limit):
            trFormat(
                DiagnosticTokens.dailyQuotaExhaustedKey,
                manager: manager,
                modelTitle,
                Int64(limit)
            )
        default:
            nil
        }
    }

    private static func workspaceDiagnosticMessage(
        _ code: RuntimeDiagnosticCode,
        manager: LanguageManager?
    ) -> String? {
        if let gitMessage = gitAndChangesDiagnosticMessage(code, manager: manager) {
            return gitMessage
        }
        switch code {
        case .externalHookBlockedDigest:
            return tr(
                DiagnosticTokens.externalHookBlockedKey,
                manager: manager
            )
        case .sessionStartScratchVerified:
            return tr(
                DiagnosticTokens.sessionStartScratchKey,
                manager: manager
            )
        case .sessionStartProjectVerified:
            return tr(
                DiagnosticTokens.sessionStartProjectKey,
                manager: manager
            )
        case let .worktreeIsolationActivated(path):
            return trFormat(
                DiagnosticTokens.worktreeActivatedKey,
                manager: manager,
                path
            )
        case let .directCheckoutRestored(path):
            return trFormat(
                DiagnosticTokens.directRestoredKey,
                manager: manager,
                path
            )
        case .offlinePromptAcknowledged:
            return tr(
                DiagnosticTokens.offlinePromptKey,
                manager: manager
            )
        case .defaultUntitledSessionTitle:
            return tr(
                DiagnosticTokens.defaultUntitledTitleKey,
                manager: manager
            )
        default:
            return nil
        }
    }

    private static func gitAndChangesDiagnosticMessage(
        _ code: RuntimeDiagnosticCode,
        manager: LanguageManager?
    ) -> String? {
        switch code {
        case let .gitPushSucceeded(branch):
            trFormat(
                DiagnosticTokens.gitPushSucceededKey,
                manager: manager,
                branch
            )
        case let .gitPushFailed(reason):
            trFormat(
                DiagnosticTokens.gitPushFailedKey,
                manager: manager,
                reason
            )
        case let .changesFileReverted(relativePath):
            trFormat(
                DiagnosticTokens.fileRevertedKey,
                manager: manager,
                relativePath
            )
        case let .changesAllFilesReverted(count):
            trFormat(
                DiagnosticTokens.allFilesRevertedKey,
                manager: manager,
                Int64(count)
            )
        default:
            nil
        }
    }
}
