// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+Finalization.swift
// ROLE: Форматирование брифа с Pass-by-Pointer <inbound_handoff>, финализация хода, синтез фолбэк-конверта #H-N и <subagent_memory_footprint>.
// BOUNDARIES: Nonisolated-расширение SubagentOrchestrationService; запрещены зависимости от @MainActor, SwiftUI и AppStrings.
// CONTEXT: Завершает делегированный цикл экземпляра агента, гарантируя детерминированный конверт HandoffEnvelope даже без вызова complete_handoff.

package import Domain
import Foundation

package extension SubagentOrchestrationService {
    /// Формирует структурированный входной бриф дочернего агента с инъекцией `<inbound_handoff id="H-N" from="...">`,
    /// `<skill_parameters>` и областей видимости.
    static func formatInboundBrief(
        objective: String,
        allowedPaths: [String],
        targetNodes: [String],
        inboundEnvelopes: [HandoffEnvelope] = [],
        skillParameters: [String: String] = [:]
    ) -> String {
        HandoffPassByPointerService.formatInboundBrief(
            objective: objective,
            allowedPaths: allowedPaths,
            targetNodes: targetNodes,
            inboundEnvelopes: inboundEnvelopes,
            skillParameters: skillParameters
        )
    }

    /// Рендерит канонический XML-блок `<inbound_handoff id="H-N" from="...">...</inbound_handoff>` для передачи знаний
    /// по ссылке (`Pass-by-Pointer`).
    static func formatInboundHandoffXML(_ envelope: HandoffEnvelope) -> String {
        HandoffPassByPointerService.formatInboundHandoffXML(envelope)
    }

    /// Форматирует диагностику провала дочернего агента, явно помечая инфраструктурные сбои/таймауты провайдера.
    static func formatSubagentFailureDiagnostic(
        roleSpec: SystemHarnessAgentRoleSpec,
        agentID: AgentInstanceID? = nil,
        errorMessage: String
    ) -> String {
        let lowercased = errorMessage.lowercased()
        let isProviderOutage = lowercased.contains("llm request failed")
            || lowercased.contains("nsurlerrordomain code=-1001")
            || lowercased.contains("timed out")
            || lowercased.contains("status 503")
            || lowercased.contains("status 429")
            || lowercased.contains("unavailable")
            || lowercased.contains("rate limit")
        guard isProviderOutage else {
            return errorMessage
        }
        let resolvedID = agentID ?? AgentInstanceID(roleSlug: roleSpec.roleSlug)
        return "\(errorMessage)\n[SUBAGENT_PROVIDER_FAILURE]: Agent \(resolvedID.displayLabel) failed due to an upstream LLM provider timeout or unavailability. Do not retry the same delegation in a loop; report the provider issue concisely or proceed with remaining available results."
    }
}

extension SubagentOrchestrationService {
    private enum FinalizationTokens {
        static let handoffHeaderPrefix = "[Handoff: "
        static let handoffHeaderStatusInfix = " | status: "
        static let handoffHeaderClose = "]\n"
    }

    struct SubagentFinalizationInput {
        let callID: String
        let sessionID: UUID
        let targetAgent: AgentInstanceID
        let parentAgentID: AgentInstanceID?
        let roleSpec: SystemHarnessAgentRoleSpec
        let turnResponseEventID: UUID
        let turnSequence: Int
        let outcome: AgentReActLoopOutcome
        let wasCancelled: Bool
        let explicitlyPublishedEnvelope: HandoffEnvelope?
    }

    func finalizeSubagentTurn(
        _ input: SubagentFinalizationInput
    ) async -> AuthorVerifierTurnStep {
        if input.wasCancelled {
            let cancelledResult = await finalizeCancelledSubagentTurn(input)
            return AuthorVerifierTurnStep(
                toolResult: cancelledResult,
                envelope: input.explicitlyPublishedEnvelope,
                wasCancelled: true
            )
        }

        switch input.outcome {
        case let .succeeded(accumulatedResponse, modifiedPaths, executedSteps, totalDuration):
            return await finalizeSucceededSubagentTurn(
                input: input,
                result: SucceededSubagentPayload(
                    response: accumulatedResponse,
                    modifiedPaths: modifiedPaths,
                    steps: executedSteps,
                    duration: totalDuration
                )
            )
        case let .failed(errorMessage):
            return await finalizeFailedSubagentTurn(input: input, errorMessage: errorMessage)
        }
    }

    private func finalizeCancelledSubagentTurn(
        _ input: SubagentFinalizationInput
    ) async -> AgentToolResult {
        let targetAgent = input.targetAgent
        let notice = AgentToolTokens.subagentStoppedByUserNotice
        if (input.outcome.accumulatedResponse ?? "").isEmpty {
            await uiBridge.onStreamingChunk(targetAgent, notice)
        }
        try? await kernel.recordAgentResponse(
            notice,
            sessionID: input.sessionID,
            eventID: input.turnResponseEventID,
            steps: input.outcome.executedSteps,
            totalDurationMilliseconds: input.outcome.totalDurationMilliseconds,
            hasFileChangesInTurn: false,
            actorTag: targetAgent
        )
        _ = try? await kernel.recordSubagentLifecycleTransition(
            sessionID: input.sessionID,
            actorTag: targetAgent,
            state: .stopped,
            resetMemory: false
        )
        _ = agentTreeRegistry.transitionLifecycleState(
            sessionID: input.sessionID,
            agentID: targetAgent,
            to: .standby
        )
        let snapshot = workingContextTracker.recordDelegationFinished(
            sessionID: input.sessionID,
            actorTag: targetAgent,
            finalState: .stopped
        )
        await uiBridge.onStreamingFinished(targetAgent, nil, input.turnResponseEventID, notice)
        await uiBridge.onSubagentStateUpdated()

        let isHot = kernel.promptCacheCoordinator.hasHotWindow(
            sessionID: input.sessionID,
            actorTag: targetAgent,
            moduleKind: .execution
        )
        let footprint = SubagentMemoryFootprintFormatter.format(
            roleSpec: input.roleSpec,
            agentID: targetAgent,
            state: .stopped,
            snapshot: snapshot,
            isKVCacheWarm: isHot
        )
        return AgentToolResult(
            toolCallID: input.callID,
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
        input: SubagentFinalizationInput,
        result: SucceededSubagentPayload
    ) async -> AuthorVerifierTurnStep {
        let targetAgent = input.targetAgent
        await persistSucceededSubagentOutcome(
            sessionID: input.sessionID,
            targetAgent: targetAgent,
            turnResponseEventID: input.turnResponseEventID,
            result: result
        )
        let fallbackTokens = HarnessTokens.estimateTokens(for: result.response)
        let snapshot = workingContextTracker.recordDelegationFinished(
            sessionID: input.sessionID,
            actorTag: targetAgent,
            finalState: .standby,
            fallbackWindowTokens: fallbackTokens
        )
        _ = agentTreeRegistry.transitionLifecycleState(
            sessionID: input.sessionID,
            agentID: targetAgent,
            to: .standby,
            markWarmHistory: true
        )

        let resolvedEnvelope: HandoffEnvelope = if let explicit = input.explicitlyPublishedEnvelope {
            explicit
        } else {
            await synthesizeAndPublishFallbackHandoff(
                input: input,
                responseText: result.response,
                modifiedPaths: result.modifiedPaths,
                snapshot: snapshot
            )
        }

        await uiBridge.onStreamingFinished(targetAgent, nil, input.turnResponseEventID, result.response)
        await uiBridge.onSubagentStateUpdated()
        if !result.modifiedPaths.isEmpty {
            await uiBridge.onSubagentFilesMutated()
        }

        let toolResult = buildSucceededSubagentToolResult(
            input: input,
            result: result,
            snapshot: snapshot,
            resolvedEnvelope: resolvedEnvelope
        )
        return AuthorVerifierTurnStep(toolResult: toolResult, envelope: resolvedEnvelope)
    }

    private func buildSucceededSubagentToolResult(
        input: SubagentFinalizationInput,
        result: SucceededSubagentPayload,
        snapshot: SubagentWorkingContextSnapshot,
        resolvedEnvelope: HandoffEnvelope
    ) -> AgentToolResult {
        let isHot = kernel.promptCacheCoordinator.hasHotWindow(
            sessionID: input.sessionID,
            actorTag: input.targetAgent,
            moduleKind: .execution
        )
        let footprint = SubagentMemoryFootprintFormatter.format(
            roleSpec: input.roleSpec,
            agentID: input.targetAgent,
            state: .standby,
            snapshot: snapshot,
            isKVCacheWarm: isHot
        )
        let handoffBanner = "\(FinalizationTokens.handoffHeaderPrefix)\(resolvedEnvelope.id.displayTag)"
            + "\(FinalizationTokens.handoffHeaderStatusInfix)\(resolvedEnvelope.status.rawValue)\(FinalizationTokens.handoffHeaderClose)"
        let bodyText = result.response.trimmedNonEmpty ?? resolvedEnvelope.summary
        return AgentToolResult(
            toolCallID: input.callID,
            toolName: AgentToolTokens.delegateSubagentToolName,
            content: SubagentMemoryFootprintFormatter.appendFootprint(footprint, to: handoffBanner + bodyText),
            isError: false,
            modifiedRelativePaths: result.modifiedPaths
        )
    }

    private func synthesizeAndPublishFallbackHandoff(
        input: SubagentFinalizationInput,
        responseText: String,
        modifiedPaths: [String],
        snapshot: SubagentWorkingContextSnapshot
    ) async -> HandoffEnvelope {
        await HandoffPassByPointerService().synthesizeAndPublishFallbackEnvelope(
            FallbackHandoffSynthesisRequest(
                sessionID: input.sessionID,
                authorAgentID: input.targetAgent,
                authorRoleSlug: input.roleSpec.roleSlug,
                recipientAgentID: input.parentAgentID,
                responseText: responseText,
                modifiedPaths: modifiedPaths,
                workingSnapshot: snapshot,
                turnSequence: input.turnSequence
            ),
            kernel: kernel,
            agentTreeRegistry: agentTreeRegistry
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
        input: SubagentFinalizationInput,
        errorMessage: String
    ) async -> AuthorVerifierTurnStep {
        let targetAgent = input.targetAgent
        let watchdogEnvelope: HandoffEnvelope? = if let existing = input.explicitlyPublishedEnvelope {
            existing
        } else {
            await stallWatchdog.inspectErrorAndReportIfDegraded(
                target: SquadWatchdogTarget(
                    sessionID: input.sessionID,
                    agentID: targetAgent,
                    parentAgentID: input.parentAgentID,
                    turnSequence: input.turnSequence
                ),
                errorMessage: errorMessage
            )
        }

        let targetTreeState: AgentLifecycleState = (watchdogEnvelope != nil) ? .stalled : .standby
        _ = agentTreeRegistry.transitionLifecycleState(
            sessionID: input.sessionID,
            agentID: targetAgent,
            to: targetTreeState
        )
        _ = try? await kernel.recordSubagentLifecycleTransition(
            sessionID: input.sessionID,
            actorTag: targetAgent,
            state: (watchdogEnvelope != nil) ? .stopped : .standby,
            resetMemory: false
        )
        _ = workingContextTracker.recordDelegationFinished(
            sessionID: input.sessionID,
            actorTag: targetAgent,
            finalState: (watchdogEnvelope != nil) ? .stopped : .standby
        )
        await uiBridge.onStreamingFinished(targetAgent, errorMessage, input.turnResponseEventID, "")
        await uiBridge.onSubagentStateUpdated()

        let diagnostic = Self.formatSubagentFailureDiagnostic(
            roleSpec: input.roleSpec,
            agentID: targetAgent,
            errorMessage: errorMessage
        )
        let toolResult = AgentToolResult(
            toolCallID: input.callID,
            toolName: AgentToolTokens.delegateSubagentToolName,
            content: diagnostic,
            isError: true
        )
        return AuthorVerifierTurnStep(toolResult: toolResult, envelope: watchdogEnvelope)
    }

    func formatAvailableSubagentsRoster() -> String {
        let rootSlug = systemHarnessProvider.defaultSessionPreset.rootRoleSlug
        return systemHarnessProvider.declaredSquadSpecs
            .filter { $0.roleSlug.caseInsensitiveCompare(rootSlug) != .orderedSame }
            .map { spec in
                let agentID = AgentInstanceID(roleSlug: spec.roleSlug)
                return "\(spec.roleSlug)\(Tokens.rolePairOpen)\(agentID.code)\(Tokens.rolePairClose)"
            }
            .joined(separator: HarnessTokens.commaSeparator)
    }
}
