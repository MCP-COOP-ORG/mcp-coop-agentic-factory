// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+Finalization.swift
// ROLE: Финализация хода резидентного саб-агента, фиксация диффов/артефактов и присоединение <subagent_memory_footprint>.
// BOUNDARIES: Запрещены зависимости от @MainActor, SwiftUI и AppStrings.
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (Slice 2.7b)

import Domain
import Foundation

package extension SubagentOrchestrationService {
    /// Формирует структурированный входной бриф саб-агента с явными директивами разрешённых путей и узлов `.context/`.
    static func formatInboundBrief(
        objective: String,
        allowedPaths: [String],
        targetNodes: [String]
    ) -> String {
        var result = objective.trimmingCharacters(in: .whitespacesAndNewlines)
        if !allowedPaths.isEmpty {
            result += "\(Tokens.allowedPathsDirectiveHeader)\(allowedPaths.joined(separator: HarnessTokens.commaSeparator))"
        }
        if !targetNodes.isEmpty {
            result += "\(Tokens.targetNodesDirectiveHeader)\(targetNodes.joined(separator: HarnessTokens.commaSeparator))"
        }
        return result
    }
}

extension SubagentOrchestrationService {
    func finalizeSubagentTurn(
        callID: String,
        sessionID: UUID,
        roleSpec: SystemHarnessAgentRoleSpec,
        turnResponseEventID: UUID,
        outcome: AgentReActLoopOutcome,
        wasCancelled: Bool
    ) async -> AgentToolResult {
        let targetAgent = roleSpec.actorTag

        if wasCancelled {
            let notice = AgentToolTokens.subagentStoppedByUserNotice
            if (outcome.accumulatedResponse ?? "").isEmpty {
                await uiBridge.onStreamingChunk(targetAgent, notice)
            }
            try? await kernel.recordAgentResponse(
                notice,
                eventID: turnResponseEventID,
                steps: outcome.executedSteps,
                totalDurationMilliseconds: outcome.totalDurationMilliseconds,
                hasFileChangesInTurn: false,
                actorTag: targetAgent
            )
            _ = try? await kernel.recordSubagentLifecycleTransition(
                actorTag: targetAgent,
                state: .stopped,
                resetMemory: false
            )
            let snapshot = workingContextTracker.recordDelegationFinished(
                sessionID: sessionID,
                actorTag: targetAgent,
                finalState: .stopped
            )
            await uiBridge.onStreamingFinished(targetAgent, nil, turnResponseEventID, notice)
            await uiBridge.onSubagentStateUpdated()

            let isHot = kernel.promptCacheCoordinator.hasHotWindow(
                sessionID: sessionID,
                actorTag: targetAgent,
                moduleKind: .execution
            )
            let footprint = SubagentMemoryFootprintFormatter.format(
                roleSpec: roleSpec,
                state: .stopped,
                snapshot: snapshot,
                isKVCacheWarm: isHot
            )
            return AgentToolResult(
                toolCallID: callID,
                toolName: AgentToolTokens.delegateSubagentToolName,
                content: SubagentMemoryFootprintFormatter.appendFootprint(footprint, to: notice),
                isError: false
            )
        }

        switch outcome {
        case let .succeeded(accumulatedResponse, modifiedPaths, executedSteps, totalDuration):
            for relativePath in modifiedPaths {
                let nsPath = relativePath as NSString
                let fileName = nsPath.lastPathComponent
                let normalizedDir = InspectorFileSyntaxTokens.normalizeDirectoryPath(
                    nsPath.deletingLastPathComponent
                )
                try? await kernel.recordFileChange(
                    directoryPath: normalizedDir,
                    fileName: fileName,
                    kind: .modified,
                    actorTag: targetAgent
                )
            }
            _ = try? await kernel.extractAndRecordResponseArtifacts(
                from: accumulatedResponse,
                actorTag: targetAgent
            )
            try? await kernel.recordAgentResponse(
                accumulatedResponse,
                eventID: turnResponseEventID,
                steps: executedSteps,
                totalDurationMilliseconds: totalDuration,
                hasFileChangesInTurn: !modifiedPaths.isEmpty,
                actorTag: targetAgent
            )
            _ = try? await kernel.recordSubagentLifecycleTransition(
                actorTag: targetAgent,
                state: .standby,
                resetMemory: false
            )

            let fallbackTokens = HarnessTokens.estimateTokens(for: accumulatedResponse)
            let snapshot = workingContextTracker.recordDelegationFinished(
                sessionID: sessionID,
                actorTag: targetAgent,
                finalState: .standby,
                fallbackWindowTokens: fallbackTokens
            )
            await uiBridge.onStreamingFinished(targetAgent, nil, turnResponseEventID, accumulatedResponse)
            await uiBridge.onSubagentStateUpdated()
            if !modifiedPaths.isEmpty {
                await uiBridge.onSubagentFilesMutated()
            }

            let isHot = kernel.promptCacheCoordinator.hasHotWindow(
                sessionID: sessionID,
                actorTag: targetAgent,
                moduleKind: .execution
            )
            let footprint = SubagentMemoryFootprintFormatter.format(
                roleSpec: roleSpec,
                state: .standby,
                snapshot: snapshot,
                isKVCacheWarm: isHot
            )
            return AgentToolResult(
                toolCallID: callID,
                toolName: AgentToolTokens.delegateSubagentToolName,
                content: SubagentMemoryFootprintFormatter.appendFootprint(footprint, to: accumulatedResponse),
                isError: false,
                modifiedRelativePaths: modifiedPaths
            )

        case let .failed(errorMessage):
            _ = try? await kernel.recordSubagentLifecycleTransition(
                actorTag: targetAgent,
                state: .standby,
                resetMemory: false
            )
            _ = workingContextTracker.recordDelegationFinished(
                sessionID: sessionID,
                actorTag: targetAgent,
                finalState: .standby
            )
            await uiBridge.onStreamingFinished(targetAgent, errorMessage, turnResponseEventID, "")
            await uiBridge.onSubagentStateUpdated()
            return AgentToolResult(
                toolCallID: callID,
                toolName: AgentToolTokens.delegateSubagentToolName,
                content: errorMessage,
                isError: true
            )
        }
    }

    func formatAvailableSubagentsRoster() -> String {
        systemHarnessProvider.declaredSquadSpecs
            .filter(\.actorTag.isSubAgent)
            .map { "\($0.roleSlug)\(Tokens.rolePairOpen)\($0.actorTag.code)\(Tokens.rolePairClose)" }
            .joined(separator: HarnessTokens.commaSeparator)
    }
}
