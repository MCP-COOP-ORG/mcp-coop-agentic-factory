// ABOUTME: PresentationState/OrchestrationStore+Ports.swift
// ROLE: Снимок состояния оркестрации (сетка, слоты, права ролей) и Struct Witness порт действий OrchestrationActionPort.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и хранение мутабельного UI-состояния.
// CONTEXT: Определяет гексагональную границу между OrchestrationStore и фоновыми реализациями портов в AppComposition.

package import Domain
package import Foundation

/// Консистентный срез оркестрационного состояния сессии для гидратации `OrchestrationStore`.
package struct OrchestrationSnapshot: Equatable {
    package var activeAgentManifest: AgentManifestDescriptor?
    package var agentCatalog: AgentCatalogConfiguration
    package var modelChainsByAgent: [AgentActorTag: [AgentModelModuleKind: [UUID]]]
    package var subagentLifecycleStates: [AgentActorTag: SubagentLifecycleState]
    package var subagentWorkingContexts: [AgentActorTag: SubagentWorkingContextSnapshot]
    package var harnessCatalog: HarnessCatalogSnapshot?
    package var disabledHarnessIDs: Set<String>
    package var contextGraph: ContextGraphSnapshot?
    package var mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot]
    package var sessionTelemetry: AgentSessionTelemetrySnapshot?
    package var telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
    package var subagentGridSnapshot: SessionTileListSnapshot?
    package var sessionOverriddenSlots: Set<AgentModelModuleKind>
    package var roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec]

    package init(
        activeAgentManifest: AgentManifestDescriptor? = nil,
        agentCatalog: AgentCatalogConfiguration = AgentCatalogConfiguration(),
        modelChainsByAgent: [AgentActorTag: [AgentModelModuleKind: [UUID]]] = [:],
        subagentLifecycleStates: [AgentActorTag: SubagentLifecycleState] = [:],
        subagentWorkingContexts: [AgentActorTag: SubagentWorkingContextSnapshot] = [:],
        harnessCatalog: HarnessCatalogSnapshot? = nil,
        disabledHarnessIDs: Set<String> = [],
        contextGraph: ContextGraphSnapshot? = nil,
        mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot] = [:],
        sessionTelemetry: AgentSessionTelemetrySnapshot? = nil,
        telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] = [:],
        subagentGridSnapshot: SessionTileListSnapshot? = nil,
        sessionOverriddenSlots: Set<AgentModelModuleKind> = [],
        roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec] = [:]
    ) {
        self.activeAgentManifest = activeAgentManifest
        self.agentCatalog = agentCatalog
        self.modelChainsByAgent = modelChainsByAgent
        self.subagentLifecycleStates = subagentLifecycleStates
        self.subagentWorkingContexts = subagentWorkingContexts
        self.harnessCatalog = harnessCatalog
        self.disabledHarnessIDs = disabledHarnessIDs
        self.contextGraph = contextGraph
        self.mcpSnapshotsByServerID = mcpSnapshotsByServerID
        self.sessionTelemetry = sessionTelemetry
        self.telemetryByAgent = telemetryByAgent
        self.subagentGridSnapshot = subagentGridSnapshot
        self.sessionOverriddenSlots = sessionOverriddenSlots
        self.roleSpecsByTag = roleSpecsByTag
    }

    package static let empty = Self()

    package static let previewSample = Self(
        activeAgentManifest: PresentationPreviewSeeds.sampleMainAgentManifest,
        agentCatalog: PresentationPreviewSeeds.sampleAgentCatalog,
        modelChainsByAgent: PresentationPreviewSeeds.sampleModelChainsByAgent,
        subagentLifecycleStates: PresentationPreviewSeeds.sampleSubagentLifecycleStates,
        subagentWorkingContexts: PresentationPreviewSeeds.sampleSubagentWorkingContexts,
        harnessCatalog: PresentationPreviewSeeds.sampleHarnessCatalog,
        disabledHarnessIDs: [],
        contextGraph: PresentationPreviewSeeds.sampleContextGraph,
        mcpSnapshotsByServerID: PresentationPreviewSeeds.sampleMCPSnapshotsByServerID,
        sessionTelemetry: PresentationPreviewSeeds.sampleSessionTelemetry,
        telemetryByAgent: [.mainAgent: PresentationPreviewSeeds.sampleSessionTelemetry],
        subagentGridSnapshot: PresentationPreviewSeeds.sampleSubagentGridSnapshot,
        sessionOverriddenSlots: [],
        roleSpecsByTag: PresentationPreviewSeeds.sampleRoleSpecsByTag
    )
}

/// Гексагональный порт управления моделями слотов, Harness, графом контекста, MCP и субагентами.
package struct OrchestrationActionPort {
    package typealias AssignSlotHandler = @MainActor (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag,
        _ slot: AgentModelModuleKind,
        _ modelID: UUID
    ) async throws -> Void

    package typealias RemoveSlotHandler = @MainActor (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag,
        _ slot: AgentModelModuleKind,
        _ modelID: UUID
    ) async throws -> Void

    package typealias HarnessToggleHandler = @MainActor (
        _ sessionID: UUID?,
        _ entityID: String,
        _ isEnabled: Bool
    ) async throws -> Void

    package typealias SaveMCPSecretHandler = @MainActor (
        _ serverID: String,
        _ envKey: String,
        _ secretValue: String
    ) async throws -> Void

    package typealias SubagentOverrideHandler = @MainActor (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag,
        _ state: SubagentLifecycleState
    ) async throws -> Void

    package typealias SetSlotModelChainHandler = @MainActor (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag,
        _ slot: AgentModelModuleKind,
        _ modelIDs: [UUID]
    ) async throws -> Void

    package typealias ResetSlotHandler = @MainActor (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag,
        _ slot: AgentModelModuleKind
    ) async throws -> Void

    package typealias SaveSubagentGridHandler = @MainActor (
        _ sessionID: UUID?,
        _ snapshot: SessionTileListSnapshot
    ) async throws -> Void

    package var loadOrchestration: @MainActor (_ sessionID: UUID?) async throws -> OrchestrationSnapshot
    package var assignModelToSlot: AssignSlotHandler
    package var removeModelFromSlot: RemoveSlotHandler
    package var setHarnessEntityEnabled: HarnessToggleHandler
    package var refreshContextGraph: @MainActor (_ sessionID: UUID?) async throws -> ContextGraphSnapshot
    package var syncMCPServers: @MainActor (_ sessionID: UUID?) async throws -> [String: MCPServerSessionSnapshot]
    package var saveMCPServer: @MainActor (
        _ sessionID: UUID?,
        _ draft: HarnessMCPServerDescriptor
    ) async throws -> MCPServerSessionSnapshot
    package var deleteMCPServer: @MainActor (_ sessionID: UUID?, _ serverID: String) async throws -> Void
    package var saveMCPSecret: SaveMCPSecretHandler
    package var setSubagentOverride: SubagentOverrideHandler
    package var setSlotModelChain: SetSlotModelChainHandler
    package var resetSlotToGlobalDefault: ResetSlotHandler
    package var saveSubagentGridSnapshot: SaveSubagentGridHandler
    package var stopMainAgentCascade: @MainActor (_ sessionID: UUID?) async throws -> Void
    package var openContextNodeInObsidian: @MainActor (_ canonicalFilePath: String) -> Void

    package init(
        loadOrchestration: @escaping @MainActor (_ sessionID: UUID?) async throws -> OrchestrationSnapshot = { _ in
            .empty
        },
        assignModelToSlot: @escaping AssignSlotHandler = { _, _, _, _ in },
        removeModelFromSlot: @escaping RemoveSlotHandler = { _, _, _, _ in },
        setHarnessEntityEnabled: @escaping HarnessToggleHandler = { _, _, _ in },
        refreshContextGraph: @escaping @MainActor (_ sessionID: UUID?) async throws -> ContextGraphSnapshot = { _ in
            .empty
        },
        syncMCPServers: @escaping @MainActor (
            _ sessionID: UUID?
        ) async throws -> [String: MCPServerSessionSnapshot] = { _ in [:] },
        saveMCPServer: @escaping @MainActor (
            _ sessionID: UUID?,
            _ draft: HarnessMCPServerDescriptor
        ) async throws -> MCPServerSessionSnapshot = { _, _ in
            PresentationPreviewSeeds.sampleMCPServerSnapshot
        },
        deleteMCPServer: @escaping @MainActor (_ sessionID: UUID?, _ serverID: String) async throws -> Void = { _, _ in
        },
        saveMCPSecret: @escaping SaveMCPSecretHandler = { _, _, _ in },
        setSubagentOverride: @escaping SubagentOverrideHandler = { _, _, _ in },
        setSlotModelChain: @escaping SetSlotModelChainHandler = { _, _, _, _ in },
        resetSlotToGlobalDefault: @escaping ResetSlotHandler = { _, _, _ in },
        saveSubagentGridSnapshot: @escaping SaveSubagentGridHandler = { _, _ in },
        stopMainAgentCascade: @escaping @MainActor (_ sessionID: UUID?) async throws -> Void = { _ in },
        openContextNodeInObsidian: @escaping @MainActor (_ canonicalFilePath: String) -> Void = { _ in }
    ) {
        self.loadOrchestration = loadOrchestration
        self.assignModelToSlot = assignModelToSlot
        self.removeModelFromSlot = removeModelFromSlot
        self.setHarnessEntityEnabled = setHarnessEntityEnabled
        self.refreshContextGraph = refreshContextGraph
        self.syncMCPServers = syncMCPServers
        self.saveMCPServer = saveMCPServer
        self.deleteMCPServer = deleteMCPServer
        self.saveMCPSecret = saveMCPSecret
        self.setSubagentOverride = setSubagentOverride
        self.setSlotModelChain = setSlotModelChain
        self.resetSlotToGlobalDefault = resetSlotToGlobalDefault
        self.saveSubagentGridSnapshot = saveSubagentGridSnapshot
        self.stopMainAgentCascade = stopMainAgentCascade
        self.openContextNodeInObsidian = openContextNodeInObsidian
    }

    package static let noop = Self()

    package static let previewMock = Self(
        loadOrchestration: { _ in .previewSample },
        refreshContextGraph: { _ in PresentationPreviewSeeds.sampleContextGraph },
        syncMCPServers: { _ in PresentationPreviewSeeds.sampleMCPSnapshotsByServerID },
        saveMCPServer: { _, _ in PresentationPreviewSeeds.sampleMCPServerSnapshot }
    )
}
