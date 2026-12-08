// ABOUTME: EngineRuntime/Execution/Tools/DelegateSubagentToolExecutor.swift
// ROLE: Исполнитель инструмента delegate_subagent и протокол оркестрации резидентных субагентов SubagentOrchestrating.
// BOUNDARIES: Nonisolated-структура; блокирует рекурсивный вызов из субагентов и не зависит от конкретной реализации AgentKernel или SwiftUI.
// CONTEXT: Связывает AgentToolDispatcher и CognitiveNodeChainExecutor+SubagentFanOut с SubagentOrchestrationService в слое Kernel.

package import Domain
import Foundation
import SystemHarness

/// Параметры делегирования задачи резидентному субагенту.
package struct SubagentDelegationCommand: Sendable {
    package let callID: String
    package let rawAgentIdentifier: String
    package let objective: String
    package let targetContextNodeIDs: [String]
    package let allowedRelativePaths: [String]
    package let resetContext: Bool
    package let parentContext: AgentToolExecutionContext

    package init(
        callID: String,
        rawAgentIdentifier: String,
        objective: String,
        targetContextNodeIDs: [String],
        allowedRelativePaths: [String],
        resetContext: Bool,
        parentContext: AgentToolExecutionContext
    ) {
        self.callID = callID
        self.rawAgentIdentifier = rawAgentIdentifier
        self.objective = objective
        self.targetContextNodeIDs = targetContextNodeIDs
        self.allowedRelativePaths = allowedRelativePaths
        self.resetContext = resetContext
        self.parentContext = parentContext
    }
}

/// Протокол сервиса оркестрации автономного цикла резидентного субагента.
package protocol SubagentOrchestrating: Sendable {
    /// Выполняет делегирование задачи резидентному субагенту и возвращает результат с `<subagent_memory_footprint>`.
    func executeDelegation(_ command: SubagentDelegationCommand) async -> AgentToolResult
}

/// Исполнитель инструмента `delegate_subagent` для пробуждения резидентных субагентов отряда (`[MA] -> [SA-1..N]`).
package struct DelegateSubagentToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let listDelimiters = ",;\n"
        static let nestedSubagentForbiddenError = "Subagents cannot invoke 'delegate_subagent' recursively. Return your findings or ARCHITECTURAL_BLOCKER directly to the Orchestrator."
    }

    package let kind: AgentToolKind = .delegateSubagent
    private let orchestrator: any SubagentOrchestrating
    private let systemHarnessProvider: any SystemHarnessProviding

    package init(
        orchestrator: any SubagentOrchestrating,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.orchestrator = orchestrator
        self.systemHarnessProvider = systemHarnessProvider
    }

    package var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .delegateSubagent)
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        guard context.actorTag.isDefaultRoot else {
            return errorResult(callID: callID, content: Tokens.nestedSubagentForbiddenError)
        }

        return await withDecodedArguments(callID: callID,
                                          argumentsJSON: argumentsJSON) { args throws(AgentToolValidationError) in
            let rawAgent = try AgentToolArgumentDecoder.requireString(AgentToolTokens.agentParam, in: args)
            let objective = try AgentToolArgumentDecoder.requireString(AgentToolTokens.objectiveParam, in: args)
            let rawNodes = AgentToolArgumentDecoder.optionalString(AgentToolTokens.targetContextNodesParam, in: args)
            let rawAllowedPaths = AgentToolArgumentDecoder.optionalString(AgentToolTokens.allowedPathsParam, in: args)
            let resetContext = AgentToolArgumentDecoder.optionalBool(
                AgentToolTokens.resetContextParam,
                in: args,
                default: false
            )

            let parsedNodeIDs = Self.parseDelimitedItems(rawNodes)
            let parsedAllowedPaths = Self.parseDelimitedItems(rawAllowedPaths)

            return await orchestrator.executeDelegation(
                SubagentDelegationCommand(
                    callID: callID,
                    rawAgentIdentifier: rawAgent,
                    objective: objective,
                    targetContextNodeIDs: parsedNodeIDs,
                    allowedRelativePaths: parsedAllowedPaths,
                    resetContext: resetContext,
                    parentContext: context
                )
            )
        }
    }

    /// Разбирает строку идентификаторов узлов или относительных путей, разделённых запятыми, точками с запятой или
    /// переводами строк.
    package static func parseDelimitedItems(_ rawValue: String?) -> [String] {
        guard let rawValue else { return [] }
        let delimiterSet = CharacterSet(charactersIn: Tokens.listDelimiters)
        var seen = Set<String>()
        var ordered: [String] = []
        for piece in rawValue.components(separatedBy: delimiterSet) {
            let trimmed = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            ordered.append(trimmed)
        }
        return ordered
    }
}
