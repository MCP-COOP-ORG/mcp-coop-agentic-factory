//
//  DecisionConsultationCoordinator.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Единый Sendable-координатор консультаций consult_decision для Loop и Graph с переключением активного модуля [DEC] и мгновенной Short-Circuit эскалацией пользователю (SDD con-runtime-decisions-api AC-3, AC-4 / 100% DRY / SRP / Sendable / Zero Magic)
//

import Foundation

/// Типизированный исход выполнения инструмента `consult_decision` в `DecisionConsultationCoordinator` (`AC-4`).
nonisolated public enum DecisionConsultationOutcome: Sendable, Equatable {
    /// Калиброванные вероятности `[DEC]` требуют немедленной остановки хода и вывода вопроса пользователю без лишней итерации `[THK]`/`[MA]`.
    case shortCircuitEscalateToUser(
        escalationText: String,
        completedStep: ConversationAgentStepItem
    )
    /// Структурированный результат консультации (или мягкая ошибка валидации/сети `isError: true`) для возврата в вызывающий агентный контур.
    case toolResult(
        result: AgentToolResult,
        completedStep: ConversationAgentStepItem
    )
}

/// Единый `Sendable`-координатор вызова `consult_decision`, разделяемый между `AgentCognitiveGraphRunner` и `AgentReActLoopRunner` (`100% DRY`, `AC-4`).
///
/// **Why & How:**
/// Декодирует вложенную JSON-схему `ConsultDecisionToolArguments`, переключает индикатор активной плитки на `.decision`,
/// делегирует оценку в `CognitiveDecisionNodeRunner`, восстанавливает исходный модуль (`returnModule`) и предоставляет
/// общий помощник `applyShortCircuitEscalation` для детерминированного завершения хода при эскалации вопроса пользователю.
nonisolated public struct DecisionConsultationCoordinator: Sendable {
    private enum Tokens {
        static let malformedArgumentsMessagePrefix = "Invalid consult_decision JSON arguments: "
        static let emptyQuestionsMessage = "Invalid consult_decision call: 'questions' array must contain at least one atomic question (noul, choice, or score)."
    }

    private let decisionRunner: CognitiveDecisionNodeRunner

    public init(decisionRunner: CognitiveDecisionNodeRunner) {
        self.decisionRunner = decisionRunner
    }

    public init(decisionsExecutor: DecisionsChainExecutor) {
        self.decisionRunner = CognitiveDecisionNodeRunner(decisionsExecutor: decisionsExecutor)
    }

    /// Декодирует вызов `consult_decision`, выполняет оценку в `[DEC]` и возвращает либо сигнал `Short-Circuit` эскалации, либо `AgentToolResult`.
    public func consult(
        sessionID: UUID,
        actorTag: AgentActorTag,
        returnModule: AgentModelModuleKind,
        toolCall: AgentToolCall,
        decisionSystemPrompt: String?,
        decisionChain: [LLMModelDescriptor],
        isReadOnlyMode: Bool = false,
        onActiveModuleChanged: (@MainActor @Sendable (AgentModelModuleKind) -> Void)?,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> DecisionConsultationOutcome {
        let decodedArguments: ConsultDecisionToolArguments
        do {
            guard let jsonData = toolCall.argumentsJSON.data(using: .utf8) else {
                return await emitValidationFailure(
                    toolCall: toolCall,
                    errorMessage: "\(Tokens.malformedArgumentsMessagePrefix)\(toolCall.argumentsJSON)",
                    onStepStarted: onStepStarted,
                    onStepCompleted: onStepCompleted
                )
            }
            decodedArguments = try JSONDecoder().decode(ConsultDecisionToolArguments.self, from: jsonData)
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
            return await emitValidationFailure(
                toolCall: toolCall,
                errorMessage: "\(Tokens.malformedArgumentsMessagePrefix)\(reason)",
                onStepStarted: onStepStarted,
                onStepCompleted: onStepCompleted
            )
        }

        guard !decodedArguments.questions.isEmpty else {
            return await emitValidationFailure(
                toolCall: toolCall,
                errorMessage: Tokens.emptyQuestionsMessage,
                onStepStarted: onStepStarted,
                onStepCompleted: onStepCompleted
            )
        }

        await onActiveModuleChanged?(.decision)
        let outcome = await decisionRunner.runDecisionNode(
            sessionID: sessionID,
            actorTag: actorTag,
            arguments: decodedArguments,
            decisionSystemPrompt: decisionSystemPrompt,
            decisionChain: decisionChain,
            isReadOnlyMode: isReadOnlyMode,
            onStepStarted: onStepStarted,
            onStepCompleted: onStepCompleted,
            onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted
        )
        await onActiveModuleChanged?(returnModule)

        switch outcome {
        case let .succeeded(verdict, completedStep):
            if verdict.resolution == .escalateToUser {
                return .shortCircuitEscalateToUser(
                    escalationText: verdict.answer,
                    completedStep: completedStep
                )
            }
            let toolResult = AgentToolResult(
                toolCallID: toolCall.id,
                toolName: toolCall.toolName,
                content: verdict.answer,
                isError: false
            )
            return .toolResult(result: toolResult, completedStep: completedStep)

        case let .failed(errorMessage, failedStep):
            let errorResult = AgentToolResult(
                toolCallID: toolCall.id,
                toolName: toolCall.toolName,
                content: errorMessage,
                isError: true
            )
            return .toolResult(result: errorResult, completedStep: failedStep)
        }
    }

    /// Единый помощник `Short-Circuit` эскалации (`100% DRY` между `AgentCognitiveGraphRunner` и `AgentReActLoopRunner` — `AC-4`):
    /// транслирует вопрос в поток чата с учётом абзацного разделителя, обновляет чекпоинт хода и формирует финальный `.succeeded`.
    public static func applyShortCircuitEscalation(
        escalationText: String,
        priorAccumulatedResponse: String,
        executedSteps: [ConversationAgentStepItem],
        modifiedRelativePaths: [String],
        totalDurationMilliseconds: Int,
        onChunkEmitted: @MainActor @Sendable (String) -> Void,
        onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)?
    ) async -> AgentReActLoopOutcome {
        let emittedChunk = CognitiveNodeChainExecutor.needsParagraphSeparator(
            prior: priorAccumulatedResponse,
            addition: escalationText
        ) ? (CognitiveNodeChainExecutor.paragraphSeparator + escalationText) : escalationText
        await onChunkEmitted(emittedChunk)

        let combinedResponse = CognitiveNodeChainExecutor.combineStepTexts(
            prior: priorAccumulatedResponse,
            addition: escalationText
        )
        await onTurnCheckpointUpdated?(
            combinedResponse,
            executedSteps,
            totalDurationMilliseconds,
            !modifiedRelativePaths.isEmpty
        )
        return .succeeded(
            accumulatedResponse: combinedResponse,
            modifiedRelativePaths: modifiedRelativePaths,
            executedSteps: executedSteps,
            totalDurationMilliseconds: totalDurationMilliseconds
        )
    }

    /// Завершает ход `Loop` или `Graph` с автоматической публикацией `fallbackCompletionSummary`, если модель выполнила шаги без финального текста (`100% DRY`).
    public static func finalizeTurnOutcome(
        accumulatedResponse: String,
        modifiedRelativePaths: [String],
        executedSteps: [ConversationAgentStepItem],
        totalDurationMilliseconds: Int,
        onChunkEmitted: @MainActor @Sendable (String) -> Void,
        onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)?
    ) async -> AgentReActLoopOutcome {
        var resolvedResponse = accumulatedResponse
        if resolvedResponse.trimmedNonEmpty == nil, !executedSteps.isEmpty {
            let fallbackText = CognitiveNodeChainExecutor.fallbackCompletionSummary(
                modifiedPaths: modifiedRelativePaths,
                executedSteps: executedSteps
            )
            await onChunkEmitted(fallbackText)
            resolvedResponse = fallbackText
            await onTurnCheckpointUpdated?(
                resolvedResponse,
                executedSteps,
                totalDurationMilliseconds,
                !modifiedRelativePaths.isEmpty
            )
        }
        return .succeeded(
            accumulatedResponse: resolvedResponse,
            modifiedRelativePaths: modifiedRelativePaths,
            executedSteps: executedSteps,
            totalDurationMilliseconds: totalDurationMilliseconds
        )
    }

    /// Публикует шаг предупреждения `SlashCommandTokens.processStepReadOnlyGate` при перехвате мутирующего инструмента (`100% DRY` между `Loop` и `Graph`).
    public static func emitReadOnlyGateStep(
        toolName: String,
        detailContent: String,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?
    ) async -> ConversationAgentStepItem {
        let gateStep = ConversationAgentStepItem(
            id: UUID(),
            kind: .custom(SlashCommandTokens.processStepReadOnlyGate),
            title: "",
            targetLabel: toolName,
            durationMilliseconds: 0,
            status: .warning,
            detailContent: detailContent
        )
        await onStepStarted?(gateStep)
        await onStepCompleted?(gateStep)
        return gateStep
    }

    private func emitValidationFailure(
        toolCall: AgentToolCall,
        errorMessage: String,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?
    ) async -> DecisionConsultationOutcome {
        let failedStep = ConversationAgentStepItem.cognitiveNodeStep(
            id: UUID(),
            module: .decision,
            targetLabel: AgentCognitiveToolKind.consultDecision.rawValue,
            durationMilliseconds: 0,
            status: .failed,
            detailContent: errorMessage
        )
        await onStepStarted?(failedStep)
        await onStepCompleted?(failedStep)
        let errorResult = AgentToolResult(
            toolCallID: toolCall.id,
            toolName: toolCall.toolName,
            content: errorMessage,
            isError: true
        )
        return .toolResult(result: errorResult, completedStep: failedStep)
    }
}
