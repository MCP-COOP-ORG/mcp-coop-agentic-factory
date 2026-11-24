// ABOUTME: PresentationState/OrchestrationStore.swift
// ROLE: Реактивный @Observable стор оркестрации агентов, карты-пульта Pipeline, Harness, Context Graph, MCP и телеметрии.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямые вызовы файловой системы или акторов ядра.
// CONTEXT: Агрегирует реактивное состояние оркестрации сессии для всех вкладок FeatureOrchestration и транслятора событий.

package import Domain
package import Foundation
import Observation

/// Реактивное хранилище топологии агентов, когнитивных слотов `[THK]/[DEC]/[EXC]`, Harness, MCP и телеметрии.
@Observable
package final class OrchestrationStore {
    package private(set) var activeSessionID: UUID?
    package private(set) var selectedAgentTag: AgentActorTag
    package private(set) var activeAgentManifest: AgentManifestDescriptor?
    package private(set) var agentCatalog: AgentCatalogConfiguration
    package internal(set) var modelChainsByAgent: [AgentActorTag: [AgentModelModuleKind: [UUID]]]
    package internal(set) var subagentLifecycleStates: [AgentActorTag: SubagentLifecycleState]
    package internal(set) var subagentWorkingContexts: [AgentActorTag: SubagentWorkingContextSnapshot]
    package private(set) var harnessCatalog: HarnessCatalogSnapshot?
    package internal(set) var disabledHarnessIDs: Set<String>
    package internal(set) var disabledHarnessIDsByAgent: [AgentActorTag: Set<String>] = [:]
    package internal(set) var roleDefaultDisabledHarnessIDsByAgent: [AgentActorTag: Set<String>] = [:]
    package private(set) var contextGraph: ContextGraphSnapshot?
    package internal(set) var mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot]
    package internal(set) var harnessRibbonSnapshotsByKind: [HarnessEntityKind: SessionTileListSnapshot] = [:]
    package internal(set) var mcpRibbonSnapshot: SessionTileListSnapshot?
    package internal(set) var mcpConnectorPresets: [MCPConnectorPresetDescriptor] = []
    package private(set) var sessionTelemetry: AgentSessionTelemetrySnapshot?
    package private(set) var telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
    package internal(set) var subagentGridSnapshot: SessionTileListSnapshot?
    package internal(set) var sessionOverriddenSlots: Set<AgentModelModuleKind>
    package internal(set) var roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec]
    package internal(set) var liveActivityBySessionID: [UUID: PipelineLiveActivityState] = [:]
    package internal(set) var contextGraphLens: ContextGraphLensMode = .architecture
    package internal(set) var contextGraphFilter: ContextGraphFilterCriteria = .default
    package internal(set) var contextGraphLocalFocus: ContextGraphLocalFocus?
    package internal(set) var contextGraphLiveActivity: ContextGraphLiveActivityState = .idle
    package internal(set) var projectedContextGraph: ContextGraphProjectedScene = .empty
    package internal(set) var configuredMCPSecretKeysByServerID: [String: Set<String>] = [:]
    package var selectedHarnessAgentTag: AgentActorTag = .mainAgent
    package internal(set) var checkingHealthMCPServerIDs: Set<String> = []
    package internal(set) var authenticatingMCPServerIDs: Set<String> = []
    package private(set) var isLoading: Bool = false
    package internal(set) var lastErrorMessage: String?

    // MARK: - Состояние 3-зонной обсерватории телеметрии

    package var telemetryGroupingMode: TelemetryChartGroupingMode = .byAgent
    package var selectedTelemetryTurnID: UUID?
    package var hoveredTelemetryTurnID: UUID?
    package var selectedTelemetryModelKey: String?
    package var modelRateLimitsByKey: [String: LLMProviderRateLimitSnapshot] = [:]
    package var pinnedTelemetryModelKeys: [String] = []
    package var orderedTelemetryModelKeys: [String] = []
    package var sessionUndoRollbacksCount: Int = 0

    @ObservationIgnored package let port: OrchestrationActionPort
    @ObservationIgnored package let formatError: PresentationErrorFormatter

    package init(
        activeSessionID: UUID? = nil,
        selectedAgentTag: AgentActorTag = .mainAgent,
        initialSnapshot: OrchestrationSnapshot = .empty,
        port: OrchestrationActionPort = .noop,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.activeSessionID = activeSessionID
        self.selectedAgentTag = selectedAgentTag
        self.agentCatalog = initialSnapshot.agentCatalog
        self.activeAgentManifest = initialSnapshot.activeAgentManifest
            ?? initialSnapshot.agentCatalog.manifest(for: selectedAgentTag)
        self.modelChainsByAgent = initialSnapshot.modelChainsByAgent
        self.subagentLifecycleStates = initialSnapshot.subagentLifecycleStates
        self.subagentWorkingContexts = initialSnapshot.subagentWorkingContexts
        self.harnessCatalog = initialSnapshot.harnessCatalog
        var normalizedByAgent = initialSnapshot.disabledHarnessIDsByAgent
        if normalizedByAgent[.mainAgent] == nil, !initialSnapshot.disabledHarnessIDs.isEmpty {
            normalizedByAgent[.mainAgent] = initialSnapshot.disabledHarnessIDs
        }
        self.disabledHarnessIDsByAgent = normalizedByAgent
        self.roleDefaultDisabledHarnessIDsByAgent = initialSnapshot.roleDefaultDisabledHarnessIDsByAgent
        self.disabledHarnessIDs = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: .mainAgent,
            catalog: initialSnapshot.harnessCatalog,
            sessionDisabledByAgent: normalizedByAgent,
            roleDefaultDisabledByAgent: initialSnapshot.roleDefaultDisabledHarnessIDsByAgent
        )
        self.contextGraph = initialSnapshot.contextGraph
        self.mcpSnapshotsByServerID = initialSnapshot.mcpSnapshotsByServerID
        self.harnessRibbonSnapshotsByKind = initialSnapshot.harnessRibbonSnapshotsByKind
        self.mcpRibbonSnapshot = initialSnapshot.mcpRibbonSnapshot
        self.mcpConnectorPresets = initialSnapshot.mcpConnectorPresets
        self.configuredMCPSecretKeysByServerID = initialSnapshot.configuredMCPSecretKeysByServerID
        self.sessionTelemetry = initialSnapshot.sessionTelemetry
        self.telemetryByAgent = initialSnapshot.telemetryByAgent
        self.subagentGridSnapshot = initialSnapshot.subagentGridSnapshot
        self.sessionOverriddenSlots = initialSnapshot.sessionOverriddenSlots
        self.roleSpecsByTag = initialSnapshot.roleSpecsByTag
        self.port = port
        self.formatError = formatError
        recomputeProjectedContextGraph()
    }

    // MARK: - Вычисляемые проекции и синхронные селекторы

    package var liveActivity: PipelineLiveActivityState {
        liveActivity(for: activeSessionID)
    }

    package func liveActivity(for sessionID: UUID?) -> PipelineLiveActivityState {
        guard let sessionID else { return .idle }
        return liveActivityBySessionID[sessionID] ?? .idle
    }

    package func modelChain(
        for actorTag: AgentActorTag = .mainAgent,
        slot: AgentModelModuleKind
    ) -> [UUID] {
        modelChainsByAgent[actorTag]?[slot] ?? []
    }

    package func isHarnessEntityEnabled(_ entityID: String) -> Bool {
        !disabledHarnessIDs.contains(entityID)
    }

    package func lifecycleState(for actorTag: AgentActorTag) -> SubagentLifecycleState {
        subagentLifecycleStates[actorTag] ?? .sleeping
    }

    package func selectAgent(_ actorTag: AgentActorTag) {
        selectedAgentTag = actorTag
        if let manifest = agentCatalog.manifest(for: actorTag) {
            activeAgentManifest = manifest
        }
        if let agentTelemetry = telemetryByAgent[actorTag] {
            sessionTelemetry = agentTelemetry
        }
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    package func clearActiveSession() {
        activeSessionID = nil
        selectedAgentTag = .mainAgent
        selectedHarnessAgentTag = .mainAgent
        checkingHealthMCPServerIDs = []
        authenticatingMCPServerIDs = []
        contextGraphLocalFocus = nil
        contextGraphLiveActivity = .idle
        resetTelemetrySelections(resetSessionCounters: true)
        applyOrchestrationSnapshot(.empty)
    }

    package func applyOrchestrationSnapshot(_ snapshot: OrchestrationSnapshot) {
        agentCatalog = snapshot.agentCatalog
        activeAgentManifest = snapshot.activeAgentManifest
            ?? snapshot.agentCatalog.manifest(for: selectedAgentTag)
        modelChainsByAgent = snapshot.modelChainsByAgent
        subagentLifecycleStates = snapshot.subagentLifecycleStates
        subagentWorkingContexts = snapshot.subagentWorkingContexts
        harnessCatalog = snapshot.harnessCatalog
        var normalizedByAgent = snapshot.disabledHarnessIDsByAgent
        if normalizedByAgent[.mainAgent] == nil, !snapshot.disabledHarnessIDs.isEmpty {
            normalizedByAgent[.mainAgent] = snapshot.disabledHarnessIDs
        }
        disabledHarnessIDsByAgent = normalizedByAgent
        roleDefaultDisabledHarnessIDsByAgent = snapshot.roleDefaultDisabledHarnessIDsByAgent
        disabledHarnessIDs = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: .mainAgent,
            catalog: snapshot.harnessCatalog,
            sessionDisabledByAgent: normalizedByAgent,
            roleDefaultDisabledByAgent: snapshot.roleDefaultDisabledHarnessIDsByAgent
        )
        contextGraph = snapshot.contextGraph
        mcpSnapshotsByServerID = snapshot.mcpSnapshotsByServerID
        harnessRibbonSnapshotsByKind = snapshot.harnessRibbonSnapshotsByKind
        mcpRibbonSnapshot = snapshot.mcpRibbonSnapshot
        mcpConnectorPresets = snapshot.mcpConnectorPresets
        configuredMCPSecretKeysByServerID = snapshot.configuredMCPSecretKeysByServerID
        telemetryByAgent = snapshot.telemetryByAgent
        sessionTelemetry = snapshot.sessionTelemetry ?? snapshot.telemetryByAgent[selectedAgentTag]
        subagentGridSnapshot = snapshot.subagentGridSnapshot
        sessionOverriddenSlots = snapshot.sessionOverriddenSlots
        roleSpecsByTag = snapshot.roleSpecsByTag
        recomputeProjectedContextGraph()
    }

    // MARK: - Асинхронные операции через порт

    package func loadOrchestration(for sessionID: UUID? = nil) async {
        let resolvedSessionID = sessionID ?? activeSessionID
        if resolvedSessionID != activeSessionID {
            selectedAgentTag = .mainAgent
            selectedHarnessAgentTag = .mainAgent
            checkingHealthMCPServerIDs = []
            authenticatingMCPServerIDs = []
            contextGraphLocalFocus = nil
            contextGraphLiveActivity = .idle
        }
        activeSessionID = resolvedSessionID
        isLoading = true
        lastErrorMessage = nil
        defer { isLoading = false }

        do {
            let snapshot = try await port.loadOrchestration(resolvedSessionID)
            guard activeSessionID == resolvedSessionID else { return }
            applyOrchestrationSnapshot(snapshot)
        } catch {
            guard activeSessionID == resolvedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func assignModelToSlot(
        modelID: UUID,
        slot: AgentModelModuleKind,
        for actorTag: AgentActorTag = .mainAgent
    ) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        do {
            try await port.assignModelToSlot(capturedSessionID, actorTag, slot, modelID)
            guard activeSessionID == capturedSessionID else { return }
            var agentSlots = modelChainsByAgent[actorTag] ?? [:]
            var chain = agentSlots[slot] ?? []
            if !chain.contains(modelID) {
                chain.append(modelID)
            }
            agentSlots[slot] = chain
            modelChainsByAgent[actorTag] = agentSlots
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func removeModelFromSlot(
        modelID: UUID,
        slot: AgentModelModuleKind,
        for actorTag: AgentActorTag = .mainAgent
    ) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        do {
            try await port.removeModelFromSlot(capturedSessionID, actorTag, slot, modelID)
            guard activeSessionID == capturedSessionID,
                  var agentSlots = modelChainsByAgent[actorTag],
                  var chain = agentSlots[slot] else {
                return
            }
            chain.removeAll { $0 == modelID }
            if chain.isEmpty {
                agentSlots.removeValue(forKey: slot)
            } else {
                agentSlots[slot] = chain
            }
            modelChainsByAgent[actorTag] = agentSlots
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func setHarnessEntityEnabled(_ entityID: String, isEnabled: Bool) async {
        await setHarnessEntityEnabled(entityID, for: .mainAgent, isEnabled: isEnabled)
    }

    package func toggleHarnessEntity(_ entityID: String) async {
        await setHarnessEntityEnabled(entityID, isEnabled: !isHarnessEntityEnabled(entityID))
    }

    package func refreshContextGraph() async {
        let capturedSessionID = activeSessionID
        isLoading = true
        lastErrorMessage = nil
        defer { isLoading = false }

        do {
            let graph = try await port.refreshContextGraph(capturedSessionID)
            guard activeSessionID == capturedSessionID else { return }
            contextGraph = graph
            recomputeProjectedContextGraph()
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func syncMCPServers() async {
        let capturedSessionID = activeSessionID
        isLoading = true
        lastErrorMessage = nil
        defer { isLoading = false }

        do {
            let snapshots = try await port.syncMCPServers(capturedSessionID)
            guard activeSessionID == capturedSessionID else { return }
            mcpSnapshotsByServerID = snapshots
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func saveMCPServer(_ draft: HarnessMCPServerDescriptor) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        do {
            let snapshot = try await port.saveMCPServer(capturedSessionID, draft)
            guard activeSessionID == capturedSessionID else { return }
            mcpSnapshotsByServerID[snapshot.serverID] = snapshot
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func deleteMCPServer(serverID: String) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        do {
            try await port.deleteMCPServer(capturedSessionID, serverID)
            guard activeSessionID == capturedSessionID else { return }
            mcpSnapshotsByServerID.removeValue(forKey: serverID)
            configuredMCPSecretKeysByServerID.removeValue(forKey: serverID)
            cleanupDeletedMCPServerState(serverID)
            if let existingCatalog = harnessCatalog {
                let filtered = existingCatalog.items.filter { item in
                    !(item.kind == .mcpServer && (item.id == serverID || item.title == serverID))
                }
                harnessCatalog = HarnessCatalogSnapshot(items: filtered)
                synchronizeHarnessBindingsIfAvailable()
            }
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func saveMCPSecret(serverID: String, envKey: String, secretValue: String) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        do {
            try await port.saveMCPSecret(serverID, envKey, secretValue)
            guard activeSessionID == capturedSessionID else { return }
            var keys = configuredMCPSecretKeysByServerID[serverID] ?? []
            keys.insert(envKey)
            configuredMCPSecretKeysByServerID[serverID] = keys
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    package func setSubagentOverride(
        _ state: SubagentLifecycleState,
        for actorTag: AgentActorTag
    ) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        do {
            try await port.setSubagentOverride(capturedSessionID, actorTag, state)
            guard activeSessionID == capturedSessionID else { return }
            subagentLifecycleStates[actorTag] = state
            if state == .stopped {
                subagentWorkingContexts.removeValue(forKey: actorTag)
                recomputeProjectedContextGraph()
            }
        } catch {
            guard activeSessionID == capturedSessionID else { return }
            lastErrorMessage = formatError(error)
        }
    }

    // MARK: - Реактивные приёмники фоновых событий

    package func applySubagentLifecycle(
        _ state: SubagentLifecycleState,
        for actorTag: AgentActorTag,
        resetMemory: Bool = false
    ) {
        subagentLifecycleStates[actorTag] = state
        if resetMemory {
            subagentWorkingContexts.removeValue(forKey: actorTag)
            recomputeProjectedContextGraph()
        }
    }

    package func applySubagentContext(
        _ context: SubagentWorkingContextSnapshot,
        for actorTag: AgentActorTag
    ) {
        subagentWorkingContexts[actorTag] = context
        recomputeProjectedContextGraph()
    }

    package func applyTelemetry(
        _ snapshot: AgentSessionTelemetrySnapshot,
        for sessionID: UUID? = nil
    ) {
        if let sessionID, sessionID != activeSessionID {
            return
        }
        telemetryByAgent[snapshot.agentActor] = snapshot
        if snapshot.agentActor == selectedAgentTag || sessionTelemetry == nil {
            sessionTelemetry = snapshot
        }
    }

    package func applyMCPSnapshot(_ snapshot: MCPServerSessionSnapshot) {
        mcpSnapshotsByServerID[snapshot.serverID] = snapshot
    }

    // MARK: - Детерминированные проекции для UI-слоя

    /// Снимки подключённых MCP-серверов, отсортированные по отображаемому имени без учёта регистра.
    package var sortedMCPSnapshots: [MCPServerSessionSnapshot] {
        mcpSnapshotsByServerID.values.sorted {
            $0.serverTitle.localizedCaseInsensitiveCompare($1.serverTitle) == .orderedAscending
        }
    }

    /// Теги агентов с телеметрией, отсортированные по коду актора (`[MA]`, `[SA-1]`, ...).
    package var sortedTelemetryAgents: [AgentActorTag] {
        telemetryByAgent.keys.sorted { $0.code < $1.code }
    }

    // MARK: - Фабрика превью

    package static func previewMock() -> OrchestrationStore {
        OrchestrationStore(
            activeSessionID: PresentationPreviewSeeds.projectSessionID,
            selectedAgentTag: .mainAgent,
            initialSnapshot: .previewSample,
            port: .previewMock
        )
    }

    // MARK: - Приватные инварианты

    func synchronizeHarnessBindingsIfAvailable() {
        guard let harnessCatalog else { return }
        agentCatalog.applyHarnessBindings(
            from: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            for: .mainAgent
        )
        if let updatedManifest = agentCatalog.manifest(for: selectedAgentTag) {
            activeAgentManifest = updatedManifest
        } else if activeAgentManifest?.actorTag == .mainAgent {
            let resolved = harnessCatalog.resolvedBoundNames(excluding: disabledHarnessIDs)
            activeAgentManifest?.boundSkills = resolved.skills
            activeAgentManifest?.boundRules = resolved.rules
            activeAgentManifest?.boundHooks = resolved.hooks
            activeAgentManifest?.boundMCPServers = resolved.mcpServers
            activeAgentManifest?.disabledHarnessIDs = disabledHarnessIDs.sorted()
        }
    }
}
