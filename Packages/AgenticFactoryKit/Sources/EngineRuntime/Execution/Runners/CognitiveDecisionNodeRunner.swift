// ABOUTME: EngineRuntime/Execution/Runners/CognitiveDecisionNodeRunner.swift
// ROLE: Безконтекстный исполнитель узла решений Decide поверх Decisions API с авто-инъекцией can_resolve_without_user и калиброванным вердиктом.
// BOUNDARIES: Nonisolated-структура; запрещено накапливать историю чата, вызывать генеративные стриминговые модели и добавлять UI-зависимости (@MainActor, AppStrings).
// CONTEXT: Вызывается DecisionConsultationCoordinator поверх DecisionsChainExecutor для детерминированной оценки неоднозначностей.

package import Domain
import Foundation

/// Результат работы негенеративного узла `Decide` при обработке `consult_decision`.
enum CognitiveDecisionNodeOutcome: Sendable, Equatable {
    case succeeded(
        verdict: ConsultDecisionVerdict,
        completedStep: ConversationAgentStepItem
    )
    case failed(errorMessage: String, failedStep: ConversationAgentStepItem)
}

/// Типизированные промпт-инструкции системных вопросов `CognitiveDecisionNodeRunner` (`Zero-Hardcode`).
enum CognitiveDecisionNodeTokens: Sendable {
    static let systemCanResolveInstructions = "The provided context and project rules contain enough unambiguous information to resolve all requested questions without asking the human user."
}

/// Специализированный раннер когнитивного узла `Decide` поверх `DecisionsChainExecutor`.
/// Выполняет `100%` безконтекстную оценку вопросов (`0` истории чата, `0` выходных токенов), автоматически добавляя
/// системный `noul`-индикатор `can_resolve_without_user`, и возвращает либо `RESOLVED`, либо `ESCALATE_TO_USER`.
struct CognitiveDecisionNodeRunner: Sendable {
    private let decisionsExecutor: DecisionsChainExecutor

    init(decisionsExecutor: DecisionsChainExecutor) {
        self.decisionsExecutor = decisionsExecutor
    }

    struct Callbacks: Sendable {
        let onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
        let onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)?
    }

    private struct DecisionStepMetadata {
        let stepID: UUID
        let stepTarget: String
        let detailPrompt: String
        let fallbackDurationMs: Int
    }

    /// Выполняет безконтекстную консультацию в узле `Decide` с публикацией шага `.cognitiveNode(.decision)` в
    /// таймлайне.
    func runDecisionNode(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag,
        arguments: ConsultDecisionToolArguments,
        decisionSystemPrompt: String?,
        decisionChain: [LLMModelDescriptor],
        isReadOnlyMode: Bool = false,
        callbacks: Callbacks
    ) async -> CognitiveDecisionNodeOutcome {
        var effectiveQuestions = arguments.questions
        if effectiveQuestions[DecisionsAPITokens.systemCanResolveQuestionKey] == nil {
            effectiveQuestions[DecisionsAPITokens.systemCanResolveQuestionKey] = .noul(
                instructions: CognitiveDecisionNodeTokens.systemCanResolveInstructions
            )
        }

        let inputText = CognitiveBranchContextStore.formatDecisionInputState(
            decisionSystemPrompt: decisionSystemPrompt,
            arguments: arguments,
            isReadOnlyMode: isReadOnlyMode
        )
        let (stepTarget, detailPrompt) = CognitiveBranchContextStore.formatDecisionTimelineSummary(from: arguments)

        let stepID = UUID()
        let runningStep = ConversationAgentStepItem.makeCognitiveNodeStep(
            id: stepID,
            module: .decision,
            targetLabel: stepTarget,
            status: .running,
            detailContent: detailPrompt
        )
        await callbacks.onStepStarted?(runningStep)

        let nodeClock = ContinuousClock()
        let startTime = nodeClock.now

        let evaluationOutcome = await decisionsExecutor.evaluateWithFallback(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: .decision,
            chain: decisionChain,
            inputText: inputText,
            questions: effectiveQuestions,
            onLogEmitted: callbacks.onLogEmitted,
            onStepTelemetryEmitted: callbacks.onStepTelemetryEmitted
        )

        let fallbackDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: nodeClock)
        return await finalizeDecisionOutcome(
            evaluationOutcome,
            metadata: DecisionStepMetadata(
                stepID: stepID,
                stepTarget: stepTarget,
                detailPrompt: detailPrompt,
                fallbackDurationMs: fallbackDurationMs
            ),
            arguments: arguments,
            onStepCompleted: callbacks.onStepCompleted
        )
    }

    private func finalizeDecisionOutcome(
        _ evaluationOutcome: DecisionsChainEvaluationOutcome,
        metadata: DecisionStepMetadata,
        arguments: ConsultDecisionToolArguments,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
    ) async -> CognitiveDecisionNodeOutcome {
        switch evaluationOutcome {
        case let .failure(errorMessage):
            let failedStep = ConversationAgentStepItem.makeCognitiveNodeStep(
                id: metadata.stepID,
                module: .decision,
                targetLabel: metadata.stepTarget,
                durationMilliseconds: metadata.fallbackDurationMs,
                status: .failed,
                detailContent: errorMessage
            )
            await onStepCompleted?(failedStep)
            return .failed(errorMessage: errorMessage, failedStep: failedStep)

        case let .success(response, _, durationMilliseconds):
            let verdict = CognitiveBranchContextStore.evaluateAndFormatDecisionVerdict(
                arguments: arguments,
                response: response
            )
            let resolvedDuration = max(durationMilliseconds, metadata.fallbackDurationMs)
            let completedStep = ConversationAgentStepItem.makeCognitiveNodeStep(
                id: metadata.stepID,
                module: .decision,
                targetLabel: metadata.stepTarget,
                durationMilliseconds: resolvedDuration,
                status: verdict.resolution == .escalateToUser ? .warning : .succeeded,
                detailContent: "\(metadata.detailPrompt)\(AgentToolTokens.cognitiveStepDetailSeparator)\(verdict.answer)"
            )
            await onStepCompleted?(completedStep)
            return .succeeded(
                verdict: verdict,
                completedStep: completedStep
            )
        }
    }
}
