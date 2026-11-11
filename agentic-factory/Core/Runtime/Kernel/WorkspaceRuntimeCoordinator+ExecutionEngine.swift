//
//  WorkspaceRuntimeCoordinator+ExecutionEngine.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Движок запуска когнитивного хода агента: маршрутизация между Loop Engineering (AgentReActLoopRunner) и Graph Engineering (AgentCognitiveGraphRunner) с поддержкой 3 веток памяти и живых спиннеров [THK]/[DEC]/[EXC] (SDD AC-1..AC-9 / SRP / DRY)
//

import Foundation

/// Унифицированный набор колбэков когнитивного хода, общий для режимов `Loop Engineering` и `Graph Engineering` (`100% DRY`).
private struct AgentTurnExecutionCallbacks: Sendable {
    let onActiveModuleChanged: @MainActor @Sendable (AgentModelModuleKind) -> Void
    let onChunkEmitted: @MainActor @Sendable (String) -> Void
    let onPartialStepReset: @MainActor @Sendable () -> Void
    let onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
    let onStepStarted: @MainActor @Sendable (ConversationAgentStepItem) -> Void
    let onStepCompleted: @MainActor @Sendable (ConversationAgentStepItem) -> Void
    let onCaptureFileCheckpoint: @Sendable (String) async -> Void
    let onBranchTurnRecorded: @Sendable (AgentModelModuleKind, String, String) async -> Void
    let onTurnCheckpointUpdated: @Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void
    let onStepTelemetryEmitted: @Sendable (CognitiveStepTelemetryReport) async -> Void
}

extension WorkspaceRuntimeCoordinator {
    /// Создаёт единый пакет замыканий-колбэков для выполнения хода агента без дублирования между `.loop` и `.graph`.
    private func makeTurnExecutionCallbacks(
        actorTag: AgentActorTag,
        turnResponseEventID: UUID,
        turnID: UUID,
        turnIndex: Int,
        promptPreview: String,
        projectID: UUID?,
        projectName: String,
        sessionID: UUID,
        engineeringMode: AgentEngineeringMode,
        activeRunningTurn: AgentTelemetryTurnSummary
    ) -> AgentTurnExecutionCallbacks {
        let runtimeKernel = kernel
        let stepCounter = NonisolatedStepIndexCounter()
        return AgentTurnExecutionCallbacks(
            onActiveModuleChanged: { [weak self] activeModule in
                self?.onActiveCognitiveModuleChanged?(actorTag, activeModule)
            },
            onChunkEmitted: { [weak self] chunk in
                self?.onStreamingChunkEmitted?(actorTag, chunk)
            },
            onPartialStepReset: { [weak self] in
                self?.onStreamingPartialReset?(actorTag)
            },
            onLogEmitted: { logRecord in
                try? await runtimeKernel.emitRuntimeLog(
                    level: logRecord.level,
                    actorTag: logRecord.actorTag,
                    message: logRecord.message
                )
            },
            onStepStarted: { [weak self] step in
                self?.onAgentStepStarted?(actorTag, step)
            },
            onStepCompleted: { [weak self] step in
                self?.onAgentStepCompleted?(actorTag, step)
            },
            onCaptureFileCheckpoint: { [weak self] relativePath in
                guard let self, let eventID = await self.kernel.lastSubmittedUserPromptEventID else { return }
                try? await self.kernel.captureFileCheckpointIfNeeded(
                    forTurnUserEventID: eventID,
                    relativePath: relativePath
                )
            },
            onBranchTurnRecorded: { module, requestText, responseText in
                try? await runtimeKernel.recordCognitiveBranchTurn(
                    module: module,
                    requestText: requestText,
                    responseText: responseText,
                    actorTag: actorTag
                )
            },
            onTurnCheckpointUpdated: { partialResponse, partialSteps, durationMs, hasFileChanges in
                try? await runtimeKernel.recordAgentResponse(
                    partialResponse,
                    eventID: turnResponseEventID,
                    steps: partialSteps,
                    totalDurationMilliseconds: durationMs,
                    hasFileChangesInTurn: hasFileChanges,
                    actorTag: actorTag
                )
            },
            onStepTelemetryEmitted: { [weak self] report in
                let stepIdx = stepCounter.next()
                let record = AgentTelemetryStepRecord(
                    projectID: projectID,
                    projectName: projectName,
                    sessionID: sessionID,
                    turnID: turnID,
                    turnIndex: turnIndex,
                    promptPreview: promptPreview,
                    stepIndex: stepIdx,
                    agentActor: report.actorTag,
                    engineeringMode: engineeringMode,
                    moduleKind: report.moduleKind,
                    providerKind: report.providerKind,
                    modelID: report.modelID,
                    modelDisplayName: report.modelDisplayName,
                    usage: report.usage,
                    systemPromptTokens: report.systemPromptTokens,
                    declaredToolCount: report.declaredToolCount,
                    toolCallsEmittedCount: report.toolCallsEmittedCount,
                    ttftMilliseconds: report.ttftMilliseconds,
                    durationMilliseconds: report.durationMilliseconds,
                    finishStatus: report.finishStatus,
                    cacheAnalytics: report.cacheAnalytics
                )
                try? await runtimeKernel.recordTelemetryStep(record)
                await self?.refreshActiveSessionTelemetry(activeRunningTurn: activeRunningTurn)
            }
        )
    }

    /// Выполняет когнитивный ход агента в выбранном режиме инжиниринга (`profileStore.engineeringMode`: `.loop` или `.graph`)
    /// с инъекцией активного Харнеса, автоматическим фолбэком моделей и живым переключением спиннеров `[THK]`, `[DEC]`, `[EXC]` (`SDD AC-1..AC-9`).
    func executeThinkingStreamWithFallback(
        actorTag: AgentActorTag,
        activeChain: [LLMModelDescriptor],
        fallbackPromptText: String,
        contextSupplement: String = "",
        currentTurnAttachments: [AgentArtifactItem] = [],
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = [],
        parsedInvocation: ParsedSlashCommandInvocation? = nil
    ) async {
        _ = try? await kernel.beginAgentTurnExecution(actorTag)
        onStreamingStateChanged?(actorTag, true, nil)
        onActiveCognitiveModuleChanged?(actorTag, .thinking)

        let artifactStore = kernel.artifactStore
        let currentTurnImages = artifactStore.loadImageAttachments(for: currentTurnAttachments)

        let chatMessages: [LLMChatMessage]
        if let sessionID = activeSessionID,
           let activeMessages = try? await catalogService.loadActiveLLMConversationMessages(
               sessionID: sessionID,
               actorTag: actorTag,
               artifactStore: artifactStore
           ),
           !activeMessages.isEmpty {
            var mapped = activeMessages
            if let lastIndex = mapped.indices.last, mapped[lastIndex].role == .user {
                let userBody = parsedInvocation?.outboundUserMessageBody ?? mapped[lastIndex].content
                let updatedText = contextSupplement.isEmpty
                    ? userBody
                    : userBody + contextSupplement
                let updatedImages = mapped[lastIndex].imageAttachments.isEmpty
                    ? currentTurnImages
                    : mapped[lastIndex].imageAttachments
                mapped[lastIndex] = LLMChatMessage(
                    role: .user,
                    content: updatedText,
                    imageAttachments: updatedImages
                )
            }
            chatMessages = mapped
        } else {
            let userBody = parsedInvocation?.outboundUserMessageBody ?? fallbackPromptText
            let initialText = contextSupplement.isEmpty ? userBody : userBody + contextSupplement
            chatMessages = [
                LLMChatMessage(
                    role: .user,
                    content: initialText,
                    imageAttachments: currentTurnImages
                )
            ]
        }

        let manifest = agentCatalogConfiguration.manifest(for: actorTag)
        let disabledIDs = Set(manifest.disabledHarnessIDs)
        let activeEngineeringMode = profileStore.engineeringMode
        let activeContextGraphMode = profileStore.contextGraphMode
        let effectiveContextGraph = activeContextGraphMode.isEnabled ? activeContextGraph : .empty
        let activeMCPSnapshots = Array(mcpServerSnapshots.values)
        let boundMCPServerNames = manifest.boundMCPServers.filter { !disabledIDs.contains($0) }

        let customExecIDs = modelCatalogConfiguration.customConfiguredModelIDs(for: actorTag, module: .execution) ?? []
        let hasDedicatedExecutionModels = !customExecIDs.isEmpty || modelCatalogConfiguration.hasProfileModels(for: .execution)
        let resolvedExecutionChain: [LLMModelDescriptor] = switch activeEngineeringMode {
        case .loop:
            hasDedicatedExecutionModels ? modelCatalogConfiguration.resolvedActiveChain(for: actorTag, module: .execution) : activeChain
        case .graph:
            modelCatalogConfiguration.resolvedActiveChain(for: actorTag, module: .execution)
        }
        let isExecutionActive = !resolvedExecutionChain.isEmpty && (activeEngineeringMode == .graph || hasDedicatedExecutionModels)

        let thinkingMCPDisclosure = mcpDisclosureCompiler.compileTools(
            from: activeMCPSnapshots,
            boundServerNames: boundMCPServerNames,
            moduleKind: .thinking,
            isExecutionModuleActive: isExecutionActive
        )
        let executionMCPDisclosure = mcpDisclosureCompiler.compileTools(
            from: activeMCPSnapshots,
            boundServerNames: boundMCPServerNames,
            moduleKind: .execution,
            isExecutionModuleActive: isExecutionActive
        )

        let buildModulePrompt: (AgentModelModuleKind, Bool, String?) -> HarnessSystemPromptOutput = { [promptBuilder, activeHarnessCatalog] moduleKind, includeTools, mcpXML in
            promptBuilder.build(
                manifest: manifest,
                harnessCatalog: activeHarnessCatalog,
                disabledHarnessIDs: disabledIDs,
                includeToolGuidelines: includeTools,
                contextGraph: effectiveContextGraph,
                contextGraphMode: activeContextGraphMode,
                moduleKind: moduleKind,
                engineeringMode: activeEngineeringMode,
                mcpLazyToolsXMLSection: mcpXML
            )
        }

        let thinkingPromptOutput = buildModulePrompt(
            .thinking,
            activeAuthority != nil,
            thinkingMCPDisclosure.availableToolsXML
        )

        let effectiveBlocksMutatingTools = parsedInvocation?.blocksMutatingToolsInTurn
            ?? (activeStickyModeByAgent[actorTag.code] != nil)
        let effectiveUserGoalSummary = parsedInvocation?.visibleUserPrompt ?? fallbackPromptText

        let toolContext: AgentToolExecutionContext? = activeAuthority.map { authority in
            AgentToolExecutionContext(
                sessionID: authority.sessionID,
                actorTag: actorTag,
                workspaceAuthority: authority,
                allowedReadOnlySkillDirectoryPaths: thinkingPromptOutput.allowedReadOnlySkillDirectoryPaths,
                activeHookTileIDs: activeHookTileIDs,
                customHooks: customHooks,
                contextGraphSnapshot: effectiveContextGraph,
                contextGraphMode: activeContextGraphMode,
                localPermissionMode: activeLocalPermissionMode,
                blocksMutatingTools: effectiveBlocksMutatingTools,
                userGoalSummary: effectiveUserGoalSummary
            )
        }

        let turnResponseEventID = UUID()
        let resolvedSessionID = activeSessionID ?? UUID()
        let resolvedTurnID = (await kernel.lastSubmittedUserPromptEventID) ?? turnResponseEventID
        let existingTurnsCount = activeSessionTelemetryByAgent[actorTag]?.turns.count ?? 0
        let resolvedTurnIndex = existingTurnsCount + 1
        let resolvedProjectID = activeAuthority.flatMap { authority in
            projects.first(where: { $0.rootDirectoryPath == authority.projectRootDirectoryURL.path })?.id
        }
        let resolvedProjectName = activeAuthority?.projectFolderDisplayName ?? AppStrings.workspaceCheckoutScratchBadge
        let activeRunningTurn = AgentTelemetryTurnSummary(
            id: resolvedTurnID,
            turnIndex: resolvedTurnIndex,
            promptPreview: fallbackPromptText,
            agentActor: actorTag,
            engineeringMode: activeEngineeringMode,
            startedAt: Date(),
            isRunning: true
        )
        await refreshActiveSessionTelemetry(activeRunningTurn: activeRunningTurn)

        let callbacks = makeTurnExecutionCallbacks(
            actorTag: actorTag,
            turnResponseEventID: turnResponseEventID,
            turnID: resolvedTurnID,
            turnIndex: resolvedTurnIndex,
            promptPreview: fallbackPromptText,
            projectID: resolvedProjectID,
            projectName: resolvedProjectName,
            sessionID: resolvedSessionID,
            engineeringMode: activeEngineeringMode,
            activeRunningTurn: activeRunningTurn
        )

        let activationStep: ConversationAgentStepItem?
        if let explicit = parsedInvocation?.explicitDescriptor {
            let stepKindID = explicit.source.builtInKind?.processStepIdentifier ?? "\(SlashCommandTokens.processStepPrefix)\(explicit.slug)"
            let step = ConversationAgentStepItem(
                kind: .custom(stepKindID),
                title: AppStrings.slashProcessStepActivated(explicit.displayCommand),
                status: .succeeded
            )
            onAgentStepStarted?(actorTag, step)
            onAgentStepCompleted?(actorTag, step)
            activationStep = step
        } else {
            activationStep = nil
        }

        var mutableReadOnlyMCPToolNames = Set<String>()
        for serverSnapshot in activeMCPSnapshots {
            for tool in serverSnapshot.discoveredTools where tool.annotations.isAllowedInThinkingWhenExecutionActive {
                mutableReadOnlyMCPToolNames.insert(tool.namespacedToolName)
                mutableReadOnlyMCPToolNames.insert(tool.toolName)
            }
        }
        let readOnlyMCPToolNames = mutableReadOnlyMCPToolNames

        let slashDirectiveXML = parsedInvocation?.renderedDirectiveXML
        let blocksMutatingTools = parsedInvocation?.blocksMutatingToolsInTurn ?? false
        let iterationMultiplier = parsedInvocation?.effectiveIterationMultiplier ?? SlashCommandTokens.defaultStandardIterationMultiplier

        let outcome: AgentReActLoopOutcome
        let wasCancelled: Bool
        let activeRateLimitMode = profileStore.apiRateLimitMode
        let thinkingSystemPrompt = thinkingPromptOutput.systemPrompt.trimmedNonEmpty
        let thinkingTools = thinkingMCPDisclosure.tools
        let executionTools = executionMCPDisclosure.tools

        switch activeEngineeringMode {
        case .loop:
            let loopRunner = AgentReActLoopRunner(
                keychainStore: keychainStore,
                llmClient: llmClient,
                toolDispatcher: toolDispatcher,
                systemHarnessProvider: systemHarnessProvider,
                promptCacheCoordinator: kernel.promptCacheCoordinator,
                readCacheStore: kernel.readCacheStore,
                rateLimitCoordinator: kernel.rateLimitCoordinator,
                rateLimitMode: activeRateLimitMode
            )
            let result = await cancellationRegistry.runInterruptibleTurn(
                sessionID: resolvedSessionID,
                actorTag: actorTag,
                operation: {
                    await loopRunner.run(
                        actorTag: actorTag,
                        initialMessages: chatMessages,
                        systemPrompt: thinkingSystemPrompt,
                        thinkingChain: activeChain,
                        executionChain: resolvedExecutionChain,
                        toolContext: toolContext,
                        mcpToolsByModule: [
                            .thinking: thinkingTools,
                            .execution: executionTools
                        ],
                        slashCommandDirectiveXML: slashDirectiveXML,
                        blocksMutatingTools: blocksMutatingTools,
                        iterationMultiplier: iterationMultiplier,
                        readOnlyMCPToolNames: readOnlyMCPToolNames,
                        onActiveModuleChanged: callbacks.onActiveModuleChanged,
                        onChunkEmitted: callbacks.onChunkEmitted,
                        onPartialStepReset: callbacks.onPartialStepReset,
                        onLogEmitted: callbacks.onLogEmitted,
                        onStepStarted: callbacks.onStepStarted,
                        onStepCompleted: callbacks.onStepCompleted,
                        onCaptureFileCheckpoint: callbacks.onCaptureFileCheckpoint,
                        onTurnCheckpointUpdated: callbacks.onTurnCheckpointUpdated,
                        onStepTelemetryEmitted: callbacks.onStepTelemetryEmitted
                    )
                },
                onCancelledFallback: {
                    .failed(errorMessage: AgentToolTokens.agentTurnStoppedByUserNotice)
                }
            )
            outcome = result.value
            wasCancelled = result.wasCancelled

        case .graph:
            let decisionChain = modelCatalogConfiguration.resolvedActiveChain(for: actorTag, module: .decision)

            let decisionPromptOutput = buildModulePrompt(.decision, false, nil)
            let executionPromptOutput = buildModulePrompt(
                .execution,
                true,
                executionMCPDisclosure.availableToolsXML
            )

            let priorBranchHistories: [AgentModelModuleKind: [LLMChatMessage]]
            if let sessionID = activeSessionID,
               let loadedBranches = try? await catalogService.loadCognitiveBranchHistories(sessionID: sessionID, actorTag: actorTag) {
                priorBranchHistories = loadedBranches
            } else {
                priorBranchHistories = [:]
            }

            let graphConfiguration = CognitiveGraphTurnConfiguration(
                thinkingSystemPrompt: thinkingSystemPrompt,
                decisionSystemPrompt: decisionPromptOutput.systemPrompt.trimmedNonEmpty,
                executionSystemPrompt: executionPromptOutput.systemPrompt.trimmedNonEmpty,
                thinkingChain: activeChain,
                decisionChain: decisionChain,
                executionChain: resolvedExecutionChain,
                mcpThinkingTools: thinkingTools,
                mcpExecutionTools: executionTools
            )

            let graphRunner = AgentCognitiveGraphRunner(
                keychainStore: keychainStore,
                llmClient: llmClient,
                toolDispatcher: toolDispatcher,
                systemHarnessProvider: systemHarnessProvider,
                promptCacheCoordinator: kernel.promptCacheCoordinator,
                readCacheStore: kernel.readCacheStore,
                rateLimitCoordinator: kernel.rateLimitCoordinator,
                rateLimitMode: activeRateLimitMode
            )

            let result = await cancellationRegistry.runInterruptibleTurn(
                sessionID: resolvedSessionID,
                actorTag: actorTag,
                operation: {
                    await graphRunner.run(
                        actorTag: actorTag,
                        initialThinkingMessages: chatMessages,
                        priorBranchHistories: priorBranchHistories,
                        configuration: graphConfiguration,
                        toolContext: toolContext,
                        slashCommandDirectiveXML: slashDirectiveXML,
                        blocksMutatingTools: blocksMutatingTools,
                        iterationMultiplier: iterationMultiplier,
                        readOnlyMCPToolNames: readOnlyMCPToolNames,
                        onActiveModuleChanged: callbacks.onActiveModuleChanged,
                        onChunkEmitted: callbacks.onChunkEmitted,
                        onPartialStepReset: callbacks.onPartialStepReset,
                        onLogEmitted: callbacks.onLogEmitted,
                        onStepStarted: callbacks.onStepStarted,
                        onStepCompleted: callbacks.onStepCompleted,
                        onCaptureFileCheckpoint: callbacks.onCaptureFileCheckpoint,
                        onBranchTurnRecorded: callbacks.onBranchTurnRecorded,
                        onTurnCheckpointUpdated: callbacks.onTurnCheckpointUpdated,
                        onStepTelemetryEmitted: callbacks.onStepTelemetryEmitted
                    )
                },
                onCancelledFallback: {
                    .failed(errorMessage: AgentToolTokens.agentTurnStoppedByUserNotice)
                }
            )
            outcome = result.value
            wasCancelled = result.wasCancelled
        }

        await kernel.endAgentTurnExecution(actorTag)
        await refreshActiveSessionTelemetry(activeRunningTurn: nil)

        if wasCancelled {
            onStreamingStateChanged?(actorTag, false, nil)
            onStreamingFinished?(actorTag, nil)
            notifySubagentStatesAndContextsChanged()
            await refreshActiveSessionChanges()
            await refreshActiveSessionArtifacts()
            await refreshSidebarCatalog()
            return
        }

        switch outcome {
        case let .succeeded(accumulatedResponse, modifiedPaths, executedSteps, totalDuration):
            for relativePath in modifiedPaths {
                let nsPath = relativePath as NSString
                let fileName = nsPath.lastPathComponent
                let alreadyAttributedToSubagent = (actorTag == .mainAgent)
                    && activeSessionChangedFiles.contains {
                        $0.relativePath == relativePath && $0.actorTag.isSubAgent
                    }
                    && !executedSteps.contains { step in
                        switch step.kind {
                        case .tool(.writeFile), .tool(.editFile):
                            return step.filePath == relativePath || step.targetLabel == fileName
                        default:
                            return false
                        }
                    }
                guard !alreadyAttributedToSubagent else { continue }
                let normalizedDir = InspectorFileSyntaxTokens.normalizeDirectoryPath(
                    nsPath.deletingLastPathComponent
                )
                try? await kernel.recordFileChange(
                    directoryPath: normalizedDir,
                    fileName: fileName,
                    kind: .modified,
                    actorTag: actorTag
                )
            }

            let extractedArtifacts = (try? await kernel.extractAndRecordResponseArtifacts(
                from: accumulatedResponse,
                actorTag: actorTag
            )) ?? []
            let hasPlanArtifact = extractedArtifacts.contains(where: { $0.kind == .plan })

            let extracted = SlashCommandOutputExtractor.extract(
                from: accumulatedResponse,
                activeStickyMode: activeStickyModeByAgent[actorTag.code],
                explicitSlashKind: parsedInvocation?.explicitDescriptor?.source.builtInKind,
                isPlanArtifactPresent: hasPlanArtifact
            )

            let finalSteps: [ConversationAgentStepItem] = if let activationStep {
                [activationStep] + executedSteps
            } else {
                executedSteps
            }

            if !accumulatedResponse.isEmpty || !finalSteps.isEmpty {
                try? await kernel.recordAgentResponse(
                    extracted.cleanedMarkdownText,
                    eventID: turnResponseEventID,
                    steps: finalSteps,
                    totalDurationMilliseconds: totalDuration,
                    hasFileChangesInTurn: !modifiedPaths.isEmpty,
                    grillQuestion: extracted.grillQuestion,
                    hasActionablePlan: extracted.hasActionablePlan,
                    actorTag: actorTag
                )
            }

            onStreamingStateChanged?(actorTag, false, nil)
            onStreamingFinished?(actorTag, nil)

            onAgentTurnMetadataResolved?(
                actorTag,
                turnResponseEventID,
                extracted.cleanedMarkdownText,
                extracted.grillQuestion,
                extracted.hasActionablePlan
            )

            if let proposal = extracted.learnProposal {
                pendingLearnProposal = proposal
                onPendingLearnProposalDidChange?(proposal)
            }

            if !modifiedPaths.isEmpty {
                refreshActiveSessionContextGraph()
            }
            await refreshActiveSessionChanges()
            await refreshActiveSessionArtifacts()
            await refreshSidebarCatalog()

        case let .failed(errorMessage):
            onStreamingStateChanged?(actorTag, false, .error)
            onStreamingFinished?(actorTag, errorMessage)
        }
    }
}
