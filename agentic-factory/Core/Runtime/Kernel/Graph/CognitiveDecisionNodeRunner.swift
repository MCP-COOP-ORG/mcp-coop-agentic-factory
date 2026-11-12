//
//  CognitiveDecisionNodeRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Безконтекстный исполнитель когнитивного узла решений [DEC] поверх негенеративного Decisions API: авто-инъекция can_resolve_without_user и резолюция или Short-Circuit эскалация (SDD con-runtime-decisions-api AC-2, AC-3, AC-4 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Результат работы негенеративного узла `[DEC]` при обработке `consult_decision` (`AC-3`, `AC-4`).
nonisolated public enum CognitiveDecisionNodeOutcome: Sendable, Equatable {
    case succeeded(
        verdict: ConsultDecisionVerdict,
        completedStep: ConversationAgentStepItem
    )
    case failed(errorMessage: String, failedStep: ConversationAgentStepItem)
}

/// Специализированный раннер когнитивного узла `[DEC]` поверх `DecisionsChainExecutor` (`SDD con-runtime-decisions-api AC-2..AC-4`).
/// Выполняет 100% безконтекстную оценку вопросов (`0` истории чата, `0` выходных токенов), автоматически добавляя системный `noul`-индикатор
/// `can_resolve_without_user`, и возвращает либо калиброванное резюме (`RESOLVED`), либо сигнал `Short-Circuit` эскалации пользователю (`ESCALATE_TO_USER`).
nonisolated public struct CognitiveDecisionNodeRunner: Sendable {
    private enum Tokens {
        static let systemCanResolveInstructions = "The provided context and project rules contain enough unambiguous information to resolve all requested questions without asking the human user."
    }

    private let decisionsExecutor: DecisionsChainExecutor

    public init(decisionsExecutor: DecisionsChainExecutor) {
        self.decisionsExecutor = decisionsExecutor
    }

    /// Выполняет безконтекстную консультацию в узле `[DEC]` с публикацией шага `.cognitiveNode(.decision)` в таймлайне чата.
    public func runDecisionNode(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag,
        arguments: ConsultDecisionToolArguments,
        decisionSystemPrompt: String?,
        decisionChain: [LLMModelDescriptor],
        isReadOnlyMode: Bool = false,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> CognitiveDecisionNodeOutcome {
        var effectiveQuestions = arguments.questions
        if effectiveQuestions[DecisionsAPITokens.systemCanResolveQuestionKey] == nil {
            effectiveQuestions[DecisionsAPITokens.systemCanResolveQuestionKey] = .noul(
                instructions: Tokens.systemCanResolveInstructions
            )
        }

        let inputText = CognitiveBranchContextStore.formatDecisionInputState(
            decisionSystemPrompt: decisionSystemPrompt,
            arguments: arguments,
            isReadOnlyMode: isReadOnlyMode
        )
        let (stepTarget, detailPrompt) = CognitiveBranchContextStore.formatDecisionTimelineSummary(from: arguments)

        let stepID = UUID()
        let runningStep = ConversationAgentStepItem.cognitiveNodeStep(
            id: stepID,
            module: .decision,
            targetLabel: stepTarget,
            status: .running,
            detailContent: detailPrompt
        )
        await onStepStarted?(runningStep)

        let nodeClock = ContinuousClock()
        let startTime = nodeClock.now

        let evaluationOutcome = await decisionsExecutor.evaluateWithFallback(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: .decision,
            chain: decisionChain,
            inputText: inputText,
            questions: effectiveQuestions,
            onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted
        )

        let fallbackDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: nodeClock)

        switch evaluationOutcome {
        case let .failure(errorMessage):
            let failedStep = ConversationAgentStepItem.cognitiveNodeStep(
                id: stepID,
                module: .decision,
                targetLabel: stepTarget,
                durationMilliseconds: fallbackDurationMs,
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
            let resolvedDuration = max(durationMilliseconds, fallbackDurationMs)
            let completedStep = ConversationAgentStepItem.cognitiveNodeStep(
                id: stepID,
                module: .decision,
                targetLabel: stepTarget,
                durationMilliseconds: resolvedDuration,
                status: verdict.resolution == .escalateToUser ? .warning : .succeeded,
                detailContent: "\(detailPrompt)\(AgentToolTokens.cognitiveStepDetailSeparator)\(verdict.answer)"
            )
            await onStepCompleted?(completedStep)
            return .succeeded(
                verdict: verdict,
                completedStep: completedStep
            )
        }
    }
}
