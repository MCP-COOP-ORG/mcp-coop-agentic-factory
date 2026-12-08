// ABOUTME: EngineRuntime/Execution/Tools/AgentToolCallSummarizer.swift
// ROLE: Опции оркестрации отряда SquadToolDispatcherOptions и детерминированный суммаризатор аргументов вызовов инструментов.
// BOUNDARIES: Nonisolated Sendable-типы без I/O, блокировок, зависимостей от SwiftUI и @MainActor.
// CONTEXT: Выделяет единую ответственность формирования однострочных превью аргументов инструментов для таймлайна и аудит-логов.

package import EngineSandbox
import Domain
import Foundation

/// Дополнительные зависимости оркестрации отряда и доски `#H-N` для `AgentToolDispatcher`.
package struct SquadToolDispatcherOptions: Sendable {
    package var handoffBlackboard: SessionHandoffBlackboard?
    package var eventBus: AgentEventBus?
    package var completeHandoffHooks: CompleteHandoffToolHooks
    package var parallelAuthorBuildGate: ParallelAuthorBuildGate?
    package var disjointPathGuard: DisjointPathOwnershipGuard?

    package init(
        handoffBlackboard: SessionHandoffBlackboard? = nil,
        eventBus: AgentEventBus? = nil,
        completeHandoffHooks: CompleteHandoffToolHooks = CompleteHandoffToolHooks(),
        parallelAuthorBuildGate: ParallelAuthorBuildGate? = nil,
        disjointPathGuard: DisjointPathOwnershipGuard? = nil
    ) {
        self.handoffBlackboard = handoffBlackboard
        self.eventBus = eventBus
        self.completeHandoffHooks = completeHandoffHooks
        self.parallelAuthorBuildGate = parallelAuthorBuildGate
        self.disjointPathGuard = disjointPathGuard
    }
}

/// Чистый сервис извлечения краткой однострочной сводки главного аргумента вызова `AgentToolCall`.
enum AgentToolCallSummarizer: Sendable {
    private enum Tokens {
        static let roleSlugAlias = "role_slug"
        static let refSummaryOpen = " [ref="
        static let refSummaryClose = "]"
    }

    /// Возвращает усечённую однострочную сводку целевого параметра вызова инструмента для логов и карточек шагов.
    package static func summarize(for call: AgentToolCall) -> String {
        guard let dict = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON) else {
            return ""
        }
        if call.toolName == AgentToolTokens.delegateSubagentToolName {
            return summarizeDelegationArguments(dict)
        }
        if call.toolName == AgentToolTokens.completeHandoffToolName {
            return summarizeHandoffArguments(dict)
        }
        if call.toolName == MCPDomainTokens.lazyBridgeToolName,
           let serverID = dict[MCPDomainTokens.lazyBridgeServerIDParam] as? String,
           let toolName = dict[MCPDomainTokens.lazyBridgeToolNameParam] as? String {
            return String(
                "\(serverID)\(MCPDomainTokens.summaryColonSeparator)\(toolName)"
                    .prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength)
            )
        }
        if call.toolName == AgentToolTokens.browserActToolName,
           let action = dict[AgentToolTokens.actionParam] as? String,
           !action.isEmpty {
            if let ref = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.refParam, in: dict) {
                return String(
                    "\(action)\(Tokens.refSummaryOpen)\(ref)\(Tokens.refSummaryClose)"
                        .prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength)
                )
            }
            return String(action.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
        }
        return summarizeStandardWorkspaceParameter(dict)
    }

    private static func summarizeDelegationArguments(_ dict: [String: Any]) -> String {
        let target = AgentToolArgumentDecoder.optionalString(
            AgentToolTokens.agentIDParam,
            aliases: [AgentToolTokens.agentParam, Tokens.roleSlugAlias],
            in: dict
        )?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let objective = (dict[AgentToolTokens.objectiveParam] as? String)?
            .replacingOccurrences(of: AgentToolTokens.newlineString, with: AgentToolTokens.singleSpaceString)
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let combined = objective.isEmpty ? target : "\(target)\(MCPDomainTokens.summaryColonSeparator)\(objective)"
        return String(combined.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
    }

    private static func summarizeHandoffArguments(_ dict: [String: Any]) -> String {
        let status = (dict[AgentToolTokens.statusParam] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let headline = (dict[AgentToolTokens.headlineParam] as? String)?
            .replacingOccurrences(of: AgentToolTokens.newlineString, with: AgentToolTokens.singleSpaceString)
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let combined = status.isEmpty ? headline : "\(status)\(MCPDomainTokens.summaryColonSeparator)\(headline)"
        return String(combined.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
    }

    private static func summarizeStandardWorkspaceParameter(_ dict: [String: Any]) -> String {
        let candidateKeys = [
            AgentToolTokens.pathParam,
            AgentToolTokens.urlParam,
            AgentToolTokens.queryParam,
            AgentToolTokens.commandParam,
            AgentToolTokens.nodeIDParam
        ]
        for key in candidateKeys {
            if let value = dict[key] as? String, !value.isEmpty {
                let singleLine = value.replacingOccurrences(
                    of: AgentToolTokens.newlineString,
                    with: AgentToolTokens.singleSpaceString
                )
                return String(singleLine.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
            }
        }
        return ""
    }
}
