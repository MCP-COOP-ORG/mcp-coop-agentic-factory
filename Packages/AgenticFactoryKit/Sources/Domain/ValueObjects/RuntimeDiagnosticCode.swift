// ABOUTME: Domain/ValueObjects/RuntimeDiagnosticCode.swift
// ROLE: Типизированные коды диагностических событий, ошибок песочницы и предупреждений безопасности рантайма.
// BOUNDARIES: Запрещены зависимости от UI, AppStrings и строковые сообщения вместо кодов.
// CONTEXT: Стандартизированные коды диагностических событий и предупреждений безопасности ядра рантайма.

private enum RuntimeDiagnosticTokens {
    static let llmNoModelConfigured =
        "No model connected to Think module. Click + on the Think tile or open Settings -> Models to add a model."
    static let rateLimitPrefix = "Rate-Limit Mode: \""
    static let rateLimitRotatedInfix = "\" is in quota window, rotating immediately to ready model \""
    static let rateLimitRotatedSuffix = "\"."
    static let rateLimitPacingPrefix = "Rate-Limit Mode: pacing request to \""
    static let rateLimitPacingInfix = "\" ("
    static let rateLimitPacingSuffix = " s window pause)..."
    static let requestStartedPrefix = "Starting streaming request for model \""
    static let requestStartedOpenParen = "\" ("
    static let requestStartedSlash = " / "
    static let requestStartedSuffix = ")…"
    static let requestSucceededPrefix = "Model \""
    static let requestSucceededSuffix = "\" successfully completed streaming response"
    static let requestFailedPrefix = "LLM request failed for model \""
    static let requestFailedInfix = "\": "
    static let cooldownPrefix = "Rate-Limit Mode: quota reached for \""
    static let cooldownWaitingInfix = "\" (429). Waiting "
    static let cooldownRetryInfix = " s for window reset (retry "
    static let cooldownSlash = "/"
    static let cooldownSuffix = ")..."
    static let dailyQuotaExhaustedPrefix = "Daily RPD quota exhausted for \""
    static let dailyQuotaExhaustedInfix = "\" ("
    static let dailyQuotaExhaustedSuffix = " RPD)."
    static let fallbackPrefix = "Model \""
    static let fallbackReasonInfix = "\" failed: "
    static let fallbackNextInfix = ". Falling back to \""
    static let fallbackSuffix = "\"…"
    static let externalHookBlockedDigest =
        "Blocked untrusted external hook script: SHA-256 digest is not approved in profile security manifest"
    static let sessionStartScratchVerified =
        "SessionStart hook verified isolated Scratch sandbox (0700) and Seatbelt deny-default policy"
    static let sessionStartProjectVerified =
        "SessionStart hook verified project workspace boundary and protected path locks (.git/hooks, .agents, .env)"
    static let worktreeActivatedPrefix = "Switched session to isolated worktree snapshot at \""
    static let worktreeActivatedSuffix = "\" (primary checkout untouched)"
    static let directRestoredPrefix = "Switched session back to direct project checkout at \""
    static let quotedSuffix = "\""
    static let offlinePromptAcknowledged =
        "Offline AgentKernel recorded prompt in append-only JSONL store inside sandboxed boundary"
    static let defaultUntitledSessionTitle = "New Conversation"
    static let gitPushSucceededPrefix = "Successfully pushed commits on branch \""
    static let gitPushSucceededSuffix = "\" to remote repository"
    static let gitPushFailedPrefix = "Failed to push commits to remote repository: "
    static let fileRevertedPrefix = "Reverted changes in \""
    static let allFilesRevertedPrefix = "Reverted changes across "
    static let allFilesRevertedSuffix = " file(s)"
    static let toolFailedPrefix = "Command failed: "
    static let userHookExecutedPrefix = "Hook executed: "
    static let userHookBlockedPrefix = "Hook blocked execution: "
    static let subagentDelegatedPrefix = "Delegated task to "
    static let subagentCompletedPrefix = "Subagent completed task: "
    static let approvalRequiredPrefix = "Approval required: "
    static let approvalDeniedPrefix = "Command denied: "
    static let browserTakeoverPrefix = "Browser action required"
    static let browserTakeoverHostSeparator = ": "
    static let turnCompletedPrefix = "Task completed"
    static let turnCompletedCommandsSuffix = " cmd"
    static let turnCompletedSecondsSuffix = "s"
    static let turnFailedDefault = "Agent turn failed"
}

/// Машиночитаемый код диагностического события фонового движка для телеметрии и журналов без привязки к UI-локализации.
package enum RuntimeDiagnosticCode: Sendable, Equatable, Hashable, Codable {
    case llmNoModelConfigured
    case llmRateLimitChainRotated(throttledModel: String, readyModel: String)
    case llmRateLimitPacingWait(modelTitle: String, seconds: Int)
    case llmRequestStarted(modelTitle: String, provider: String, modelID: String)
    case llmRequestSucceeded(modelTitle: String)
    case llmRequestFailed(modelTitle: String, reason: String)
    case llmRateLimitCooldownRetry(modelTitle: String, waitSeconds: Int, attempt: Int, maxAttempts: Int)
    case llmDailyQuotaExhausted(modelTitle: String, limit: Int)
    case llmFallbackTriggered(failedModel: String, nextModel: String, reason: String)
    case externalHookBlockedDigest
    case sessionStartScratchVerified
    case sessionStartProjectVerified
    case worktreeIsolationActivated(path: String)
    case directCheckoutRestored(path: String)
    case offlinePromptAcknowledged
    case defaultUntitledSessionTitle
    case gitPushSucceeded(branch: String)
    case gitPushFailed(reason: String)
    case changesFileReverted(relativePath: String)
    case changesAllFilesReverted(count: Int)
    case toolExecuted(toolName: String, target: String?)
    case toolFailed(toolName: String, target: String?)
    case userHookExecuted(hookName: String)
    case userHookBlocked(hookName: String)
    case subagentDelegated(agentCode: String, taskSummary: String)
    case subagentCompleted(agentCode: String)
    case approvalRequired(commandSummary: String)
    case approvalDenied(commandSummary: String)
    case browserTakeoverRequired(host: String?)
    case turnCompleted(commandCount: Int, durationMilliseconds: Int)
    case turnFailed

    /// Возвращает детерминированное каноническое техническое сообщение на английском языке для JSONL-логов и
    /// headless-тестов.
    package var defaultTechnicalMessage: String {
        switch self {
        case .llmNoModelConfigured:
            return RuntimeDiagnosticTokens.llmNoModelConfigured
        case let .llmRateLimitChainRotated(throttledModel, readyModel):
            return "\(RuntimeDiagnosticTokens.rateLimitPrefix)\(throttledModel)\(RuntimeDiagnosticTokens.rateLimitRotatedInfix)\(readyModel)\(RuntimeDiagnosticTokens.rateLimitRotatedSuffix)"
        case let .llmRateLimitPacingWait(modelTitle, seconds):
            return "\(RuntimeDiagnosticTokens.rateLimitPacingPrefix)\(modelTitle)\(RuntimeDiagnosticTokens.rateLimitPacingInfix)\(seconds)\(RuntimeDiagnosticTokens.rateLimitPacingSuffix)"
        case let .llmRequestStarted(modelTitle, provider, modelID):
            return "\(RuntimeDiagnosticTokens.requestStartedPrefix)\(modelTitle)\(RuntimeDiagnosticTokens.requestStartedOpenParen)\(provider)\(RuntimeDiagnosticTokens.requestStartedSlash)\(modelID)\(RuntimeDiagnosticTokens.requestStartedSuffix)"
        case let .llmRequestSucceeded(modelTitle):
            return "\(RuntimeDiagnosticTokens.requestSucceededPrefix)\(modelTitle)\(RuntimeDiagnosticTokens.requestSucceededSuffix)"
        case let .llmRequestFailed(modelTitle, reason):
            return "\(RuntimeDiagnosticTokens.requestFailedPrefix)\(modelTitle)\(RuntimeDiagnosticTokens.requestFailedInfix)\(reason)"
        case let .llmRateLimitCooldownRetry(modelTitle, waitSeconds, attempt, maxAttempts):
            return "\(RuntimeDiagnosticTokens.cooldownPrefix)\(modelTitle)\(RuntimeDiagnosticTokens.cooldownWaitingInfix)\(waitSeconds)\(RuntimeDiagnosticTokens.cooldownRetryInfix)\(attempt)\(RuntimeDiagnosticTokens.cooldownSlash)\(maxAttempts)\(RuntimeDiagnosticTokens.cooldownSuffix)"
        case let .llmDailyQuotaExhausted(modelTitle, limit):
            return "\(RuntimeDiagnosticTokens.dailyQuotaExhaustedPrefix)\(modelTitle)\(RuntimeDiagnosticTokens.dailyQuotaExhaustedInfix)\(limit)\(RuntimeDiagnosticTokens.dailyQuotaExhaustedSuffix)"
        case let .llmFallbackTriggered(failedModel, nextModel, reason):
            return "\(RuntimeDiagnosticTokens.fallbackPrefix)\(failedModel)\(RuntimeDiagnosticTokens.fallbackReasonInfix)\(reason)\(RuntimeDiagnosticTokens.fallbackNextInfix)\(nextModel)\(RuntimeDiagnosticTokens.fallbackSuffix)"
        case .externalHookBlockedDigest:
            return RuntimeDiagnosticTokens.externalHookBlockedDigest
        case .sessionStartScratchVerified:
            return RuntimeDiagnosticTokens.sessionStartScratchVerified
        case .sessionStartProjectVerified:
            return RuntimeDiagnosticTokens.sessionStartProjectVerified
        case let .worktreeIsolationActivated(path):
            return "\(RuntimeDiagnosticTokens.worktreeActivatedPrefix)\(path)\(RuntimeDiagnosticTokens.worktreeActivatedSuffix)"
        case let .directCheckoutRestored(path):
            return "\(RuntimeDiagnosticTokens.directRestoredPrefix)\(path)\(RuntimeDiagnosticTokens.quotedSuffix)"
        case .offlinePromptAcknowledged:
            return RuntimeDiagnosticTokens.offlinePromptAcknowledged
        case .defaultUntitledSessionTitle:
            return RuntimeDiagnosticTokens.defaultUntitledSessionTitle
        case let .gitPushSucceeded(branch):
            return "\(RuntimeDiagnosticTokens.gitPushSucceededPrefix)\(branch)\(RuntimeDiagnosticTokens.gitPushSucceededSuffix)"
        case let .gitPushFailed(reason):
            return "\(RuntimeDiagnosticTokens.gitPushFailedPrefix)\(reason)"
        case let .changesFileReverted(relativePath):
            return "\(RuntimeDiagnosticTokens.fileRevertedPrefix)\(relativePath)\(RuntimeDiagnosticTokens.quotedSuffix)"
        case let .changesAllFilesReverted(count):
            return "\(RuntimeDiagnosticTokens.allFilesRevertedPrefix)\(count)\(RuntimeDiagnosticTokens.allFilesRevertedSuffix)"
        case let .toolExecuted(toolName, target):
            guard let target, !target.isEmpty else { return toolName }
            return "\(toolName)\(HarnessTokens.toolTargetSeparator)\(target)"
        case let .toolFailed(toolName, target):
            guard let target, !target.isEmpty else {
                return "\(RuntimeDiagnosticTokens.toolFailedPrefix)\(toolName)"
            }
            return "\(RuntimeDiagnosticTokens.toolFailedPrefix)\(toolName)\(HarnessTokens.toolTargetSeparator)\(target)"
        case let .userHookExecuted(hookName):
            return "\(RuntimeDiagnosticTokens.userHookExecutedPrefix)\(hookName)"
        case let .userHookBlocked(hookName):
            return "\(RuntimeDiagnosticTokens.userHookBlockedPrefix)\(hookName)"
        case let .subagentDelegated(agentCode, taskSummary):
            return "\(RuntimeDiagnosticTokens.subagentDelegatedPrefix)\(agentCode)\(HarnessTokens.toolTargetSeparator)\(taskSummary)"
        case let .subagentCompleted(agentCode):
            return "\(RuntimeDiagnosticTokens.subagentCompletedPrefix)\(agentCode)"
        case let .approvalRequired(commandSummary):
            return "\(RuntimeDiagnosticTokens.approvalRequiredPrefix)\(commandSummary)"
        case let .approvalDenied(commandSummary):
            return "\(RuntimeDiagnosticTokens.approvalDeniedPrefix)\(commandSummary)"
        case let .browserTakeoverRequired(host):
            guard let host, !host.isEmpty else { return RuntimeDiagnosticTokens.browserTakeoverPrefix }
            return "\(RuntimeDiagnosticTokens.browserTakeoverPrefix)\(RuntimeDiagnosticTokens.browserTakeoverHostSeparator)\(host)"
        case let .turnCompleted(commandCount, durationMilliseconds):
            let seconds = max(
                0,
                Int((Double(durationMilliseconds) / SharedUnitTokens.millisecondsPerSecond).rounded())
            )
            if commandCount > 0 {
                return "\(RuntimeDiagnosticTokens.turnCompletedPrefix)\(HarnessTokens.toolTargetSeparator)\(commandCount)\(RuntimeDiagnosticTokens.turnCompletedCommandsSuffix)\(HarnessTokens.toolTargetSeparator)\(seconds)\(RuntimeDiagnosticTokens.turnCompletedSecondsSuffix)"
            }
            return "\(RuntimeDiagnosticTokens.turnCompletedPrefix)\(HarnessTokens.toolTargetSeparator)\(seconds)\(RuntimeDiagnosticTokens.turnCompletedSecondsSuffix)"
        case .turnFailed:
            return RuntimeDiagnosticTokens.turnFailedDefault
        }
    }
}
