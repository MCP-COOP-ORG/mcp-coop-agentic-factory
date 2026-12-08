// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentMemoryFootprintFormatter.swift
// ROLE: Детерминированный форматер 3-строчного XML-блока <subagent_memory_footprint> для сохранения горячего KV-кеша экземпляров агентов.
// BOUNDARIES: Чистая nonisolated-функция без I/O, сетевых вызовов LLM, SwiftUI и локализованных строк.
// CONTEXT: Вызывается SubagentOrchestrationService+Finalization при возврате результата дочернего агента родителю, сохраняя тёплое окно Standby.

package import Domain
import Foundation

/// Детерминированный генератор блока `<subagent_memory_footprint>...</subagent_memory_footprint>`.
///
/// Вместо принудительного `/compact` после каждого поручения дописывает 3-строчный паспорт (~30 токенов)
/// к `AgentToolResult.content`, информируя родительского агента о тёплом окне памяти в состоянии `Standby`.
package enum SubagentMemoryFootprintFormatter: Sendable {
    /// Формирует канонический 3-строчный XML-блок `<subagent_memory_footprint>` по слепку контекста экземпляра агента.
    package static func format(
        roleSpec: SystemHarnessAgentRoleSpec,
        agentID: AgentInstanceID? = nil,
        state: SubagentLifecycleState,
        snapshot: SubagentWorkingContextSnapshot,
        isKVCacheWarm: Bool = false
    ) -> String {
        let kvCacheLabel = isKVCacheWarm
            ? AgentToolTokens.subagentFootprintWarmValue
            : AgentToolTokens.subagentFootprintColdValue

        let resolvedAgentID = agentID ?? AgentInstanceID(roleSlug: roleSpec.roleSlug)
        let headerLine = "\(AgentToolTokens.subagentFootprintAgentPrefix)\(resolvedAgentID.displayLabel)"
            + "\(AgentToolTokens.subagentFootprintStateSeparator)\(state.rawValue)"
            + "\(AgentToolTokens.subagentFootprintWindowTokensSeparator)\(snapshot.estimatedWindowTokens)"
            + "\(AgentToolTokens.subagentFootprintKVCacheSeparator)\(kvCacheLabel)"

        var orderedNodes: [String] = []
        for id in snapshot.recommendedNodeIDs + snapshot.queriedNodeIDs where !orderedNodes.contains(id) {
            orderedNodes.append(id)
        }
        let nodesValue = orderedNodes.isEmpty
            ? AgentToolTokens.subagentFootprintNoneValue
            : orderedNodes.joined(separator: HarnessTokens.commaSeparator)
        let contextNodesLine = "\(AgentToolTokens.subagentFootprintContextNodesPrefix)\(nodesValue)"

        let formattedFiles = snapshot.touchedFiles.map { entry in
            let suffix = entry.wasModified
                ? AgentToolTokens.subagentFootprintModifiedSuffix
                : AgentToolTokens.subagentFootprintReadSuffix
            return "\(entry.relativePath)\(suffix)"
        }
        let filesValue = formattedFiles.isEmpty
            ? AgentToolTokens.subagentFootprintNoneValue
            : formattedFiles.joined(separator: HarnessTokens.commaSeparator)
        let filesLine = "\(AgentToolTokens.subagentFootprintFilesPrefix)\(filesValue)"

        return [
            AgentToolTokens.subagentMemoryFootprintOpenTag,
            headerLine,
            contextNodesLine,
            filesLine,
            AgentToolTokens.subagentMemoryFootprintCloseTag
        ].joined(separator: AgentToolTokens.newlineString)
    }

    /// Присоединяет блок `<subagent_memory_footprint>` к основному тексту отчёта агента через двойной перенос строки.
    package static func appendFootprint(
        _ footprintBlock: String,
        to responseBody: String
    ) -> String {
        let trimmedBody = responseBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else {
            return footprintBlock
        }
        return "\(trimmedBody)\(CognitiveNodeChainExecutor.paragraphSeparator)\(footprintBlock)"
    }
}
