// ABOUTME: EngineRuntime/Execution/Workflow/WorkflowInputValidator.swift
// ROLE: Детерминированный валидатор входных параметров делегирования субагента до запуска LLM (Input Gate).
// BOUNDARIES: Nonisolated Sendable-тип; запрещены LLM-вызовы, сетевой I/O и UI-зависимости.
// CONTEXT: Проверяет SubagentDelegationCommand против WorkflowInputRequirement в DelegateSubagentToolExecutor.

import Domain
import Foundation

/// Детерминированный валидатор входного контракта воркфлоу (`Input Gate`) с нулевой тратой токенов LLM.
enum WorkflowInputValidator: Sendable {
    private enum Tokens {
        static let errorPrefix = "Workflow input validation failed for role '"
        static let workflowInfix = "' (workflow '"
        static let missingFieldsInfix = "'): missing required parameter(s): "
        static let retrySuffix = ". Provide these fields in delegate_subagent and retry."
        static let inboundScopeLabel =
            "\(AgentToolTokens.inputHandoffIDsParam) (or \(AgentToolTokens.allowedPathsParam)/\(AgentToolTokens.targetContextNodesParam))"
        static let verificationCommandLabel =
            "\(AgentToolTokens.skillParametersParam).\(AgentToolTokens.verificationCommandParam)"
    }

    /// Проверяет команду делегирования по `WorkflowInputRequirement`; возвращает текст ошибки или `nil`.
    package static func validate(
        command: SubagentDelegationCommand,
        roleSpec: SystemHarnessAgentRoleSpec,
        workflow: AgentWorkflowDefinition?
    ) -> String? {
        guard let workflow else {
            return nil
        }

        let requirement = workflow.inputRequirement
        var missingFields: [String] = []

        if requirement.requiresObjective,
           command.objective.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            missingFields.append(AgentToolTokens.objectiveParam)
        }
        if requirement.requiresAllowedPaths,
           command.allowedRelativePaths.isEmpty {
            missingFields.append(AgentToolTokens.allowedPathsParam)
        }
        if requirement.requiresInboundHandoffOrScope,
           command.inputHandoffIDs.isEmpty,
           command.allowedRelativePaths.isEmpty,
           command.targetContextNodeIDs.isEmpty {
            missingFields.append(Tokens.inboundScopeLabel)
        }
        if requirement.requiresVerificationCommand {
            let rawCommand = command.skillParameters[AgentToolTokens.verificationCommandParam]?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if rawCommand.isEmpty {
                missingFields.append(Tokens.verificationCommandLabel)
            }
        }

        guard !missingFields.isEmpty else {
            return nil
        }
        let missingList = missingFields.joined(separator: HarnessTokens.commaSeparator)
        return "\(Tokens.errorPrefix)\(roleSpec.roleSlug)\(Tokens.workflowInfix)\(workflow.id.rawValue)\(Tokens.missingFieldsInfix)\(missingList)\(Tokens.retrySuffix)"
    }
}
