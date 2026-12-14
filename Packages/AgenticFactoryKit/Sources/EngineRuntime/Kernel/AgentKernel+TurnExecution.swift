// ABOUTME: EngineRuntime/Kernel/AgentKernel+TurnExecution.swift
// ROLE: Исполнение оффлайн- и онлайн-ходов ReAct/CognitiveGraph с асинхронным стримингом событий и координацией рантайм-раннеров.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, @Observable и AppStrings; все колбэки строго @Sendable (...) async -> Void.
// CONTEXT: Компилирует системный промпт и активные MCP-инструменты для хода агента, связывая AgentKernel с раннерами выполнения.

package import Domain
package import Foundation
import EngineSandbox
import SystemHarness

package extension AgentKernel {
    /// Принимает промпт пользователя, прогоняет `UserPromptSubmit`, сохраняет событие в `JSONL` и опционально логирует
    /// оффлайн-подтверждение.
    @discardableResult
    func submitUserPrompt(
        _ prompt: String,
        sessionID: UUID,
        eventID: UUID = UUID(),
        attachments: [AgentArtifactItem] = [],
        mentions: [AtMentionAttachment] = [],
        slashCommandSlug: String? = nil,
        actorTag: AgentActorTag = .defaultRoot,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = [],
        emitOfflineAcknowledgementLog: Bool = true
    ) async throws -> (eventID: UUID?, decisions: [AgentHookDecision]) {
        if actorTag.isDefaultRoot, case .ready = state(for: sessionID) {
            _ = try await ensureIsolatedSnapshotIfProjectCheckoutBusy(sessionID: sessionID)
        }
        let authority = try await resolveAuthorityForPrompt(
            sessionID: sessionID,
            actorTag: actorTag,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
        sessions[sessionID]?.activeExecutingAgents.insert(actorTag)
        sessions[sessionID]?.state = .executingTurn(authority)
        touchSessionAccess(sessionID)
        defer {
            _ = sessions[sessionID]?.activeExecutingAgents.remove(actorTag)
            if sessions[sessionID]?.activeExecutingAgents.isEmpty == true,
               case .executingTurn = sessions[sessionID]?.state {
                sessions[sessionID]?.state = .ready(authority)
            }
        }

        let decisions = try await dispatchAndRecordHooks(
            eventKind: .userPromptSubmit,
            authority: authority,
            actorTag: actorTag,
            activeHookTileIDs: activeHookTileIDs,
            userPrompt: prompt,
            customHooks: customHooks
        )
        guard decisions.allSatisfy(\.isAllowed) else {
            releaseDirectCheckoutReservation(for: sessionID)
            return (nil, decisions)
        }

        let event = try await recordAndPublish(
            eventID: eventID,
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .userPromptSubmitted(
                promptPreview: prompt,
                blobReference: nil,
                attachments: attachments,
                slashCommandSlug: slashCommandSlug,
                mentions: mentions
            )
        )
        if actorTag.isDefaultRoot {
            sessions[sessionID]?.lastSubmittedUserPromptEventID = event.id
        }
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID, autoTitleFromPrompt: prompt)
        if emitOfflineAcknowledgementLog {
            try await emitOfflinePromptAck(sessionID: authority.sessionID, actorTag: actorTag)
        }
        return (event.id, decisions)
    }

    /// Выполняет полный онлайн-ход агента в режиме `Loop` или `Graph` с асинхронным стримингом, телеметрией и записью в
    /// `JSONL`.
    func executeOnlineTurn(
        _ request: AgentKernelOnlineTurnRequest,
        toolDispatcher: any AgentToolDispatching,
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        decisionsClient: any LLMDecisionsClientProtocol = URLSessionLLMDecisionsClient(),
        promptBuilder: HarnessSystemPromptBuilder? = nil,
        mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler = MCPProgressiveDisclosureCompiler(),
        cancellationRegistry: AgentTurnCancellationRegistry,
        callbacks: AgentKernelTurnCallbacks = .noop
    ) async throws -> AgentKernelOnlineTurnResult {
        let sessionID = request.sessionID
        if request.actorTag.isDefaultRoot, case .ready = state(for: sessionID) {
            _ = try await ensureIsolatedSnapshotIfProjectCheckoutBusy(sessionID: sessionID)
        }
        let authority = try beginAgentTurnExecution(sessionID: sessionID, actorTag: request.actorTag)
        defer {
            endAgentTurnExecution(sessionID: sessionID, actorTag: request.actorTag)
        }
        let segmentRecorder = TurnTimelineSegmentRecorder()
        let bridgedCallbacks = bridgingTurnCallbacks(callbacks, sessionID: sessionID, segmentRecorder: segmentRecorder)
        await bridgedCallbacks.onActiveModuleChanged(request.actorTag, .thinking)

        let turnResponseEventID = UUID()
        let turnID = request.turnID ?? lastSubmittedUserPromptEventID(for: sessionID) ?? turnResponseEventID
        let setup = await prepareOnlineTurnSetup(
            request: request, authority: authority, turnID: turnID,
            promptBuilder: promptBuilder, mcpDisclosureCompiler: mcpDisclosureCompiler
        )
        await bridgedCallbacks.onTelemetryUpdated(setup.runningTurn)
        if let activationStep = setup.activationStep {
            await bridgedCallbacks.onStepStarted(request.actorTag, activationStep)
            await bridgedCallbacks.onStepCompleted(request.actorTag, activationStep)
        }

        let runnerInput = makeOnlineTurnRunnerInput(
            request: request, authority: authority, turnID: turnID,
            turnResponseEventID: turnResponseEventID, setup: setup,
            services: OnlineTurnServices(
                toolDispatcher: toolDispatcher, keychainStore: keychainStore, llmClient: llmClient,
                decisionsClient: decisionsClient, cancellationRegistry: cancellationRegistry,
                callbacks: bridgedCallbacks
            )
        )
        let (outcome, wasCancelled) = await runOnlineRunner(input: runnerInput)
        await bridgedCallbacks.onTelemetryUpdated(nil)
        return await finalizeOnlineTurnResult(OnlineTurnFinalizationInput(
            request: request, turnID: turnID, turnResponseEventID: turnResponseEventID,
            activationStep: setup.activationStep, segmentRecorder: segmentRecorder,
            outcome: outcome, wasCancelled: wasCancelled
        ))
    }

    private struct OnlineTurnFinalizationInput {
        let request: AgentKernelOnlineTurnRequest
        let turnID: UUID
        let turnResponseEventID: UUID
        let activationStep: ConversationAgentStepItem?
        let segmentRecorder: TurnTimelineSegmentRecorder
        let outcome: AgentReActLoopOutcome
        let wasCancelled: Bool
    }

    private func finalizeOnlineTurnResult(_ input: OnlineTurnFinalizationInput) async -> AgentKernelOnlineTurnResult {
        guard !input.wasCancelled, case let .succeeded(response, modifiedPaths, steps, duration) = input.outcome else {
            return await finalizeUnsuccessfulTurn(
                request: input.request,
                turnID: input.turnID,
                outcome: input.outcome,
                wasCancelled: input.wasCancelled
            )
        }
        return await finalizeSucceededTurn(
            request: input.request,
            turnID: input.turnID,
            turnResponseEventID: input.turnResponseEventID,
            activationStep: input.activationStep,
            outcome: input.outcome,
            result: SucceededTurnPayload(
                response: response,
                modifiedPaths: modifiedPaths,
                steps: steps,
                duration: duration,
                segmentRecorder: input.segmentRecorder
            )
        )
    }
}

private struct OnlineTurnServices {
    let toolDispatcher: any AgentToolDispatching
    let keychainStore: any LLMKeychainStoring
    let llmClient: any LLMStreamingClientProtocol
    let decisionsClient: any LLMDecisionsClientProtocol
    let cancellationRegistry: AgentTurnCancellationRegistry
    let callbacks: AgentKernelTurnCallbacks
}

private struct CompiledPromptsAndMCPTools {
    let thinkingPrompt: String?
    let decisionPrompt: String?
    let executionPrompt: String?
    let allowedSkillDirs: [String]
    let executionChain: [LLMModelDescriptor]
    let thinkingTools: [AgentToolDefinition]
    let executionTools: [AgentToolDefinition]
}

private struct PreparedOnlineTurnSetup {
    let chatMessages: [LLMChatMessage]
    let thinkingSystemPrompt: String?
    let decisionSystemPrompt: String?
    let executionSystemPrompt: String?
    let executionChain: [LLMModelDescriptor]
    let thinkingTools: [AgentToolDefinition]
    let executionTools: [AgentToolDefinition]
    let toolContext: AgentToolExecutionContext
    let readOnlyMCPNames: Set<String>
    let turnIndex: Int
    let runningTurn: AgentTelemetryTurnSummary
    let activationStep: ConversationAgentStepItem?
}

extension AgentKernel {
    private func resolveAuthorityForPrompt(
        sessionID: UUID,
        actorTag: AgentActorTag,
        activeHookTileIDs: [String],
        customHooks: [AgentHookDescriptor]
    ) async throws -> WorkspaceAuthority {
        if let inFlightBootstrap = bootstrappingTasks[sessionID] {
            return try await inFlightBootstrap.value
        }
        let sessionState = state(for: sessionID)
        switch sessionState {
        case .uninitialized:
            return try await bootstrapSession(
                sessionID: sessionID,
                activeHookTileIDs: activeHookTileIDs,
                customHooks: customHooks
            )
        case let .ready(activeAuthority):
            return activeAuthority
        case let .executingTurn(activeAuthority)
            where !actorTag.isDefaultRoot && !activeExecutingAgents(for: sessionID).contains(actorTag):
            return activeAuthority
        case .bootstrappingSession, .executingTurn, .terminated:
            throw AgentKernelError.invalidStateTransition(current: sessionState.label, expected: State.readyLabel)
        }
    }

    private func emitOfflinePromptAck(sessionID: UUID, actorTag: AgentActorTag) async throws {
        let logRecord = AgentRuntimeLogRecord(
            level: .info,
            actorTag: actorTag,
            message: RuntimeDiagnosticCode.offlinePromptAcknowledged.defaultTechnicalMessage
        )
        try await recordAndPublish(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .logEmitted(record: logRecord)
        )
    }

    private func prepareOnlineTurnSetup(
        request: AgentKernelOnlineTurnRequest,
        authority: WorkspaceAuthority,
        turnID: UUID,
        promptBuilder: HarnessSystemPromptBuilder?,
        mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler
    ) async -> PreparedOnlineTurnSetup {
        let sessionID = authority.sessionID
        let chatMessages = await buildInitialTurnMessages(sessionID: sessionID, request: request)
        let effectiveGraph = request.contextGraphMode.isEnabled ? request.contextGraph : .empty
        let compiled = compilePromptsAndMCPTools(
            request: request,
            effectiveGraph: effectiveGraph,
            promptBuilder: promptBuilder,
            mcpDisclosureCompiler: mcpDisclosureCompiler
        )
        let toolContext = AgentToolExecutionContext(
            sessionID: sessionID, actorTag: request.actorTag, workspaceAuthority: authority,
            allowedReadOnlySkillDirectoryPaths: compiled.allowedSkillDirs,
            activeHookTileIDs: request.activeHookTileIDs, customHooks: request.customHooks,
            contextGraphSnapshot: effectiveGraph, contextGraphMode: request.contextGraphMode,
            localPermissionMode: request.localPermissionMode,
            blocksMutatingTools: request.parsedInvocation?
                .blocksMutatingToolsInTurn ?? (request.activeStickyMode != nil),
            userGoalSummary: request.parsedInvocation?.visibleUserPrompt ?? request.fallbackPromptText,
            steeringScope: request.steeringScope
        )
        let turnIndex = await nextTurnIndex(sessionID: sessionID, actorTag: request.actorTag)
        let runningTurn = AgentTelemetryTurnSummary(
            id: turnID, turnIndex: turnIndex, promptPreview: request.fallbackPromptText,
            agentActor: request.actorTag, engineeringMode: request.engineeringMode, startedAt: Date(), isRunning: true
        )
        let activationStep: ConversationAgentStepItem? = request.parsedInvocation?.explicitDescriptor.map { explicit in
            ConversationAgentStepItem(
                kind: .custom(explicit.source.builtInKind?
                    .processStepIdentifier ?? "\(SlashCommandTokens.processStepPrefix)\(explicit.slug)"),
                title: explicit.displayCommand, status: .succeeded
            )
        }
        let readOnlyMCPNames = Set(request.mcpSnapshots.flatMap(\.discoveredTools)
            .filter { MCPToolSchemaAdapter.isAllowedInThinkingWhenExecutionActive($0.annotations) }
            .flatMap { [$0.namespacedToolName, $0.toolName] })

        return PreparedOnlineTurnSetup(
            chatMessages: chatMessages,
            thinkingSystemPrompt: compiled.thinkingPrompt,
            decisionSystemPrompt: compiled.decisionPrompt,
            executionSystemPrompt: compiled.executionPrompt,
            executionChain: compiled.executionChain,
            thinkingTools: compiled.thinkingTools,
            executionTools: compiled.executionTools,
            toolContext: toolContext,
            readOnlyMCPNames: readOnlyMCPNames,
            turnIndex: turnIndex,
            runningTurn: runningTurn,
            activationStep: activationStep
        )
    }

    private func nextTurnIndex(sessionID: UUID, actorTag: AgentActorTag) async -> Int {
        let priorRecords = await (try? telemetryStore.loadStepRecords(
            sessionID: sessionID,
            agentActor: actorTag
        )) ?? []
        return AgentSessionTelemetrySnapshot.rebuilding(
            sessionID: sessionID,
            agentActor: actorTag,
            from: priorRecords
        ).turns.count + 1
    }

    private func makeOnlineTurnRunnerInput(
        request: AgentKernelOnlineTurnRequest,
        authority: WorkspaceAuthority,
        turnID: UUID,
        turnResponseEventID: UUID,
        setup: PreparedOnlineTurnSetup,
        services: OnlineTurnServices
    ) -> OnlineTurnRunnerInput {
        OnlineTurnRunnerInput(
            request: request,
            sessionID: authority.sessionID,
            turnID: turnID,
            turnIndex: setup.turnIndex,
            turnResponseEventID: turnResponseEventID,
            chatMessages: setup.chatMessages,
            thinkingSystemPrompt: setup.thinkingSystemPrompt,
            decisionSystemPrompt: setup.decisionSystemPrompt,
            executionSystemPrompt: setup.executionSystemPrompt,
            executionChain: setup.executionChain,
            thinkingTools: setup.thinkingTools,
            executionTools: setup.executionTools,
            toolContext: setup.toolContext,
            readOnlyMCPNames: setup.readOnlyMCPNames,
            runningTurn: setup.runningTurn,
            toolDispatcher: services.toolDispatcher,
            keychainStore: services.keychainStore,
            llmClient: services.llmClient,
            decisionsClient: services.decisionsClient,
            cancellationRegistry: services.cancellationRegistry,
            callbacks: services.callbacks
        )
    }

    private func compilePromptsAndMCPTools(
        request: AgentKernelOnlineTurnRequest,
        effectiveGraph: ContextGraphSnapshot,
        promptBuilder: HarnessSystemPromptBuilder?,
        mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler
    ) -> CompiledPromptsAndMCPTools {
        let activeCatalogMCPIDs = request.harnessCatalog.effectiveMCPServers
            .filter { !request.disabledHarnessIDs.contains($0.id) }
            .map(\.id)
        let boundMCPNames = activeCatalogMCPIDs.isEmpty
            ? request.manifest.boundMCPServers.filter { !request.disabledHarnessIDs.contains($0) }
            : activeCatalogMCPIDs
        let execChain = request.executionChain.isEmpty && request.engineeringMode == .loop
            ? request.thinkingChain : request.executionChain
        let isExecActive = !execChain.isEmpty && (request.engineeringMode == .graph || !request.executionChain.isEmpty)

        let thinkingMCP = mcpDisclosureCompiler.compileTools(
            from: request.mcpSnapshots, boundServerNames: boundMCPNames, moduleKind: .thinking,
            isExecutionModuleActive: isExecActive
        )
        let executionMCP = mcpDisclosureCompiler.compileTools(
            from: request.mcpSnapshots, boundServerNames: boundMCPNames, moduleKind: .execution,
            isExecutionModuleActive: isExecActive
        )
        let builder = promptBuilder ?? HarnessSystemPromptBuilder(systemHarnessProvider: systemHarnessProvider)
        let buildPrompt: (AgentModelModuleKind, Bool, String?) -> HarnessSystemPromptOutput = { module, tools, xml in
            builder.build(
                manifest: request.manifest, harnessCatalog: request.harnessCatalog,
                disabledHarnessIDs: request.disabledHarnessIDs, includeToolGuidelines: tools,
                contextGraph: effectiveGraph, contextGraphMode: request.contextGraphMode,
                moduleKind: module, engineeringMode: request.engineeringMode, mcpLazyToolsXMLSection: xml
            )
        }
        let thinking = buildPrompt(.thinking, true, thinkingMCP.availableToolsXML)
        let decision = request.decisionChain.isEmpty ? nil : buildPrompt(.decision, false, nil)
            .systemPrompt.trimmedNonEmpty
        let execution = request.engineeringMode == .graph
            ? buildPrompt(.execution, true, executionMCP.availableToolsXML).systemPrompt.trimmedNonEmpty
            : nil
        return CompiledPromptsAndMCPTools(
            thinkingPrompt: thinking.systemPrompt.trimmedNonEmpty,
            decisionPrompt: decision,
            executionPrompt: execution,
            allowedSkillDirs: thinking.allowedReadOnlySkillDirectoryPaths,
            executionChain: execChain,
            thinkingTools: thinkingMCP.tools,
            executionTools: executionMCP.tools
        )
    }

    private func buildInitialTurnMessages(sessionID: UUID,
                                          request: AgentKernelOnlineTurnRequest) async -> [LLMChatMessage] {
        let images = artifactStore.loadImageAttachments(for: request.currentTurnAttachments)
        if var mapped = try? await catalogService.loadActiveLLMConversationMessages(
            sessionID: sessionID, actorTag: request.actorTag, artifactStore: artifactStore
        ), let last = mapped.indices.last {
            if mapped[last].role == .user {
                let body = request.parsedInvocation?.outboundUserMessageBody ?? mapped[last].content
                mapped[last] = LLMChatMessage(
                    role: .user, content: body + request.contextSupplement,
                    imageAttachments: mapped[last].imageAttachments.isEmpty ? images : mapped[last].imageAttachments
                )
            }
            return mapped
        }
        let body = request.parsedInvocation?.outboundUserMessageBody ?? request.fallbackPromptText
        return [LLMChatMessage(role: .user, content: body + request.contextSupplement, imageAttachments: images)]
    }
}
