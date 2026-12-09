// ABOUTME: PresentationState/OrchestrationStore.swift
// ROLE: Реактивный @Observable стор оркестрации агентов, карты-пульта Pipeline, Harness, Context Graph, MCP и телеметрии.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямые вызовы файловой системы или акторов ядра.
// CONTEXT: Агрегирует четыре сгруппированных под-состояния оркестрации сессии и оркеструет операции через порт.

package import Domain
package import Foundation
import Observation

/// Реактивное хранилище топологии агентов, когнитивных слотов `[THK]/[DEC]/[EXC]`, Harness, MCP и телеметрии.
@Observable
package final class OrchestrationStore: SessionScopedStore {
    package private(set) var activeSessionID: UUID?
    package private(set) var isLoading: Bool = false
    package internal(set) var lastErrorMessage: String?

    package let pipelineState: OrchestrationPipelineState
    package let harnessState: OrchestrationHarnessDeckState
    package let contextGraphState: OrchestrationContextGraphViewState
    package let telemetryState: OrchestrationTelemetryViewState

    @ObservationIgnored package let port: OrchestrationActionPort
    @ObservationIgnored package let formatError: PresentationErrorFormatter
    @ObservationIgnored private var activeLoadCount: Int = 0
    @ObservationIgnored package var onSnapshotHydrated: (
        @MainActor (_ sessionID: UUID, _ snapshot: OrchestrationSnapshot) -> Void
    )?

    // MARK: - Совместимые проксирующие проекции под-состояний

    package private(set) var selectedAgentTag: AgentActorTag {
        get { pipelineState.selectedAgentTag }
        set { pipelineState.selectedAgentTag = newValue }
    }

    package private(set) var activeAgentManifest: AgentManifestDescriptor? {
        get { pipelineState.activeAgentManifest }
        set { pipelineState.activeAgentManifest = newValue }
    }

    package private(set) var agentCatalog: AgentCatalogConfiguration {
        get { pipelineState.agentCatalog }
        set { pipelineState.agentCatalog = newValue }
    }

    package internal(set) var modelChainsByAgent: [AgentActorTag: [AgentModelModuleKind: [UUID]]] {
        get { pipelineState.modelChainsByAgent }
        set { pipelineState.modelChainsByAgent = newValue }
    }

    package internal(set) var subagentLifecycleStates: [AgentActorTag: SubagentLifecycleState] {
        get { pipelineState.subagentLifecycleStates }
        set { pipelineState.subagentLifecycleStates = newValue }
    }

    package internal(set) var subagentWorkingContexts: [AgentActorTag: SubagentWorkingContextSnapshot] {
        get { pipelineState.subagentWorkingContexts }
        set { pipelineState.subagentWorkingContexts = newValue }
    }

    package internal(set) var subagentGridSnapshot: SessionTileListSnapshot? {
        get { pipelineState.subagentGridSnapshot }
        set { pipelineState.subagentGridSnapshot = newValue }
    }

    package internal(set) var sessionOverriddenSlots: Set<AgentModelModuleKind> {
        get { pipelineState.sessionOverriddenSlots }
        set { pipelineState.sessionOverriddenSlots = newValue }
    }

    package internal(set) var roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec] {
        get { pipelineState.roleSpecsByTag }
        set { pipelineState.roleSpecsByTag = newValue }
    }

    package internal(set) var liveActivityBySessionID: [UUID: PipelineLiveActivityState] {
        get { pipelineState.liveActivityBySessionID }
        set { pipelineState.liveActivityBySessionID = newValue }
    }

    package private(set) var harnessCatalog: HarnessCatalogSnapshot? {
        get { harnessState.harnessCatalog }
        set { harnessState.harnessCatalog = newValue }
    }

    package internal(set) var disabledHarnessIDs: Set<String> {
        get { harnessState.disabledHarnessIDs }
        set { harnessState.disabledHarnessIDs = newValue }
    }

    package internal(set) var disabledHarnessIDsByAgent: [AgentActorTag: Set<String>] {
        get { harnessState.disabledHarnessIDsByAgent }
        set { harnessState.disabledHarnessIDsByAgent = newValue }
    }

    package internal(set) var roleDefaultDisabledHarnessIDsByAgent: [AgentActorTag: Set<String>] {
        get { harnessState.roleDefaultDisabledHarnessIDsByAgent }
        set { harnessState.roleDefaultDisabledHarnessIDsByAgent = newValue }
    }

    package internal(set) var mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot] {
        get { harnessState.mcpSnapshotsByServerID }
        set { harnessState.mcpSnapshotsByServerID = newValue }
    }

    package internal(set) var harnessRibbonSnapshotsByKind: [HarnessEntityKind: SessionTileListSnapshot] {
        get { harnessState.harnessRibbonSnapshotsByKind }
        set { harnessState.harnessRibbonSnapshotsByKind = newValue }
    }

    package internal(set) var mcpRibbonSnapshot: SessionTileListSnapshot? {
        get { harnessState.mcpRibbonSnapshot }
        set { harnessState.mcpRibbonSnapshot = newValue }
    }

    package internal(set) var mcpConnectorPresets: [MCPConnectorPresetDescriptor] {
        get { harnessState.mcpConnectorPresets }
        set { harnessState.mcpConnectorPresets = newValue }
    }

    package internal(set) var configuredMCPSecretKeysByServerID: [String: Set<String>] {
        get { harnessState.configuredMCPSecretKeysByServerID }
        set { harnessState.configuredMCPSecretKeysByServerID = newValue }
    }

    package internal(set) var selectedHarnessAgentTag: AgentActorTag {
        get { harnessState.selectedHarnessAgentTag }
        set { harnessState.selectedHarnessAgentTag = newValue }
    }

    package internal(set) var checkingHealthMCPServerIDs: Set<String> {
        get { harnessState.checkingHealthMCPServerIDs }
        set { harnessState.checkingHealthMCPServerIDs = newValue }
    }

    package internal(set) var authenticatingMCPServerIDs: Set<String> {
        get { harnessState.authenticatingMCPServerIDs }
        set { harnessState.authenticatingMCPServerIDs = newValue }
    }

    package private(set) var contextGraph: ContextGraphSnapshot? {
        get { contextGraphState.contextGraph }
        set { contextGraphState.contextGraph = newValue }
    }

    package internal(set) var contextGraphLens: ContextGraphLensMode {
        get { contextGraphState.contextGraphLens }
        set { contextGraphState.contextGraphLens = newValue }
    }

    package internal(set) var contextGraphFilter: ContextGraphFilterCriteria {
        get { contextGraphState.contextGraphFilter }
        set { contextGraphState.contextGraphFilter = newValue }
    }

    package internal(set) var contextGraphLocalFocus: ContextGraphLocalFocus? {
        get { contextGraphState.contextGraphLocalFocus }
        set { contextGraphState.contextGraphLocalFocus = newValue }
    }

    package internal(set) var contextGraphLiveActivity: ContextGraphLiveActivityState {
        get { contextGraphState.contextGraphLiveActivity }
        set { contextGraphState.contextGraphLiveActivity = newValue }
    }

    package internal(set) var projectedContextGraph: ContextGraphProjectedScene {
        get { contextGraphState.projectedContextGraph }
        set { contextGraphState.projectedContextGraph = newValue }
    }

    package private(set) var sessionTelemetry: AgentSessionTelemetrySnapshot? {
        get { telemetryState.sessionTelemetry }
        set { telemetryState.sessionTelemetry = newValue }
    }

    package private(set) var telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] {
        get { telemetryState.telemetryByAgent }
        set { telemetryState.telemetryByAgent = newValue }
    }

    package internal(set) var telemetryGroupingMode: TelemetryChartGroupingMode {
        get { telemetryState.telemetryGroupingMode }
        set { telemetryState.telemetryGroupingMode = newValue }
    }

    package internal(set) var selectedTelemetryTurnID: UUID? {
        get { telemetryState.selectedTelemetryTurnID }
        set { telemetryState.selectedTelemetryTurnID = newValue }
    }

    package internal(set) var hoveredTelemetryTurnID: UUID? {
        get { telemetryState.hoveredTelemetryTurnID }
        set { telemetryState.hoveredTelemetryTurnID = newValue }
    }

    package internal(set) var selectedTelemetryModelKey: String? {
        get { telemetryState.selectedTelemetryModelKey }
        set { telemetryState.selectedTelemetryModelKey = newValue }
    }

    package internal(set) var modelRateLimitsByKey: [String: LLMProviderRateLimitSnapshot] {
        get { telemetryState.modelRateLimitsByKey }
        set { telemetryState.modelRateLimitsByKey = newValue }
    }

    package internal(set) var pinnedTelemetryModelKeys: [String] {
        get { telemetryState.pinnedTelemetryModelKeys }
        set { telemetryState.pinnedTelemetryModelKeys = newValue }
    }

    package internal(set) var orderedTelemetryModelKeys: [String] {
        get { telemetryState.orderedTelemetryModelKeys }
        set { telemetryState.orderedTelemetryModelKeys = newValue }
    }

    package internal(set) var sessionUndoRollbacksCount: Int {
        get { telemetryState.sessionUndoRollbacksCount }
        set { telemetryState.sessionUndoRollbacksCount = newValue }
    }

    package init(
        activeSessionID: UUID? = nil,
        selectedAgentTag: AgentActorTag = .defaultRoot,
        initialSnapshot: OrchestrationSnapshot = .empty,
        port: OrchestrationActionPort = .noop,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.activeSessionID = activeSessionID
        self.pipelineState = OrchestrationPipelineState(snapshot: initialSnapshot, selectedAgentTag: selectedAgentTag)
        self.harnessState = OrchestrationHarnessDeckState(snapshot: initialSnapshot)
        self.contextGraphState = OrchestrationContextGraphViewState(contextGraph: initialSnapshot.contextGraph)
        self.telemetryState = OrchestrationTelemetryViewState(
            snapshot: initialSnapshot,
            selectedAgentTag: selectedAgentTag
        )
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
        return pipelineState.liveActivityBySessionID[sessionID] ?? .idle
    }

    package func modelChain(
        for actorTag: AgentActorTag = .defaultRoot,
        slot: AgentModelModuleKind
    ) -> [UUID] {
        pipelineState.modelChainsByAgent[actorTag]?[slot] ?? []
    }

    package func isHarnessEntityEnabled(_ entityID: String) -> Bool {
        !harnessState.disabledHarnessIDs.contains(entityID)
    }

    package func lifecycleState(for actorTag: AgentActorTag) -> SubagentLifecycleState {
        pipelineState.subagentLifecycleStates[actorTag] ?? .sleeping
    }

    package func selectAgent(_ actorTag: AgentActorTag) {
        pipelineState.selectAgent(actorTag)
        telemetryState.selectAgent(actorTag)
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    package func clearActiveSession() {
        activeSessionID = nil
        resetTransientSessionSelections()
        resetTelemetrySelections(resetSessionCounters: true)
        applyOrchestrationSnapshot(.empty)
    }

    package func applyOrchestrationSnapshot(_ snapshot: OrchestrationSnapshot) {
        pipelineState.apply(snapshot: snapshot)
        harnessState.apply(snapshot: snapshot)
        contextGraphState.contextGraph = snapshot.contextGraph
        telemetryState.apply(snapshot: snapshot, selectedAgentTag: pipelineState.selectedAgentTag)
        recomputeProjectedContextGraph()
    }

    private func resetTransientSessionSelections() {
        pipelineState.selectedAgentTag = .defaultRoot
        harnessState.resetTransientSelections()
        contextGraphState.resetTransientFocus()
    }

    // MARK: - Асинхронные операции через порт

    package func loadOrchestration(for sessionID: UUID? = nil) async {
        let resolvedSessionID = sessionID ?? activeSessionID
        if resolvedSessionID != activeSessionID {
            resetTransientSessionSelections()
        }
        activeSessionID = resolvedSessionID
        await runSessionPortAction(
            for: resolvedSessionID,
            trackLoading: true,
            operation: { try await self.port.loadOrchestration($0) },
            onSuccess: { snapshot in
                self.applyOrchestrationSnapshot(snapshot)
                if let resolvedSessionID {
                    self.onSnapshotHydrated?(resolvedSessionID, snapshot)
                }
            }
        )
    }

    package func assignModelToSlot(
        modelID: UUID,
        slot: AgentModelModuleKind,
        for actorTag: AgentActorTag = .defaultRoot
    ) async {
        await runSessionPortAction(
            operation: { try await self.port.assignModelToSlot($0, actorTag, slot, modelID) },
            onSuccess: { _ in self.pipelineState.appendModel(modelID, slot: slot, for: actorTag) }
        )
    }

    package func removeModelFromSlot(
        modelID: UUID,
        slot: AgentModelModuleKind,
        for actorTag: AgentActorTag = .defaultRoot
    ) async {
        await runSessionPortAction(
            operation: { try await self.port.removeModelFromSlot($0, actorTag, slot, modelID) },
            onSuccess: { _ in self.pipelineState.removeModel(modelID, slot: slot, for: actorTag) }
        )
    }

    package func setHarnessEntityEnabled(_ entityID: String, isEnabled: Bool) async {
        await setHarnessEntityEnabled(entityID, for: .defaultRoot, isEnabled: isEnabled)
    }

    package func toggleHarnessEntity(_ entityID: String) async {
        await setHarnessEntityEnabled(entityID, isEnabled: !isHarnessEntityEnabled(entityID))
    }

    package func refreshContextGraph() async {
        await runSessionPortAction(
            trackLoading: true,
            operation: { try await self.port.refreshContextGraph($0) },
            onSuccess: { graph in
                self.contextGraphState.contextGraph = graph
                self.recomputeProjectedContextGraph()
            }
        )
    }

    package func syncMCPServers() async {
        await runSessionPortAction(
            trackLoading: true,
            operation: { try await self.port.syncMCPServers($0) },
            onSuccess: { self.harnessState.mcpSnapshotsByServerID = $0 }
        )
    }

    package func saveMCPServer(_ draft: HarnessMCPServerDescriptor) async {
        await runSessionPortAction(
            operation: { try await self.port.saveMCPServer($0, draft) },
            onSuccess: { self.harnessState.mcpSnapshotsByServerID[$0.serverID] = $0 }
        )
    }

    package func deleteMCPServer(serverID: String) async {
        await runSessionPortAction(
            operation: { try await self.port.deleteMCPServer($0, serverID) },
            onSuccess: { _ in
                self.cleanupDeletedMCPServerState(serverID)
                if self.harnessState.removeDeletedMCPCatalogEntry(serverID: serverID) {
                    self.synchronizeHarnessBindingsIfAvailable()
                }
            }
        )
    }

    package func saveMCPSecret(serverID: String, envKey: String, secretValue: String) async {
        await runSessionPortAction(
            operation: { _ in try await self.port.saveMCPSecret(serverID, envKey, secretValue) },
            onSuccess: { _ in self.harnessState.recordConfiguredSecret(serverID: serverID, envKey: envKey) }
        )
    }

    package func setSubagentOverride(_ state: SubagentLifecycleState, for actorTag: AgentActorTag) async {
        await runSessionPortAction(
            operation: { try await self.port.setSubagentOverride($0, actorTag, state) },
            onSuccess: { _ in self.applySubagentLifecycle(state, for: actorTag, resetMemory: state == .stopped) }
        )
    }

    func runSessionPortAction<Result>(
        for sessionID: UUID? = nil,
        trackLoading: Bool = false,
        operation: @escaping @MainActor (UUID?) async throws -> Result,
        onSuccess: @escaping @MainActor (Result) -> Void
    ) async {
        let targetSessionID = sessionID ?? activeSessionID
        if trackLoading {
            activeLoadCount += 1
            isLoading = activeLoadCount > 0
        }
        lastErrorMessage = nil
        defer {
            if trackLoading {
                activeLoadCount = max(0, activeLoadCount - 1)
                isLoading = activeLoadCount > 0
            }
        }
        await performIfSessionActive(
            targetSessionID,
            operation: { try await operation(targetSessionID) },
            onSuccess: onSuccess,
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    // MARK: - Реактивные приёмники фоновых событий

    package func applySubagentLifecycle(
        _ state: SubagentLifecycleState,
        for actorTag: AgentActorTag,
        resetMemory: Bool = false
    ) {
        pipelineState.subagentLifecycleStates[actorTag] = state
        if resetMemory {
            pipelineState.subagentWorkingContexts.removeValue(forKey: actorTag)
            recomputeProjectedContextGraph()
        }
    }

    package func applySubagentContext(
        _ context: SubagentWorkingContextSnapshot,
        for actorTag: AgentActorTag
    ) {
        pipelineState.subagentWorkingContexts[actorTag] = context
        recomputeProjectedContextGraph()
    }

    package func applyTelemetry(
        _ snapshot: AgentSessionTelemetrySnapshot,
        for sessionID: UUID? = nil
    ) {
        if let sessionID, sessionID != activeSessionID {
            return
        }
        telemetryState.apply(snapshot, selectedAgentTag: pipelineState.selectedAgentTag)
    }

    package func applyMCPSnapshot(_ snapshot: MCPServerSessionSnapshot) {
        harnessState.mcpSnapshotsByServerID[snapshot.serverID] = snapshot
    }

    /// Удаляет per-session буфер живой активности удалённой сессии.
    package func evictSession(_ sessionID: UUID) {
        pipelineState.liveActivityBySessionID.removeValue(forKey: sessionID)
    }

    // MARK: - Детерминированные проекции для UI-слоя

    /// Снимки подключённых MCP-серверов, отсортированные по отображаемому имени без учёта регистра.
    package var sortedMCPSnapshots: [MCPServerSessionSnapshot] {
        harnessState.sortedMCPSnapshots
    }

    /// Теги агентов с телеметрией, отсортированные по коду актора (`[MA]`, `[SA-1]`, ...).
    package var sortedTelemetryAgents: [AgentActorTag] {
        telemetryState.sortedTelemetryAgents
    }

    // MARK: - Фабрика превью

    package static func previewMock() -> OrchestrationStore {
        OrchestrationStore(
            activeSessionID: PresentationPreviewSeeds.projectSessionID,
            selectedAgentTag: .defaultRoot,
            initialSnapshot: .previewSample,
            port: .previewMock
        )
    }

    // MARK: - Приватные инварианты

    func synchronizeHarnessBindingsIfAvailable() {
        pipelineState.synchronizeHarnessBindings(
            from: harnessState.harnessCatalog,
            disabledHarnessIDs: harnessState.disabledHarnessIDs
        )
    }
}
