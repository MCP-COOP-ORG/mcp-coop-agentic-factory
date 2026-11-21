// ABOUTME: DesignSystem/Localization/AppStrings+ActivityLogs.swift
// ROLE: Двуязычная EN/RU локализация структурированных записей Activity Flow и контролов Progressive Disclosure в логах.
// BOUNDARIES: Запрещены импорты Engine*/AppKit и сырые строковые литералы вне токенов локализации.
// CONTEXT: Модуль DesignSystem (Localization) пакета AgenticFactoryKit для живого рендера DiagnosticsLogsWidget.

package import Domain
import Foundation

package extension AppStrings {
    private enum ActivityLogTokens {
        static let toolTargetSeparator = " · "
        static let millisecondsSuffix = "ms"
        static let secondsSuffix = "s"
        static let millisecondsPerSecond = 1000
        static let millisecondsPerSecondDouble: Double = 1000.0
        static let fractionalSecondsThreshold: Double = 10.0
        static let oneDecimalDurationFormat = "%.1f%@"

        static let toolFailedKey = "logs.activity.toolFailed"
        static let toolFailedDefault = "Command failed: %@"
        static let userHookExecutedKey = "logs.activity.userHookExecuted"
        static let userHookExecutedDefault = "Hook executed: %@"
        static let userHookBlockedKey = "logs.activity.userHookBlocked"
        static let userHookBlockedDefault = "Hook blocked execution: %@"
        static let subagentDelegatedKey = "logs.activity.subagentDelegated"
        static let subagentDelegatedDefault = "Delegated to %@ · %@"
        static let subagentCompletedKey = "logs.activity.subagentCompleted"
        static let subagentCompletedDefault = "Subagent %@ completed task"
        static let approvalRequiredKey = "logs.activity.approvalRequired"
        static let approvalRequiredDefault = "Approval required: %@"
        static let approvalDeniedKey = "logs.activity.approvalDenied"
        static let approvalDeniedDefault = "Command denied: %@"
        static let browserTakeoverKey = "logs.activity.browserTakeover"
        static let browserTakeoverDefault = "Browser action required"
        static let browserTakeoverHostKey = "logs.activity.browserTakeoverHost"
        static let browserTakeoverHostDefault = "Browser action required: %@"
        static let turnCompletedWithCommandsKey = "logs.activity.turnCompletedWithCommands"
        static let turnCompletedWithCommandsDefault = "Task completed · %d cmd · %@"
        static let turnCompletedKey = "logs.activity.turnCompleted"
        static let turnCompletedDefault = "Task completed · %@"
        static let turnFailedKey = "logs.activity.turnFailed"
        static let turnFailedDefault = "Agent turn failed"
        static let llmRateLimitWaitKey = "logs.activity.llmRateLimitWait"
        static let llmRateLimitWaitDefault = "Rate limit for %@ — waiting %ds (%d/%d)"
        static let llmPacingWaitKey = "logs.activity.llmPacingWait"
        static let llmPacingWaitDefault = "Pacing request to %@ (%ds)"
        static let llmChainRotatedKey = "logs.activity.llmChainRotated"
        static let llmChainRotatedDefault = "Rotated from %@ to %@"
        static let llmFallbackKey = "logs.activity.llmFallback"
        static let llmFallbackDefault = "Model %@ failed — falling back to %@"
        static let llmRequestFailedKey = "logs.activity.llmRequestFailed"
        static let llmRequestFailedDefault = "Model request failed: %@"
        static let llmNoModelKey = "logs.activity.llmNoModel"
        static let llmNoModelDefault = "No model configured for [THK]"
        static let copyDetailsTooltipKey = "logs.activity.copyDetailsTooltip"
        static let copyDetailsTooltipDefault = "Copy details"
        static let copiedTooltipKey = "logs.activity.copiedTooltip"
        static let copiedTooltipDefault = "Copied"
        static let toggleDetailsTooltipKey = "logs.activity.toggleDetailsTooltip"
        static let toggleDetailsTooltipDefault = "Show or hide details"
    }

    /// Возвращает локализованный заголовок записи лога с учётом текущего языка (`RuntimeDiagnosticCode` -> `message`
    /// fallback).
    static func activityLogTitle(
        for entry: AgentLogEntry,
        manager: LanguageManager? = nil
    ) -> String {
        guard let code = entry.diagnosticCode else {
            return entry.message
        }
        return activityLogTitle(for: code, manager: manager)
    }

    /// Локализует структурированный `RuntimeDiagnosticCode` в краткий заголовок для ленты активности.
    static func activityLogTitle(
        for code: RuntimeDiagnosticCode,
        manager: LanguageManager? = nil
    ) -> String {
        if let llmTitle = llmActivityLogTitle(for: code, manager: manager) {
            return llmTitle
        }
        if let hookOrTurnTitle = hookAndTurnActivityLogTitle(for: code, manager: manager) {
            return hookOrTurnTitle
        }
        switch code {
        case let .toolExecuted(toolName, target):
            guard let target, !target.isEmpty else { return toolName }
            return "\(toolName)\(ActivityLogTokens.toolTargetSeparator)\(target)"
        case let .toolFailed(toolName, target):
            let label = (target?.isEmpty == false)
                ? "\(toolName)\(ActivityLogTokens.toolTargetSeparator)\(target ?? "")"
                : toolName
            return trFormat(
                ActivityLogTokens.toolFailedKey,
                default: ActivityLogTokens.toolFailedDefault,
                manager: manager,
                label
            )
        case let .subagentDelegated(agentCode, taskSummary):
            return trFormat(
                ActivityLogTokens.subagentDelegatedKey,
                default: ActivityLogTokens.subagentDelegatedDefault,
                manager: manager,
                agentCode,
                taskSummary
            )
        case let .subagentCompleted(agentCode):
            return trFormat(
                ActivityLogTokens.subagentCompletedKey,
                default: ActivityLogTokens.subagentCompletedDefault,
                manager: manager,
                agentCode
            )
        default:
            return code.defaultTechnicalMessage
        }
    }

    private static func hookAndTurnActivityLogTitle(
        for code: RuntimeDiagnosticCode,
        manager: LanguageManager?
    ) -> String? {
        switch code {
        case let .userHookExecuted(hookName):
            return trFormat(
                ActivityLogTokens.userHookExecutedKey,
                default: ActivityLogTokens.userHookExecutedDefault,
                manager: manager,
                hookName
            )
        case let .userHookBlocked(hookName):
            return trFormat(
                ActivityLogTokens.userHookBlockedKey,
                default: ActivityLogTokens.userHookBlockedDefault,
                manager: manager,
                hookName
            )
        case let .approvalRequired(commandSummary):
            return trFormat(
                ActivityLogTokens.approvalRequiredKey,
                default: ActivityLogTokens.approvalRequiredDefault,
                manager: manager,
                commandSummary
            )
        case let .approvalDenied(commandSummary):
            return trFormat(
                ActivityLogTokens.approvalDeniedKey,
                default: ActivityLogTokens.approvalDeniedDefault,
                manager: manager,
                commandSummary
            )
        case let .browserTakeoverRequired(host):
            if let host, !host.isEmpty {
                return trFormat(
                    ActivityLogTokens.browserTakeoverHostKey,
                    default: ActivityLogTokens.browserTakeoverHostDefault,
                    manager: manager,
                    host
                )
            }
            return tr(
                ActivityLogTokens.browserTakeoverKey,
                default: ActivityLogTokens.browserTakeoverDefault,
                manager: manager
            )
        case .turnCompleted, .turnFailed:
            return turnActivityLogTitle(for: code, manager: manager)
        default:
            return nil
        }
    }

    private static func turnActivityLogTitle(
        for code: RuntimeDiagnosticCode,
        manager: LanguageManager?
    ) -> String? {
        switch code {
        case let .turnCompleted(commandCount, durationMilliseconds):
            let formattedDuration = formatActivityDuration(milliseconds: durationMilliseconds)
            if commandCount > 0 {
                return trFormat(
                    ActivityLogTokens.turnCompletedWithCommandsKey,
                    default: ActivityLogTokens.turnCompletedWithCommandsDefault,
                    manager: manager,
                    commandCount,
                    formattedDuration
                )
            }
            return trFormat(
                ActivityLogTokens.turnCompletedKey,
                default: ActivityLogTokens.turnCompletedDefault,
                manager: manager,
                formattedDuration
            )
        case .turnFailed:
            return tr(ActivityLogTokens.turnFailedKey, default: ActivityLogTokens.turnFailedDefault, manager: manager)
        default:
            return nil
        }
    }

    private static func llmActivityLogTitle(
        for code: RuntimeDiagnosticCode,
        manager: LanguageManager?
    ) -> String? {
        switch code {
        case let .llmRateLimitCooldownRetry(modelTitle, waitSeconds, attempt, maxAttempts):
            trFormat(
                ActivityLogTokens.llmRateLimitWaitKey,
                default: ActivityLogTokens.llmRateLimitWaitDefault,
                manager: manager,
                modelTitle,
                waitSeconds,
                attempt,
                maxAttempts
            )
        case let .llmRateLimitPacingWait(modelTitle, seconds):
            trFormat(
                ActivityLogTokens.llmPacingWaitKey,
                default: ActivityLogTokens.llmPacingWaitDefault,
                manager: manager,
                modelTitle,
                seconds
            )
        case let .llmRateLimitChainRotated(throttledModel, readyModel):
            trFormat(
                ActivityLogTokens.llmChainRotatedKey,
                default: ActivityLogTokens.llmChainRotatedDefault,
                manager: manager,
                throttledModel,
                readyModel
            )
        case let .llmFallbackTriggered(failedModel, nextModel, _):
            trFormat(
                ActivityLogTokens.llmFallbackKey,
                default: ActivityLogTokens.llmFallbackDefault,
                manager: manager,
                failedModel,
                nextModel
            )
        case let .llmRequestFailed(modelTitle, _):
            trFormat(
                ActivityLogTokens.llmRequestFailedKey,
                default: ActivityLogTokens.llmRequestFailedDefault,
                manager: manager,
                modelTitle
            )
        case .llmNoModelConfigured:
            tr(ActivityLogTokens.llmNoModelKey, default: ActivityLogTokens.llmNoModelDefault, manager: manager)
        default:
            nil
        }
    }

    /// Форматирует длительность шага в компактную метку (`420ms` или `1.4s`).
    static func formatActivityDuration(milliseconds: Int) -> String {
        let clamped = max(0, milliseconds)
        if clamped < ActivityLogTokens.millisecondsPerSecond {
            return "\(clamped)\(ActivityLogTokens.millisecondsSuffix)"
        }
        let seconds = Double(clamped) / ActivityLogTokens.millisecondsPerSecondDouble
        if seconds < ActivityLogTokens.fractionalSecondsThreshold {
            // Константная форматная строка соответствует Double-значению секунд и строковому суффиксу.
            return unsafe String(
                format: ActivityLogTokens.oneDecimalDurationFormat,
                seconds,
                ActivityLogTokens.secondsSuffix
            )
        }
        return "\(Int(seconds.rounded()))\(ActivityLogTokens.secondsSuffix)"
    }

    static func activityLogCopyDetailsTooltip(manager: LanguageManager? = nil) -> String {
        tr(
            ActivityLogTokens.copyDetailsTooltipKey,
            default: ActivityLogTokens.copyDetailsTooltipDefault,
            manager: manager
        )
    }

    static func activityLogCopiedTooltip(manager: LanguageManager? = nil) -> String {
        tr(ActivityLogTokens.copiedTooltipKey, default: ActivityLogTokens.copiedTooltipDefault, manager: manager)
    }

    static func activityLogToggleDetailsTooltip(manager: LanguageManager? = nil) -> String {
        tr(
            ActivityLogTokens.toggleDetailsTooltipKey,
            default: ActivityLogTokens.toggleDetailsTooltipDefault,
            manager: manager
        )
    }
}
