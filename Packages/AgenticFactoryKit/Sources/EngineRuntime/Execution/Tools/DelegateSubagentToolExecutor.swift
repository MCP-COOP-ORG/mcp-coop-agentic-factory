// ABOUTME: EngineRuntime/Execution/Tools/DelegateSubagentToolExecutor.swift
// ROLE: Исполнитель инструмента delegate_subagent для рекурсивного найма и пробуждения дочерних агентов с Pass-by-Pointer #H-N и Author⇄Verifier.
// BOUNDARIES: Nonisolated-структура; не содержит UI-зависимостей и делегирует проверку глубины дерева и путей в SubagentOrchestrating.
// CONTEXT: Разбирает agent/role_slug, agent_id, input_handoff_ids, verifier_agent_id, workspace_mode и skill_parameters для SubagentOrchestrationService.

package import Domain
import Foundation
import SystemHarness

/// Параметры делегирования задачи дочернему экземпляру агента в рекурсивном дереве сессии.
package struct SubagentDelegationCommand: Sendable {
    package let callID: String
    package let rawAgentIdentifier: String
    package let explicitAgentID: AgentInstanceID?
    package let objective: String
    package let targetContextNodeIDs: [String]
    package let allowedRelativePaths: [String]
    package let inputHandoffIDs: [HandoffID]
    package let verifierAgentIdentifier: String?
    package let workspaceMode: AgentWorkspaceIsolationMode
    package let skillParameters: [String: String]
    package let resetContext: Bool
    package let parentContext: AgentToolExecutionContext

    package init(
        callID: String,
        rawAgentIdentifier: String,
        explicitAgentID: AgentInstanceID? = nil,
        objective: String,
        targetContextNodeIDs: [String] = [],
        allowedRelativePaths: [String] = [],
        inputHandoffIDs: [HandoffID] = [],
        verifierAgentIdentifier: String? = nil,
        workspaceMode: AgentWorkspaceIsolationMode = .sharedDisjointPaths,
        skillParameters: [String: String] = [:],
        resetContext: Bool = false,
        parentContext: AgentToolExecutionContext
    ) {
        self.callID = callID
        self.rawAgentIdentifier = rawAgentIdentifier
        self.explicitAgentID = explicitAgentID
        self.objective = objective
        self.targetContextNodeIDs = targetContextNodeIDs
        self.allowedRelativePaths = allowedRelativePaths
        self.inputHandoffIDs = inputHandoffIDs
        self.verifierAgentIdentifier = verifierAgentIdentifier
        self.workspaceMode = workspaceMode
        self.skillParameters = skillParameters
        self.resetContext = resetContext
        self.parentContext = parentContext
    }
}

/// Протокол сервиса оркестрации автономного цикла экземпляров агентов в рекурсивном дереве сессии.
package protocol SubagentOrchestrating: Sendable {
    /// Выполняет делегирование задачи дочернему агенту (включая опциональный цикл `Author ⇄ Verifier`) и возвращает
    /// отчёт с `<subagent_memory_footprint>`.
    func executeDelegation(_ command: SubagentDelegationCommand) async -> AgentToolResult
}

/// Исполнитель инструмента `delegate_subagent` для спавна и пробуждения дочерних экземпляров агентов в пределах
/// `maxDelegationDepth`.
package struct DelegateSubagentToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let roleSlugAlias = "role_slug"
        static let listDelimiters = ",;\n"
        static let roleDelegationForbiddenPrefix = "Role '"
        static let roleDelegationForbiddenSuffix =
            "' is not permitted to invoke 'delegate_subagent'. Publish your findings or architectural_blocker via complete_handoff."
        static let invalidAgentIDPrefix = "Invalid 'agent_id' format '"
        static let invalidAgentIDSuffix = "'. Expected '<role_slug>-<ordinal>', e.g. 'implementer-1'."
        static let mismatchedRoleAndIDPrefix = "Mismatched role '"
        static let mismatchedRoleAndIDInfix = "' and explicit agent_id '"
        static let mismatchedRoleAndIDSuffix = "'."
        static let invalidHandoffIDPrefix = "Invalid handoff ID '"
        static let invalidHandoffIDSuffix = "' in 'input_handoff_ids'. Expected format 'H-1' or '#H-1'."
        static let invalidWorkspaceModePrefix = "Invalid 'workspace_mode' value '"
        static let invalidWorkspaceModeInfix = "'. Allowed values: "
        static let invalidSkillParametersError = "Parameter 'skill_parameters' must be a JSON key-value object."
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
        let callerSpec = systemHarnessProvider.roleSpec(for: context.actorTag)
        guard callerSpec.allowedToolKinds.contains(.delegateSubagent) else {
            return errorResult(
                callID: callID,
                content: "\(Tokens.roleDelegationForbiddenPrefix)\(callerSpec.roleSlug)\(Tokens.roleDelegationForbiddenSuffix)"
            )
        }

        return await withDecodedArguments(
            callID: callID,
            argumentsJSON: argumentsJSON
        ) { args throws(AgentToolValidationError) in
            let command = try Self.buildDelegationCommand(
                callID: callID,
                args: args,
                context: context,
                systemHarnessProvider: systemHarnessProvider
            )
            if let validationError = validateWorkflowInput(for: command) {
                return errorResult(callID: callID, content: validationError)
            }
            return await orchestrator.executeDelegation(command)
        }
    }

    private func validateWorkflowInput(for command: SubagentDelegationCommand) -> String? {
        guard let targetSpec = systemHarnessProvider.resolveRoleBlueprint(by: command.rawAgentIdentifier) else {
            return nil
        }
        let targetAgentID = AgentInstanceID(roleSlug: targetSpec.roleSlug)
        let workflow = systemHarnessProvider.resolvedWorkflow(for: targetAgentID)
        return WorkflowInputValidator.validate(command: command, roleSpec: targetSpec, workflow: workflow)
    }

    private static func buildDelegationCommand(
        callID: String,
        args: [String: Any],
        context: AgentToolExecutionContext,
        systemHarnessProvider: any SystemHarnessProviding
    ) throws(AgentToolValidationError) -> SubagentDelegationCommand {
        let explicitAgentID = try parseExplicitAgentID(in: args)
        let rawAgent = try resolveTargetRoleOrIdentifier(
            in: args,
            explicitAgentID: explicitAgentID,
            systemHarnessProvider: systemHarnessProvider
        )
        let objective = try AgentToolArgumentDecoder.requireString(AgentToolTokens.objectiveParam, in: args)
        let parsedNodeIDs = parseListOrDelimited(key: AgentToolTokens.targetContextNodesParam, in: args)
        let parsedAllowedPaths = parseListOrDelimited(key: AgentToolTokens.allowedPathsParam, in: args)
        let inputHandoffIDs = try parseInputHandoffIDs(in: args)
        let verifierAgent = AgentToolArgumentDecoder.optionalString(
            AgentToolTokens.verifierAgentIDParam,
            in: args
        )?.trimmingCharacters(in: .whitespacesAndNewlines)
        let workspaceMode = try parseWorkspaceMode(in: args)
        let skillParameters = try parseSkillParameters(in: args)
        let resetContext = AgentToolArgumentDecoder.optionalBool(
            AgentToolTokens.resetContextParam,
            in: args,
            default: false
        )
        return SubagentDelegationCommand(
            callID: callID,
            rawAgentIdentifier: rawAgent,
            explicitAgentID: explicitAgentID,
            objective: objective,
            targetContextNodeIDs: parsedNodeIDs,
            allowedRelativePaths: parsedAllowedPaths,
            inputHandoffIDs: inputHandoffIDs,
            verifierAgentIdentifier: (verifierAgent?.isEmpty == true) ? nil : verifierAgent,
            workspaceMode: workspaceMode,
            skillParameters: skillParameters,
            resetContext: resetContext,
            parentContext: context
        )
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

    // MARK: - Валидация параметров рекурсивного делегирования и Pass-by-Pointer

    private static func parseExplicitAgentID(
        in args: [String: Any]
    ) throws(AgentToolValidationError) -> AgentInstanceID? {
        guard let rawAgentID = AgentToolArgumentDecoder.optionalString(
                  AgentToolTokens.agentIDParam,
                  in: args
              )?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawAgentID.isEmpty else {
            return nil
        }
        guard let parsed = AgentInstanceID(rawValue: rawAgentID) else {
            throw AgentToolValidationError(
                "\(Tokens.invalidAgentIDPrefix)\(rawAgentID)\(Tokens.invalidAgentIDSuffix)"
            )
        }
        return parsed
    }

    private static func resolveTargetRoleOrIdentifier(
        in args: [String: Any],
        explicitAgentID: AgentInstanceID?,
        systemHarnessProvider: any SystemHarnessProviding
    ) throws(AgentToolValidationError) -> String {
        if let rawAgent = AgentToolArgumentDecoder.optionalString(
               AgentToolTokens.agentParam,
               aliases: [Tokens.roleSlugAlias],
               in: args
           )?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawAgent.isEmpty {
            if let explicitAgentID,
               let resolvedSpec = systemHarnessProvider.resolveRoleBlueprint(by: rawAgent),
               resolvedSpec.roleSlug.caseInsensitiveCompare(explicitAgentID.roleSlug) != .orderedSame {
                throw AgentToolValidationError(
                    "\(Tokens.mismatchedRoleAndIDPrefix)\(rawAgent)\(Tokens.mismatchedRoleAndIDInfix)\(explicitAgentID.rawValue)\(Tokens.mismatchedRoleAndIDSuffix)"
                )
            }
            return rawAgent
        }
        if let explicitAgentID {
            return explicitAgentID.roleSlug
        }
        return try AgentToolArgumentDecoder.requireString(
            AgentToolTokens.agentParam,
            aliases: [Tokens.roleSlugAlias],
            in: args
        )
    }

    private static func parseListOrDelimited(key: String, in args: [String: Any]) -> [String] {
        if let arrayItems = AgentToolArgumentDecoder.optionalStringArray(key, in: args) {
            var seen = Set<String>()
            return arrayItems.flatMap { parseDelimitedItems($0) }.filter { seen.insert($0).inserted }
        }
        return parseDelimitedItems(AgentToolArgumentDecoder.optionalString(key, in: args))
    }

    private static func parseInputHandoffIDs(
        in args: [String: Any]
    ) throws(AgentToolValidationError) -> [HandoffID] {
        guard let rawValue = args[AgentToolTokens.inputHandoffIDsParam], !(rawValue is NSNull) else {
            return []
        }
        let rawTokens: [String]
        if let rawArray = rawValue as? [Any] {
            var collected: [String] = []
            for item in rawArray {
                guard let str = item as? String else {
                    throw AgentToolValidationError(
                        "\(Tokens.invalidHandoffIDPrefix)\(item)\(Tokens.invalidHandoffIDSuffix)"
                    )
                }
                collected.append(contentsOf: parseDelimitedItems(str))
            }
            rawTokens = collected
        } else if let rawString = rawValue as? String {
            rawTokens = parseDelimitedItems(rawString)
        } else {
            throw AgentToolValidationError(
                "\(Tokens.invalidHandoffIDPrefix)\(rawValue)\(Tokens.invalidHandoffIDSuffix)"
            )
        }

        var seen = Set<HandoffID>()
        var result: [HandoffID] = []
        for rawToken in rawTokens {
            guard let parsed = HandoffID(rawValue: rawToken) else {
                throw AgentToolValidationError(
                    "\(Tokens.invalidHandoffIDPrefix)\(rawToken)\(Tokens.invalidHandoffIDSuffix)"
                )
            }
            if seen.insert(parsed).inserted {
                result.append(parsed)
            }
        }
        return result
    }

    private static func parseWorkspaceMode(
        in args: [String: Any]
    ) throws(AgentToolValidationError) -> AgentWorkspaceIsolationMode {
        guard let rawMode = AgentToolArgumentDecoder.optionalString(
                  AgentToolTokens.workspaceModeParam,
                  in: args
              )?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawMode.isEmpty else {
            return .sharedDisjointPaths
        }
        guard let mode = AgentWorkspaceIsolationMode(rawValue: rawMode.lowercased()) else {
            let allowed = AgentWorkspaceIsolationMode.allCases.map(\.rawValue)
                .joined(separator: HarnessTokens.commaSeparator)
            throw AgentToolValidationError(
                "\(Tokens.invalidWorkspaceModePrefix)\(rawMode)\(Tokens.invalidWorkspaceModeInfix)\(allowed)"
            )
        }
        return mode
    }

    private static func parseSkillParameters(
        in args: [String: Any]
    ) throws(AgentToolValidationError) -> [String: String] {
        guard let rawValue = args[AgentToolTokens.skillParametersParam], !(rawValue is NSNull) else {
            return [:]
        }
        guard let rawDict = rawValue as? [String: Any] else {
            throw AgentToolValidationError(Tokens.invalidSkillParametersError)
        }
        var result: [String: String] = [:]
        for (rawKey, value) in rawDict {
            let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, !(value is NSNull) else { continue }
            if let str = value as? String {
                result[key] = str
            } else if let boolVal = value as? Bool {
                result[key] = String(boolVal)
            } else if let numVal = value as? NSNumber {
                result[key] = numVal.stringValue
            } else {
                throw AgentToolValidationError(Tokens.invalidSkillParametersError)
            }
        }
        return result
    }
}
