// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+Finalization.swift
// ROLE: Форматирование входного брифа, финализация хода резидентного субагента, фиксация диффов/артефактов и присоединение <subagent_memory_footprint>.
// BOUNDARIES: Nonisolated-расширение SubagentOrchestrationService; запрещены зависимости от @MainActor, SwiftUI и AppStrings.
// CONTEXT: Завершает делегированный цикл в SubagentOrchestrationService, обновляя SubagentWorkingContextTracker и возвращая результат в [MA].

package import Domain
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

    /// Форматирует диагностику провала саб-агента, явно помечая инфраструктурные сбои/таймауты провайдера, чтобы `[MA]`
    /// не зацикливал повторный спавн.
    static func formatSubagentFailureDiagnostic(
        roleSpec: SystemHarnessAgentRoleSpec,
        errorMessage: String
    ) -> String {
        let lowercased = errorMessage.lowercased()
        let isProviderOutage = lowercased.contains("llm request failed")
            || lowercased.contains("nsurlerrordomain code=-1001")
            || lowercased.contains("timed out")
            || lowercased.contains("status 503")
            || lowercased.contains("unavailable")
            || lowercased.contains("rate limit")
        guard isProviderOutage else {
            return errorMessage
        }
        let agentID = AgentInstanceID(roleSlug: roleSpec.roleSlug)
        return "\(errorMessage)\n[SUBAGENT_PROVIDER_FAILURE]: Subagent \(agentID.displayLabel) failed due to an upstream LLM provider timeout or unavailability. Do not retry the same delegation in a loop; report the provider issue concisely or proceed with remaining available results."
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
        if wasCancelled {
            return await finalizeCancelledSubagentTurn(
                callID: callID,
                sessionID: sessionID,
                roleSpec: roleSpec,
                turnResponseEventID: turnResponseEventID,
                outcome: outcome
            )
        }

        switch outcome {
        case let .succeeded(accumulatedResponse, modifiedPaths, executedSteps, totalDuration):
            return await finalizeSucceededSubagentTurn(
                callID: callID,
                sessionID: sessionID,
                roleSpec: roleSpec,
                turnResponseEventID: turnResponseEventID,
                result: SucceededSubagentPayload(
                    response: accumulatedResponse,
                    modifiedPaths: modifiedPaths,
                    steps: executedSteps,
                    duration: totalDuration
                )
            )
        case let .failed(errorMessage):
            return await finalizeFailedSubagentTurn(
                callID: callID,
                sessionID: sessionID,
                roleSpec: roleSpec,
                turnResponseEventID: turnResponseEventID,
                errorMessage: errorMessage
            )
        }
    }

    private func finalizeCancelledSubagentTurn(
        callID: String,
        sessionID: UUID,
        roleSpec: SystemHarnessAgentRoleSpec,
        turnResponseEventID: UUID,
        outcome: AgentReActLoopOutcome
    ) async -> AgentToolResult {
        let targetAgent = AgentInstanceID(roleSlug: roleSpec.roleSlug)
        let notice = AgentToolTokens.subagentStoppedByUserNotice
        if (outcome.accumulatedResponse ?? "").isEmpty {
            await uiBridge.onStreamingChunk(targetAgent, notice)
        }
        try? await kernel.recordAgentResponse(
            notice,
            sessionID: sessionID,
            eventID: turnResponseEventID,
            steps: outcome.executedSteps,
            totalDurationMilliseconds: outcome.totalDurationMilliseconds,
            hasFileChangesInTurn: false,
            actorTag: targetAgent
        )
        _ = try? await kernel.recordSubagentLifecycleTransition(
            sessionID: sessionID,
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

    private struct SucceededSubagentPayload {
        let response: String
        let modifiedPaths: [String]
        let steps: [ConversationAgentStepItem]
        let duration: Int
    }

    private func finalizeSucceededSubagentTurn(
        callID: String,
        sessionID: UUID,
        roleSpec: SystemHarnessAgentRoleSpec,
        turnResponseEventID: UUID,
        result: SucceededSubagentPayload
    ) async -> AgentToolResult {
        let targetAgent = AgentInstanceID(roleSlug: roleSpec.roleSlug)
        await persistSucceededSubagentOutcome(
            sessionID: sessionID,
            targetAgent: targetAgent,
            turnResponseEventID: turnResponseEventID,
            result: result
        )
        let fallbackTokens = HarnessTokens.estimateTokens(for: result.response)
        let snapshot = workingContextTracker.recordDelegationFinished(
            sessionID: sessionID,
            actorTag: targetAgent,
            finalState: .standby,
            fallbackWindowTokens: fallbackTokens
        )
        await uiBridge.onStreamingFinished(targetAgent, nil, turnResponseEventID, result.response)
        await uiBridge.onSubagentStateUpdated()
        if !result.modifiedPaths.isEmpty {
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
            content: SubagentMemoryFootprintFormatter.appendFootprint(footprint, to: result.response),
            isError: false,
            modifiedRelativePaths: result.modifiedPaths
        )
    }

    private func persistSucceededSubagentOutcome(
        sessionID: UUID,
        targetAgent: AgentActorTag,
        turnResponseEventID: UUID,
        result: SucceededSubagentPayload
    ) async {
        for relativePath in result.modifiedPaths {
            let nsPath = relativePath as NSString
            let normalizedDir = InspectorFileSyntaxTokens.normalizeDirectoryPath(nsPath.deletingLastPathComponent)
            try? await kernel.recordFileChange(
                sessionID: sessionID,
                directoryPath: normalizedDir,
                fileName: nsPath.lastPathComponent,
                kind: .modified,
                actorTag: targetAgent
            )
        }
        _ = try? await kernel.extractAndRecordResponseArtifacts(
            from: result.response,
            sessionID: sessionID,
            actorTag: targetAgent
        )
        try? await kernel.recordAgentResponse(
            result.response,
            sessionID: sessionID,
            eventID: turnResponseEventID,
            steps: result.steps,
            totalDurationMilliseconds: result.duration,
            hasFileChangesInTurn: !result.modifiedPaths.isEmpty,
            actorTag: targetAgent
        )
        _ = try? await kernel.recordSubagentLifecycleTransition(
            sessionID: sessionID,
            actorTag: targetAgent,
            state: .standby,
            resetMemory: false
        )
    }

    private func finalizeFailedSubagentTurn(
        callID: String,
        sessionID: UUID,
        roleSpec: SystemHarnessAgentRoleSpec,
        turnResponseEventID: UUID,
        errorMessage: String
    ) async -> AgentToolResult {
        let targetAgent = AgentInstanceID(roleSlug: roleSpec.roleSlug)
        _ = try? await kernel.recordSubagentLifecycleTransition(
            sessionID: sessionID,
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
            content: Self.formatSubagentFailureDiagnostic(roleSpec: roleSpec, errorMessage: errorMessage),
            isError: true
        )
    }

    func formatAvailableSubagentsRoster() -> String {
        systemHarnessProvider.declaredSquadSpecs
            .filter { $0.roleSlug != AgentInstanceID.defaultRootRoleSlug }
            .map { spec in
                let agentID = AgentInstanceID(roleSlug: spec.roleSlug)
                return "\(spec.roleSlug)\(Tokens.rolePairOpen)\(agentID.code)\(Tokens.rolePairClose)"
            }
            .joined(separator: HarnessTokens.commaSeparator)
    }
}
