// ABOUTME: EngineRuntime/Kernel/Subagents/SquadStallWatchdog.swift
// ROLE: Нативный 0-токенный сторожевой таймер зависаний агентов и детектор деградации LLM-провайдера (HTTP 429/502/503/504).
// BOUNDARIES: Nonisolated Sendable-сервис на базе MutexBox и структурированного TaskGroup; запрещены LLM-запросы, утечки Task и UI-импорты.
// CONTEXT: Публикует диагностический конверт #H-N на SessionHandoffBlackboard и безопасно переводит зависшего агента в состояние stalled.

package import Domain
package import EngineSandbox
package import Foundation
import CommonFoundation

/// Зависимости сторожевого сервиса `SquadStallWatchdog` для публикации диагностических `#H-N` и остановки хода.
package struct SquadStallWatchdogDependencies: Sendable {
    package let handoffBlackboard: SessionHandoffBlackboard
    package let eventBus: AgentEventBus?
    package let cancellationRegistry: AgentTurnCancellationRegistry
    package let recordSessionEvent: (@Sendable (AgentSessionEvent) async -> Void)?
    package let onAgentStalled: (@Sendable (_ sessionID: UUID, _ agentID: AgentInstanceID,
                                            _ envelope: HandoffEnvelope) async -> Void)?

    package init(
        handoffBlackboard: SessionHandoffBlackboard,
        eventBus: AgentEventBus? = nil,
        cancellationRegistry: AgentTurnCancellationRegistry,
        recordSessionEvent: (@Sendable (AgentSessionEvent) async -> Void)? = nil,
        onAgentStalled: (@Sendable (_ sessionID: UUID, _ agentID: AgentInstanceID, _ envelope: HandoffEnvelope) async
            -> Void)? = nil
    ) {
        self.handoffBlackboard = handoffBlackboard
        self.eventBus = eventBus
        self.cancellationRegistry = cancellationRegistry
        self.recordSessionEvent = recordSessionEvent
        self.onAgentStalled = onAgentStalled
    }
}

/// Паспорт отслеживаемого хода экземпляра агента в `SquadStallWatchdog`.
package struct SquadWatchdogTarget: Sendable, Equatable {
    package let sessionID: UUID
    package let agentID: AgentInstanceID
    package let parentAgentID: AgentInstanceID?
    package let turnSequence: Int

    package init(
        sessionID: UUID,
        agentID: AgentInstanceID,
        parentAgentID: AgentInstanceID? = nil,
        turnSequence: Int = 0
    ) {
        self.sessionID = sessionID
        self.agentID = agentID
        self.parentAgentID = parentAgentID
        self.turnSequence = max(0, turnSequence)
    }
}

/// Нативный `0`-токенный сторожевой монитор зависаний (`stallTimeout`) и деградации провайдера (`429`/`503`).
package final class SquadStallWatchdog: Sendable {
    private enum WatchdogTokens {
        static let initialActivitySequence: UInt64 = 0
        static let stallHeadlinePrefix = "[WATCHDOG_STALL_TIMEOUT] Agent "
        static let stallHeadlineSuffix = " stalled with zero progress"
        static let stallSummaryPrefix = "Native 0-token SquadStallWatchdog detected zero streaming or tool progress from '"
        static let stallSummaryDurationInfix = "' for "
        static let stallSummaryDurationSuffix =
            " ms. The stalled turn was safely interrupted to prevent hanging the parent delegation lane."
        static let stallRiskItem =
            "Stalled child turn interrupted before completion; inspect partial steps or retry with narrower scope."
        static let providerHeadlinePrefix = "[WATCHDOG_PROVIDER_DEGRADED] HTTP "
        static let providerHeadlineInfix = " on "
        static let providerSummaryPrefix = "Native 0-token SquadStallWatchdog detected upstream LLM provider degradation (HTTP "
        static let providerSummaryAgentInfix = ") while executing '"
        static let providerSummaryDetailInfix = "': "
        static let providerRiskItem =
            "Upstream LLM provider returned rate-limit or availability failure (429/503); avoid blind retry loops."
        static let rateLimitKeyword = "rate limit"
        static let quotaExhaustedKeyword = "quota exhausted"
        static let status429Pattern = "429"
        static let status502Pattern = "502"
        static let status503Pattern = "503"
        static let status504Pattern = "504"
    }

    private struct MonitorKey: Hashable, Sendable {
        let sessionID: UUID
        let agentID: AgentInstanceID
    }

    private struct ActiveMonitorEntry: Sendable {
        let tokenID: UUID
        let target: SquadWatchdogTarget
        var activitySequence: UInt64
        var hasTriggered: Bool
        var publishedEnvelope: HandoffEnvelope?
    }

    private enum MonitoredRaceOutcome<Value: Sendable>: Sendable {
        case completed(Value)
        case stalled(HandoffEnvelope)
        case watcherExited
    }

    private let dependencies: SquadStallWatchdogDependencies
    private let stallTimeout: Duration
    private let sleepProvider: @Sendable (Duration) async throws -> Void
    private let monitors = MutexBox<[MonitorKey: ActiveMonitorEntry]>([:])

    package init(
        dependencies: SquadStallWatchdogDependencies,
        stallTimeout: Duration = .seconds(SquadOrchestrationTokens.defaultWatchdogStallTimeoutSeconds),
        sleepProvider: @escaping @Sendable (Duration) async throws -> Void = { duration in
            try await Task.sleep(for: duration)
        }
    ) {
        self.dependencies = dependencies
        self.stallTimeout = stallTimeout
        self.sleepProvider = sleepProvider
    }

    /// Регистрирует пульс активности агента (токен стриминга, старт/завершение инструмента или шаг телеметрии).
    package func recordActivity(sessionID: UUID, agentID: AgentInstanceID) {
        let key = MonitorKey(sessionID: sessionID, agentID: agentID)
        monitors.withLock { map in
            guard var entry = map[key], !entry.hasTriggered else { return }
            entry.activitySequence &+= 1
            map[key] = entry
        }
    }

    /// Проверяет, отслеживается ли в данный момент активный ход указанного агента.
    package func isMonitoring(sessionID: UUID, agentID: AgentInstanceID) -> Bool {
        let key = MonitorKey(sessionID: sessionID, agentID: agentID)
        return monitors.read { map in
            map[key] != nil
        }
    }

    /// Фиксирует провайдерскую деградацию (`429` / `502` / `503` / `504`), публикует диагностический `#H-N` и переводит
    /// агента в `.stalled`.
    @discardableResult
    package func reportProviderDegradation(
        target: SquadWatchdogTarget,
        statusCode: Int,
        detail: String
    ) async -> HandoffEnvelope? {
        guard SquadOrchestrationTokens.degradedProviderHTTPStatusCodes.contains(statusCode) else {
            return nil
        }
        let key = MonitorKey(sessionID: target.sessionID, agentID: target.agentID)
        let claimDecision = monitors.withLock { map -> (shouldPublish: Bool, existing: HandoffEnvelope?) in
            guard var entry = map[key] else {
                return (true, nil)
            }
            if entry.hasTriggered {
                return (false, entry.publishedEnvelope)
            }
            entry.hasTriggered = true
            map[key] = entry
            return (true, nil)
        }
        if !claimDecision.shouldPublish {
            return claimDecision.existing
        }

        let headline = String(
            "\(WatchdogTokens.providerHeadlinePrefix)\(statusCode)\(WatchdogTokens.providerHeadlineInfix)\(target.agentID.rawValue)"
                .prefix(AgentToolTokens.handoffHeadlineMaxLength)
        )
        let summary = "\(WatchdogTokens.providerSummaryPrefix)\(statusCode)"
            + "\(WatchdogTokens.providerSummaryAgentInfix)\(target.agentID.rawValue)"
            + "\(WatchdogTokens.providerSummaryDetailInfix)\(detail)"
        return await publishDiagnosticAndTransitionStalled(
            target: target,
            tokenID: nil,
            headline: headline,
            summary: summary,
            riskItem: WatchdogTokens.providerRiskItem
        )
    }

    /// Безопасно анализирует текст ошибки рантайма (`0` токенов) и публикует диагностику при `429`/`503` деградации.
    @discardableResult
    package func inspectErrorAndReportIfDegraded(
        target: SquadWatchdogTarget,
        errorMessage: String
    ) async -> HandoffEnvelope? {
        guard let detectedCode = Self.detectDegradedHTTPStatusCode(in: errorMessage) else {
            return nil
        }
        return await reportProviderDegradation(
            target: target,
            statusCode: detectedCode,
            detail: errorMessage
        )
    }

    /// Исполняет ход агента под наблюдением структурированного сторожевого таймера без утечек фоновых задач.
    package func runMonitoredTurn<Value: Sendable>(
        target: SquadWatchdogTarget,
        operation: @escaping @Sendable () async -> Value,
        onStalledFallback: @Sendable (HandoffEnvelope) async -> Value
    ) async -> (value: Value, diagnosticEnvelope: HandoffEnvelope?) {
        let tokenID = registerMonitor(target: target)
        defer { unregisterMonitor(target: target, tokenID: tokenID) }

        let raceOutcome = await runMonitoredRace(target: target, tokenID: tokenID, operation: operation)
        let key = MonitorKey(sessionID: target.sessionID, agentID: target.agentID)
        let recordedEnvelope = monitors.read { map in
            map[key]?.tokenID == tokenID ? map[key]?.publishedEnvelope : nil
        }

        switch raceOutcome {
        case let .completed(value):
            return (value, recordedEnvelope)
        case let .stalled(envelope):
            let fallback = await onStalledFallback(envelope)
            return (fallback, envelope)
        case .watcherExited:
            if let recordedEnvelope {
                let fallback = await onStalledFallback(recordedEnvelope)
                return (fallback, recordedEnvelope)
            }
            let value = await operation()
            return (value, nil)
        }
    }

    private func registerMonitor(target: SquadWatchdogTarget) -> UUID {
        let tokenID = UUID()
        let key = MonitorKey(sessionID: target.sessionID, agentID: target.agentID)
        monitors.withLock { map in
            map[key] = ActiveMonitorEntry(
                tokenID: tokenID,
                target: target,
                activitySequence: WatchdogTokens.initialActivitySequence,
                hasTriggered: false,
                publishedEnvelope: nil
            )
        }
        return tokenID
    }

    private func unregisterMonitor(target: SquadWatchdogTarget, tokenID: UUID) {
        let key = MonitorKey(sessionID: target.sessionID, agentID: target.agentID)
        monitors.withLock { map in
            if map[key]?.tokenID == tokenID {
                _ = map.removeValue(forKey: key)
            }
        }
    }

    private func runMonitoredRace<Value: Sendable>(
        target: SquadWatchdogTarget,
        tokenID: UUID,
        operation: @escaping @Sendable () async -> Value
    ) async -> MonitoredRaceOutcome<Value> {
        await withTaskGroup(of: MonitoredRaceOutcome<Value>.self) { group in
            group.addTask {
                let result = await operation()
                return .completed(result)
            }
            group.addTask { [self] in
                if let stalledEnvelope = await self.watchInactivityLoop(target: target, tokenID: tokenID) {
                    return .stalled(stalledEnvelope)
                }
                return .watcherExited
            }

            while let next = await group.next() {
                switch next {
                case let .completed(value):
                    group.cancelAll()
                    return .completed(value)
                case let .stalled(envelope):
                    group.cancelAll()
                    return .stalled(envelope)
                case .watcherExited:
                    continue
                }
            }
            return .watcherExited
        }
    }

    /// Определяет HTTP-код провайдерской деградации (`429`, `502`, `503`, `504`) по диагностическому сообщению.
    package static func detectDegradedHTTPStatusCode(in errorMessage: String) -> Int? {
        let lower = errorMessage.lowercased()
        if containsStandaloneCode(WatchdogTokens.status429Pattern, in: lower)
            || lower.contains(WatchdogTokens.rateLimitKeyword)
            || lower.contains(WatchdogTokens.quotaExhaustedKeyword) {
            return SquadOrchestrationTokens.httpStatusTooManyRequests
        }
        if containsStandaloneCode(WatchdogTokens.status503Pattern, in: lower) {
            return SquadOrchestrationTokens.httpStatusServiceUnavailable
        }
        if containsStandaloneCode(WatchdogTokens.status502Pattern, in: lower) {
            return SquadOrchestrationTokens.httpStatusBadGateway
        }
        if containsStandaloneCode(WatchdogTokens.status504Pattern, in: lower) {
            return SquadOrchestrationTokens.httpStatusGatewayTimeout
        }
        return nil
    }

    // MARK: - Внутренний цикл ожидания активности и публикация диагностического конверта

    private func watchInactivityLoop(
        target: SquadWatchdogTarget,
        tokenID: UUID
    ) async -> HandoffEnvelope? {
        let key = MonitorKey(sessionID: target.sessionID, agentID: target.agentID)
        while !Task.isCancelled {
            let observedSequence: UInt64? = monitors.read { map in
                guard let entry = map[key], entry.tokenID == tokenID, !entry.hasTriggered else {
                    return nil
                }
                return entry.activitySequence
            }
            guard let observedSequence else {
                return nil
            }

            do {
                try await sleepProvider(stallTimeout)
            } catch {
                return nil
            }
            guard !Task.isCancelled else {
                return nil
            }

            let didStall: Bool = monitors.withLock { map in
                guard var entry = map[key],
                      entry.tokenID == tokenID,
                      !entry.hasTriggered,
                      entry.activitySequence == observedSequence else {
                    return false
                }
                entry.hasTriggered = true
                map[key] = entry
                return true
            }

            if didStall {
                let timeoutMs = Self.durationMilliseconds(stallTimeout)
                let headline = String(
                    "\(WatchdogTokens.stallHeadlinePrefix)\(target.agentID.rawValue)\(WatchdogTokens.stallHeadlineSuffix)"
                        .prefix(AgentToolTokens.handoffHeadlineMaxLength)
                )
                let summary = "\(WatchdogTokens.stallSummaryPrefix)\(target.agentID.rawValue)"
                    + "\(WatchdogTokens.stallSummaryDurationInfix)\(timeoutMs)\(WatchdogTokens.stallSummaryDurationSuffix)"
                return await publishDiagnosticAndTransitionStalled(
                    target: target,
                    tokenID: tokenID,
                    headline: headline,
                    summary: summary,
                    riskItem: WatchdogTokens.stallRiskItem
                )
            }
        }
        return nil
    }

    private func publishDiagnosticAndTransitionStalled(
        target: SquadWatchdogTarget,
        tokenID: UUID?,
        headline: String,
        summary: String,
        riskItem: String
    ) async -> HandoffEnvelope? {
        let request = HandoffPublishRequest(
            sessionID: target.sessionID,
            authorAgentID: target.agentID,
            authorRoleSlug: target.agentID.roleSlug,
            recipientAgentID: target.parentAgentID,
            status: .architecturalBlocker,
            headline: headline,
            summary: summary,
            openRisks: [riskItem],
            turnSequence: target.turnSequence
        )
        let envelope: HandoffEnvelope = if let persisted = try? await dependencies.handoffBlackboard
            .publishAndPersist(request) {
            persisted
        } else {
            dependencies.handoffBlackboard.publish(request)
        }

        let key = MonitorKey(sessionID: target.sessionID, agentID: target.agentID)
        monitors.withLock { map in
            guard var entry = map[key] else { return }
            if tokenID == nil || entry.tokenID == tokenID {
                entry.publishedEnvelope = envelope
                map[key] = entry
            }
        }

        let event = AgentSessionEvent(
            sessionID: target.sessionID,
            actorTag: target.agentID,
            payload: .handoffPublished(projection: envelope.makeChipProjection())
        )
        if let recordSessionEvent = dependencies.recordSessionEvent {
            await recordSessionEvent(event)
        } else if let eventBus = dependencies.eventBus {
            await eventBus.publish(event)
        }

        dependencies.cancellationRegistry.cancelAgent(
            sessionID: target.sessionID,
            actorTag: target.agentID
        )
        await dependencies.onAgentStalled?(target.sessionID, target.agentID, envelope)
        return envelope
    }

    private static func containsStandaloneCode(_ code: String, in text: String) -> Bool {
        var searchStart = text.startIndex
        while let range = text.range(of: code, range: searchStart ..< text.endIndex) {
            let validBefore = (range.lowerBound == text.startIndex)
                || !text[text.index(before: range.lowerBound)].isNumber
            let validAfter = (range.upperBound == text.endIndex)
                || !text[range.upperBound].isNumber
            if validBefore, validAfter {
                return true
            }
            searchStart = range.upperBound
        }
        return false
    }

    private static func durationMilliseconds(_ duration: Duration) -> Int {
        let (seconds, attoseconds) = duration.components
        let millisFromSeconds = seconds * SquadOrchestrationTokens.millisecondsPerSecond
        let millisFromAtto = attoseconds / SquadOrchestrationTokens.attosecondsPerMillisecond
        return Int(max(0, millisFromSeconds + millisFromAtto))
    }
}
