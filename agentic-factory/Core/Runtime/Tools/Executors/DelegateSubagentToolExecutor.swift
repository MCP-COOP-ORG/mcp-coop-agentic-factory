//
//  DelegateSubagentToolExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Исполнитель инструмента командной оркестрации delegate_subagent(agent, objective, target_context_nodes?, allowed_paths?, reset_context?) с делегированием в SubagentOrchestrating (SDD AC-4, AC-6, AC-10, AC-11 / SRP / OCP / DIP / Sendable / Zero Magic)
//

import Foundation

/// Протокол сервиса оркестрации автономного цикла резидентного саб-агента (`DIP` — `AC-4`, `AC-7`).
nonisolated public protocol SubagentOrchestrating: Sendable {
    /// Выполняет делегирование задачи указанному резидентному саб-агенту и возвращает финальный `AgentToolResult` с `<subagent_memory_footprint>`.
    func executeDelegation(
        callID: String,
        rawAgentIdentifier: String,
        objective: String,
        targetContextNodeIDs: [String],
        allowedRelativePaths: [String],
        resetContext: Bool,
        parentContext: AgentToolExecutionContext
    ) async -> AgentToolResult
}

/// Исполнитель инструмента `delegate_subagent` для пробуждения резидентных саб-агентов отряда (`[MA] -> [SA-1..N]` — `AC-4`).
nonisolated public struct DelegateSubagentToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let listDelimiterSet = CharacterSet(charactersIn: ",;\n")
        static let nestedSubagentForbiddenError = "Subagents cannot invoke 'delegate_subagent' recursively. Return your findings or ARCHITECTURAL_BLOCKER directly to the Orchestrator."
    }

    public let kind: AgentToolKind = .delegateSubagent
    private let orchestrator: any SubagentOrchestrating
    private let systemHarnessProvider: any SystemHarnessProviding

    public init(
        orchestrator: any SubagentOrchestrating,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.orchestrator = orchestrator
        self.systemHarnessProvider = systemHarnessProvider
    }

    public var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .delegateSubagent)
    }

    public func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        guard !context.actorTag.isSubAgent else {
            return errorResult(callID: callID, content: Tokens.nestedSubagentForbiddenError)
        }

        return await withDecodedArguments(callID: callID, argumentsJSON: argumentsJSON) { args throws(AgentToolValidationError) in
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
                callID: callID,
                rawAgentIdentifier: rawAgent,
                objective: objective,
                targetContextNodeIDs: parsedNodeIDs,
                allowedRelativePaths: parsedAllowedPaths,
                resetContext: resetContext,
                parentContext: context
            )
        }
    }

    /// Разбирает строку идентификаторов узлов или относительных путей, разделённых запятыми, точками с запятой или переносами строк (`Zero Magic`).
    public static func parseDelimitedItems(_ rawValue: String?) -> [String] {
        guard let rawValue else { return [] }
        var seen = Set<String>()
        var ordered: [String] = []
        for piece in rawValue.components(separatedBy: Tokens.listDelimiterSet) {
            let trimmed = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            ordered.append(trimmed)
        }
        return ordered
    }
}
