// ABOUTME: DesignSystem/Localization/AppStrings+ActivityLogs.swift
// ROLE: Двуязычная EN/RU локализация структурированных записей Activity Flow и контролов Progressive Disclosure в логах.
// BOUNDARIES: Запрещены импорты Engine*/AppKit и сырые строковые литералы вне токенов локализации.
// CONTEXT: Обеспечивает типизированные строки для отображения журнала операций и фильтров в DiagnosticsLogsWidget.

package import Domain
import Foundation

package extension AppStrings {
    private enum ActivityLogTokens {
        static let toolTargetSeparator = HarnessTokens.toolTargetSeparator
        static let millisecondsSuffix = SharedUnitTokens.millisecondsSuffix
        static let secondsSuffix = "s"
        static let millisecondsPerSecond = SharedUnitTokens.millisecondsPerSecondInt
        static let millisecondsPerSecondDouble: Double = SharedUnitTokens.millisecondsPerSecond
        static let fractionalSecondsThreshold: Double = 10.0
        static let oneDecimalDurationFormat = "%.1f%@"

        static let toolFailedKey = "logs.activity.toolFailed"
        static let userHookExecutedKey = "logs.activity.userHookExecuted"
        static let userHookBlockedKey = "logs.activity.userHookBlocked"
        static let subagentDelegatedKey = "logs.activity.subagentDelegated"
        static let subagentCompletedKey = "logs.activity.subagentCompleted"
        static let approvalRequiredKey = "logs.activity.approvalRequired"
        static let approvalDeniedKey = "logs.activity.approvalDenied"
        static let browserTakeoverKey = "logs.activity.browserTakeover"
        static let browserTakeoverHostKey = "logs.activity.browserTakeoverHost"
        static let turnCompletedWithCommandsKey = "logs.activity.turnCompletedWithCommands"
        static let turnCompletedKey = "logs.activity.turnCompleted"
        static let turnFailedKey = "logs.activity.turnFailed"
        static let llmRateLimitWaitKey = "logs.activity.llmRateLimitWait"
        static let llmPacingWaitKey = "logs.activity.llmPacingWait"
        static let llmChainRotatedKey = "logs.activity.llmChainRotated"
        static let llmDailyQuotaExhaustedKey = "logs.activity.llmDailyQuotaExhausted"
        static let llmFallbackKey = "logs.activity.llmFallback"
        static let llmRequestFailedKey = "logs.activity.llmRequestFailed"
        static let llmNoModelKey = "logs.activity.llmNoModel"
        static let copyDetailsTooltipKey = "logs.activity.copyDetailsTooltip"
        static let copiedTooltipKey = "logs.activity.copiedTooltip"
        static let toggleDetailsTooltipKey = "logs.activity.toggleDetailsTooltip"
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
                manager: manager,
                label
            )
        case let .subagentDelegated(agentCode, taskSummary):
            return trFormat(
                ActivityLogTokens.subagentDelegatedKey,
                manager: manager,
                agentCode,
                taskSummary
            )
        case let .subagentCompleted(agentCode):
            return trFormat(
                ActivityLogTokens.subagentCompletedKey,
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
                manager: manager,
                hookName
            )
        case let .userHookBlocked(hookName):
            return trFormat(
                ActivityLogTokens.userHookBlockedKey,
                manager: manager,
                hookName
            )
        case let .approvalRequired(commandSummary):
            return trFormat(
                ActivityLogTokens.approvalRequiredKey,
                manager: manager,
                commandSummary
            )
        case let .approvalDenied(commandSummary):
            return trFormat(
                ActivityLogTokens.approvalDeniedKey,
                manager: manager,
                commandSummary
            )
        case let .browserTakeoverRequired(host):
            if let host, !host.isEmpty {
                return trFormat(
                    ActivityLogTokens.browserTakeoverHostKey,
                    manager: manager,
                    host
                )
            }
            return tr(
                ActivityLogTokens.browserTakeoverKey,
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
                    manager: manager,
                    commandCount,
                    formattedDuration
                )
            }
            return trFormat(
                ActivityLogTokens.turnCompletedKey,
                manager: manager,
                formattedDuration
            )
        case .turnFailed:
            return tr(ActivityLogTokens.turnFailedKey, manager: manager)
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
                manager: manager,
                modelTitle,
                waitSeconds,
                attempt,
                maxAttempts
            )
        case let .llmRateLimitPacingWait(modelTitle, seconds):
            trFormat(
                ActivityLogTokens.llmPacingWaitKey,
                manager: manager,
                modelTitle,
                seconds
            )
        case let .llmRateLimitChainRotated(throttledModel, readyModel):
            trFormat(
                ActivityLogTokens.llmChainRotatedKey,
                manager: manager,
                throttledModel,
                readyModel
            )
        case let .llmDailyQuotaExhausted(modelTitle, limit):
            trFormat(
                ActivityLogTokens.llmDailyQuotaExhaustedKey,
                manager: manager,
                modelTitle,
                Int64(limit)
            )
        case let .llmFallbackTriggered(failedModel, nextModel, _):
            trFormat(
                ActivityLogTokens.llmFallbackKey,
                manager: manager,
                failedModel,
                nextModel
            )
        case let .llmRequestFailed(modelTitle, _):
            trFormat(
                ActivityLogTokens.llmRequestFailedKey,
                manager: manager,
                modelTitle
            )
        case .llmNoModelConfigured:
            tr(ActivityLogTokens.llmNoModelKey, manager: manager)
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
            manager: manager
        )
    }

    static func activityLogCopiedTooltip(manager: LanguageManager? = nil) -> String {
        tr(ActivityLogTokens.copiedTooltipKey, manager: manager)
    }

    static func activityLogToggleDetailsTooltip(manager: LanguageManager? = nil) -> String {
        tr(
            ActivityLogTokens.toggleDetailsTooltipKey,
            manager: manager
        )
    }
}
