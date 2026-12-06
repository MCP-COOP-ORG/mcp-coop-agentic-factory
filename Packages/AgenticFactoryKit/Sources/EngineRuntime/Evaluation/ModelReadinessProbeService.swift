// ABOUTME: EngineRuntime/Evaluation/ModelReadinessProbeService.swift
// ROLE: Сервис асинхронной проверки готовности LLM-модели (THK/DEC/EXC) перед сохранением в каталог.
// BOUNDARIES: Nonisolated stateless Sendable-сервис; запрещены SwiftUI/AppKit, прямой URLSession и утечки API-ключей в диагностику.
// CONTEXT: Оркестрирует шаги ModelReadinessProbeStepKind поверх LLMStreamingClientProtocol, LLMDecisionsClientProtocol и LLMKeychainStoring.

package import Domain
import Foundation

/// Асинхронный сервис проверки готовности LLM-модели к работе в назначенной когнитивной роли.
package struct ModelReadinessProbeService: Sendable {
    private struct StepTimeoutError: Error {}

    struct StepExecutionOutcome: Sendable {
        let status: ModelReadinessProbeStepStatus
        let failureCode: ModelReadinessProbeFailureCode?
        let diagnosticDetail: String?
    }

    private struct ProbeExecutionContext: Sendable {
        let model: LLMModelDescriptor
        let apiKey: String
        let timeoutSeconds: Double
        let stepKinds: [ModelReadinessProbeStepKind]
    }

    let streamingClient: any LLMStreamingClientProtocol
    let decisionsClient: any LLMDecisionsClientProtocol
    private let keychainStore: any LLMKeychainStoring
    private let timeoutSleep: @Sendable (Duration) async throws -> Void

    package init(
        streamingClient: any LLMStreamingClientProtocol,
        decisionsClient: any LLMDecisionsClientProtocol,
        keychainStore: any LLMKeychainStoring,
        timeoutSleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.streamingClient = streamingClient
        self.decisionsClient = decisionsClient
        self.keychainStore = keychainStore
        self.timeoutSleep = timeoutSleep
    }

    /// Выполняет последовательность role-specific проверок готовности модели и возвращает агрегированный паспорт.
    package func runProbe(
        _ request: ModelReadinessProbeRequest,
        onProgress: @escaping @Sendable (ModelReadinessProbeProgress) async -> Void
    ) async -> ModelReadinessPassport {
        let role = request.model.recommendedTag
        let stepKinds = ModelReadinessProbeStepKind.steps(for: role)
        var stepResults = stepKinds.map { ModelReadinessProbeStepResult(kind: $0, status: .pending) }
        await onProgress(ModelReadinessProbeProgress(role: role, steps: stepResults))

        guard let resolvedAPIKey = resolveAPIKey(for: request) else {
            return await finishWithImmediateFailure(
                role: role,
                stepKinds: stepKinds,
                failureCode: .missingAPIKey,
                detail: ModelReadinessProbeCatalog.EndpointTokens.missingAPIKeyDetail,
                onProgress: onProgress
            )
        }

        let context = ProbeExecutionContext(
            model: request.model,
            apiKey: resolvedAPIKey,
            timeoutSeconds: ModelReadinessProbeCatalog.clampedTimeoutSeconds(request.timeoutSeconds),
            stepKinds: stepKinds
        )
        await executeOrderedSteps(
            context: context,
            stepResults: &stepResults,
            onProgress: onProgress
        )

        let passport = ModelReadinessPassport.aggregate(role: role, steps: stepResults)
        await onProgress(
            ModelReadinessProbeProgress(
                role: role,
                steps: stepResults,
                isCompleted: true,
                passport: passport
            )
        )
        return passport
    }

    // MARK: - Разрешение ключа и координация шагов

    private func executeOrderedSteps(
        context: ProbeExecutionContext,
        stepResults: inout [ModelReadinessProbeStepResult],
        onProgress: @escaping @Sendable (ModelReadinessProbeProgress) async -> Void
    ) async {
        let role = context.model.recommendedTag
        for index in context.stepKinds.indices {
            if Task.isCancelled {
                markRemainingSteps(
                    &stepResults,
                    from: index,
                    failureCode: .cancelled,
                    detail: ModelReadinessProbeCatalog.EndpointTokens.cancelledDetail
                )
                break
            }

            let stepKind = context.stepKinds[index]
            stepResults[index] = ModelReadinessProbeStepResult(kind: stepKind, status: .running)
            await onProgress(ModelReadinessProbeProgress(role: role, steps: stepResults))

            let result = await executeStep(
                stepKind,
                model: context.model,
                apiKey: context.apiKey,
                timeoutSeconds: context.timeoutSeconds
            )
            stepResults[index] = result

            if stepKind == .connectivity, result.status == .failed {
                let shortCircuitCode = result.failureCode ?? .networkError
                markRemainingSteps(
                    &stepResults,
                    from: index + 1,
                    failureCode: shortCircuitCode,
                    detail: ModelReadinessProbeCatalog.EndpointTokens.connectivityAbortedDetail
                )
                break
            }
            await onProgress(ModelReadinessProbeProgress(role: role, steps: stepResults))
        }
    }

    private func resolveAPIKey(for request: ModelReadinessProbeRequest) -> String? {
        if let overrideKey = request.apiKeyOverride?.trimmedNonEmpty {
            return overrideKey
        }
        if let storedKey = (try? keychainStore.loadAPIKey(forModelID: request.model.id))?.trimmedNonEmpty {
            return storedKey
        }
        if ModelReadinessProbeCatalog.isLocalProvider(request.model.provider) {
            return ModelReadinessProbeCatalog.EndpointTokens.localPlaceholderAPIKey
        }
        return nil
    }

    private func finishWithImmediateFailure(
        role: AgentModelModuleKind,
        stepKinds: [ModelReadinessProbeStepKind],
        failureCode: ModelReadinessProbeFailureCode,
        detail: String,
        onProgress: @escaping @Sendable (ModelReadinessProbeProgress) async -> Void
    ) async -> ModelReadinessPassport {
        let failedSteps = stepKinds.enumerated().map { index, kind in
            ModelReadinessProbeStepResult(
                kind: kind,
                status: .failed,
                failureCode: failureCode,
                diagnosticDetail: index == 0
                    ? detail
                    : ModelReadinessProbeCatalog.EndpointTokens.connectivityAbortedDetail
            )
        }
        let passport = ModelReadinessPassport.aggregate(role: role, steps: failedSteps)
        await onProgress(
            ModelReadinessProbeProgress(
                role: role,
                steps: failedSteps,
                isCompleted: true,
                passport: passport
            )
        )
        return passport
    }

    private func markRemainingSteps(
        _ results: inout [ModelReadinessProbeStepResult],
        from startIndex: Int,
        failureCode: ModelReadinessProbeFailureCode,
        detail: String
    ) {
        guard startIndex < results.count else { return }
        for idx in startIndex ..< results.count {
            results[idx] = ModelReadinessProbeStepResult(
                kind: results[idx].kind,
                status: .failed,
                failureCode: failureCode,
                diagnosticDetail: detail
            )
        }
    }

    private func executeStep(
        _ kind: ModelReadinessProbeStepKind,
        model: LLMModelDescriptor,
        apiKey: String,
        timeoutSeconds: Double
    ) async -> ModelReadinessProbeStepResult {
        let clock = ContinuousClock()
        let start = clock.now
        do {
            let outcome = try await runWithTimeout(seconds: timeoutSeconds) {
                try await performStep(kind, model: model, apiKey: apiKey)
            }
            try Task.checkCancellation()
            let elapsedMs = LLMModelFailoverChainRunner.elapsedMilliseconds(from: start, using: clock)
            return ModelReadinessProbeStepResult(
                kind: kind,
                status: outcome.status,
                latencyMs: elapsedMs,
                failureCode: outcome.failureCode,
                diagnosticDetail: outcome.diagnosticDetail
            )
        } catch is StepTimeoutError {
            let elapsedMs = LLMModelFailoverChainRunner.elapsedMilliseconds(from: start, using: clock)
            return ModelReadinessProbeStepResult(
                kind: kind,
                status: .failed,
                latencyMs: elapsedMs,
                failureCode: .timeout,
                diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.timeoutDetail
            )
        } catch {
            let elapsedMs = LLMModelFailoverChainRunner.elapsedMilliseconds(from: start, using: clock)
            let code = ModelReadinessProbeCatalog.mapErrorToFailureCode(error)
            let rawDetail = code == .cancelled
                ? ModelReadinessProbeCatalog.EndpointTokens.cancelledDetail
                : LLMModelFailoverChainRunner.describeError(error)
            return ModelReadinessProbeStepResult(
                kind: kind,
                status: .failed,
                latencyMs: elapsedMs,
                failureCode: code,
                diagnosticDetail: ModelReadinessProbeCatalog.sanitizeDiagnostic(rawDetail, apiKey: apiKey)
            )
        }
    }

    private func runWithTimeout<T: Sendable>(
        seconds: Double,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try Task.checkCancellation()
        let sleepClosure = timeoutSleep
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await sleepClosure(.seconds(seconds))
                throw StepTimeoutError()
            }
            guard let first = try await group.next() else {
                throw CancellationError()
            }
            group.cancelAll()
            return first
        }
    }
}
