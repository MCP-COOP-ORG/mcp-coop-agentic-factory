// ABOUTME: EngineRuntime/Execution/Tools/AdvancePhaseToolExecutor.swift
// ROLE: Исполнитель инструмента advance_phase для явного перехода агента к следующей фазе детерминированного воркфлоу.
// BOUNDARIES: Nonisolated-структура; запрещены UI-зависимости и прямая мутация состояния фазовой машины.
// CONTEXT: Регистрируется в AgentToolDispatcher и обрабатывается WorkflowPhaseMachine внутри AgentReActLoopRunner.

package import Domain
import Foundation
import SystemHarness

/// Исполнитель нативного инструмента `advance_phase` для перехода между фазами воркфлоу.
struct AdvancePhaseToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let unknownPhasePrefix = "Unknown workflow phase identifier '"
        static let unknownPhaseSuffix = "'."
        static let advancedPrefix = "Phase advance requested"
        static let targetInfix = " -> target_phase: "
        static let reasonInfix = " | reason: "
        static let period = "."
    }

    package let kind: AgentToolKind = .advancePhase
    private let systemHarnessProvider: any SystemHarnessProviding

    package init(
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.systemHarnessProvider = systemHarnessProvider
    }

    package var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .advancePhase)
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context _: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(
            callID: callID,
            argumentsJSON: argumentsJSON
        ) { args throws(AgentToolValidationError) in
            let rawTarget = AgentToolArgumentDecoder.optionalString(
                AgentToolTokens.targetPhaseParam,
                in: args
            )?.trimmingCharacters(in: .whitespacesAndNewlines)

            if let rawTarget, !rawTarget.isEmpty, WorkflowPhaseID(rawValue: rawTarget) == nil {
                throw AgentToolValidationError("\(Tokens.unknownPhasePrefix)\(rawTarget)\(Tokens.unknownPhaseSuffix)")
            }

            let reason = AgentToolArgumentDecoder.optionalString(
                AgentToolTokens.reasonParam,
                in: args
            )?.trimmingCharacters(in: .whitespacesAndNewlines)

            var message = Tokens.advancedPrefix
            if let rawTarget, !rawTarget.isEmpty {
                message += "\(Tokens.targetInfix)\(rawTarget)"
            }
            if let reason, !reason.isEmpty {
                message += "\(Tokens.reasonInfix)\(reason)"
            }
            message += Tokens.period
            return successResult(callID: callID, content: message)
        }
    }
}
