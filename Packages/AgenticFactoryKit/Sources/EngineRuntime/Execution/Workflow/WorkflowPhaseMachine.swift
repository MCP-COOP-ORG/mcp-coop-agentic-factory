// ABOUTME: EngineRuntime/Execution/Workflow/WorkflowPhaseMachine.swift
// ROLE: Детерминированная фазовая машина состояний воркфлоу агента с фильтрацией инструментов и контролем самоисправления.
// BOUNDARIES: Чистая nonisolated Sendable-модель состояния без I/O и LLM-вызовов.
// CONTEXT: Управляет переходами фаз, авто-проверкой, блокировкой запрещённых инструментов и эскалацией после исчерпания попыток.

package import Domain
import Foundation

/// Результат проверки нарушения фазового контракта с учётом лимита попыток самоисправления.
package enum WorkflowViolationOutcome: Sendable, Equatable {
    case correctiveError(remainingAttempts: Int, reason: String)
    case escalate(reason: String)
}

/// Событие перехода фазы после обработки результатов инструментов шага.
package enum WorkflowPhaseTransitionEvent: Sendable, Equatable {
    case stayed
    case correctiveFeedback(message: String)
    case advanced(to: WorkflowPhaseSpec)
    case retried(to: WorkflowPhaseSpec)
    case terminalHandoffCompleted
    case escalate(reason: String)
}

/// Детерминированная машина состояний исполнения `AgentWorkflowDefinition` в рамках хода агента.
package struct WorkflowPhaseMachine: Sendable {
    private enum Tokens {
        static let phaseDirectiveOpenPrefix = "<active_workflow_phase workflow=\""
        static let phaseAttr = "\" phase=\""
        static let indexAttr = "\" step=\""
        static let transitionAttr = "\" transition=\""
        static let allowedToolsAttr = "\" allowed_tools=\""
        static let phaseDirectiveClose = "\">"
        static let phaseDirectiveFooter = "</active_workflow_phase>"
        static let phaseViolationPrefix = "Tool '"
        static let phaseViolationInfix = "' is not allowed in phase '"
        static let phaseViolationAllowedInfix = "'. Allowed tools in this phase: "
        static let disallowedReasonPrefix = "Disallowed tool '"
        static let disallowedReasonInfix = "' in phase '"
        static let remainingAttemptsInfix = ". Remaining self-correction attempts: "
        static let maxStepsExceededPrefix = "Maximum steps exceeded in phase '"
        static let maxStepsExceededSuffix = "' without advancing."
        static let phaseSkipPrefix = "Cannot skip workflow phases: next phase from '"
        static let phaseSkipIsInfix = "' is '"
        static let phaseSkipNotInfix = "', not '"
        static let noNextPhasePrefix = "Cannot advance beyond final workflow phase '"
        static let unknownTargetPhasePrefix = "Unknown workflow target_phase '"
        static let prematureExitPrefix = "Cannot finish with plain text during active workflow phase '"
        static let prematureExitInfix = "'. Continue with allowed tools ("
        static let prematureExitHandoffSuffix = ") and conclude via complete_handoff in the terminal handoff phase"
        static let correctivePrefix = "<workflow_phase_correction>"
        static let correctiveSuffix = "</workflow_phase_correction>"
        static let quotePeriod = "'."
        static let period = "."
    }

    package let workflow: AgentWorkflowDefinition
    package private(set) var currentPhaseIndex: Int = 0
    package private(set) var phaseStepCount: Int = 0
    package private(set) var selfCorrectionAttempts: Int = 0
    package private(set) var verificationState: WorkflowVerificationState
    private var completedPreActionsPhaseIndices: Set<Int> = []
    private var lastEmittedDirectivePhaseIndex: Int?

    package init(workflow: AgentWorkflowDefinition) {
        self.workflow = workflow
        let hasVerificationGate = workflow.phases.contains { $0.transition == .automaticOnVerificationPass }
        self.verificationState = hasVerificationGate ? .pending : .notApplicable
    }

    package var currentPhase: WorkflowPhaseSpec {
        workflow.phases[currentPhaseIndex]
    }

    package var isTerminalHandoffPhase: Bool {
        currentPhase.transition == .terminalHandoff
    }

    package func needsPreActionsForCurrentPhase() -> Bool {
        !currentPhase.preActions.isEmpty && !completedPreActionsPhaseIndices.contains(currentPhaseIndex)
    }

    package mutating func markPreActionsCompleted() {
        completedPreActionsPhaseIndices.insert(currentPhaseIndex)
        if currentPhase.transition == .automaticOnPreActions {
            advanceToNextPhase()
        }
    }

    /// Возвращает XML-директиву текущей фазы один раз при входе в неё (не меняет `systemPrompt`, сохраняя KV-кэш).
    package mutating func consumePendingPhaseDirective() -> String? {
        guard lastEmittedDirectivePhaseIndex != currentPhaseIndex else {
            return nil
        }
        lastEmittedDirectivePhaseIndex = currentPhaseIndex
        return formatActivePhaseDirective()
    }

    /// Возвращает множество встроенных инструментов, разрешённых в текущей фазе.
    package func allowedToolKindsForCurrentPhase() -> Set<AgentToolKind> {
        var allowed = Set(currentPhase.allowedToolKinds)
        switch currentPhase.transition {
        case .explicitAdvancePhase:
            allowed.insert(.advancePhase)
        case .terminalHandoff:
            allowed.insert(.completeHandoff)
        case .automaticOnPreActions, .automaticOnVerificationPass:
            break
        }
        return allowed
    }

    /// Фильтрует определения инструментов строго по контракту текущей фазы.
    package func filterTools(_ tools: [AgentToolDefinition]) -> [AgentToolDefinition] {
        tools.filter { isToolCallAllowed($0.name) }
    }

    /// Проверяет, разрешён ли вызов инструмента в текущей фазе.
    package func isToolCallAllowed(_ toolName: String) -> Bool {
        if let kind = AgentToolKind(rawValue: toolName) {
            return allowedToolKindsForCurrentPhase().contains(kind)
        }
        return !isTerminalHandoffPhase && workflow.id != .browser
    }

    /// Валидирует аргументы вызова `advance_phase` до его исполнения, запрещая пропуск фаз.
    package func validateAdvancePhaseCall(_ call: AgentToolCall) -> String? {
        let nextIndex = currentPhaseIndex + 1
        guard nextIndex < workflow.phases.count else {
            return "\(Tokens.noNextPhasePrefix)\(currentPhase.id.rawValue)\(Tokens.quotePeriod)"
        }
        guard let rawTarget = Self.extractRawTargetPhase(from: call.argumentsJSON) else {
            return nil
        }
        guard let targetPhaseID = WorkflowPhaseID(rawValue: rawTarget) else {
            return "\(Tokens.unknownTargetPhasePrefix)\(rawTarget)\(Tokens.quotePeriod)"
        }
        let nextPhase = workflow.phases[nextIndex]
        guard targetPhaseID == nextPhase.id else {
            return formatPhaseSkipError(nextPhaseID: nextPhase.id, requestedPhaseID: targetPhaseID)
        }
        return nil
    }

    /// Формирует причину нарушения для запрещённого инструмента в текущей фазе.
    package func formatDisallowedToolReason(toolName: String) -> String {
        "\(Tokens.disallowedReasonPrefix)\(toolName)\(Tokens.disallowedReasonInfix)"
            + "\(currentPhase.id.rawValue)\(Tokens.quotePeriod)"
    }

    /// Формирует структурированное сообщение об ошибке запрещённого в фазе инструмента.
    package func formatDisallowedToolMessage(toolName: String, remainingAttempts: Int) -> String {
        let allowedList = formattedAllowedToolsList()
        return "\(Tokens.phaseViolationPrefix)\(toolName)\(Tokens.phaseViolationInfix)"
            + "\(currentPhase.id.rawValue)\(Tokens.phaseViolationAllowedInfix)\(allowedList)"
            + "\(Tokens.remainingAttemptsInfix)\(remainingAttempts)\(Tokens.period)"
    }

    /// Формирует корректирующее сообщение при попытке преждевременного текстового выхода без `complete_handoff`.
    package func formatPrematureExitMessage(remainingAttempts: Int) -> String {
        let reason = "\(Tokens.prematureExitPrefix)\(currentPhase.id.rawValue)"
            + "\(Tokens.prematureExitInfix)\(formattedAllowedToolsList())"
            + "\(Tokens.prematureExitHandoffSuffix)"
        return formatCorrectiveDirective(reason: reason, remainingAttempts: remainingAttempts)
    }

    /// Формирует корректирующую директиву в хвост диалога с указанием оставшихся попыток.
    package func formatCorrectiveDirective(reason: String, remainingAttempts: Int) -> String {
        "\(Tokens.correctivePrefix)\(reason)\(Tokens.remainingAttemptsInfix)\(remainingAttempts)\(Tokens.period)\(Tokens.correctiveSuffix)"
    }

    /// Регистрирует нарушение фазового/выходного контракта и решает: вернуть ошибку или эскалировать.
    package mutating func recordViolation(reason: String) -> WorkflowViolationOutcome {
        selfCorrectionAttempts += 1
        if selfCorrectionAttempts > workflow.maxSelfCorrectionAttempts {
            return .escalate(reason: reason)
        }
        let remaining = workflow.maxSelfCorrectionAttempts - selfCorrectionAttempts
        return .correctiveError(remainingAttempts: remaining, reason: reason)
    }

    /// Увеличивает счётчик шагов фазы и проверяет превышение `maxSteps`.
    package mutating func recordStepCompleted() -> WorkflowViolationOutcome? {
        phaseStepCount += 1
        guard phaseStepCount > currentPhase.maxSteps else {
            return nil
        }
        return recordViolation(
            reason: "\(Tokens.maxStepsExceededPrefix)\(currentPhase.id.rawValue)\(Tokens.maxStepsExceededSuffix)"
        )
    }

    /// Обрабатывает результаты инструментов шага и выполняет переходы/повторы/эскалацию.
    package mutating func processToolResults(
        _ results: [AgentToolResult],
        calls: [AgentToolCall]
    ) -> WorkflowPhaseTransitionEvent {
        if let handoffResult = results.first(where: { $0.toolName == AgentToolTokens.completeHandoffToolName }) {
            if !handoffResult.isError {
                return .terminalHandoffCompleted
            }
            if case let .escalate(reason) = recordViolation(reason: handoffResult.content) {
                return .escalate(reason: reason)
            }
            return .stayed
        }

        if let advanceResult = results.first(where: { $0.toolName == AgentToolTokens.advancePhaseToolName }),
           !advanceResult.isError {
            let matchingCall = calls.first { $0.id == advanceResult.toolCallID }
            let targetPhaseID = matchingCall.flatMap { Self.extractTargetPhaseID(from: $0.argumentsJSON) }
            return advanceOnExplicitRequest(targetPhaseID: targetPhaseID)
        }

        if currentPhase.transition == .automaticOnVerificationPass {
            let commandResults = results.filter { $0.toolName == AgentToolTokens.runCommandToolName }
            if !commandResults.isEmpty {
                if commandResults.allSatisfy({ !$0.isError }) {
                    verificationState = .passed
                    advanceToNextPhase()
                    return .advanced(to: currentPhase)
                }
                verificationState = .pending
                if let retryID = currentPhase.retryTargetPhaseID, jumpToPhase(retryID) {
                    return .retried(to: currentPhase)
                }
            }
        }

        return .stayed
    }

    /// Формирует компактную XML-директиву активной фазы для хвоста диалога.
    package func formatActivePhaseDirective() -> String {
        let allowed = formattedAllowedToolsList()
        return "\(Tokens.phaseDirectiveOpenPrefix)\(workflow.id.rawValue)"
            + "\(Tokens.phaseAttr)\(currentPhase.id.rawValue)"
            + "\(Tokens.indexAttr)\(currentPhaseIndex + 1)/\(workflow.phases.count)"
            + "\(Tokens.transitionAttr)\(currentPhase.transition.rawValue)"
            + "\(Tokens.allowedToolsAttr)\(allowed)\(Tokens.phaseDirectiveClose)"
            + "\(currentPhase.title)\(Tokens.phaseDirectiveFooter)"
    }

    private mutating func advanceOnExplicitRequest(
        targetPhaseID: WorkflowPhaseID?
    ) -> WorkflowPhaseTransitionEvent {
        let nextIndex = currentPhaseIndex + 1
        guard nextIndex < workflow.phases.count else {
            return .stayed
        }
        let nextPhase = workflow.phases[nextIndex]
        if let targetPhaseID, targetPhaseID != nextPhase.id {
            let reason = formatPhaseSkipError(nextPhaseID: nextPhase.id, requestedPhaseID: targetPhaseID)
            switch recordViolation(reason: reason) {
            case let .correctiveError(remaining, violationReason):
                return .correctiveFeedback(
                    message: formatCorrectiveDirective(reason: violationReason, remainingAttempts: remaining)
                )
            case let .escalate(escalation):
                return .escalate(reason: escalation)
            }
        }
        currentPhaseIndex = nextIndex
        phaseStepCount = 0
        return .advanced(to: currentPhase)
    }

    private mutating func advanceToNextPhase() {
        if currentPhaseIndex + 1 < workflow.phases.count {
            currentPhaseIndex += 1
            phaseStepCount = 0
        }
    }

    private mutating func jumpToPhase(_ targetPhaseID: WorkflowPhaseID) -> Bool {
        guard let targetIndex = workflow.phases.firstIndex(where: { $0.id == targetPhaseID }) else {
            return false
        }
        currentPhaseIndex = targetIndex
        phaseStepCount = 0
        return true
    }

    private func formattedAllowedToolsList() -> String {
        allowedToolKindsForCurrentPhase()
            .map(\.rawValue)
            .sorted()
            .joined(separator: HarnessTokens.commaSeparator)
    }

    private func formatPhaseSkipError(
        nextPhaseID: WorkflowPhaseID,
        requestedPhaseID: WorkflowPhaseID
    ) -> String {
        "\(Tokens.phaseSkipPrefix)\(currentPhase.id.rawValue)"
            + "\(Tokens.phaseSkipIsInfix)\(nextPhaseID.rawValue)"
            + "\(Tokens.phaseSkipNotInfix)\(requestedPhaseID.rawValue)\(Tokens.quotePeriod)"
    }

    private static func extractRawTargetPhase(from argumentsJSON: String) -> String? {
        guard let args = try? AgentToolArgumentDecoder.decodeObject(from: argumentsJSON),
              let rawTarget = AgentToolArgumentDecoder.optionalString(AgentToolTokens.targetPhaseParam, in: args)?
                  .trimmingCharacters(in: .whitespacesAndNewlines),
              !rawTarget.isEmpty else {
            return nil
        }
        return rawTarget
    }

    private static func extractTargetPhaseID(from argumentsJSON: String) -> WorkflowPhaseID? {
        extractRawTargetPhase(from: argumentsJSON).flatMap(WorkflowPhaseID.init(rawValue:))
    }
}
