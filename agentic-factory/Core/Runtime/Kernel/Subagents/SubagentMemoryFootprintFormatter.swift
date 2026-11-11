//
//  SubagentMemoryFootprintFormatter.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Subagents
//  Детерминированный форматер 3-строчного XML-блока <subagent_memory_footprint> (~30 токенов, 0 вызовов LLM) для информирования [MA] о тёплом контексте саб-агента (SDD AC-11 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Чистый детерминированный генератор блока `<subagent_memory_footprint>...</subagent_memory_footprint>` (`AC-11`).
///
/// **Why & How:**
/// Вместо принудительного вызова `/compact` в конце каждого хода саб-агента (который сбрасывал бы горячий 5-минутный `KV-cache`),
/// рантайм дописывает компактную 3-строчную сводку (~30 токенов) к `AgentToolResult.content`.
/// Это позволяет оркестратору `[MA]` точно видеть, какие узлы `.context/` и файлы уже находятся в тёплой памяти саб-агента (`Standby`),
/// не пересылая их повторно в следующих поручениях.
nonisolated public enum SubagentMemoryFootprintFormatter: Sendable {
    private enum Tokens {
        static let commaSeparator = ", "
    }

    /// Формирует канонический 3-строчный XML-блок `<subagent_memory_footprint>` с использованием `AgentToolTokens` (`Zero Magic Strings`).
    public static func format(
        roleSpec: SystemHarnessAgentRoleSpec,
        state: SubagentLifecycleState,
        snapshot: SubagentWorkingContextSnapshot,
        isKVCacheWarm: Bool? = nil
    ) -> String {
        let resolvedWarm = isKVCacheWarm ?? state.hasWarmMemory
        let kvCacheLabel = resolvedWarm
            ? AgentToolTokens.subagentFootprintWarmValue
            : AgentToolTokens.subagentFootprintColdValue

        let headerLine = "\(AgentToolTokens.subagentFootprintAgentPrefix)\(roleSpec.actorTag.bracketedBadge) \(roleSpec.displayName)"
            + "\(AgentToolTokens.subagentFootprintStateSeparator)\(state.rawValue)"
            + "\(AgentToolTokens.subagentFootprintWindowTokensSeparator)\(snapshot.estimatedWindowTokens)"
            + "\(AgentToolTokens.subagentFootprintKVCacheSeparator)\(kvCacheLabel)"

        var orderedNodes: [String] = []
        for id in snapshot.recommendedNodeIDs + snapshot.queriedNodeIDs where !orderedNodes.contains(id) {
            orderedNodes.append(id)
        }
        let nodesValue = orderedNodes.isEmpty
            ? AgentToolTokens.subagentFootprintNoneValue
            : orderedNodes.joined(separator: Tokens.commaSeparator)
        let contextNodesLine = "\(AgentToolTokens.subagentFootprintContextNodesPrefix)\(nodesValue)"

        let formattedFiles = snapshot.touchedFiles.map { entry in
            let suffix = entry.wasModified
                ? AgentToolTokens.subagentFootprintModifiedSuffix
                : AgentToolTokens.subagentFootprintReadSuffix
            return "\(entry.relativePath)\(suffix)"
        }
        let filesValue = formattedFiles.isEmpty
            ? AgentToolTokens.subagentFootprintNoneValue
            : formattedFiles.joined(separator: Tokens.commaSeparator)
        let filesLine = "\(AgentToolTokens.subagentFootprintFilesPrefix)\(filesValue)"

        return [
            AgentToolTokens.subagentMemoryFootprintOpenTag,
            headerLine,
            contextNodesLine,
            filesLine,
            AgentToolTokens.subagentMemoryFootprintCloseTag
        ].joined(separator: AgentToolTokens.newlineString)
    }

    /// Присоединяет блок `<subagent_memory_footprint>` к основному тексту отчёта саб-агента через двойной перенос строки.
    public static func appendFootprint(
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
