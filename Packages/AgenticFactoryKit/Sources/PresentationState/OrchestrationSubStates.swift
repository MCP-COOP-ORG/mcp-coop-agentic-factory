// ABOUTME: PresentationState/OrchestrationSubStates.swift
// ROLE: Изолированные value-type под-состояния Pipeline, Harness, Context Graph и телеметрии для OrchestrationStore.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и побочные эффекты; только чистые структуры состояния.
// CONTEXT: Декомпозирует хранимое состояние OrchestrationStore на четыре когезивных домена представления.

package import Domain
package import Foundation

/// Под-состояние топологии агентов, когнитивных слотов и живой активности пайплайна.
package struct OrchestrationPipelineState: Equatable {
    package var selectedAgentTag: AgentActorTag
    package var activeAgentManifest: AgentManifestDescriptor?
    package var agentCatalog: AgentCatalogConfiguration
    package var modelChainsByAgent: [AgentActorTag: [AgentModelModuleKind: [UUID]]]
    package var subagentLifecycleStates: [AgentActorTag: SubagentLifecycleState]
    package var subagentWorkingContexts: [AgentActorTag: SubagentWorkingContextSnapshot]
    package var subagentGridSnapshot: SessionTileListSnapshot?
    package var sessionOverriddenSlots: Set<AgentModelModuleKind>
    package var roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec]
    package var liveActivityBySessionID: [UUID: PipelineLiveActivityState]

    package init(
        snapshot: OrchestrationSnapshot = .empty,
        selectedAgentTag: AgentActorTag = .mainAgent,
        liveActivityBySessionID: [UUID: PipelineLiveActivityState] = [:]
    ) {
        self.selectedAgentTag = selectedAgentTag
        self.agentCatalog = snapshot.agentCatalog
        self.activeAgentManifest = snapshot.activeAgentManifest
            ?? snapshot.agentCatalog.manifest(for: selectedAgentTag)
        self.modelChainsByAgent = snapshot.modelChainsByAgent
        self.subagentLifecycleStates = snapshot.subagentLifecycleStates
        self.subagentWorkingContexts = snapshot.subagentWorkingContexts
        self.subagentGridSnapshot = snapshot.subagentGridSnapshot
        self.sessionOverriddenSlots = snapshot.sessionOverriddenSlots
        self.roleSpecsByTag = snapshot.roleSpecsByTag
        self.liveActivityBySessionID = liveActivityBySessionID
    }

    mutating func apply(snapshot: OrchestrationSnapshot) {
        agentCatalog = snapshot.agentCatalog
        activeAgentManifest = snapshot.activeAgentManifest
            ?? snapshot.agentCatalog.manifest(for: selectedAgentTag)
        modelChainsByAgent = snapshot.modelChainsByAgent
        subagentLifecycleStates = snapshot.subagentLifecycleStates
        subagentWorkingContexts = snapshot.subagentWorkingContexts
        subagentGridSnapshot = snapshot.subagentGridSnapshot
        sessionOverriddenSlots = snapshot.sessionOverriddenSlots
        roleSpecsByTag = snapshot.roleSpecsByTag
    }

    mutating func selectAgent(_ actorTag: AgentActorTag) {
        selectedAgentTag = actorTag
        if let manifest = agentCatalog.manifest(for: actorTag) {
            activeAgentManifest = manifest
        }
    }

    mutating func appendModel(_ modelID: UUID, slot: AgentModelModuleKind, for actorTag: AgentActorTag) {
        var agentSlots = modelChainsByAgent[actorTag] ?? [:]
        var chain = agentSlots[slot] ?? []
        if !chain.contains(modelID) {
            chain.append(modelID)
        }
        agentSlots[slot] = chain
        modelChainsByAgent[actorTag] = agentSlots
    }

    mutating func removeModel(_ modelID: UUID, slot: AgentModelModuleKind, for actorTag: AgentActorTag) {
        guard var agentSlots = modelChainsByAgent[actorTag],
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
    }

    mutating func synchronizeHarnessBindings(
        from harnessCatalog: HarnessCatalogSnapshot?,
        disabledHarnessIDs: Set<String>
    ) {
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

/// Под-состояние Harness-каталога, переключателей ролей и подключённых MCP-серверов.
package struct OrchestrationHarnessDeckState: Equatable {
    package var harnessCatalog: HarnessCatalogSnapshot?
    package var disabledHarnessIDs: Set<String>
    package var disabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
    package var roleDefaultDisabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
    package var mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot]
    package var harnessRibbonSnapshotsByKind: [HarnessEntityKind: SessionTileListSnapshot]
    package var mcpRibbonSnapshot: SessionTileListSnapshot?
    package var mcpConnectorPresets: [MCPConnectorPresetDescriptor]
    package var configuredMCPSecretKeysByServerID: [String: Set<String>]
    package var selectedHarnessAgentTag: AgentActorTag
    package var checkingHealthMCPServerIDs: Set<String>
    package var authenticatingMCPServerIDs: Set<String>

    package init(snapshot: OrchestrationSnapshot = .empty) {
        let normalizedByAgent = Self.normalizedDisabledByAgent(from: snapshot)
        self.harnessCatalog = snapshot.harnessCatalog
        self.disabledHarnessIDsByAgent = normalizedByAgent
        self.roleDefaultDisabledHarnessIDsByAgent = snapshot.roleDefaultDisabledHarnessIDsByAgent
        self.disabledHarnessIDs = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: .mainAgent,
            catalog: snapshot.harnessCatalog,
            sessionDisabledByAgent: normalizedByAgent,
            roleDefaultDisabledByAgent: snapshot.roleDefaultDisabledHarnessIDsByAgent
        )
        self.mcpSnapshotsByServerID = snapshot.mcpSnapshotsByServerID
        self.harnessRibbonSnapshotsByKind = snapshot.harnessRibbonSnapshotsByKind
        self.mcpRibbonSnapshot = snapshot.mcpRibbonSnapshot
        self.mcpConnectorPresets = snapshot.mcpConnectorPresets
        self.configuredMCPSecretKeysByServerID = snapshot.configuredMCPSecretKeysByServerID
        self.selectedHarnessAgentTag = .mainAgent
        self.checkingHealthMCPServerIDs = []
        self.authenticatingMCPServerIDs = []
    }

    mutating func apply(snapshot: OrchestrationSnapshot) {
        let normalizedByAgent = Self.normalizedDisabledByAgent(from: snapshot)
        harnessCatalog = snapshot.harnessCatalog
        disabledHarnessIDsByAgent = normalizedByAgent
        roleDefaultDisabledHarnessIDsByAgent = snapshot.roleDefaultDisabledHarnessIDsByAgent
        disabledHarnessIDs = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: .mainAgent,
            catalog: snapshot.harnessCatalog,
            sessionDisabledByAgent: normalizedByAgent,
            roleDefaultDisabledByAgent: snapshot.roleDefaultDisabledHarnessIDsByAgent
        )
        mcpSnapshotsByServerID = snapshot.mcpSnapshotsByServerID
        harnessRibbonSnapshotsByKind = snapshot.harnessRibbonSnapshotsByKind
        mcpRibbonSnapshot = snapshot.mcpRibbonSnapshot
        mcpConnectorPresets = snapshot.mcpConnectorPresets
        configuredMCPSecretKeysByServerID = snapshot.configuredMCPSecretKeysByServerID
    }

    mutating func resetTransientSelections() {
        selectedHarnessAgentTag = .mainAgent
        checkingHealthMCPServerIDs = []
        authenticatingMCPServerIDs = []
    }

    mutating func removeDeletedMCPCatalogEntry(serverID: String) -> Bool {
        mcpSnapshotsByServerID.removeValue(forKey: serverID)
        configuredMCPSecretKeysByServerID.removeValue(forKey: serverID)
        guard let existingCatalog = harnessCatalog else { return false }
        let filtered = existingCatalog.items.filter { item in
            !(item.kind == .mcpServer && (item.id == serverID || item.title == serverID))
        }
        harnessCatalog = HarnessCatalogSnapshot(items: filtered)
        return true
    }

    mutating func recordConfiguredSecret(serverID: String, envKey: String) {
        var keys = configuredMCPSecretKeysByServerID[serverID] ?? []
        keys.insert(envKey)
        configuredMCPSecretKeysByServerID[serverID] = keys
    }

    var sortedMCPSnapshots: [MCPServerSessionSnapshot] {
        mcpSnapshotsByServerID.values.sorted {
            $0.serverTitle.localizedCaseInsensitiveCompare($1.serverTitle) == .orderedAscending
        }
    }

    private static func normalizedDisabledByAgent(
        from snapshot: OrchestrationSnapshot
    ) -> [AgentActorTag: Set<String>] {
        var normalized = snapshot.disabledHarnessIDsByAgent
        if normalized[.mainAgent] == nil, !snapshot.disabledHarnessIDs.isEmpty {
            normalized[.mainAgent] = snapshot.disabledHarnessIDs
        }
        return normalized
    }
}

/// Под-состояние графа контекста, линз фильтрации, фокуса и проецируемой сцены.
package struct OrchestrationContextGraphViewState: Equatable {
    package var contextGraph: ContextGraphSnapshot?
    package var contextGraphLens: ContextGraphLensMode
    package var contextGraphFilter: ContextGraphFilterCriteria
    package var contextGraphLocalFocus: ContextGraphLocalFocus?
    package var contextGraphLiveActivity: ContextGraphLiveActivityState
    package var projectedContextGraph: ContextGraphProjectedScene
    package var contextGraphViewportResetToken: Int

    package init(
        contextGraph: ContextGraphSnapshot? = nil,
        contextGraphLens: ContextGraphLensMode = .architecture,
        contextGraphFilter: ContextGraphFilterCriteria = .default,
        contextGraphLocalFocus: ContextGraphLocalFocus? = nil,
        contextGraphLiveActivity: ContextGraphLiveActivityState = .idle,
        projectedContextGraph: ContextGraphProjectedScene = .empty,
        contextGraphViewportResetToken: Int = 0
    ) {
        self.contextGraph = contextGraph
        self.contextGraphLens = contextGraphLens
        self.contextGraphFilter = contextGraphFilter
        self.contextGraphLocalFocus = contextGraphLocalFocus
        self.contextGraphLiveActivity = contextGraphLiveActivity
        self.projectedContextGraph = projectedContextGraph
        self.contextGraphViewportResetToken = contextGraphViewportResetToken
    }

    mutating func resetTransientFocus() {
        contextGraphLocalFocus = nil
        contextGraphLiveActivity = .idle
    }
}

/// Под-состояние обсерватории телеметрии, рейтингов провайдеров и счётчика откатов.
package struct OrchestrationTelemetryViewState: Equatable {
    package var sessionTelemetry: AgentSessionTelemetrySnapshot?
    package var telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
    package var telemetryGroupingMode: TelemetryChartGroupingMode
    package var selectedTelemetryTurnID: UUID?
    package var hoveredTelemetryTurnID: UUID?
    package var selectedTelemetryModelKey: String?
    package var modelRateLimitsByKey: [String: LLMProviderRateLimitSnapshot]
    package var pinnedTelemetryModelKeys: [String]
    package var orderedTelemetryModelKeys: [String]
    package var sessionUndoRollbacksCount: Int

    package init(
        snapshot: OrchestrationSnapshot = .empty,
        selectedAgentTag: AgentActorTag = .mainAgent
    ) {
        self.telemetryByAgent = snapshot.telemetryByAgent
        self.sessionTelemetry = snapshot.sessionTelemetry ?? snapshot.telemetryByAgent[selectedAgentTag]
        self.telemetryGroupingMode = .byAgent
        self.selectedTelemetryTurnID = nil
        self.hoveredTelemetryTurnID = nil
        self.selectedTelemetryModelKey = nil
        self.modelRateLimitsByKey = snapshot.rateLimitsByModelKey
        self.pinnedTelemetryModelKeys = []
        self.orderedTelemetryModelKeys = []
        self.sessionUndoRollbacksCount = 0
    }

    mutating func apply(snapshot: OrchestrationSnapshot, selectedAgentTag: AgentActorTag) {
        telemetryByAgent = snapshot.telemetryByAgent
        sessionTelemetry = snapshot.sessionTelemetry ?? snapshot.telemetryByAgent[selectedAgentTag]
        for (modelKey, incoming) in snapshot.rateLimitsByModelKey {
            if let existing = modelRateLimitsByKey[modelKey], existing.source == .providerHTTPHeaders {
                modelRateLimitsByKey[modelKey] = existing.mergingSeedBaseline(incoming)
            } else {
                modelRateLimitsByKey[modelKey] = incoming
            }
        }
    }

    mutating func selectAgent(_ actorTag: AgentActorTag) {
        if let agentTelemetry = telemetryByAgent[actorTag] {
            sessionTelemetry = agentTelemetry
        }
    }

    mutating func apply(_ snapshot: AgentSessionTelemetrySnapshot, selectedAgentTag: AgentActorTag) {
        telemetryByAgent[snapshot.agentActor] = snapshot
        if snapshot.agentActor == selectedAgentTag || sessionTelemetry == nil {
            sessionTelemetry = snapshot
        }
    }

    var sortedTelemetryAgents: [AgentActorTag] {
        telemetryByAgent.keys.sorted { $0.code < $1.code }
    }
}
