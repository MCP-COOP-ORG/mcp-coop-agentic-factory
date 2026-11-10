//
//  CognitiveDecisionNodeRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Исполнитель когнитивного узла решений [DEC]: обработка consult_decision, резолюция развилки по правилам проекта или эскалация вопроса пользователю (SDD AC-3, AC-5, AC-8 / SRP / Sendable)
//

import Foundation

/// Результат работы узла `[DEC]` при обработке `consult_decision`.
nonisolated public enum CognitiveDecisionNodeOutcome: Sendable, Equatable {
    case succeeded(
        verdict: ConsultDecisionVerdict,
        promptText: String,
        rawResponseText: String,
        completedStep: ConversationAgentStepItem
    )
    case failed(errorMessage: String, failedStep: ConversationAgentStepItem)
}

/// Специализированный раннер когнитивного узла `[DEC]` (`SDD AC-3`).
/// Работает в изолированной ветке памяти `.decision`, не вызывая файловых инструментов,
/// и возвращает либо внутреннее архитектурное решение (`RESOLVED`), либо сигнал остановки для вопроса пользователю (`ESCALATE_TO_USER`).
nonisolated public struct CognitiveDecisionNodeRunner: Sendable {
    private let chainExecutor: CognitiveNodeChainExecutor

    public init(chainExecutor: CognitiveNodeChainExecutor) {
        self.chainExecutor = chainExecutor
    }

    /// Выполняет консультацию в узле `[DEC]` с отображением шага `.cognitiveNode(.decision)` в таймлайне чата.
    public func runDecisionNode(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag,
        arguments: ConsultDecisionToolArguments,
        priorDecisionHistory: [LLMChatMessage],
        decisionSystemPrompt: String?,
        decisionChain: [LLMModelDescriptor],
        contextGraph: ContextGraphSnapshot = .empty,
        branchIsolatedSavedTokens: Int = 0,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> CognitiveDecisionNodeOutcome {
        let promptText = CognitiveBranchContextStore.formatDecisionPrompt(from: arguments)
        var branchMessages = priorDecisionHistory
        branchMessages.append(LLMChatMessage(role: .user, content: promptText))

        let stepID = UUID()
        let stepTarget = String(arguments.question.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
        let runningStep = ConversationAgentStepItem.cognitiveNodeStep(
            id: stepID,
            module: .decision,
            targetLabel: stepTarget,
            status: .running,
            detailContent: promptText
        )
        await onStepStarted?(runningStep)

        let nodeClock = ContinuousClock()
        let startTime = nodeClock.now

        let stepOutcome = await chainExecutor.executeStepWithFallback(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: .decision,
            chain: decisionChain,
            messages: branchMessages,
            systemPrompt: decisionSystemPrompt,
            tools: [],
            contextGraph: contextGraph,
            branchIsolatedSavedTokens: branchIsolatedSavedTokens,
            emitChunksToChat: false,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted
        )

        let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: nodeClock)

        switch stepOutcome {
        case let .failure(errorMessage):
            let failedStep = ConversationAgentStepItem.cognitiveNodeStep(
                id: stepID,
                module: .decision,
                targetLabel: stepTarget,
                durationMilliseconds: durationMs,
                status: .failed,
                detailContent: errorMessage
            )
            await onStepCompleted?(failedStep)
            return .failed(errorMessage: errorMessage, failedStep: failedStep)

        case let .success(rawText, _):
            let verdict = CognitiveBranchContextStore.parseDecisionVerdict(from: rawText)
            let completedStep = ConversationAgentStepItem.cognitiveNodeStep(
                id: stepID,
                module: .decision,
                targetLabel: stepTarget,
                durationMilliseconds: durationMs,
                status: verdict.resolution == .escalateToUser ? .warning : .succeeded,
                detailContent: "\(promptText)\(AgentToolTokens.cognitiveStepDetailSeparator)\(rawText)"
            )
            await onStepCompleted?(completedStep)
            return .succeeded(
                verdict: verdict,
                promptText: promptText,
                rawResponseText: rawText,
                completedStep: completedStep
            )
        }
    }
}
