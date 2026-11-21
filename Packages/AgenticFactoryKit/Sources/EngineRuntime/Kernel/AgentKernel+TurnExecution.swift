// ABOUTME: EngineRuntime/Kernel/AgentKernel+TurnExecution.swift
// ROLE: Исполнение оффлайн- и онлайн-ходов ReAct/CognitiveGraph с асинхронным стримингом событий и координацией рантайм-раннеров.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, @Observable и AppStrings; все колбэки строго @Sendable (...) async -> Void.
// CONTEXT: Компилирует системный промпт и активные MCP-инструменты для хода агента, связывая AgentKernel с раннерами выполнения.

package import Domain
package import Foundation
import EngineSandbox
import SystemHarness

/// Потокобезопасный набор асинхронных колбэков исполнения хода `AgentKernel` без привязки к `@MainActor`.
package struct AgentKernelTurnCallbacks: Sendable {
    package let onActiveModuleChanged: @Sendable (AgentActorTag, AgentModelModuleKind) async -> Void
    package let onChunkEmitted: @Sendable (AgentActorTag, String) async -> Void
    package let onPartialStepReset: @Sendable (AgentActorTag) async -> Void
    package let onStepStarted: @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void
    package let onStepCompleted: @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void
    package let onTelemetryUpdated: @Sendable (AgentTelemetryTurnSummary?) async -> Void

    package init(
        onActiveModuleChanged: @escaping @Sendable (AgentActorTag, AgentModelModuleKind) async -> Void = { _, _ in },
        onChunkEmitted: @escaping @Sendable (AgentActorTag, String) async -> Void = { _, _ in },
        onPartialStepReset: @escaping @Sendable (AgentActorTag) async -> Void = { _ in },
        onStepStarted: @escaping @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void = { _, _ in },
        onStepCompleted: @escaping @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void = { _, _ in },
        onTelemetryUpdated: @escaping @Sendable (AgentTelemetryTurnSummary?) async -> Void = { _ in }
    ) {
        self.onActiveModuleChanged = onActiveModuleChanged
        self.onChunkEmitted = onChunkEmitted
        self.onPartialStepReset = onPartialStepReset
        self.onStepStarted = onStepStarted
        self.onStepCompleted = onStepCompleted
        self.onTelemetryUpdated = onTelemetryUpdated
    }

    package static let noop = Self()
}

/// Входной пакет конфигурации онлайн-хода `ReAct` (`.loop`) или `CognitiveGraph` (`.graph`).
package struct AgentKernelOnlineTurnRequest: Sendable {
    package var actorTag: AgentActorTag
    package var engineeringMode: AgentEngineeringMode
    package var thinkingChain: [LLMModelDescriptor]
    package var executionChain: [LLMModelDescriptor]
    package var decisionChain: [LLMModelDescriptor]
    package var fallbackPromptText: String
    package var contextSupplement: String
    package var currentTurnAttachments: [AgentArtifactItem]
    package var activeHookTileIDs: [String]
    package var customHooks: [AgentHookDescriptor]
    package var parsedInvocation: ParsedSlashCommandInvocation?
    package var activeStickyMode: SessionStickySlashMode?
    package var manifest: AgentManifestDescriptor
    package var disabledHarnessIDs: Set<String>
    package var harnessCatalog: HarnessCatalogSnapshot
    package var mcpSnapshots: [MCPServerSessionSnapshot]
    package var contextGraph: ContextGraphSnapshot
    package var contextGraphMode: AgentContextGraphMode
    package var localPermissionMode: AgentLocalPermissionMode
    package var rateLimitMode: AgentAPIRateLimitMode
    package var projectID: UUID?
    package var projectName: String
    package var existingChangedFiles: [AgentChangedFileItem]

    package init(
        actorTag: AgentActorTag = .mainAgent,
        engineeringMode: AgentEngineeringMode = .loop,
        thinkingChain: [LLMModelDescriptor],
        executionChain: [LLMModelDescriptor] = [],
        decisionChain: [LLMModelDescriptor] = [],
        fallbackPromptText: String,
        contextSupplement: String = "",
        currentTurnAttachments: [AgentArtifactItem] = [],
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = [],
        parsedInvocation: ParsedSlashCommandInvocation? = nil,
        activeStickyMode: SessionStickySlashMode? = nil,
        manifest: AgentManifestDescriptor,
        disabledHarnessIDs: Set<String> = [],
        harnessCatalog: HarnessCatalogSnapshot = .empty,
        mcpSnapshots: [MCPServerSessionSnapshot] = [],
        contextGraph: ContextGraphSnapshot = .empty,
        contextGraphMode: AgentContextGraphMode = .enabled,
        localPermissionMode: AgentLocalPermissionMode = .defaultValue,
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        projectID: UUID? = nil,
        projectName: String = SubagentRuntimeBridgeTokens.defaultScratchProjectLabel,
        existingChangedFiles: [AgentChangedFileItem] = []
    ) {
        self.actorTag = actorTag
        self.engineeringMode = engineeringMode
        self.thinkingChain = thinkingChain
        self.executionChain = executionChain
        self.decisionChain = decisionChain
        self.fallbackPromptText = fallbackPromptText
        self.contextSupplement = contextSupplement
        self.currentTurnAttachments = currentTurnAttachments
        self.activeHookTileIDs = activeHookTileIDs
        self.customHooks = customHooks
        self.parsedInvocation = parsedInvocation
        self.activeStickyMode = activeStickyMode
        self.manifest = manifest
        self.disabledHarnessIDs = disabledHarnessIDs
        self.harnessCatalog = harnessCatalog
        self.mcpSnapshots = mcpSnapshots
        self.contextGraph = contextGraph
        self.contextGraphMode = contextGraphMode
        self.localPermissionMode = localPermissionMode
        self.rateLimitMode = rateLimitMode
        self.projectID = projectID
        self.projectName = projectName
        self.existingChangedFiles = existingChangedFiles
    }
}

/// Детерминированный результат выполнения онлайн-хода `AgentKernel`.
package struct AgentKernelOnlineTurnResult: Sendable, Equatable {
    package let turnResponseEventID: UUID
    package let outcome: AgentReActLoopOutcome
    package let wasCancelled: Bool
    package let extractedOutput: SlashCommandExtractedOutput?
    package let extractedArtifacts: [AgentArtifactItem]

    package init(
        turnResponseEventID: UUID,
        outcome: AgentReActLoopOutcome,
        wasCancelled: Bool,
        extractedOutput: SlashCommandExtractedOutput? = nil,
        extractedArtifacts: [AgentArtifactItem] = []
    ) {
        self.turnResponseEventID = turnResponseEventID
        self.outcome = outcome
        self.wasCancelled = wasCancelled
        self.extractedOutput = extractedOutput
        self.extractedArtifacts = extractedArtifacts
    }
}

package extension AgentKernel {
    /// Принимает промпт пользователя, прогоняет `UserPromptSubmit`, сохраняет событие в `JSONL` и опционально логирует
    /// оффлайн-подтверждение.
    @discardableResult
    func submitUserPrompt(
        _ prompt: String,
        attachments: [AgentArtifactItem] = [],
        mentions: [AtMentionAttachment] = [],
        slashCommandSlug: String? = nil,
        actorTag: AgentActorTag = .mainAgent,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = [],
        emitOfflineAcknowledgementLog: Bool = true
    ) async throws -> (eventID: UUID?, decisions: [AgentHookDecision]) {
        let authority: WorkspaceAuthority
        switch state {
        case .uninitialized:
            authority = try await bootstrapSession(activeHookTileIDs: activeHookTileIDs, customHooks: customHooks)
        case let .ready(activeAuthority):
            authority = activeAuthority
        case let .executingTurn(activeAuthority) where actorTag.isSubAgent && !activeExecutingAgents.contains(actorTag):
            authority = activeAuthority
        case .bootstrappingSession, .executingTurn, .terminated:
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }

        activeExecutingAgents.insert(actorTag)
        state = .executingTurn(authority)
        defer {
            _ = activeExecutingAgents.remove(actorTag)
            if activeExecutingAgents.isEmpty, case .executingTurn = state {
                state = .ready(authority)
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
        guard decisions.allSatisfy(\.isAllowed) else { return (nil, decisions) }

        let event = try await recordAndPublish(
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
        if !actorTag.isSubAgent {
            lastSubmittedUserPromptEventID = event.id
        }
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID, autoTitleFromPrompt: prompt)

        if emitOfflineAcknowledgementLog {
            let logRecord = AgentRuntimeLogRecord(
                level: .info,
                actorTag: actorTag,
                message: RuntimeDiagnosticCode.offlinePromptAcknowledged.defaultTechnicalMessage
            )
            try await recordAndPublish(
                sessionID: authority.sessionID,
                actorTag: actorTag,
                payload: .logEmitted(record: logRecord)
            )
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
        let authority = try beginAgentTurnExecution(request.actorTag)
        let sessionID = authority.sessionID
        let actorTag = request.actorTag
        await callbacks.onActiveModuleChanged(actorTag, .thinking)

        let chatMessages = await buildInitialTurnMessages(sessionID: sessionID, request: request)
        let effectiveGraph = request.contextGraphMode.isEnabled ? request.contextGraph : .empty
        let activeCatalogMCPIDs = request.harnessCatalog.mcpServers
            .filter { !request.disabledHarnessIDs.contains($0.id) }
            .map(\.id)
        let boundMCPNames = activeCatalogMCPIDs.isEmpty
            ? request.manifest.boundMCPServers.filter { !request.disabledHarnessIDs.contains($0) }
            : activeCatalogMCPIDs
        let execChain = request.executionChain.isEmpty && request.engineeringMode == .loop ? request
            .thinkingChain : request.executionChain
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
        let buildPrompt: (AgentModelModuleKind, Bool, String?)
            -> HarnessSystemPromptOutput = { module, includeTools, xml in
                builder.build(
                    manifest: request.manifest, harnessCatalog: request.harnessCatalog,
                    disabledHarnessIDs: request.disabledHarnessIDs,
                    includeToolGuidelines: includeTools, contextGraph: effectiveGraph,
                    contextGraphMode: request.contextGraphMode,
                    moduleKind: module, engineeringMode: request.engineeringMode, mcpLazyToolsXMLSection: xml
                )
            }
        let thinkingPrompt = buildPrompt(.thinking, true, thinkingMCP.availableToolsXML)
        let decisionPrompt = request.decisionChain.isEmpty ? nil : buildPrompt(.decision, false, nil).systemPrompt
            .trimmedNonEmpty

        let toolContext = AgentToolExecutionContext(
            sessionID: sessionID, actorTag: actorTag, workspaceAuthority: authority,
            allowedReadOnlySkillDirectoryPaths: thinkingPrompt.allowedReadOnlySkillDirectoryPaths,
            activeHookTileIDs: request.activeHookTileIDs, customHooks: request.customHooks,
            contextGraphSnapshot: effectiveGraph, contextGraphMode: request.contextGraphMode,
            localPermissionMode: request.localPermissionMode,
            blocksMutatingTools: request.parsedInvocation?
                .blocksMutatingToolsInTurn ?? (request.activeStickyMode != nil),
            userGoalSummary: request.parsedInvocation?.visibleUserPrompt ?? request.fallbackPromptText
        )

        let turnResponseEventID = UUID()
        let turnID = lastSubmittedUserPromptEventID ?? turnResponseEventID
        let priorRecords = await (try? telemetryStore.loadStepRecords(sessionID: sessionID, agentActor: actorTag)) ?? []
        let turnIndex = AgentSessionTelemetrySnapshot.rebuilding(
            sessionID: sessionID,
            agentActor: actorTag,
            from: priorRecords
        ).turns.count + 1
        let runningTurn = AgentTelemetryTurnSummary(
            id: turnID, turnIndex: turnIndex, promptPreview: request.fallbackPromptText,
            agentActor: actorTag, engineeringMode: request.engineeringMode, startedAt: Date(), isRunning: true
        )
        await callbacks.onTelemetryUpdated(runningTurn)

        let activationStep: ConversationAgentStepItem? = if let explicit = request.parsedInvocation?
            .explicitDescriptor {
            ConversationAgentStepItem(
                kind: .custom(explicit.source.builtInKind?
                    .processStepIdentifier ?? "\(SlashCommandTokens.processStepPrefix)\(explicit.slug)"),
                title: explicit.displayCommand, status: .succeeded
            )
        } else {
            nil
        }
        if let activationStep {
            await callbacks.onStepStarted(actorTag, activationStep)
            await callbacks.onStepCompleted(actorTag, activationStep)
        }

        let readOnlyMCPNames = Set(request.mcpSnapshots.flatMap(\.discoveredTools)
            .filter { MCPToolSchemaAdapter.isAllowedInThinkingWhenExecutionActive($0.annotations) }
            .flatMap { [$0.namespacedToolName, $0.toolName] })

        let (outcome, wasCancelled) = await runOnlineRunner(
            request: request, sessionID: sessionID, turnID: turnID, turnIndex: turnIndex,
            turnResponseEventID: turnResponseEventID, chatMessages: chatMessages,
            thinkingSystemPrompt: thinkingPrompt.systemPrompt.trimmedNonEmpty, decisionSystemPrompt: decisionPrompt,
            executionSystemPrompt: request.engineeringMode == .graph ? buildPrompt(
                .execution,
                true,
                executionMCP.availableToolsXML
            ).systemPrompt.trimmedNonEmpty : nil,
            executionChain: execChain, thinkingTools: thinkingMCP.tools, executionTools: executionMCP.tools,
            toolContext: toolContext, readOnlyMCPNames: readOnlyMCPNames, runningTurn: runningTurn,
            toolDispatcher: toolDispatcher, keychainStore: keychainStore, llmClient: llmClient,
            decisionsClient: decisionsClient, cancellationRegistry: cancellationRegistry, callbacks: callbacks
        )

        endAgentTurnExecution(actorTag)
        await callbacks.onTelemetryUpdated(nil)

        guard !wasCancelled, case let .succeeded(response, modifiedPaths, steps, duration) = outcome else {
            if !wasCancelled, case let .failed(errorMessage) = outcome {
                let failRecord = AgentActivityLogger().makeTurnFailedRecord(
                    actorTag: actorTag,
                    turnID: turnID,
                    technicalReason: errorMessage
                )
                try? await emitRuntimeLog(failRecord)
            }
            _ = try? await dispatchStopHooks(
                actorTag: actorTag,
                activeHookTileIDs: request.activeHookTileIDs,
                customHooks: request.customHooks
            )
            return AgentKernelOnlineTurnResult(
                turnResponseEventID: turnResponseEventID,
                outcome: outcome,
                wasCancelled: wasCancelled
            )
        }

        await recordModifiedPathsForTurn(
            modifiedPaths,
            actorTag: actorTag,
            steps: steps,
            existingChangedFiles: request.existingChangedFiles
        )
        let artifacts: [AgentArtifactItem] = await (try? extractAndRecordResponseArtifacts(
            from: response,
            actorTag: actorTag
        )) ?? []
        let hasPlanArtifact = artifacts.contains { $0.kind == AgentArtifactKind.plan }
        let extracted = SlashCommandOutputExtractor.extract(
            from: response, activeStickyMode: request.activeStickyMode,
            explicitSlashKind: request.parsedInvocation?.explicitDescriptor?.source.builtInKind,
            isPlanArtifactPresent: hasPlanArtifact
        )
        let finalSteps = activationStep.map { [$0] + steps } ?? steps
        if !response.isEmpty || !finalSteps.isEmpty {
            try? await recordAgentResponse(
                extracted.cleanedMarkdownText, eventID: turnResponseEventID, steps: finalSteps,
                totalDurationMilliseconds: duration, hasFileChangesInTurn: !modifiedPaths.isEmpty,
                grillQuestion: extracted.grillQuestion, hasActionablePlan: extracted.hasActionablePlan,
                actorTag: actorTag
            )
        }
        let completedRecord = AgentActivityLogger().makeTurnCompletedRecord(
            actorTag: actorTag,
            turnID: turnID,
            commandCount: steps.count,
            durationMilliseconds: duration
        )
        try? await emitRuntimeLog(completedRecord)
        _ = try? await dispatchStopHooks(
            actorTag: actorTag,
            activeHookTileIDs: request.activeHookTileIDs,
            customHooks: request.customHooks
        )
        return AgentKernelOnlineTurnResult(
            turnResponseEventID: turnResponseEventID, outcome: outcome, wasCancelled: false,
            extractedOutput: extracted, extractedArtifacts: artifacts
        )
    }
}

extension AgentKernel {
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

    private func runOnlineRunner(
        request: AgentKernelOnlineTurnRequest, sessionID: UUID, turnID: UUID, turnIndex: Int, turnResponseEventID: UUID,
        chatMessages: [LLMChatMessage], thinkingSystemPrompt: String?, decisionSystemPrompt: String?,
        executionSystemPrompt: String?,
        executionChain: [LLMModelDescriptor], thinkingTools: [AgentToolDefinition],
        executionTools: [AgentToolDefinition],
        toolContext: AgentToolExecutionContext, readOnlyMCPNames: Set<String>, runningTurn: AgentTelemetryTurnSummary,
        toolDispatcher: any AgentToolDispatching, keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        decisionsClient: any LLMDecisionsClientProtocol, cancellationRegistry: AgentTurnCancellationRegistry,
        callbacks: AgentKernelTurnCallbacks
    ) async -> (outcome: AgentReActLoopOutcome, wasCancelled: Bool) {
        let actorTag = request.actorTag
        let stepCounter = NonisolatedStepIndexCounter()
        let activityLogger = AgentActivityLogger()
        let onLog: @Sendable (AgentRuntimeLogRecord) async -> Void = { [self] record in
            let enriched = activityLogger.attachingTurnID(turnID, to: record)
            try? await self.emitRuntimeLog(enriched)
        }
        let onFileCheckpoint: @Sendable (String) async -> Void = { [self] path in
            guard let id = await self.lastSubmittedUserPromptEventID else { return }
            try? await self.captureFileCheckpointIfNeeded(forTurnUserEventID: id, relativePath: path)
        }
        let onTurnCheckpoint: @Sendable (String, [ConversationAgentStepItem], Int, Bool) async
            -> Void = { [self] partial, steps, ms, changed in
                try? await self.recordAgentResponse(
                    partial,
                    eventID: turnResponseEventID,
                    steps: steps,
                    totalDurationMilliseconds: ms,
                    hasFileChangesInTurn: changed,
                    actorTag: actorTag
                )
            }
        let onTelemetry: @Sendable (CognitiveStepTelemetryReport) async -> Void = { [self] report in
            let record = AgentTelemetryStepRecord(
                projectID: request.projectID, projectName: request.projectName, sessionID: sessionID, turnID: turnID,
                turnIndex: turnIndex, promptPreview: request.fallbackPromptText, stepIndex: stepCounter.next(),
                agentActor: report.actorTag, engineeringMode: request.engineeringMode, moduleKind: report.moduleKind,
                providerKind: report.providerKind, modelID: report.modelID, modelDisplayName: report.modelDisplayName,
                usage: report.usage, systemPromptTokens: report.systemPromptTokens,
                declaredToolCount: report.declaredToolCount,
                toolCallsEmittedCount: report.toolCallsEmittedCount, ttftMilliseconds: report.ttftMilliseconds,
                durationMilliseconds: report.durationMilliseconds, finishStatus: report.finishStatus,
                cacheAnalytics: report.cacheAnalytics,
                toolExecutionDurationMilliseconds: report.toolExecutionDurationMilliseconds,
                toolFailuresCount: report.toolFailuresCount,
                wasFailoverAttempt: report.wasFailoverAttempt
            )
            try? await self.recordTelemetryStep(record)
            await callbacks.onTelemetryUpdated(runningTurn)
        }
        let directive = request.parsedInvocation?.renderedDirectiveXML
        let blocksMutating = request.parsedInvocation?.blocksMutatingToolsInTurn ?? false
        let multiplier = request.parsedInvocation?.effectiveIterationMultiplier ?? SlashCommandTokens
            .defaultStandardIterationMultiplier

        switch request.engineeringMode {
        case .loop:
            let runner = AgentReActLoopRunner(
                keychainStore: keychainStore, llmClient: llmClient, decisionsClient: decisionsClient,
                toolDispatcher: toolDispatcher,
                systemHarnessProvider: systemHarnessProvider, promptCacheCoordinator: promptCacheCoordinator,
                readCacheStore: readCacheStore, rateLimitCoordinator: rateLimitCoordinator,
                rateLimitMode: request.rateLimitMode
            )
            let res = await cancellationRegistry.runInterruptibleTurn(
                sessionID: sessionID,
                actorTag: actorTag,
                operation: {
                    await runner.run(
                        actorTag: actorTag, initialMessages: chatMessages, systemPrompt: thinkingSystemPrompt,
                        thinkingChain: request.thinkingChain, executionChain: executionChain,
                        decisionChain: request.decisionChain,
                        decisionSystemPrompt: decisionSystemPrompt, toolContext: toolContext,
                        mcpToolsByModule: [.thinking: thinkingTools, .execution: executionTools],
                        slashCommandDirectiveXML: directive,
                        blocksMutatingTools: blocksMutating, iterationMultiplier: multiplier,
                        readOnlyMCPToolNames: readOnlyMCPNames,
                        onActiveModuleChanged: { await callbacks.onActiveModuleChanged(actorTag, $0) },
                        onChunkEmitted: { await callbacks.onChunkEmitted(actorTag, $0) },
                        onPartialStepReset: { await callbacks.onPartialStepReset(actorTag) }, onLogEmitted: onLog,
                        onStepStarted: { await callbacks.onStepStarted(actorTag, $0) },
                        onStepCompleted: { await callbacks.onStepCompleted(actorTag, $0) },
                        onCaptureFileCheckpoint: onFileCheckpoint, onTurnCheckpointUpdated: onTurnCheckpoint,
                        onStepTelemetryEmitted: onTelemetry
                    )
                },
                onCancelledFallback: { .failed(errorMessage: AgentToolTokens.agentTurnStoppedByUserNotice) }
            )
            return (res.value, res.wasCancelled)

        case .graph:
            let priorBranches = await (try? catalogService.loadCognitiveBranchHistories(
                sessionID: sessionID,
                actorTag: actorTag
            )) ?? [:]
            let config = CognitiveGraphTurnConfiguration(
                thinkingSystemPrompt: thinkingSystemPrompt, decisionSystemPrompt: decisionSystemPrompt,
                executionSystemPrompt: executionSystemPrompt, thinkingChain: request.thinkingChain,
                decisionChain: request.decisionChain, executionChain: executionChain,
                mcpThinkingTools: thinkingTools, mcpExecutionTools: executionTools
            )
            let runner = AgentCognitiveGraphRunner(
                keychainStore: keychainStore, llmClient: llmClient, decisionsClient: decisionsClient,
                toolDispatcher: toolDispatcher,
                systemHarnessProvider: systemHarnessProvider, promptCacheCoordinator: promptCacheCoordinator,
                readCacheStore: readCacheStore, rateLimitCoordinator: rateLimitCoordinator,
                rateLimitMode: request.rateLimitMode
            )
            let res = await cancellationRegistry.runInterruptibleTurn(
                sessionID: sessionID,
                actorTag: actorTag,
                operation: { [self] in
                    await runner.run(
                        actorTag: actorTag, initialThinkingMessages: chatMessages, priorBranchHistories: priorBranches,
                        configuration: config, toolContext: toolContext, slashCommandDirectiveXML: directive,
                        blocksMutatingTools: blocksMutating, iterationMultiplier: multiplier,
                        readOnlyMCPToolNames: readOnlyMCPNames,
                        onActiveModuleChanged: { await callbacks.onActiveModuleChanged(actorTag, $0) },
                        onChunkEmitted: { await callbacks.onChunkEmitted(actorTag, $0) },
                        onPartialStepReset: { await callbacks.onPartialStepReset(actorTag) }, onLogEmitted: onLog,
                        onStepStarted: { await callbacks.onStepStarted(actorTag, $0) },
                        onStepCompleted: { await callbacks.onStepCompleted(actorTag, $0) },
                        onCaptureFileCheckpoint: onFileCheckpoint,
                        onBranchTurnRecorded: { m, req, resp in try? await self.recordCognitiveBranchTurn(
                            module: m,
                            requestText: req,
                            responseText: resp,
                            actorTag: actorTag
                        ) },
                        onTurnCheckpointUpdated: onTurnCheckpoint, onStepTelemetryEmitted: onTelemetry
                    )
                },
                onCancelledFallback: { .failed(errorMessage: AgentToolTokens.agentTurnStoppedByUserNotice) }
            )
            return (res.value, res.wasCancelled)
        }
    }

    private func recordModifiedPathsForTurn(
        _ modifiedPaths: [String], actorTag: AgentActorTag, steps: [ConversationAgentStepItem],
        existingChangedFiles: [AgentChangedFileItem]
    ) async {
        for relativePath in modifiedPaths {
            let nsPath = relativePath as NSString
            let fileName = nsPath.lastPathComponent
            let attributedToSubagent = (actorTag == .mainAgent)
                && existingChangedFiles.contains { $0.relativePath == relativePath && $0.actorTag.isSubAgent }
                && !steps.contains {
                    if case .tool(.writeFile) = $0
                        .kind {
                        return $0.filePath == relativePath || $0.targetLabel == fileName
                    }
                    if case .tool(.editFile) = $0
                        .kind {
                        return $0.filePath == relativePath || $0.targetLabel == fileName
                    }
                    return false
                }
            guard !attributedToSubagent else { continue }
            let dir = InspectorFileSyntaxTokens.normalizeDirectoryPath(nsPath.deletingLastPathComponent)
            try? await recordFileChange(directoryPath: dir, fileName: fileName, kind: .modified, actorTag: actorTag)
        }
    }
}
