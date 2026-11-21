// ABOUTME: PresentationState/OrchestrationStore+Ports.swift
// ROLE: Снимок состояния оркестрации (сетка, слоты, поагентный харнесс, Role Defaults, MCP) и Struct Witness порт OrchestrationActionPort.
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
    package var disabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
    package var roleDefaultDisabledHarnessIDsByAgent: [AgentActorTag: Set<String>]
    package var contextGraph: ContextGraphSnapshot?
    package var mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot]
    package var harnessRibbonSnapshotsByKind: [HarnessEntityKind: SessionTileListSnapshot]
    package var mcpRibbonSnapshot: SessionTileListSnapshot?
    package var mcpConnectorPresets: [MCPConnectorPresetDescriptor]
    package var configuredMCPSecretKeysByServerID: [String: Set<String>]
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
        disabledHarnessIDsByAgent: [AgentActorTag: Set<String>] = [:],
        roleDefaultDisabledHarnessIDsByAgent: [AgentActorTag: Set<String>] = [:],
        contextGraph: ContextGraphSnapshot? = nil,
        mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot] = [:],
        harnessRibbonSnapshotsByKind: [HarnessEntityKind: SessionTileListSnapshot] = [:],
        mcpRibbonSnapshot: SessionTileListSnapshot? = nil,
        mcpConnectorPresets: [MCPConnectorPresetDescriptor] = [],
        configuredMCPSecretKeysByServerID: [String: Set<String>] = [:],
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
        self.disabledHarnessIDsByAgent = disabledHarnessIDsByAgent
        self.roleDefaultDisabledHarnessIDsByAgent = roleDefaultDisabledHarnessIDsByAgent
        self.contextGraph = contextGraph
        self.mcpSnapshotsByServerID = mcpSnapshotsByServerID
        self.harnessRibbonSnapshotsByKind = harnessRibbonSnapshotsByKind
        self.mcpRibbonSnapshot = mcpRibbonSnapshot
        self.mcpConnectorPresets = mcpConnectorPresets
        self.configuredMCPSecretKeysByServerID = configuredMCPSecretKeysByServerID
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
        disabledHarnessIDsByAgent: [:],
        roleDefaultDisabledHarnessIDsByAgent: [:],
        contextGraph: PresentationPreviewSeeds.sampleContextGraph,
        mcpSnapshotsByServerID: PresentationPreviewSeeds.sampleMCPSnapshotsByServerID,
        harnessRibbonSnapshotsByKind: [:],
        mcpRibbonSnapshot: nil,
        mcpConnectorPresets: PresentationPreviewSeeds.sampleMCPConnectorPresets,
        configuredMCPSecretKeysByServerID: [:],
        sessionTelemetry: PresentationPreviewSeeds.sampleSessionTelemetry,
        telemetryByAgent: PresentationPreviewSeeds.sampleTelemetryByAgent,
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
        _ actorTag: AgentActorTag,
        _ entityID: String,
        _ isEnabled: Bool
    ) async throws -> Void

    package typealias SaveAgentHarnessDefaultsHandler = @MainActor (
        _ actorTag: AgentActorTag,
        _ disabledIDs: Set<String>
    ) async throws -> Void

    package typealias ResetAgentHarnessDefaultsHandler = @MainActor (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag
    ) async throws -> Void

    package typealias SaveMCPRibbonHandler = @MainActor (
        _ sessionID: UUID?,
        _ snapshot: SessionTileListSnapshot
    ) async throws -> Void

    package typealias SaveHarnessRibbonHandler = @MainActor (
        _ sessionID: UUID?,
        _ kind: HarnessEntityKind,
        _ snapshot: SessionTileListSnapshot
    ) async throws -> Void

    package typealias MCPServerActionHandler = @MainActor (
        _ sessionID: UUID?,
        _ serverID: String
    ) async throws -> MCPServerSessionSnapshot

    package typealias DeleteMCPSecretHandler = @MainActor (
        _ serverID: String,
        _ envKey: String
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
    package var saveAgentHarnessRoleDefaults: SaveAgentHarnessDefaultsHandler
    package var resetAgentHarnessToRoleDefaults: ResetAgentHarnessDefaultsHandler
    package var saveMCPRibbonSnapshot: SaveMCPRibbonHandler
    package var saveHarnessRibbonSnapshot: SaveHarnessRibbonHandler
    package var checkMCPServerHealth: MCPServerActionHandler
    package var authenticateMCPServerOAuth: MCPServerActionHandler
    package var deleteMCPSecret: DeleteMCPSecretHandler
    package var openHarnessFile: @MainActor (_ canonicalFilePath: String) -> Void

    package init(
        loadOrchestration: @escaping @MainActor (_ sessionID: UUID?) async throws -> OrchestrationSnapshot = { _ in
            .empty
        },
        assignModelToSlot: @escaping AssignSlotHandler = { _, _, _, _ in },
        removeModelFromSlot: @escaping RemoveSlotHandler = { _, _, _, _ in },
        setHarnessEntityEnabled: @escaping HarnessToggleHandler = { _, _, _, _ in },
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
        openContextNodeInObsidian: @escaping @MainActor (_ canonicalFilePath: String) -> Void = { _ in },
        saveAgentHarnessRoleDefaults: @escaping SaveAgentHarnessDefaultsHandler = { _, _ in },
        resetAgentHarnessToRoleDefaults: @escaping ResetAgentHarnessDefaultsHandler = { _, _ in },
        saveMCPRibbonSnapshot: @escaping SaveMCPRibbonHandler = { _, _ in },
        saveHarnessRibbonSnapshot: @escaping SaveHarnessRibbonHandler = { _, _, _ in },
        checkMCPServerHealth: @escaping MCPServerActionHandler = { _, _ in
            PresentationPreviewSeeds.sampleMCPServerSnapshot
        },
        authenticateMCPServerOAuth: @escaping MCPServerActionHandler = { _, _ in
            PresentationPreviewSeeds.sampleMCPServerSnapshot
        },
        deleteMCPSecret: @escaping DeleteMCPSecretHandler = { _, _ in },
        openHarnessFile: @escaping @MainActor (_ canonicalFilePath: String) -> Void = { _ in }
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
        self.saveAgentHarnessRoleDefaults = saveAgentHarnessRoleDefaults
        self.resetAgentHarnessToRoleDefaults = resetAgentHarnessToRoleDefaults
        self.saveMCPRibbonSnapshot = saveMCPRibbonSnapshot
        self.saveHarnessRibbonSnapshot = saveHarnessRibbonSnapshot
        self.checkMCPServerHealth = checkMCPServerHealth
        self.authenticateMCPServerOAuth = authenticateMCPServerOAuth
        self.deleteMCPSecret = deleteMCPSecret
        self.openHarnessFile = openHarnessFile
    }

    package static let noop = Self()

    package static let previewMock = Self(
        loadOrchestration: { _ in .previewSample },
        refreshContextGraph: { _ in PresentationPreviewSeeds.sampleContextGraph },
        syncMCPServers: { _ in PresentationPreviewSeeds.sampleMCPSnapshotsByServerID },
        saveMCPServer: { _, _ in PresentationPreviewSeeds.sampleMCPServerSnapshot }
    )
}
