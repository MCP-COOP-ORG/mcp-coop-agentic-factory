// ABOUTME: EngineRuntime/LLM/LLMModelFailoverChainRunner+Models.swift
// ROLE: Модели контекста попытки, результата, ошибок и отчётов CognitiveStepTelemetryReport для цепочки фолбэка LLM.
// BOUNDARIES: Запрещены MainActor, AppStrings, сетевые вызовы и бизнес-логика ротации моделей.
// CONTEXT: Вспомогательные типы данных для LLMModelFailoverChainRunner в модуле EngineRuntime (LLM).

package import Domain
import CommonFoundation
import Foundation

/// Атомарный отчёт телеметрии одного завершённого обращения к LLM (общий контракт между `DecisionsChainExecutor` и
/// `CognitiveNodeChainExecutor`).
package struct CognitiveStepTelemetryReport: Sendable, Equatable {
    package let actorTag: AgentActorTag
    package let moduleKind: AgentModelModuleKind
    package let providerKind: String
    package let modelID: String
    package let modelDisplayName: String
    package let usage: LLMTokenUsage
    package let systemPromptTokens: Int
    package let declaredToolCount: Int
    package let toolCallsEmittedCount: Int
    package let ttftMilliseconds: Int
    package let durationMilliseconds: Int
    package let finishStatus: AgentTelemetryStepFinishStatus
    package let cacheAnalytics: AgentStepCacheAnalytics
    package let toolExecutionDurationMilliseconds: Int?
    package let toolFailuresCount: Int?
    // swiftlint:disable:next discouraged_optional_boolean
    package let wasFailoverAttempt: Bool?

    package init(
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind,
        providerKind: String,
        modelID: String,
        modelDisplayName: String,
        usage: LLMTokenUsage,
        systemPromptTokens: Int,
        declaredToolCount: Int,
        toolCallsEmittedCount: Int,
        ttftMilliseconds: Int,
        durationMilliseconds: Int,
        finishStatus: AgentTelemetryStepFinishStatus,
        cacheAnalytics: AgentStepCacheAnalytics = .zero,
        toolExecutionDurationMilliseconds: Int? = nil,
        toolFailuresCount: Int? = nil,
        // swiftlint:disable:next discouraged_optional_boolean
        wasFailoverAttempt: Bool? = nil
    ) {
        let clamp: (Int) -> Int = { max(0, $0) }
        self.actorTag = actorTag
        self.moduleKind = moduleKind
        self.providerKind = providerKind
        self.modelID = modelID
        self.modelDisplayName = modelDisplayName
        self.usage = usage
        self.systemPromptTokens = clamp(systemPromptTokens)
        self.declaredToolCount = clamp(declaredToolCount)
        self.toolCallsEmittedCount = clamp(toolCallsEmittedCount)
        self.ttftMilliseconds = clamp(ttftMilliseconds)
        self.durationMilliseconds = clamp(durationMilliseconds)
        self.finishStatus = finishStatus
        self.cacheAnalytics = cacheAnalytics
        self.toolExecutionDurationMilliseconds = toolExecutionDurationMilliseconds.map(clamp)
        self.toolFailuresCount = toolFailuresCount.map(clamp)
        self.wasFailoverAttempt = wasFailoverAttempt
    }
}

/// Контекст одной попытки обращения к конкретной модели внутри `LLMModelFailoverChainRunner`.
package struct LLMChainAttemptContext: Sendable {
    package let model: LLMModelDescriptor
    package let didFallback: Bool
    package let cooldownRetryAttempt: Int
    package let stepStartTime: ContinuousClock.Instant
    private let clock: ContinuousClock

    package init(
        model: LLMModelDescriptor,
        modelIndex: Int,
        cooldownRetryAttempt: Int,
        stepStartTime: ContinuousClock.Instant,
        clock: ContinuousClock = ContinuousClock()
    ) {
        self.model = model
        self.didFallback = modelIndex > 0
        self.cooldownRetryAttempt = cooldownRetryAttempt
        self.stepStartTime = stepStartTime
        self.clock = clock
    }

    package func elapsedMilliseconds() -> Int {
        LLMModelFailoverChainRunner.elapsedMilliseconds(from: stepStartTime, using: clock)
    }
}

/// Успешный результат одной попытки обращения к модели внутри `LLMModelFailoverChainRunner`.
package struct LLMChainAttemptSuccess<Value: Sendable>: Sendable {
    package let value: Value
    package let usage: LLMTokenUsage
    package let telemetryReport: CognitiveStepTelemetryReport?

    package init(
        value: Value,
        usage: LLMTokenUsage,
        telemetryReport: CognitiveStepTelemetryReport? = nil
    ) {
        self.value = value
        self.usage = usage
        self.telemetryReport = telemetryReport
    }
}

/// Контекст ошибки попытки обращения к модели (для частичного сброса стрима или финальной телеметрии).
package struct LLMChainFailureContext: Sendable {
    package let model: LLMModelDescriptor
    package let didFallback: Bool
    package let durationMilliseconds: Int
    package let isCancelled: Bool

    package init(
        model: LLMModelDescriptor,
        modelIndex: Int,
        durationMilliseconds: Int,
        reason: String,
        isCancelled: Bool,
        willRetryOrFallback: Bool
    ) {
        _ = reason
        _ = willRetryOrFallback
        self.model = model
        self.didFallback = modelIndex > 0
        self.durationMilliseconds = max(0, durationMilliseconds)
        self.isCancelled = isCancelled
    }
}

/// Обобщённый итог прохождения цепочки моделей `LLMModelFailoverChainRunner`.
package enum LLMChainExecutionOutcome<Value: Sendable>: Sendable {
    case success(
        value: Value,
        model: LLMModelDescriptor,
        durationMilliseconds: Int,
        didFallback: Bool
    )
    case failure(
        errorMessage: String,
        isCancelled: Bool
    )
}

package extension LLMModelFailoverChainRunner {
    /// Проверяет, вызвана ли ошибка отменой Swift Concurrency `Task` или `URLSession`.
    static func isCancellationError(_ error: any Error) -> Bool {
        if error is CancellationError {
            return true
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return true
        }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }

    /// Вычисляет прошедшее время в миллисекундах по монотонным часам `ContinuousClock`.
    static func elapsedMilliseconds(
        from start: ContinuousClock.Instant,
        using clock: ContinuousClock = ContinuousClock()
    ) -> Int {
        let elapsed = clock.now - start
        let ms = elapsed.components.seconds * SharedUnitTokens.millisecondsPerSecondInt64
            + elapsed.components.attoseconds / SharedUnitTokens.attosecondsPerMillisecond
        return max(0, Int(ms))
    }

    /// Формирует человекочитаемое техническое описание произвольной ошибки без локализации через UI.
    static func describeError(_ error: any Error) -> String {
        if let localized = (error as? any LocalizedError)?.errorDescription, !localized.isEmpty {
            return localized
        }
        return String(describing: error)
    }

    internal static func isLocalPreflightFailure(_ error: any Error) -> Bool {
        guard let runtimeError = error as? LLMRuntimeError else { return false }
        switch runtimeError {
        case .missingAPIKey, .invalidEndpoint:
            return true
        case .noModelConfigured, .authenticationFailed, .rateLimitedOrQuotaExhausted, .serverError, .networkFailure:
            return false
        }
    }

    internal static func emitLog(
        level: AgentLogLevel,
        actorTag: AgentActorTag,
        code: RuntimeDiagnosticCode,
        details: String? = nil,
        onLogEmitted: (@Sendable (AgentRuntimeLogRecord) async -> Void)?
    ) async {
        guard let onLogEmitted else { return }
        let activityLogger = AgentActivityLogger()
        let record: AgentRuntimeLogRecord = if level == .error {
            activityLogger.makeLLMFailureRecord(
                actorTag: actorTag,
                code: code,
                technicalDetails: details
            )
        } else {
            activityLogger.makeLLMResilienceRecord(
                actorTag: actorTag,
                code: code,
                details: details
            )
        }
        await onLogEmitted(record)
    }
}
