// ABOUTME: DesignSystem/Localization/AppStrings+RuntimeDiagnostics.swift
// ROLE: Исчерпывающая локализация всех диагностических кодов RuntimeDiagnosticCode на английский и русский языки.
// BOUNDARIES: Запрещено добавлять визуальную вёрстку логов или зависимости от EngineRuntime.
// CONTEXT: Модуль DesignSystem (Localization) пакета AgenticFactoryKit.

package import Domain
import Foundation

package extension AppStrings {
    private enum DiagnosticTokens {
        static let noModelConfiguredKey = "runtime.llm.noModelConfigured"
        static let noModelConfiguredDefault = "No model connected to [THK] module. Click + on the [THK] tile or open Settings -> Models to add a model."

        static let rateLimitRotatedKey = "runtime.llm.rateLimit.chainRotated"
        static let rateLimitRotatedDefault = "Rate-Limit Mode: \"%@\" is in quota window, rotating immediately to ready model \"%@\"."

        static let rateLimitPacingKey = "runtime.llm.rateLimit.pacingWait"
        static let rateLimitPacingDefault = "Rate-Limit Mode: pacing request to \"%@\" (%d s window pause)…"

        static let requestStartedKey = "runtime.llm.requestStarted"
        static let requestStartedDefault = "Starting streaming request for model \"%@\" (%@ / %@)…"

        static let requestSucceededKey = "runtime.llm.requestSucceeded"
        static let requestSucceededDefault = "Model \"%@\" successfully completed streaming response"

        static let requestFailedKey = "runtime.llm.requestFailed"
        static let requestFailedDefault = "LLM request failed for model \"%@\": %@"

        static let rateLimitCooldownKey = "runtime.llm.rateLimit.cooldownRetry"
        static let rateLimitCooldownDefault = "Rate-Limit Mode: quota reached for \"%@\" (429). Waiting %d s for window reset (retry %d/%d)…"

        static let fallbackTriggeredKey = "runtime.llm.fallbackTriggered"
        static let fallbackTriggeredDefault = "Model \"%@\" failed: %@. Falling back to \"%@\"…"

        static let externalHookBlockedKey = "runtime.hook.externalBlockedDigest"
        static let externalHookBlockedDefault = "Blocked untrusted external hook script: SHA-256 digest is not approved in profile security manifest"

        static let sessionStartScratchKey = "runtime.sessionStart.scratchVerified"
        static let sessionStartScratchDefault = "SessionStart hook verified isolated Scratch sandbox (0700) and Seatbelt deny-default policy"

        static let sessionStartProjectKey = "runtime.sessionStart.projectVerified"
        static let sessionStartProjectDefault = "SessionStart hook verified project workspace boundary and protected path locks (.git/hooks, .agents, .env)"

        static let worktreeActivatedKey = "runtime.checkout.worktreeActivated"
        static let worktreeActivatedDefault = "Switched session to isolated worktree snapshot at \"%@\" (primary checkout untouched)"

        static let directRestoredKey = "runtime.checkout.directRestored"
        static let directRestoredDefault = "Switched session back to direct project checkout at \"%@\""

        static let offlinePromptKey = "runtime.prompt.offlineProcessed"
        static let offlinePromptDefault = "Offline AgentKernel recorded prompt in append-only JSONL store inside sandboxed boundary"

        static let defaultUntitledTitleKey = "runtime.session.defaultUntitledTitle"
        static let defaultUntitledTitleDefault = "New Conversation"

        static let gitPushSucceededKey = "runtime.changes.gitPush.succeeded"
        static let gitPushSucceededDefault = "Successfully pushed commits on branch \"%@\" to remote repository"

        static let gitPushFailedKey = "runtime.changes.gitPush.failed"
        static let gitPushFailedDefault = "Git push failed: %@"

        static let fileRevertedKey = "runtime.changes.fileReverted"
        static let fileRevertedDefault = "Reverted changes in \"%@\""

        static let allFilesRevertedKey = "runtime.changes.allFilesReverted"
        static let allFilesRevertedDefault = "Reverted all uncommitted changes (%lld files)"
    }

    /// Преобразует структурный код `RuntimeDiagnosticCode` в локализованное диагностическое сообщение для UI и телеметрии.
    static func diagnosticMessage(_ code: RuntimeDiagnosticCode, manager: LanguageManager? = nil) -> String {
        switch code {
        case .llmNoModelConfigured:
            return tr(DiagnosticTokens.noModelConfiguredKey, default: DiagnosticTokens.noModelConfiguredDefault, manager: manager)
        case .llmRateLimitChainRotated(let throttledModel, let readyModel):
            return trFormat(DiagnosticTokens.rateLimitRotatedKey, default: DiagnosticTokens.rateLimitRotatedDefault, manager: manager, throttledModel, readyModel)
        case .llmRateLimitPacingWait(let modelTitle, let seconds):
            return trFormat(DiagnosticTokens.rateLimitPacingKey, default: DiagnosticTokens.rateLimitPacingDefault, manager: manager, modelTitle, seconds)
        case .llmRequestStarted(let modelTitle, let provider, let modelID):
            return trFormat(DiagnosticTokens.requestStartedKey, default: DiagnosticTokens.requestStartedDefault, manager: manager, modelTitle, provider, modelID)
        case .llmRequestSucceeded(let modelTitle):
            return trFormat(DiagnosticTokens.requestSucceededKey, default: DiagnosticTokens.requestSucceededDefault, manager: manager, modelTitle)
        case .llmRequestFailed(let modelTitle, let reason):
            return trFormat(DiagnosticTokens.requestFailedKey, default: DiagnosticTokens.requestFailedDefault, manager: manager, modelTitle, reason)
        case .llmRateLimitCooldownRetry(let modelTitle, let waitSeconds, let attempt, let maxAttempts):
            return trFormat(DiagnosticTokens.rateLimitCooldownKey, default: DiagnosticTokens.rateLimitCooldownDefault, manager: manager, modelTitle, waitSeconds, attempt, maxAttempts)
        case .llmFallbackTriggered(let failedModel, let nextModel, let reason):
            return trFormat(DiagnosticTokens.fallbackTriggeredKey, default: DiagnosticTokens.fallbackTriggeredDefault, manager: manager, failedModel, reason, nextModel)
        case .externalHookBlockedDigest:
            return tr(DiagnosticTokens.externalHookBlockedKey, default: DiagnosticTokens.externalHookBlockedDefault, manager: manager)
        case .sessionStartScratchVerified:
            return tr(DiagnosticTokens.sessionStartScratchKey, default: DiagnosticTokens.sessionStartScratchDefault, manager: manager)
        case .sessionStartProjectVerified:
            return tr(DiagnosticTokens.sessionStartProjectKey, default: DiagnosticTokens.sessionStartProjectDefault, manager: manager)
        case .worktreeIsolationActivated(let path):
            return trFormat(DiagnosticTokens.worktreeActivatedKey, default: DiagnosticTokens.worktreeActivatedDefault, manager: manager, path)
        case .directCheckoutRestored(let path):
            return trFormat(DiagnosticTokens.directRestoredKey, default: DiagnosticTokens.directRestoredDefault, manager: manager, path)
        case .offlinePromptAcknowledged:
            return tr(DiagnosticTokens.offlinePromptKey, default: DiagnosticTokens.offlinePromptDefault, manager: manager)
        case .defaultUntitledSessionTitle:
            return tr(DiagnosticTokens.defaultUntitledTitleKey, default: DiagnosticTokens.defaultUntitledTitleDefault, manager: manager)
        case .gitPushSucceeded(let branch):
            return trFormat(DiagnosticTokens.gitPushSucceededKey, default: DiagnosticTokens.gitPushSucceededDefault, manager: manager, branch)
        case .gitPushFailed(let reason):
            return trFormat(DiagnosticTokens.gitPushFailedKey, default: DiagnosticTokens.gitPushFailedDefault, manager: manager, reason)
        case .changesFileReverted(let relativePath):
            return trFormat(DiagnosticTokens.fileRevertedKey, default: DiagnosticTokens.fileRevertedDefault, manager: manager, relativePath)
        case .changesAllFilesReverted(let count):
            return trFormat(DiagnosticTokens.allFilesRevertedKey, default: DiagnosticTokens.allFilesRevertedDefault, manager: manager, Int64(count))
        case .toolExecuted,
             .toolFailed,
             .userHookExecuted,
             .userHookBlocked,
             .subagentDelegated,
             .subagentCompleted,
             .approvalRequired,
             .approvalDenied,
             .browserTakeoverRequired,
             .turnCompleted,
             .turnFailed:
            return activityLogTitle(for: code, manager: manager)
        }
    }
}
