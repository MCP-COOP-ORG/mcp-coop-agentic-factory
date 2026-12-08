// ABOUTME: EngineRuntime/Kernel/Subagents/SquadOrchestrationTokens.swift
// ROLE: Канонические числовые пороги, HTTP-коды деградации, таймауты и XML-теги оркестрации дерева агентов и доски #H-N.
// BOUNDARIES: Чистый nonisolated-перечислитель констант без состояния, I/O и зависимостей от UI.
// CONTEXT: Единый источник констант для SearchRoleBlueprintsToolExecutor, ParallelAuthorBuildGate, AuthorVerifierSubgraphRunner и SquadStallWatchdog.

/// Константы и пороги безопасности рекурсивного дерева агентов, подграфа верификации и сторожевого таймера.
package enum SquadOrchestrationTokens: Sendable {
    /// Максимально допустимое значение параметра `limit` в `search_role_blueprints`.
    package static let maxRoleSearchLimit = 50

    /// Минимальное число одновременно активных пишущих агентов для блокировки тяжёлых сборок в
    /// `ParallelAuthorBuildGate`.
    package static let parallelBuildGateAuthorThreshold = 2

    /// Максимальное число раундов прямой верификации `Author ⇄ Verifier` до эскалации родителю.
    package static let defaultMaxVerificationRounds = 2

    /// Максимальная длина превью цели делегирования в плане отряда `SquadPlanMemberSpec`.
    package static let maxSquadObjectivePreviewLength = 140

    /// Таймаут отсутствия прогресса агента по умолчанию в `SquadStallWatchdog` (в секундах).
    package static let defaultWatchdogStallTimeoutSeconds: Int64 = 45

    /// Коэффициенты перевода `Duration` в миллисекунды.
    package static let millisecondsPerSecond: Int64 = 1000
    package static let attosecondsPerMillisecond: Int64 = 1_000_000_000_000_000

    /// HTTP-коды лимитирования и недоступности LLM-провайдера, отслеживаемые `SquadStallWatchdog`.
    package static let httpStatusTooManyRequests = 429
    package static let httpStatusBadGateway = 502
    package static let httpStatusServiceUnavailable = 503
    package static let httpStatusGatewayTimeout = 504

    /// Набор кодов деградации провайдера (`429`, `502`, `503`, `504`).
    package static let degradedProviderHTTPStatusCodes: Set<Int> = [
        httpStatusTooManyRequests,
        httpStatusBadGateway,
        httpStatusServiceUnavailable,
        httpStatusGatewayTimeout
    ]

    /// XML-теги инъекции конвертов по ссылке (`Pass-by-Pointer`) и параметров навыков.
    package static let inboundHandoffOpenPrefix = "<inbound_handoff id=\""
    package static let inboundHandoffFromAttr = "\" from=\""
    package static let inboundHandoffRoleAttr = "\" role=\""
    package static let inboundHandoffStatusAttr = "\" status=\""
    package static let inboundHandoffHeadlineAttr = "\" headline=\""
    package static let inboundHandoffOpenClose = "\">"
    package static let inboundHandoffCloseTag = "</inbound_handoff>"
    package static let inboundSummaryOpenTag = "<summary>"
    package static let inboundSummaryCloseTag = "</summary>"
    package static let inboundAnchorsOpenTag = "<exact_anchors>"
    package static let inboundAnchorsCloseTag = "</exact_anchors>"
    package static let inboundRisksOpenTag = "<open_risks>"
    package static let inboundRisksCloseTag = "</open_risks>"
    package static let skillParametersOpenTag = "<skill_parameters>"
    package static let skillParametersCloseTag = "</skill_parameters>"
}
