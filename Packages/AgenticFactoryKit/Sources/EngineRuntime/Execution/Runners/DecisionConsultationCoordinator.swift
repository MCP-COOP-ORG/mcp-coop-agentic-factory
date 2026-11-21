// ABOUTME: EngineRuntime/Execution/Runners/DecisionConsultationCoordinator.swift
// ROLE: Единый Sendable-координатор consult_decision для Loop и Graph с переключением активного модуля [DEC] и Short-Circuit эскалацией пользователю.
// BOUNDARIES: Запрещено дублировать логику калибровки вероятностей [DEC] или привязывать колбэки к @MainActor и AppStrings.
// CONTEXT: Модуль EngineRuntime (Execution) пакета AgenticFactoryKit.

package import Domain
import Foundation

/// Типизированный исход выполнения инструмента `consult_decision` в `DecisionConsultationCoordinator`.
enum DecisionConsultationOutcome: Sendable, Equatable {
    /// Калиброванные вероятности `[DEC]` требуют немедленной остановки хода и вывода вопроса пользователю без лишней
    /// итерации `[THK]`/`[MA]`.
    case shortCircuitEscalateToUser(
        escalationText: String,
        completedStep: ConversationAgentStepItem
    )
    /// Структурированный результат консультации (или мягкая ошибка валидации/сети `isError: true`) для возврата в
    /// вызывающий контур.
    case toolResult(
        result: AgentToolResult,
        completedStep: ConversationAgentStepItem
    )
}

/// Типизированные сообщения валидации `DecisionConsultationCoordinator` (`Zero-Hardcode`).
enum DecisionConsultationTokens: Sendable {
    static let malformedArgumentsMessagePrefix = "Invalid consult_decision JSON arguments: "
    static let emptyQuestionsMessage = "Invalid consult_decision call: 'questions' array must contain at least one atomic question (noul, choice, or score)."
    static let emptyGateStepTitle = ""
}

/// Единый `Sendable`-координатор вызова `consult_decision`, разделяемый между `AgentCognitiveGraphRunner` и
/// `AgentReActLoopRunner` (`100% DRY`).
struct DecisionConsultationCoordinator: Sendable {
    private let decisionRunner: CognitiveDecisionNodeRunner

    init(decisionRunner: CognitiveDecisionNodeRunner) {
        self.decisionRunner = decisionRunner
    }

    init(decisionsExecutor: DecisionsChainExecutor) {
        self.decisionRunner = CognitiveDecisionNodeRunner(decisionsExecutor: decisionsExecutor)
    }

    /// Декодирует вызов `consult_decision`, выполняет оценку в `[DEC]` и возвращает либо сигнал `Short-Circuit`
    /// эскалации, либо `AgentToolResult`.
    // swiftlint:disable:next function_parameter_count
    func consult(
        sessionID: UUID,
        actorTag: AgentActorTag,
        returnModule: AgentModelModuleKind,
        toolCall: AgentToolCall,
        decisionSystemPrompt: String?,
        decisionChain: [LLMModelDescriptor],
        isReadOnlyMode: Bool = false,
        onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)?,
        onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> DecisionConsultationOutcome {
        let decodedArguments: ConsultDecisionToolArguments
        switch decodeConsultArguments(for: toolCall) {
        case let .success(args):
            decodedArguments = args
        case let .failure(errorOutcome):
            await onStepStarted?(errorOutcome.completedStep)
            await onStepCompleted?(errorOutcome.completedStep)
            return .toolResult(result: errorOutcome.result, completedStep: errorOutcome.completedStep)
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

    /// Единый помощник `Short-Circuit` эскалации (`100% DRY` между `AgentCognitiveGraphRunner` и
    /// `AgentReActLoopRunner`):
    /// транслирует вопрос в поток с абзацным разделителем, обновляет чекпоинт хода и завершает ход как `.succeeded`.
    // swiftlint:disable:next function_parameter_count
    static func applyShortCircuitEscalation(
        escalationText: String,
        priorAccumulatedResponse: String,
        executedSteps: [ConversationAgentStepItem],
        modifiedRelativePaths: [String],
        totalDurationMilliseconds: Int,
        onChunkEmitted: @Sendable (String) async -> Void,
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

    /// Завершает ход `Loop` или `Graph` с автоматической публикацией `fallbackCompletionSummary`, если модель выполнила
    /// шаги без финального текста.
    static func finalizeTurnOutcome(
        accumulatedResponse: String,
        modifiedRelativePaths: [String],
        executedSteps: [ConversationAgentStepItem],
        totalDurationMilliseconds: Int,
        onChunkEmitted: @Sendable (String) async -> Void,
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

    /// Публикует шаг предупреждения `SlashCommandTokens.processStepReadOnlyGate` при перехвате мутирующего инструмента
    /// (`100% DRY`).
    static func emitReadOnlyGateStep(
        toolName: String,
        detailContent: String,
        onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
    ) async -> ConversationAgentStepItem {
        let gateStep = ConversationAgentStepItem(
            id: UUID(),
            kind: .custom(SlashCommandTokens.processStepReadOnlyGate),
            title: DecisionConsultationTokens.emptyGateStepTitle,
            targetLabel: toolName,
            durationMilliseconds: 0,
            status: .warning,
            detailContent: detailContent
        )
        await onStepStarted?(gateStep)
        await onStepCompleted?(gateStep)
        return gateStep
    }

    private struct DecodeFailure: Error {
        let result: AgentToolResult
        let completedStep: ConversationAgentStepItem
    }

    private func decodeConsultArguments(
        for toolCall: AgentToolCall
    ) -> Result<ConsultDecisionToolArguments, DecodeFailure> {
        let decoded: ConsultDecisionToolArguments
        do {
            guard let jsonData = toolCall.argumentsJSON.data(using: .utf8) else {
                return .failure(makeValidationFailurePayload(
                    toolCall: toolCall,
                    errorMessage: "\(DecisionConsultationTokens.malformedArgumentsMessagePrefix)\(toolCall.argumentsJSON)"
                ))
            }
            decoded = try JSONDecoder().decode(ConsultDecisionToolArguments.self, from: jsonData)
        } catch {
            let reason = LLMModelFailoverChainRunner.describeError(error)
            return .failure(makeValidationFailurePayload(
                toolCall: toolCall,
                errorMessage: "\(DecisionConsultationTokens.malformedArgumentsMessagePrefix)\(reason)"
            ))
        }
        guard !decoded.questions.isEmpty else {
            return .failure(makeValidationFailurePayload(
                toolCall: toolCall,
                errorMessage: DecisionConsultationTokens.emptyQuestionsMessage
            ))
        }
        return .success(decoded)
    }

    private func makeValidationFailurePayload(
        toolCall: AgentToolCall,
        errorMessage: String
    ) -> DecodeFailure {
        let failedStep = ConversationAgentStepItem.makeCognitiveNodeStep(
            id: UUID(),
            module: .decision,
            targetLabel: AgentCognitiveToolKind.consultDecision.rawValue,
            status: .failed,
            detailContent: errorMessage
        )
        let errorResult = AgentToolResult(
            toolCallID: toolCall.id,
            toolName: toolCall.toolName,
            content: errorMessage,
            isError: true
        )
        return DecodeFailure(result: errorResult, completedStep: failedStep)
    }
}
