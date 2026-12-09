// ABOUTME: EngineRuntime/Execution/Runners/CognitiveNodeChainExecutor+SubagentFanOut.swift
// ROLE: Параллельное fan-out исполнение пакетов delegate_subagent по уникальным AgentInstanceID и координация кеша чтения Контура #4.
// BOUNDARIES: Nonisolated-расширение; запрещены Task.detached, UI-колбэки на @MainActor и дублирующий модификатор package внутри package extension.
// CONTEXT: Обеспечивает конкурентные полосы withTaskGroup для нескольких экземпляров одной роли (implementer-1..N) без коллизий ключей.

package import Domain
import EngineContext
import Foundation
import SystemHarness

package extension CognitiveNodeChainExecutor {
    private enum FanOutTokens {
        static let roleSlugAlias = "role_slug"
    }

    private enum FanOutLaneKey: Hashable, Sendable {
        case explicitInstance(AgentInstanceID)
        case distinctParallelSlot(roleSlug: String, batchSlot: Int)
        case unresolvedRawIdentifier(String, batchSlot: Int)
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

    /// Проверяет, является ли вызов инструмента обращением к `delegate_subagent`.
    static func isDelegateSubagentCall(_ call: AgentToolCall) -> Bool {
        call.toolName == AgentToolTokens.delegateSubagentToolName
    }

    /// Выполняет пакет вызовов `delegate_subagent`: разные экземпляры `AgentInstanceID` (включая `implementer-1`,
    /// `implementer-2`, `implementer-3`) работают параллельно в `withTaskGroup`, вызовы к одному явному
    /// `AgentInstanceID`
    /// сериализуются в его индивидуальной полосе (`lane`), а исходный порядок результатов сохраняется.
    func executeSubagentFanOutBatch(
        calls: [AgentToolCall],
        toolContext: AgentToolExecutionContext,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)? = nil,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)? = nil
    ) async -> [(result: AgentToolResult, completedStep: ConversationAgentStepItem)] {
        guard !calls.isEmpty else { return [] }
        if calls.count == 1, let singleCall = calls.first {
            let outcome = await executeWorkspaceToolCall(
                call: singleCall, toolContext: toolContext,
                onStepStarted: onStepStarted, onStepCompleted: onStepCompleted,
                onCaptureFileCheckpoint: onCaptureFileCheckpoint, onLogEmitted: onLogEmitted,
                onWorkspaceToolCompleted: onWorkspaceToolCompleted
            )
            return [outcome]
        }

        let lanes = Self.buildSubagentLanes(from: calls, systemHarnessProvider: systemHarnessProvider)
        let collectedOutcomes: [IndexedSubagentOutcome] = await withTaskGroup(
            of: [IndexedSubagentOutcome].self
        ) { group in
            for lane in lanes {
                group.addTask {
                    var laneResults: [IndexedSubagentOutcome] = []
                    laneResults.reserveCapacity(lane.count)
                    for item in lane {
                        let (toolResult, completedStep) = await self.executeWorkspaceToolCall(
                            call: item.call, toolContext: toolContext,
                            onStepStarted: onStepStarted, onStepCompleted: onStepCompleted,
                            onCaptureFileCheckpoint: onCaptureFileCheckpoint, onLogEmitted: onLogEmitted,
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

    private static func buildSubagentLanes(
        from calls: [AgentToolCall],
        systemHarnessProvider: any SystemHarnessProviding
    ) -> [[IndexedSubagentCall]] {
        var orderedLaneKeys: [FanOutLaneKey] = []
        var lanesByKey: [FanOutLaneKey: [IndexedSubagentCall]] = [:]
        var nextAutoSlotByRoleSlug: [String: Int] = [:]

        for (index, call) in calls.enumerated() {
            let laneKey = resolveLaneKey(
                for: call,
                fallbackIndex: index,
                nextAutoSlotByRoleSlug: &nextAutoSlotByRoleSlug,
                systemHarnessProvider: systemHarnessProvider
            )
            if lanesByKey[laneKey] == nil {
                orderedLaneKeys.append(laneKey)
                lanesByKey[laneKey] = []
            }
            lanesByKey[laneKey]?.append(IndexedSubagentCall(originalIndex: index, call: call))
        }

        return orderedLaneKeys.compactMap { lanesByKey[$0] }
    }

    /// Результат исполнения одиночного инструмента рабочей области либо сгруппированного пакета `delegate_subagent`.
    struct WorkspaceOrFanOutChunkOutcome: Sendable {
        package let outcomes: [(result: AgentToolResult, completedStep: ConversationAgentStepItem)]
        package let updatedContextGraph: ContextGraphSnapshot?
        package let nextCallIndex: Int

        package init(
            outcomes: [(result: AgentToolResult, completedStep: ConversationAgentStepItem)],
            updatedContextGraph: ContextGraphSnapshot?,
            nextCallIndex: Int
        ) {
            self.outcomes = outcomes
            self.updatedContextGraph = updatedContextGraph
            self.nextCallIndex = nextCallIndex
        }
    }

    struct WorkspaceChunkCallbacks: Sendable {
        let onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?
        let onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
        let onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)?

        init(
            onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
            onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
            onCaptureFileCheckpoint: (@Sendable (String) async -> Void)? = nil,
            onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
            onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)? = nil
        ) {
            self.onStepStarted = onStepStarted
            self.onStepCompleted = onStepCompleted
            self.onCaptureFileCheckpoint = onCaptureFileCheckpoint
            self.onLogEmitted = onLogEmitted
            self.onWorkspaceToolCompleted = onWorkspaceToolCompleted
        }
    }

    /// Выполняет пакет подряд идущих вызовов `delegate_subagent` или один прямой вызов инструмента рабочей области,
    /// автоматически пересканируя `.context/` при файловых мутациях (`100% DRY` для `Loop`, `Graph` и `Execute`).
    func executeNextWorkspaceOrFanOutChunk(
        toolCalls: [AgentToolCall],
        startingAt callIndex: Int,
        toolContext: AgentToolExecutionContext,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        canIncludeInSubagentBatch: (AgentToolCall) -> Bool = { _ in true },
        callbacks: WorkspaceChunkCallbacks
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
                calls: fanOutCalls, toolContext: toolContext,
                systemHarnessProvider: systemHarnessProvider,
                onStepStarted: callbacks.onStepStarted, onStepCompleted: callbacks.onStepCompleted,
                onCaptureFileCheckpoint: callbacks.onCaptureFileCheckpoint, onLogEmitted: callbacks.onLogEmitted,
                onWorkspaceToolCompleted: callbacks.onWorkspaceToolCompleted
            )
            nextIndex = probeIndex
        } else {
            let singleOutcome = await executeWorkspaceToolCall(
                call: currentCall, toolContext: toolContext,
                onStepStarted: callbacks.onStepStarted, onStepCompleted: callbacks.onStepCompleted,
                onCaptureFileCheckpoint: callbacks.onCaptureFileCheckpoint, onLogEmitted: callbacks.onLogEmitted,
                onWorkspaceToolCompleted: callbacks.onWorkspaceToolCompleted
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

    /// Дедуплицированно добавляет изменённые относительные пути из результата инструмента в накопительный массив хода.
    static func appendUniqueModifiedPaths(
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
        nextAutoSlotByRoleSlug: inout [String: Int],
        systemHarnessProvider: any SystemHarnessProviding
    ) -> FanOutLaneKey {
        guard let args = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON) else {
            return .unparsedCall(fallbackIndex)
        }

        if let rawExplicitID = AgentToolArgumentDecoder.optionalString(AgentToolTokens.agentIDParam, in: args)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           let explicitInstanceID = AgentInstanceID(rawValue: rawExplicitID) {
            return .explicitInstance(explicitInstanceID)
        }

        guard let rawTarget = AgentToolArgumentDecoder.optionalString(
                  AgentToolTokens.agentParam,
                  aliases: [FanOutTokens.roleSlugAlias],
                  in: args
              )?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawTarget.isEmpty else {
            return .unparsedCall(fallbackIndex)
        }

        if let directInstanceID = AgentInstanceID(rawValue: rawTarget) {
            return .explicitInstance(directInstanceID)
        }

        if let spec = systemHarnessProvider.resolveRoleBlueprint(by: rawTarget) {
            let slot = (nextAutoSlotByRoleSlug[spec.roleSlug] ?? 0) + 1
            nextAutoSlotByRoleSlug[spec.roleSlug] = slot
            return .distinctParallelSlot(roleSlug: spec.roleSlug, batchSlot: slot)
        }
        return .unresolvedRawIdentifier(rawTarget.lowercased(), batchSlot: fallbackIndex)
    }
}

extension CognitiveNodeChainExecutor {
    /// Применяет дедупликацию чтения (`SHA-256`) либо инвалидацию Контура #4 по результатам вызова инструмента рабочей
    /// области.
    func applyContour4ReadCacheOrInvalidation(
        call: AgentToolCall,
        resolvedToolKind: AgentToolKind?,
        targetPath: String?,
        rawResult: AgentToolResult,
        toolContext: AgentToolExecutionContext
    ) -> AgentToolResult {
        guard !rawResult.isError else { return rawResult }
        let sessionID = toolContext.sessionID
        let actorTag = toolContext.actorTag
        let moduleKind = toolContext.activeModuleKind ?? .thinking
        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)

        switch resolvedToolKind {
        case .readFile:
            let args = (try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON)) ?? [:]
            let rawPath = (args[AgentToolTokens.pathParam] as? String) ?? targetPath ?? ""
            let targetKey = ToolOutputReadCacheStore.makeReadFileTargetKey(
                path: rawPath,
                startLine: args[AgentToolTokens.startLineParam] as? Int,
                endLine: args[AgentToolTokens.endLineParam] as? Int
            )
            return deduplicateReadToolResult(targetKey: targetKey, branchKey: branchKey, rawResult: rawResult)

        case .queryContext:
            let args = (try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON)) ?? [:]
            let query = (args[AgentToolTokens.nodeIDParam] as? String)
                ?? (args[AgentToolTokens.queryParam] as? String)
                ?? targetPath
                ?? ""
            let targetKey = ToolOutputReadCacheStore.makeQueryContextTargetKey(
                query: query,
                depth: args[AgentToolTokens.depthParam] as? Int,
                includeAST: args[AgentToolTokens.includeASTParam] as? Bool
            )
            return deduplicateReadToolResult(targetKey: targetKey, branchKey: branchKey, rawResult: rawResult)

        case .writeFile, .editFile:
            var invalidatedPaths = Set(rawResult.modifiedRelativePaths)
            if let targetPath, !targetPath.isEmpty {
                invalidatedPaths.insert(targetPath)
            }
            for path in invalidatedPaths {
                readCacheStore.invalidateFile(sessionID: sessionID, relativePath: path)
            }
            return rawResult

        case .runCommand:
            readCacheStore.invalidateBranchOnCommandOrCompaction(
                sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind
            )
            return rawResult

        case .searchCodebase, .delegateSubagent,
             .searchRoleBlueprints, .completeHandoff, .advancePhase,
             .browserNavigate, .browserSnapshot, .browserAct, .browserScreenshot,
             .none:
            return rawResult
        }
    }

    private func deduplicateReadToolResult(
        targetKey: String,
        branchKey: AgentBranchCacheKey,
        rawResult: AgentToolResult
    ) -> AgentToolResult {
        let stepIndex = readCacheStore.currentStepIndex(for: branchKey)
        let dedup = readCacheStore.deduplicateIfUnchanged(
            branch: branchKey,
            stepIndex: stepIndex,
            toolName: rawResult.toolName,
            targetKey: targetKey,
            freshOutput: rawResult.content
        )
        guard dedup.wasCacheHit else { return rawResult }
        readCacheStore.recordReadCacheHit(branchKey: branchKey, savedTokens: dedup.savedTokens)
        return AgentToolResult(
            toolCallID: rawResult.toolCallID,
            toolName: rawResult.toolName,
            content: dedup.output,
            isError: false,
            modifiedRelativePaths: rawResult.modifiedRelativePaths
        )
    }
}
