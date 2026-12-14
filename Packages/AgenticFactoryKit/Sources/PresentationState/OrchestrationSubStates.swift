// ABOUTME: PresentationState/OrchestrationSubStates.swift
// ROLE: Гранулярные @Observable под-состояния Pipeline, Harness, Context Graph и телеметрии для OrchestrationStore.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и побочные эффекты; только реактивные агрегаты состояния.
// CONTEXT: Декомпозирует хранимое состояние OrchestrationStore на четыре независимых узла AttributeGraph.

package import Domain
package import Foundation
import Observation

/// Под-состояние топологии агентов, когнитивных слотов и живой активности пайплайна.
@Observable
package final class OrchestrationPipelineState {
    package var selectedAgentTag: AgentActorTag
    package var activeAgentManifest: AgentManifestDescriptor?
    package var agentCatalog: AgentCatalogConfiguration
    package var modelChainsByAgent: [AgentActorTag: [AgentModelModuleKind: [UUID]]]
    package var subagentLifecycleStates: [AgentActorTag: SubagentLifecycleState]
    package var subagentWorkingContexts: [AgentActorTag: SubagentWorkingContextSnapshot]
    package var subagentGridSnapshot: SessionTileListSnapshot?
    package var sessionOverriddenSlots: Set<AgentModelModuleKind>
    package var roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec]
    package var hiredAgentsByID: [AgentInstanceID: AgentInstanceDescriptor]
    package var liveActivityBySessionID: [UUID: PipelineLiveActivityState]

    package init(
        snapshot: OrchestrationSnapshot = .empty,
        selectedAgentTag: AgentActorTag = .defaultRoot,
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
        self.hiredAgentsByID = Dictionary(
            snapshot.hiredAgents.map { ($0.id, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        self.liveActivityBySessionID = liveActivityBySessionID
    }

    func apply(snapshot: OrchestrationSnapshot) {
        agentCatalog = snapshot.agentCatalog
        activeAgentManifest = snapshot.activeAgentManifest
            ?? snapshot.agentCatalog.manifest(for: selectedAgentTag)
        modelChainsByAgent = snapshot.modelChainsByAgent
        subagentLifecycleStates = snapshot.subagentLifecycleStates
        subagentWorkingContexts = snapshot.subagentWorkingContexts
        subagentGridSnapshot = snapshot.subagentGridSnapshot
        sessionOverriddenSlots = snapshot.sessionOverriddenSlots
        roleSpecsByTag = snapshot.roleSpecsByTag
        hiredAgentsByID = Dictionary(
            snapshot.hiredAgents.map { ($0.id, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
    }

    func selectAgent(_ actorTag: AgentActorTag) {
        selectedAgentTag = actorTag
        if let manifest = agentCatalog.manifest(for: actorTag) {
            activeAgentManifest = manifest
        }
    }

    func appendModel(_ modelID: UUID, slot: AgentModelModuleKind, for actorTag: AgentActorTag) {
        var agentSlots = modelChainsByAgent[actorTag] ?? [:]
        var chain = agentSlots[slot] ?? []
        if !chain.contains(modelID) {
            chain.append(modelID)
        }
        agentSlots[slot] = chain
        modelChainsByAgent[actorTag] = agentSlots
    }

    func removeModel(_ modelID: UUID, slot: AgentModelModuleKind, for actorTag: AgentActorTag) {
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

    func synchronizeHarnessBindings(
        from harnessCatalog: HarnessCatalogSnapshot?,
        disabledHarnessIDs: Set<String>
    ) {
        guard let harnessCatalog else { return }
        agentCatalog.applyHarnessBindings(
            from: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            for: .defaultRoot
        )
        if let updatedManifest = agentCatalog.manifest(for: selectedAgentTag) {
            activeAgentManifest = updatedManifest
        } else if activeAgentManifest?.actorTag == .defaultRoot {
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
@Observable
package final class OrchestrationHarnessDeckState {
    package var harnessCatalog: HarnessCatalogSnapshot?
    package var disabledHarnessIDs: Set<String>
    package var disabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
    package var roleDefaultDisabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
    package var mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot]
    package var globalMCPSnapshots: [MCPServerSessionSnapshot] = []
    package var projectMCPSettingsByProjectID: [UUID: ProjectMCPSettingsSnapshot] = [:]
    package var harnessRibbonSnapshotsByKind: [HarnessEntityKind: SessionTileListSnapshot]
    package var mcpRibbonSnapshot: SessionTileListSnapshot?
    package var mcpConnectorPresets: [MCPConnectorPresetDescriptor]
    package var configuredMCPSecretKeysByServerID: [String: Set<String>]
    package var selectedHarnessAgentTag: AgentActorTag
    package var checkingHealthMCPServerIDs: Set<String>
    package var authenticatingMCPServerIDs: Set<String>
    package var projectLessons: [ProjectLessonRecord] = []
    package var isLearnedGuardrailsInjectionEnabled: Bool = true
    @ObservationIgnored var lessonsGeneration: UInt64 = 0
    @ObservationIgnored var activeWorkspaceRootPath: String?
    @ObservationIgnored var hasHydratedSessionSnapshot: Bool = false
    @ObservationIgnored var sessionSnapshotCache = BoundedLRUCache<UUID, OrchestrationSnapshot>(
        capacity: SessionCacheTokens.maxCachedSessions
    )
    @ObservationIgnored var workspaceCache = BoundedLRUCache<String, WorkspaceHarnessGraphCacheEntry>(
        capacity: SessionCacheTokens.maxCachedWorkspaces
    )

    package var pendingProjectLessons: [ProjectLessonRecord] {
        projectLessons.filter { $0.status == .pendingReview }
    }

    package var activeProjectLessons: [ProjectLessonRecord] {
        projectLessons.filter { $0.status == .active }
    }

    package var dismissedProjectLessons: [ProjectLessonRecord] {
        projectLessons.filter { $0.status == .dismissed }
    }

    package init(snapshot: OrchestrationSnapshot = .empty) {
        let normalizedByAgent = Self.normalizedDisabledByAgent(from: snapshot)
        self.harnessCatalog = snapshot.harnessCatalog
        self.disabledHarnessIDsByAgent = normalizedByAgent
        self.roleDefaultDisabledHarnessIDsByAgent = snapshot.roleDefaultDisabledHarnessIDsByAgent
        self.disabledHarnessIDs = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: .defaultRoot,
            sessionDisabledByAgent: normalizedByAgent,
            roleDefaultDisabledByAgent: snapshot.roleDefaultDisabledHarnessIDsByAgent
        )
        self.mcpSnapshotsByServerID = snapshot.mcpSnapshotsByServerID
        self.harnessRibbonSnapshotsByKind = snapshot.harnessRibbonSnapshotsByKind
        self.mcpRibbonSnapshot = snapshot.mcpRibbonSnapshot
        self.mcpConnectorPresets = snapshot.mcpConnectorPresets
        self.configuredMCPSecretKeysByServerID = snapshot.configuredMCPSecretKeysByServerID
        self.selectedHarnessAgentTag = .defaultRoot
        self.checkingHealthMCPServerIDs = []
        self.authenticatingMCPServerIDs = []
    }

    func apply(snapshot: OrchestrationSnapshot) {
        let normalizedByAgent = Self.normalizedDisabledByAgent(from: snapshot)
        harnessCatalog = snapshot.harnessCatalog
        disabledHarnessIDsByAgent = normalizedByAgent
        roleDefaultDisabledHarnessIDsByAgent = snapshot.roleDefaultDisabledHarnessIDsByAgent
        disabledHarnessIDs = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: .defaultRoot,
            sessionDisabledByAgent: normalizedByAgent,
            roleDefaultDisabledByAgent: snapshot.roleDefaultDisabledHarnessIDsByAgent
        )
        mcpSnapshotsByServerID = snapshot.mcpSnapshotsByServerID
        harnessRibbonSnapshotsByKind = snapshot.harnessRibbonSnapshotsByKind
        mcpRibbonSnapshot = snapshot.mcpRibbonSnapshot
        mcpConnectorPresets = snapshot.mcpConnectorPresets
        configuredMCPSecretKeysByServerID = snapshot.configuredMCPSecretKeysByServerID
    }

    func resetTransientSelections() {
        selectedHarnessAgentTag = .defaultRoot
        checkingHealthMCPServerIDs = []
        authenticatingMCPServerIDs = []
        projectLessons = []
        lessonsGeneration &+= 1
    }

    func removeDeletedMCPCatalogEntry(serverID: String) -> Bool {
        mcpSnapshotsByServerID.removeValue(forKey: serverID)
        configuredMCPSecretKeysByServerID.removeValue(forKey: serverID)
        guard let existingCatalog = harnessCatalog else { return false }
        let filtered = existingCatalog.items.filter { item in
            !(item.kind == .mcpServer && (item.id == serverID || item.title == serverID))
        }
        harnessCatalog = HarnessCatalogSnapshot(items: filtered)
        return true
    }

    func recordConfiguredSecret(serverID: String, envKey: String) {
        var keys = configuredMCPSecretKeysByServerID[serverID] ?? []
        keys.insert(envKey)
        configuredMCPSecretKeysByServerID[serverID] = keys
    }

    /// Синхронно обновляет снимок MCP-сервера во всех проекциях состояния (активная сессия, Global, Project).
    func upsertMCPSnapshot(_ snapshot: MCPServerSessionSnapshot) {
        mcpSnapshotsByServerID[snapshot.serverID] = snapshot
        if let index = globalMCPSnapshots.firstIndex(where: { $0.serverID == snapshot.serverID }) {
            globalMCPSnapshots[index] = snapshot
        }
        for (projectID, settings) in projectMCPSettingsByProjectID where
            settings.snapshotsByServerID[snapshot.serverID] != nil {
            projectMCPSettingsByProjectID[projectID] = settings.withUpdatedSnapshot(snapshot)
        }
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
        if normalized[.defaultRoot] == nil, !snapshot.disabledHarnessIDs.isEmpty {
            normalized[.defaultRoot] = snapshot.disabledHarnessIDs
        }
        return normalized
    }
}

/// Тип команды управления камерой графа контекста с клавиатуры.
package enum ContextGraphCameraShortcutKind: Sendable, Equatable {
    case zoomIn
    case zoomOut
    case fitToScreen
}

/// Монотонная команда управления камерой графа контекста для реакции через `.onChange`.
package struct ContextGraphCameraShortcutCommand: Equatable, Sendable {
    package let nonce: Int
    package let kind: ContextGraphCameraShortcutKind

    package init(nonce: Int, kind: ContextGraphCameraShortcutKind) {
        self.nonce = nonce
        self.kind = kind
    }
}

/// Под-состояние графа контекста, линз фильтрации, фокуса и проецируемой сцены.
@Observable
package final class OrchestrationContextGraphViewState {
    package var contextGraph: ContextGraphSnapshot?
    package var contextGraphLens: ContextGraphLensMode
    package var contextGraphFilter: ContextGraphFilterCriteria
    package var contextGraphLocalFocus: ContextGraphLocalFocus?
    package var contextGraphLiveActivity: ContextGraphLiveActivityState
    package var projectedContextGraph: ContextGraphProjectedScene
    package var contextGraphViewportResetToken: Int
    package var cameraShortcutCommand: ContextGraphCameraShortcutCommand?

    package init(
        contextGraph: ContextGraphSnapshot? = nil,
        contextGraphLens: ContextGraphLensMode = .architecture,
        contextGraphFilter: ContextGraphFilterCriteria = .default,
        contextGraphLocalFocus: ContextGraphLocalFocus? = nil,
        contextGraphLiveActivity: ContextGraphLiveActivityState = .idle,
        projectedContextGraph: ContextGraphProjectedScene = .empty,
        contextGraphViewportResetToken: Int = 0,
        cameraShortcutCommand: ContextGraphCameraShortcutCommand? = nil
    ) {
        self.contextGraph = contextGraph
        self.contextGraphLens = contextGraphLens
        self.contextGraphFilter = contextGraphFilter
        self.contextGraphLocalFocus = contextGraphLocalFocus
        self.contextGraphLiveActivity = contextGraphLiveActivity
        self.projectedContextGraph = projectedContextGraph
        self.contextGraphViewportResetToken = contextGraphViewportResetToken
        self.cameraShortcutCommand = cameraShortcutCommand
    }

    func resetTransientFocus() {
        contextGraphLocalFocus = nil
        contextGraphLiveActivity = .idle
    }
}

/// Под-состояние обсерватории телеметрии, рейтингов провайдеров и счётчика откатов с кэшем проекции.
@Observable
package final class OrchestrationTelemetryViewState {
    struct ObservatoryCacheKey: Equatable {
        let revision: Int
        let mainAgentChains: [AgentModelModuleKind: [UUID]]
        let models: [LLMModelDescriptor]
        let cooldownBucketSecond: Int?
    }

    package var sessionTelemetry: AgentSessionTelemetrySnapshot? {
        didSet { bumpRevision() }
    }

    package var telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] {
        didSet { bumpRevision() }
    }

    package var telemetryGroupingMode: TelemetryChartGroupingMode {
        didSet { bumpRevision() }
    }

    package var selectedTelemetryTurnID: UUID? {
        didSet { bumpRevision() }
    }

    package var hoveredTelemetryTurnID: UUID?
    package var selectedTelemetryModelKey: String? {
        didSet { bumpRevision() }
    }

    package var modelRateLimitsByKey: [String: LLMProviderRateLimitSnapshot] {
        didSet { bumpRevision() }
    }

    package var pinnedTelemetryModelKeys: [String] {
        didSet { bumpRevision() }
    }

    package var orderedTelemetryModelKeys: [String] {
        didSet { bumpRevision() }
    }

    package var sessionUndoRollbacksCount: Int {
        didSet { bumpRevision() }
    }

    package var latestABGuardResult: HarnessABGuardResult?
    package var isRunningABGuard: Bool = false
    package var ambientRoutineStatusByProjectID: [UUID: AmbientRoutineStatus] = [:]

    private(set) var observatoryRevision: Int = 0
    @ObservationIgnored private var cachedObservatoryKey: ObservatoryCacheKey?
    @ObservationIgnored private var cachedObservatorySnapshot: TelemetryObservatorySnapshot?

    package init(
        snapshot: OrchestrationSnapshot = .empty,
        selectedAgentTag: AgentActorTag = .defaultRoot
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
        self.latestABGuardResult = nil
        self.isRunningABGuard = false
        self.ambientRoutineStatusByProjectID = [:]
    }

    private func bumpRevision() {
        observatoryRevision &+= 1
        cachedObservatorySnapshot = nil
        cachedObservatoryKey = nil
    }

    func apply(snapshot: OrchestrationSnapshot, selectedAgentTag: AgentActorTag) {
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

    func selectAgent(_ actorTag: AgentActorTag) {
        if let agentTelemetry = telemetryByAgent[actorTag] {
            sessionTelemetry = agentTelemetry
        }
    }

    func apply(_ snapshot: AgentSessionTelemetrySnapshot, selectedAgentTag: AgentActorTag) {
        telemetryByAgent[snapshot.agentActor] = snapshot
        if snapshot.agentActor == selectedAgentTag || sessionTelemetry == nil {
            sessionTelemetry = snapshot
        }
    }

    func memoizedObservatory(
        models: [LLMModelDescriptor],
        mainAgentChains: [AgentModelModuleKind: [UUID]],
        referenceDate: Date
    ) -> TelemetryObservatorySnapshot {
        let hasActiveCooldown = modelRateLimitsByKey.values.contains {
            $0.cooldownRemainingSeconds(at: referenceDate) != nil
        }
        let cacheKey = ObservatoryCacheKey(
            revision: observatoryRevision,
            mainAgentChains: mainAgentChains,
            models: models,
            cooldownBucketSecond: hasActiveCooldown ? Int(referenceDate.timeIntervalSince1970) : nil
        )
        if cachedObservatoryKey == cacheKey, let cachedObservatorySnapshot {
            return cachedObservatorySnapshot
        }

        let modelsByID = Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })
        var boundModelsBySlot: [AgentModelModuleKind: LLMModelDescriptor] = [:]
        for slot in AgentModelModuleKind.allCases {
            if let primaryID = mainAgentChains[slot]?.first,
               let descriptor = modelsByID[primaryID] {
                boundModelsBySlot[slot] = descriptor
            }
        }
        let projected = TelemetryObservatoryProjectionEngine.project(
            .init(
                telemetryByAgent: telemetryByAgent,
                boundModelsBySlot: boundModelsBySlot,
                allModels: models,
                rateLimitsByModelKey: modelRateLimitsByKey,
                groupingMode: telemetryGroupingMode,
                selectedTurnID: selectedTelemetryTurnID,
                selectedModelKey: selectedTelemetryModelKey,
                pinnedModelKeys: pinnedTelemetryModelKeys,
                orderedModelKeys: orderedTelemetryModelKeys,
                undoRollbacksCount: sessionUndoRollbacksCount,
                referenceDate: referenceDate
            )
        )
        cachedObservatoryKey = cacheKey
        cachedObservatorySnapshot = projected
        return projected
    }

    var sortedTelemetryAgents: [AgentActorTag] {
        telemetryByAgent.keys.sorted { $0.code < $1.code }
    }
}
