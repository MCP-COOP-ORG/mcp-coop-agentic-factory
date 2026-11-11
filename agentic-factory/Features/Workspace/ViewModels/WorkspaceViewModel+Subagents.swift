//
//  WorkspaceViewModel+Subagents.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Оркестрация субагентов в WorkspaceViewModel: состояния жизненного цикла (sleeping / working / standby / stopped), изолированные деревья контекста, ролевое наследование Harness и шов взаимодействия с WorkspaceRuntimeCoordinator (AC-2, AC-3, AC-5, AC-7, AC-9, AC-10 / Clean Architecture / SRP)
//

import Foundation

extension WorkspaceViewModel {
    // MARK: - Проекции состояния выбранного субагента и отряда (AC-2, AC-3, AC-5, AC-9)

    /// Количество субагентов отряда, находящихся в данный момент в состоянии активного выполнения (`.working` — `AC-3`).
    public var workingSubagentCount: Int {
        availableAgents.filter { agent in
            agent.isSubAgent && subagentLifecycleState(for: agent).isWorking
        }.count
    }

    /// Отображаемое ролевое имя текущего выбранного агента (`Orchestrator`, `Explorer`, `Implementer`, `Reviewer`).
    public var selectedAgentRoleDisplayName: String {
        let manifestName = agentCatalogConfiguration.manifest(for: selectedAgent).name
        if !manifestName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return manifestName
        }
        return systemHarnessProvider.roleSpec(for: selectedAgent).displayName
    }

    /// Текущее состояние жизненного цикла выбранного агента (для субагентов; для `[MA]` возвращает `.sleeping`).
    public var selectedSubagentLifecycleState: SubagentLifecycleState {
        subagentLifecycleState(for: selectedAgent)
    }

    /// Возвращает состояние жизненного цикла указанного субагента (по умолчанию `.sleeping` — `AC-2`, `AC-3`).
    public func subagentLifecycleState(for actorTag: AgentActorTag) -> SubagentLifecycleState {
        subagentStates[actorTag] ?? .sleeping
    }

    /// Возвращает изолированный снимок рабочего контекста указанного субагента (`[BRIEF]`, узлы `.context/`, затронутые файлы — `AC-10`).
    public func subagentWorkingContext(for actorTag: AgentActorTag) -> SubagentWorkingContextSnapshot {
        subagentWorkingContexts[actorTag] ?? .empty
    }

    /// Возвращает декларативную политику доступа к MCP-серверам для указанного агента из `SystemHarness` (`AC-9`).
    public func mcpAccessPolicy(for actorTag: AgentActorTag) -> SubagentMCPAccessPolicy {
        systemHarnessProvider.roleSpec(for: actorTag).mcpAccessPolicy
    }

    // MARK: - Канонический шов Coordinator <-> ViewModel (con-runtime-subagent-orchestration.md §3.4)

    /// Применяет актуальную карту состояний жизненного цикла субагентов, обновляя аксессуары плиток в `Agents`, счётчик `activeCount` у `[MA]` и честные вкладки `Context` / `Telemetry` (`AC-2`, `AC-3`, `AC-10`).
    public func applySubagentLifecycleStates(_ states: [AgentActorTag: SubagentLifecycleState]) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }

        var mergedStates: [AgentActorTag: SubagentLifecycleState] = [:]
        for agent in availableAgents where agent.isSubAgent {
            mergedStates[agent] = states[agent] ?? .sleeping
        }
        for (agent, state) in states where agent.isSubAgent {
            mergedStates[agent] = state
        }
        subagentStates = mergedStates

        synchronizeAgentTilesWithLifecycleAndCatalog()

        for agent in availableAgents where agent.isSubAgent {
            guard let session = sessionsByAgent[agent] else { continue }
            let state = subagentLifecycleState(for: agent)
            session.promptComposerViewModel.isGeneratingResponse = state.isWorking
            session.applySubagentContext(
                lifecycleState: state,
                snapshot: subagentWorkingContext(for: agent),
                contextGraph: contextGraphSnapshot
            )
            session.applyTelemetrySnapshot(
                session.telemetrySnapshot,
                subagentState: state
            )
        }
    }

    /// Применяет актуальные снимки изолированного рабочего контекста субагентов, перестраивая колонку `Workspace -> Context` каждого субагента (`AC-10`).
    public func applySubagentWorkingContexts(_ snapshots: [AgentActorTag: SubagentWorkingContextSnapshot]) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }

        subagentWorkingContexts = snapshots
        for agent in availableAgents where agent.isSubAgent {
            guard let session = sessionsByAgent[agent] else { continue }
            session.applySubagentContext(
                lifecycleState: subagentLifecycleState(for: agent),
                snapshot: subagentWorkingContext(for: agent),
                contextGraph: contextGraphSnapshot
            )
        }
    }

    /// Запрашивает остановку генерации указанного агента (`[MA]` каскадно останавливает себя и всех работающих субагентов; субагент останавливает только свой цикл ReAct — `AC-3`, `AC-5`).
    public func requestStopAgent(_ actorTag: AgentActorTag) {
        if !actorTag.isSubAgent {
            var updatedStates = subagentStates
            var didChangeSubagent = false
            for (subagent, state) in updatedStates where state.isWorking {
                updatedStates[subagent] = .stopped
                didChangeSubagent = true
            }
            if didChangeSubagent {
                applySubagentLifecycleStates(updatedStates)
            }
        } else if subagentLifecycleState(for: actorTag).isWorking {
            var updatedStates = subagentStates
            updatedStates[actorTag] = .stopped
            applySubagentLifecycleStates(updatedStates)
        }
        onStopAgentRequested?(actorTag)
    }

    /// Запрашивает перевод субагента из `.standby` или `.stopped` обратно в холодный режим `.sleeping` со сбросом памяти сессии и дерева контекста (`AC-3`, `AC-5`, `AC-6`, `AC-10`).
    public func requestPutSubagentToSleep(_ actorTag: AgentActorTag) {
        guard actorTag.isSubAgent else {
            return
        }
        var updatedContexts = subagentWorkingContexts
        updatedContexts[actorTag] = .empty
        subagentWorkingContexts = updatedContexts

        var updatedStates = subagentStates
        updatedStates[actorTag] = .sleeping
        applySubagentLifecycleStates(updatedStates)

        if let session = sessionsByAgent[actorTag] {
            let emptyTelemetry = AgentSessionTelemetrySnapshot.empty(
                sessionID: activeWorkspaceAuthority?.sessionID ?? UUID(),
                agentActor: actorTag
            )
            session.applyTelemetrySnapshot(emptyTelemetry, subagentState: .sleeping)
        }

        onPutSubagentToSleepRequested?(actorTag)
    }

    /// Возвращает фокус выбора агента с карточки субагента обратно на главного оркестратора `[MA]` (`AC-5`).
    public func switchSelectionToMainAgent() {
        selectAgent(.mainAgent)
    }

    // MARK: - Внутренняя синхронизация плиток отряда, ролевого Harness и модели Loop (AC-2, AC-3, AC-7, AC-9)

    /// Синхронизирует привязанные сущности харнеса (`Skills`, `Rules`, `Hooks`, `MCP`) во всех манифестах агентов отряда с учётом `mcpAccessPolicy` (`AC-9`).
    internal func synchronizeAllAgentHarnessBindings(
        in configuration: AgentCatalogConfiguration,
        harnessCatalog: HarnessCatalogSnapshot
    ) -> AgentCatalogConfiguration {
        var updated = configuration
        for agent in availableAgents {
            let allowsMCP = !agent.isSubAgent || mcpAccessPolicy(for: agent).allowsMCPAccess
            let effectiveHarnessCatalog = allowsMCP
                ? harnessCatalog
                : HarnessCatalogSnapshot(items: harnessCatalog.items.filter { $0.kind != .mcpServer })
            updated = updated.updatingHarnessBindings(
                from: effectiveHarnessCatalog,
                disabledHarnessIDs: disabledHarnessIDs(for: agent),
                for: agent
            )
        }
        return updated
    }

    /// Перестраивает список плиток колонки `Agents` с учётом `indentationLevel`, статусов `.subagentLifecycle(state)` и живого счётчика `activeCount` работающих субагентов на `[MA]` (`AC-2`, `AC-3`).
    internal func synchronizeAgentTilesWithLifecycleAndCatalog() {
        let baseTiles = WorkspaceSampleTileCatalog.makeDefaultAgentTiles(
            for: availableAgents,
            catalog: agentCatalogConfiguration,
            harnessProvider: systemHarnessProvider,
            subagentStates: subagentStates
        )
        let activeWorkingCount = workingSubagentCount
        let mainActiveCount: Int? = activeWorkingCount > 0 ? activeWorkingCount : nil

        let adjustedTiles = baseTiles.map { tile -> InfoTileEntity in
            guard tile.id == AgentActorTag.mainAgent.id else {
                return tile
            }
            let mainAccessory: InfoTileTopAccessory
            if isMainAgentStreaming {
                mainAccessory = .activityRing(activeCount: mainActiveCount, isSpinning: true)
            } else if let failureStatus = mainAgentFailureStatus {
                mainAccessory = .status(failureStatus)
            } else {
                mainAccessory = .activityRing(activeCount: mainActiveCount, isSpinning: false)
            }
            return tile.withActivity(
                isActive: isMainAgentStreaming || selectedAgent == .mainAgent,
                topAccessory: mainAccessory
            )
        }

        agentTileListState = Self.mergeRuntimeTileState(
            freshTiles: adjustedTiles,
            preservingFrom: agentTileListState,
            fallbackSelectedID: selectedAgent.id,
            preserveExistingActivityAndAccessory: false
        )
    }

    /// Засевает дефолтную цепочку моделей `.execution` для каждого субагента из цепочки `.execution` или `.thinking` главного агента `[MA]`, если у субагента ещё нет собственной настройки (`AC-7`).
    internal func seedSubagentExecutionChainsIfNeeded(in configuration: inout LLMModelCatalogConfiguration) {
        guard !configuration.models.isEmpty else {
            return
        }
        for agent in availableAgents where agent.isSubAgent {
            guard configuration.customConfiguredModelIDs(for: agent, module: .execution) == nil else {
                continue
            }
            let resolvedChain = WorkspaceSampleTileCatalog.resolvedSubagentExecutionChain(
                for: agent,
                in: configuration
            )
            if !resolvedChain.isEmpty {
                var agentChains = configuration.moduleChainsByAgent[agent.code] ?? [:]
                agentChains[AgentModelModuleKind.execution.rawValue] = resolvedChain.map(\.id)
                configuration.moduleChainsByAgent[agent.code] = agentChains
            }
        }
    }

    /// Обновляет индикаторы потоковой генерации для `[MA]` (3 модуля `[THK]`/`[DEC]`/`[EXC]`) или субагента (одиночный модуль `[LOOP]` и `.subagentLifecycle`) (`AC-3`, `AC-7`, `AC-8`).
    internal func applyAgentStreamingState(
        for actorTag: AgentActorTag,
        isStreaming: Bool,
        activeModule: AgentModelModuleKind,
        failureStatus: InfoTileStatus?
    ) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }

        if let session = sessionsByAgent[actorTag] {
            session.promptComposerViewModel.isGeneratingResponse = isStreaming
            var modelsState = session.tileListState(for: .pipeline, kind: .models)
            if actorTag.isSubAgent {
                let loopTileID = AgentModelModuleKind.execution.tileID(for: actorTag)
                let accessory: InfoTileTopAccessory = isStreaming
                    ? .activityRing(activeCount: nil, isSpinning: true)
                    : .icon(systemName: AppSymbols.plus)
                modelsState.setActivity(
                    for: loopTileID,
                    isActive: isStreaming,
                    topAccessory: accessory
                )
            } else {
                for moduleKind in AgentModelModuleKind.allCases {
                    let isModuleActive = isStreaming && (moduleKind == activeModule)
                    let accessory: InfoTileTopAccessory = isModuleActive
                        ? .activityRing(activeCount: nil, isSpinning: true)
                        : .icon(systemName: AppSymbols.plus)
                    modelsState.setActivity(
                        for: moduleKind.tileID(for: actorTag),
                        isActive: isModuleActive,
                        topAccessory: accessory
                    )
                }
            }
            session.updateTileListState(modelsState, for: .pipeline, kind: .models)
        }

        if !actorTag.isSubAgent {
            isMainAgentStreaming = isStreaming
            mainAgentFailureStatus = isStreaming ? nil : failureStatus
            synchronizeAgentTilesWithLifecycleAndCatalog()
        } else {
            if isStreaming {
                subagentStates[actorTag] = .working
            } else if subagentStates[actorTag] == .working {
                subagentStates[actorTag] = .standby
            }
            synchronizeAgentTilesWithLifecycleAndCatalog()
        }
    }
}
