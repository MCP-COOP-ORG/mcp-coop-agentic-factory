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

    /// Результат исполнения одиночного инструмента рабочей области либо сгруппированного пакета `delegate_subagent` (`100% DRY` между `Loop`, `Graph` и `[EXC]`).
    public struct WorkspaceOrFanOutChunkOutcome: Sendable {
        public let outcomes: [(result: AgentToolResult, completedStep: ConversationAgentStepItem)]
        public let updatedContextGraph: ContextGraphSnapshot?
        public let nextCallIndex: Int
    }

    /// Выполняет либо пакет подряд идущих вызовов `delegate_subagent` (через `executeSubagentFanOutBatch`), либо один прямой вызов инструмента рабочей области,
    /// автоматически пересканируя `.context/` при файловых мутациях (`100% DRY` для `AgentReActLoopRunner`, `AgentCognitiveGraphRunner`, `CognitiveExecutionNodeRunner`).
    public func executeNextWorkspaceOrFanOutChunk(
        toolCalls: [AgentToolCall],
        startingAt callIndex: Int,
        toolContext: AgentToolExecutionContext,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        canIncludeInSubagentBatch: (AgentToolCall) -> Bool = { _ in true },
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)? = nil
    ) async -> WorkspaceOrFanOutChunkOutcome {
        let currentCall = toolCalls[callIndex]
        let outcomes: [(result: AgentToolResult, completedStep: ConversationAgentStepItem)]
        let nextIndex: Int

        if Self.isDelegateSubagentCall(currentCall) {
            var fanOutCalls: [AgentToolCall] = [currentCall]
            var probeIndex = callIndex + 1
            while probeIndex < toolCalls.count {
                let candidate = toolCalls[probeIndex]
                guard Self.isDelegateSubagentCall(candidate),
                      canIncludeInSubagentBatch(candidate) else {
                    break
                }
                fanOutCalls.append(candidate)
                probeIndex += 1
            }
            outcomes = await executeSubagentFanOutBatch(
                calls: fanOutCalls,
                toolContext: toolContext,
                systemHarnessProvider: systemHarnessProvider,
                onStepStarted: onStepStarted,
                onStepCompleted: onStepCompleted,
                onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                onLogEmitted: onLogEmitted,
                onWorkspaceToolCompleted: onWorkspaceToolCompleted
            )
            nextIndex = probeIndex
        } else {
            let singleOutcome = await executeWorkspaceToolCall(
                call: currentCall,
                toolContext: toolContext,
                onStepStarted: onStepStarted,
                onStepCompleted: onStepCompleted,
                onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                onLogEmitted: onLogEmitted,
                onWorkspaceToolCompleted: onWorkspaceToolCompleted
            )
            outcomes = [singleOutcome]
            nextIndex = callIndex + 1
        }

        let didMutateWorkspace = outcomes.contains { !$0.result.modifiedRelativePaths.isEmpty }
        let updatedGraph: ContextGraphSnapshot? = (didMutateWorkspace && toolContext.contextGraphMode.isEnabled)
            ? WorkspaceContextGraphScanner().scanContextGraph(workspaceAuthority: toolContext.workspaceAuthority)
            : nil

        return WorkspaceOrFanOutChunkOutcome(
            outcomes: outcomes,
            updatedContextGraph: updatedGraph,
            nextCallIndex: nextIndex
        )
    }

    /// Дедуплицированно добавляет изменённые относительные пути из результата инструмента в накопительный массив хода (`100% DRY`).
    public static func appendUniqueModifiedPaths(
        from result: AgentToolResult,
        into destination: inout [String]
    ) {
        for path in result.modifiedRelativePaths where !destination.contains(path) {
            destination.append(path)
        }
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
