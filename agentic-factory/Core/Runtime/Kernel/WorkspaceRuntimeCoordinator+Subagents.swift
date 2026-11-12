//
//  WorkspaceRuntimeCoordinator+Subagents.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Расширение WorkspaceRuntimeCoordinator для управления резидентным отрядом саб-агентов: точечный и каскадный Stop, сброс памяти в Sleep, реконструкция рабочего контекста и ролевое наследование моделей и Харнеса (SDD AC-2..AC-11 / SRP / Clean Architecture / Sendable / Zero Magic)
//

import Foundation

/// Слабосвязанный `@MainActor`-бокс ссылки на `WorkspaceRuntimeCoordinator` для замыканий `SubagentRuntimeUIBridge`
/// без сильных циклов удержания (`Zero Retain Cycles`) и без `@unchecked Sendable`.
@MainActor
final class WeakWorkspaceCoordinatorBox: Sendable {
    weak var coordinator: WorkspaceRuntimeCoordinator?

    nonisolated init() {}
}

extension WorkspaceRuntimeCoordinator {
    // MARK: - Публичный контракт управления жизненным циклом отряда (Contract §3.4, AC-3, AC-5, AC-6, AC-10)

    /// Актуальные состояния жизненного цикла всех объявленных саб-агентов текущей сессии.
    public var subagentLifecycleStates: [AgentActorTag: SubagentLifecycleState] {
        subagentWorkingContextTracker.statesBySubagent(
            sessionID: activeSessionID,
            declaredAgents: systemHarnessProvider.declaredSquadAgents
        )
    }

    /// Актуальные слепки активного рабочего контекста всех объявленных саб-агентов текущей сессии (`Context (0)` для `.sleeping`).
    public var subagentWorkingContexts: [AgentActorTag: SubagentWorkingContextSnapshot] {
        subagentWorkingContextTracker.snapshotsBySubagent(
            sessionID: activeSessionID,
            declaredAgents: systemHarnessProvider.declaredSquadAgents
        )
    }

    /// Останавливает активный ход выбранного агента (`AC-3`, `AC-5`):
    /// - для `.mainAgent` каскадно останавливает `[MA]` и все работающие саб-агенты текущей сессии;
    /// - для `.subAgent(k)` точечно останавливает только `SA-k` (`working -> stopped`), возвращая управление в `[MA]` без срыва родительского хода.
    public func stopAgent(_ actorTag: AgentActorTag) {
        if actorTag == .mainAgent {
            cancelAllPendingEscalations()
        }
        guard let sessionID = activeSessionID else {
            return
        }
        let wasRegistered = cancellationRegistry.activeAgents(in: sessionID).contains(actorTag)
        cancellationRegistry.cancelAgent(sessionID: sessionID, actorTag: actorTag)

        if actorTag.isSubAgent,
           !wasRegistered,
           subagentWorkingContextTracker.lifecycleState(sessionID: sessionID, actorTag: actorTag) == .working {
            _ = subagentWorkingContextTracker.recordDelegationFinished(
                sessionID: sessionID,
                actorTag: actorTag,
                finalState: .stopped
            )
            notifySubagentStatesAndContextsChanged()
            let runtimeKernel = kernel
            Task {
                await runtimeKernel.endAgentTurnExecution(actorTag)
                _ = try? await runtimeKernel.recordSubagentLifecycleTransition(
                    actorTag: actorTag,
                    state: .stopped,
                    resetMemory: false
                )
            }
        }
    }

    /// Переводит выбранного резидентного саб-агента в состояние `Sleep` (`AC-3`, `AC-5`, `AC-6`, `AC-10`, `AC-11`):
    /// записывает персистентный маркер `.subagentStateChanged(state: .sleeping, resetMemory: true)`,
    /// инвалидирует 5-контурные кэши (`promptCacheCoordinator` + `readCacheStore`) и очищает `Context (0)` и `Telemetry (0)`.
    public func putSubagentToSleep(_ actorTag: AgentActorTag) async {
        guard actorTag.isSubAgent else {
            return
        }
        guard let sessionID = activeSessionID else {
            notifySubagentStatesAndContextsChanged()
            return
        }

        if cancellationRegistry.activeAgents(in: sessionID).contains(actorTag) {
            cancellationRegistry.cancelAgent(sessionID: sessionID, actorTag: actorTag)
        }
        await kernel.endAgentTurnExecution(actorTag)

        subagentWorkingContextTracker.resetSubagentToSleep(sessionID: sessionID, actorTag: actorTag)
        _ = try? await kernel.recordSubagentLifecycleTransition(
            actorTag: actorTag,
            state: .sleeping,
            resetMemory: true
        )
        notifySubagentStatesAndContextsChanged()
        await refreshActiveSessionTelemetry()

        if cancellationRegistry.activeAgents(in: sessionID).isEmpty {
            let updatedHistory = (try? await catalogService.loadConversationHistory(
                sessionID: sessionID,
                agents: systemHarnessProvider.declaredSquadAgents
            )) ?? [:]
            onConversationHistoryLoaded?(updatedHistory)
        }
    }

    // MARK: - Синхронизация и реконструкция состояний саб-агентов (AC-2, AC-6, AC-10)

    /// Публикует актуальные словари состояний жизненного цикла и рабочих контекстов саб-агентов подписчикам UI.
    func notifySubagentStatesAndContextsChanged() {
        let states = subagentLifecycleStates
        let contexts = subagentWorkingContexts
        onSubagentStatesDidChange?(states)
        onSubagentWorkingContextsDidChange?(contexts)
    }

    /// Детерминированно реконструирует состояния жизненного цикла и `SubagentWorkingContextSnapshot` всех саб-агентов
    /// из `events-SA-N.jsonl` и снимков телеметрии при переключении, восстановлении или откате чата.
    func rebuildAndNotifySubagentSessionState(for sessionID: UUID) async {
        let declaredAgents = systemHarnessProvider.declaredSquadAgents
        var eventsBySubagent: [AgentActorTag: [AgentSessionEvent]] = [:]
        for agent in declaredAgents where agent.isSubAgent {
            let events = (try? await catalogService.sessionStore.loadEvents(
                sessionID: sessionID,
                actorTag: agent
            )) ?? []
            eventsBySubagent[agent] = events
        }

        let executingAgents = await kernel.activeExecutingAgents
        subagentWorkingContextTracker.reconstructSession(
            sessionID: sessionID,
            declaredAgents: declaredAgents,
            eventsByAgent: eventsBySubagent,
            telemetryByAgent: activeSessionTelemetryByAgent,
            activeExecutingAgents: executingAgents,
            workspaceRootURL: activeAuthority?.rootDirectoryURL,
            contextGraph: activeContextGraph
        )
        notifySubagentStatesAndContextsChanged()
    }

    /// Безопасно отменяет активные задачи сессии и очищает флаги исполнения ядра перед переключением или удалением чата.
    func cancelAndResetSessionExecutionsIfNeeded(for sessionID: UUID?) async {
        cancelAllPendingEscalations()
        if let sessionID {
            cancellationRegistry.cancelSession(sessionID)
        }
        await egressProxyService.clearAllowedSessionDomains()
        await kernel.cancelAllActiveTurnExecutions()
    }

    // MARK: - Наследование Харнеса и цепочки Loop-моделей саб-агентов (AC-7, AC-9)

    /// Разрешает эффективное множество отключённых идентификаторов Харнеса для агента:
    /// если у саб-агента нет собственного переопределения в `disabledHarnessIDsByAgent`, наследует выбор `[MA]` (`AC-9`).
    func resolvedDisabledHarnessIDs(
        for actorTag: AgentActorTag,
        in catalog: AgentCatalogConfiguration? = nil
    ) -> Set<String> {
        let snapshotMap: [String: [String]]?
        if let sessionID = activeSessionID,
           let sessionDisabledMap = pendingWorkspaceSnapshotBySession[sessionID]?.disabledHarnessIDsByAgent {
            snapshotMap = sessionDisabledMap
        } else {
            snapshotMap = defaultSceneStateConfiguration.workspaceSnapshot?.disabledHarnessIDsByAgent
        }

        if let explicit = snapshotMap?[actorTag.code] {
            return Set(explicit)
        }
        if let inheritedMain = snapshotMap?[AgentActorTag.mainAgent.code] {
            return Set(inheritedMain)
        }

        let effectiveCatalog = catalog ?? agentCatalogConfiguration
        let agentManifest = effectiveCatalog.manifest(for: actorTag)
        if !agentManifest.disabledHarnessIDs.isEmpty || actorTag == .mainAgent {
            return Set(agentManifest.disabledHarnessIDs)
        }
        return Set(effectiveCatalog.manifest(for: .mainAgent).disabledHarnessIDs)
    }

    /// Применяет привязки обнаруженного Харнеса к манифесту агента с соблюдением ролевой `mcpAccessPolicy` (`AC-9`, `100% DRY`).
    func applyRoleFilteredHarnessBindings(
        from scannedCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        spec: SystemHarnessAgentRoleSpec,
        in catalog: inout AgentCatalogConfiguration
    ) {
        catalog.applyHarnessBindings(
            from: scannedCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            for: spec.actorTag
        )
        if !spec.mcpAccessPolicy.allowsMCPAccess {
            var updated = catalog.manifest(for: spec.actorTag)
            if !updated.boundMCPServers.isEmpty {
                updated.boundMCPServers = []
                catalog.upsertAgent(updated)
            }
        }
    }

    /// Синхронизирует привязки `Rules / Skills / Hooks / MCP` для всего отряда (`[MA]` + `[SA-1..N]`) с учётом `mcpAccessPolicy` роли (`AC-9`).
    func syncSquadHarnessBindings(from scannedCatalog: HarnessCatalogSnapshot) {
        let specs = systemHarnessProvider.declaredSquadSpecs
        mutateAgentCatalog { catalog in
            catalog.synchronizeSystemHarnessDefaults(using: systemHarnessProvider)
            for spec in specs {
                let disabledIDs = resolvedDisabledHarnessIDs(for: spec.actorTag, in: catalog)
                applyRoleFilteredHarnessBindings(
                    from: scannedCatalog,
                    disabledHarnessIDs: disabledIDs,
                    spec: spec,
                    in: &catalog
                )
            }
        }
    }

    /// Вычисляет рабочую `Loop`-цепочку моделей саб-агента (`.execution`) с прозрачным фолбэком на активную цепочку `[MA]` (`.execution` -> `.thinking`),
    /// если для саб-агента ещё не назначена собственная модель с API-ключом (`AC-7`, `100% DRY`).
    func resolvedSubagentExecutionChain(for targetAgent: AgentActorTag) -> [LLMModelDescriptor] {
        let resolvedChain = modelCatalogConfiguration.resolvedActiveChain(for: targetAgent, module: .execution)
        if modelCatalogConfiguration.customConfiguredModelIDs(for: targetAgent, module: .execution) != nil {
            return resolvedChain
        }

        let hasCredentials: ([LLMModelDescriptor]) -> Bool = { [keychainStore] chain in
            chain.contains { model in
                (try? keychainStore.loadAPIKey(forModelID: model.id))?.trimmedNonEmpty != nil
            }
        }
        if hasCredentials(resolvedChain) {
            return resolvedChain
        }

        let mainThinkingChain = modelCatalogConfiguration.resolvedActiveChain(for: .mainAgent, module: .thinking)
        if hasCredentials(mainThinkingChain) {
            return mainThinkingChain
        }
        return resolvedChain.isEmpty ? mainThinkingChain : resolvedChain
    }

    /// Формирует потокобезопасный снимок конфигурации саб-агента перед запуском его `Loop`-цикла.
    func makeSubagentSessionSnapshot(for targetAgent: AgentActorTag) -> SubagentRuntimeSessionSnapshot {
        let manifest = agentCatalogConfiguration.manifest(for: targetAgent)
        let disabledIDs = resolvedDisabledHarnessIDs(for: targetAgent)
        let roleSpec = systemHarnessProvider.roleSpec(for: targetAgent)
        let boundMCPNames: [String] = roleSpec.mcpAccessPolicy.allowsMCPAccess
            ? manifest.boundMCPServers.filter { !disabledIDs.contains($0) }
            : []
        let resolvedProjectID = activeAuthority.flatMap { authority in
            projects.first(where: { $0.rootDirectoryPath == authority.projectRootDirectoryURL.path })?.id
        }
        let resolvedProjectName = activeAuthority?.projectFolderDisplayName ?? AppStrings.workspaceCheckoutScratchBadge
        let nextTurnIndex = (activeSessionTelemetryByAgent[targetAgent]?.turns.count ?? 0) + 1

        return SubagentRuntimeSessionSnapshot(
            manifest: manifest,
            disabledHarnessIDs: disabledIDs,
            boundMCPServerNames: boundMCPNames,
            harnessCatalog: activeHarnessCatalog,
            mcpSnapshots: Array(mcpServerSnapshots.values),
            executionChain: resolvedSubagentExecutionChain(for: targetAgent),
            decisionChain: resolvedActiveDecisionChain(for: targetAgent),
            rateLimitMode: profileStore.apiRateLimitMode,
            projectID: resolvedProjectID,
            projectName: resolvedProjectName,
            nextTurnIndex: nextTurnIndex
        )
    }

    /// Конструирует слабосвязанный мост `SubagentRuntimeUIBridge` к `@MainActor`-координатору.
    static func makeSubagentUIBridge(
        box: WeakWorkspaceCoordinatorBox,
        fallbackHarnessProvider: any SystemHarnessProviding
    ) -> SubagentRuntimeUIBridge {
        SubagentRuntimeUIBridge(
            readSessionSnapshot: { targetAgent in
                if let coordinator = box.coordinator {
                    return coordinator.makeSubagentSessionSnapshot(for: targetAgent)
                }
                return SubagentRuntimeSessionSnapshot(
                    manifest: AgentManifestDescriptor.defaultManifest(for: targetAgent, using: fallbackHarnessProvider),
                    disabledHarnessIDs: [],
                    boundMCPServerNames: [],
                    harnessCatalog: .empty,
                    mcpSnapshots: [],
                    executionChain: [],
                    rateLimitMode: .rateLimited,
                    projectID: nil,
                    projectName: AppStrings.workspaceCheckoutScratchBadge,
                    nextTurnIndex: 1
                )
            },
            onSubagentStateUpdated: {
                box.coordinator?.notifySubagentStatesAndContextsChanged()
            },
            onStreamingStarted: { targetAgent in
                guard let coordinator = box.coordinator else { return }
                coordinator.onStreamingStateChanged?(targetAgent, true, nil)
                coordinator.onActiveCognitiveModuleChanged?(targetAgent, .execution)
                coordinator.notifySubagentStatesAndContextsChanged()
            },
            onStreamingChunk: { targetAgent, chunk in
                box.coordinator?.onStreamingChunkEmitted?(targetAgent, chunk)
            },
            onStreamingPartialReset: { targetAgent in
                box.coordinator?.onStreamingPartialReset?(targetAgent)
            },
            onStepStarted: { targetAgent, step in
                box.coordinator?.onAgentStepStarted?(targetAgent, step)
            },
            onStepCompleted: { targetAgent, step in
                box.coordinator?.onAgentStepCompleted?(targetAgent, step)
            },
            onStreamingFinished: { targetAgent, errorMessage, responseEventID, finalText in
                guard let coordinator = box.coordinator else { return }
                coordinator.onStreamingStateChanged?(targetAgent, false, errorMessage == nil ? nil : .error)
                coordinator.onStreamingFinished?(targetAgent, errorMessage)
                if errorMessage == nil, !finalText.isEmpty {
                    coordinator.onAgentTurnMetadataResolved?(
                        targetAgent,
                        responseEventID,
                        finalText,
                        nil,
                        false
                    )
                }
            },
            onTelemetryUpdated: { runningTurn in
                await box.coordinator?.refreshActiveSessionTelemetry(activeRunningTurn: runningTurn)
            },
            onSubagentFilesMutated: {
                guard let coordinator = box.coordinator else { return }
                coordinator.refreshActiveSessionContextGraph()
                await coordinator.refreshActiveSessionChanges()
                await coordinator.refreshActiveSessionArtifacts()
            }
        )
    }
}
