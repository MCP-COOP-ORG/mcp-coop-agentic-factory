//
//  CognitiveNodeChainExecutor+SubagentFanOut.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Параллельное fan-out исполнение пакетных вызовов delegate_subagent через структурированный withTaskGroup с сериализацией вызовов к одному и тому же саб-агенту и сохранением исходного порядка результатов (SDD AC-4 / Structured Concurrency / DRY / Sendable / Zero Magic)
//

import Foundation

nonisolated extension CognitiveNodeChainExecutor {
    private enum FanOutLaneKey: Hashable, Sendable {
        case resolvedSubagent(AgentActorTag)
        case unresolvedRawIdentifier(String)
        case unparsedCall(Int)
    }

    private struct IndexedSubagentCall: Sendable {
        let originalIndex: Int
        let call: AgentToolCall
    }

    private struct IndexedSubagentOutcome: Sendable {
        let originalIndex: Int
        let result: AgentToolResult
        let completedStep: ConversationAgentStepItem
    }

    /// Проверяет, является ли вызов инструмента обращением к `delegate_subagent` (`AC-4`).
    public static func isDelegateSubagentCall(_ call: AgentToolCall) -> Bool {
        call.toolName == AgentToolTokens.delegateSubagentToolName
    }

    /// Выполняет пакет вызовов `delegate_subagent`:
    /// - вызовы к **разным** резидентным саб-агентам запускаются конкурентно через `withTaskGroup` (`AC-4`);
    /// - вызовы к **одному и тому же** саб-агенту внутри одного шага сериализуются в его индивидуальной полосе (`lane`);
    /// - результаты и `ConversationAgentStepItem` возвращаются строго в исходном порядке `calls` (`0 ..< calls.count`).
    public func executeSubagentFanOutBatch(
        calls: [AgentToolCall],
        toolContext: AgentToolExecutionContext,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)? = nil
    ) async -> [(result: AgentToolResult, completedStep: ConversationAgentStepItem)] {
        guard !calls.isEmpty else {
            return []
        }
        if calls.count == 1, let singleCall = calls.first {
            let outcome = await executeWorkspaceToolCall(
                call: singleCall,
                toolContext: toolContext,
                onStepStarted: onStepStarted,
                onStepCompleted: onStepCompleted,
                onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                onLogEmitted: onLogEmitted,
                onWorkspaceToolCompleted: onWorkspaceToolCompleted
            )
            return [outcome]
        }

        var orderedLaneKeys: [FanOutLaneKey] = []
        var lanesByKey: [FanOutLaneKey: [IndexedSubagentCall]] = [:]

        for (index, call) in calls.enumerated() {
            let laneKey = Self.resolveLaneKey(
                for: call,
                fallbackIndex: index,
                systemHarnessProvider: systemHarnessProvider
            )
            if lanesByKey[laneKey] == nil {
                orderedLaneKeys.append(laneKey)
                lanesByKey[laneKey] = []
            }
            lanesByKey[laneKey]?.append(IndexedSubagentCall(originalIndex: index, call: call))
        }

        let lanes: [[IndexedSubagentCall]] = orderedLaneKeys.compactMap { lanesByKey[$0] }
        let collectedOutcomes: [IndexedSubagentOutcome] = await withTaskGroup(
            of: [IndexedSubagentOutcome].self
        ) { group in
            for lane in lanes {
                group.addTask {
                    var laneResults: [IndexedSubagentOutcome] = []
                    laneResults.reserveCapacity(lane.count)
                    for item in lane {
                        let (toolResult, completedStep) = await self.executeWorkspaceToolCall(
                            call: item.call,
                            toolContext: toolContext,
                            onStepStarted: onStepStarted,
                            onStepCompleted: onStepCompleted,
                            onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                            onLogEmitted: onLogEmitted,
                            onWorkspaceToolCompleted: onWorkspaceToolCompleted
                        )
                        laneResults.append(
                            IndexedSubagentOutcome(
                                originalIndex: item.originalIndex,
                                result: toolResult,
                                completedStep: completedStep
                            )
                        )
                    }
                    return laneResults
                }
            }

            var allOutcomes: [IndexedSubagentOutcome] = []
            allOutcomes.reserveCapacity(calls.count)
            for await laneOutcomes in group {
                allOutcomes.append(contentsOf: laneOutcomes)
            }
            return allOutcomes
        }

        return collectedOutcomes
            .sorted { $0.originalIndex < $1.originalIndex }
            .map { ($0.result, $0.completedStep) }
    }

    private static func resolveLaneKey(
        for call: AgentToolCall,
        fallbackIndex: Int,
        systemHarnessProvider: any SystemHarnessProviding
    ) -> FanOutLaneKey {
        guard let args = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON),
              let rawTarget = (args[AgentToolTokens.agentParam] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawTarget.isEmpty else {
            return .unparsedCall(fallbackIndex)
        }
        if let spec = systemHarnessProvider.resolveSubagent(by: rawTarget) {
            return .resolvedSubagent(spec.actorTag)
        }
        return .unresolvedRawIdentifier(rawTarget.lowercased())
    }
}

nonisolated extension AgentToolExecutionContext {
    /// Возвращает копию контекста с обновлённым живым снимком графа `.context/` после мутаций файлов в рамках текущего хода (`100% DRY`).
    func withContextGraph(_ snapshot: ContextGraphSnapshot) -> AgentToolExecutionContext {
        AgentToolExecutionContext(
            sessionID: sessionID,
            actorTag: actorTag,
            workspaceAuthority: workspaceAuthority,
            allowedReadOnlySkillDirectoryPaths: allowedReadOnlySkillDirectoryPaths,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks,
            contextGraphSnapshot: snapshot,
            contextGraphMode: contextGraphMode,
            activeModuleKind: activeModuleKind,
            isExecutionModuleActive: isExecutionModuleActive,
            scopedContextNodeIDs: scopedContextNodeIDs,
            maxScopedContextDepth: maxScopedContextDepth
        )
    }
}
