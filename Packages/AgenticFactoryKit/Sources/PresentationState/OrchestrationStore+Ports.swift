// ABOUTME: PresentationState/OrchestrationStore+Ports.swift
// ROLE: Снимок состояния оркестрации и ISP-субпорты (PipelineActionPort, HarnessActionPort, ContextGraphActionPort, TelemetryActionPort).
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
    package var rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot]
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
        rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot] = [:],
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
        self.rateLimitsByModelKey = rateLimitsByModelKey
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

/// Узкий ISP-порт управления слотами моделей, субагентами и каскадным Stop.
package struct PipelineActionPort: Sendable {
    package typealias AssignSlotHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag,
        _ slot: AgentModelModuleKind,
        _ modelID: UUID
    ) async throws -> Void
    package typealias SubagentOverrideHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag,
        _ state: SubagentLifecycleState
    ) async throws -> Void
    package typealias SetSlotModelChainHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag,
        _ slot: AgentModelModuleKind,
        _ modelIDs: [UUID]
    ) async throws -> Void
    package typealias ResetSlotHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag,
        _ slot: AgentModelModuleKind
    ) async throws -> Void
    package typealias SaveSubagentGridHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ snapshot: SessionTileListSnapshot
    ) async throws -> Void

    package var assignModelToSlot: AssignSlotHandler
    package var removeModelFromSlot: AssignSlotHandler
    package var setSubagentOverride: SubagentOverrideHandler
    package var setSlotModelChain: SetSlotModelChainHandler
    package var resetSlotToCatalogDefault: ResetSlotHandler
    package var saveSubagentGridSnapshot: SaveSubagentGridHandler
    package var stopMainAgentCascade: @MainActor @Sendable (_ sessionID: UUID?) async throws -> Void

    package init(
        assignModelToSlot: @escaping AssignSlotHandler = { _, _, _, _ in },
        removeModelFromSlot: @escaping AssignSlotHandler = { _, _, _, _ in },
        setSubagentOverride: @escaping SubagentOverrideHandler = { _, _, _ in },
        setSlotModelChain: @escaping SetSlotModelChainHandler = { _, _, _, _ in },
        resetSlotToCatalogDefault: @escaping ResetSlotHandler = { _, _, _ in },
        saveSubagentGridSnapshot: @escaping SaveSubagentGridHandler = { _, _ in },
        stopMainAgentCascade: @escaping @MainActor @Sendable (_ sessionID: UUID?) async throws -> Void = { _ in }
    ) {
        self.assignModelToSlot = assignModelToSlot
        self.removeModelFromSlot = removeModelFromSlot
        self.setSubagentOverride = setSubagentOverride
        self.setSlotModelChain = setSlotModelChain
        self.resetSlotToCatalogDefault = resetSlotToCatalogDefault
        self.saveSubagentGridSnapshot = saveSubagentGridSnapshot
        self.stopMainAgentCascade = stopMainAgentCascade
    }

    package static let noop = Self()
}

/// Узкий ISP-порт управления поагентным харнессом, Role Defaults и MCP-серверами.
package struct HarnessActionPort: Sendable {
    package typealias HarnessToggleHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag,
        _ entityID: String,
        _ isEnabled: Bool
    ) async throws -> Void
    package typealias SaveAgentHarnessDefaultsHandler = @MainActor @Sendable (
        _ actorTag: AgentActorTag,
        _ disabledIDs: Set<String>
    ) async throws -> Void
    package typealias ResetAgentHarnessDefaultsHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ actorTag: AgentActorTag
    ) async throws -> Void
    package typealias SaveMCPRibbonHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ snapshot: SessionTileListSnapshot
    ) async throws -> Void
    package typealias SaveHarnessRibbonHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ kind: HarnessEntityKind,
        _ snapshot: SessionTileListSnapshot
    ) async throws -> Void
    package typealias MCPServerActionHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ serverID: String
    ) async throws -> MCPServerSessionSnapshot
    package typealias SaveMCPSecretHandler = @MainActor @Sendable (
        _ serverID: String,
        _ envKey: String,
        _ secretValue: String
    ) async throws -> Void
    package typealias DeleteMCPSecretHandler = @MainActor @Sendable (
        _ serverID: String,
        _ envKey: String
    ) async throws -> Void

    package var setHarnessEntityEnabled: HarnessToggleHandler
    package var saveAgentHarnessRoleDefaults: SaveAgentHarnessDefaultsHandler
    package var resetAgentHarnessToRoleDefaults: ResetAgentHarnessDefaultsHandler
    package var saveMCPRibbonSnapshot: SaveMCPRibbonHandler
    package var saveHarnessRibbonSnapshot: SaveHarnessRibbonHandler
    package var openHarnessFile: @MainActor @Sendable (_ canonicalFilePath: String) -> Void
    package var syncMCPServers: @MainActor @Sendable (
        _ sessionID: UUID?
    ) async throws -> [String: MCPServerSessionSnapshot]
    package var saveMCPServer: @MainActor @Sendable (
        _ sessionID: UUID?,
        _ draft: HarnessMCPServerDescriptor
    ) async throws -> MCPServerSessionSnapshot
    package var deleteMCPServer: @MainActor @Sendable (_ sessionID: UUID?, _ serverID: String) async throws -> Void
    package var saveMCPSecret: SaveMCPSecretHandler
    package var checkMCPServerHealth: MCPServerActionHandler
    package var authenticateMCPServerOAuth: MCPServerActionHandler
    package var deleteMCPSecret: DeleteMCPSecretHandler

    package init(
        setHarnessEntityEnabled: @escaping HarnessToggleHandler = { _, _, _, _ in },
        saveAgentHarnessRoleDefaults: @escaping SaveAgentHarnessDefaultsHandler = { _, _ in },
        resetAgentHarnessToRoleDefaults: @escaping ResetAgentHarnessDefaultsHandler = { _, _ in },
        saveMCPRibbonSnapshot: @escaping SaveMCPRibbonHandler = { _, _ in },
        saveHarnessRibbonSnapshot: @escaping SaveHarnessRibbonHandler = { _, _, _ in },
        openHarnessFile: @escaping @MainActor @Sendable (_ canonicalFilePath: String) -> Void = { _ in },
        syncMCPServers: @escaping @MainActor @Sendable (
            _ sessionID: UUID?
        ) async throws -> [String: MCPServerSessionSnapshot] = { _ in [:] },
        saveMCPServer: @escaping @MainActor @Sendable (
            _ sessionID: UUID?,
            _ draft: HarnessMCPServerDescriptor
        ) async throws -> MCPServerSessionSnapshot = { _, _ in
            PresentationPreviewSeeds.sampleMCPServerSnapshot
        },
        deleteMCPServer: @escaping @MainActor @Sendable (
            _ sessionID: UUID?,
            _ serverID: String
        ) async throws -> Void = { _, _ in },
        saveMCPSecret: @escaping SaveMCPSecretHandler = { _, _, _ in },
        checkMCPServerHealth: @escaping MCPServerActionHandler = { _, _ in
            PresentationPreviewSeeds.sampleMCPServerSnapshot
        },
        authenticateMCPServerOAuth: @escaping MCPServerActionHandler = { _, _ in
            PresentationPreviewSeeds.sampleMCPServerSnapshot
        },
        deleteMCPSecret: @escaping DeleteMCPSecretHandler = { _, _ in }
    ) {
        self.setHarnessEntityEnabled = setHarnessEntityEnabled
        self.saveAgentHarnessRoleDefaults = saveAgentHarnessRoleDefaults
        self.resetAgentHarnessToRoleDefaults = resetAgentHarnessToRoleDefaults
        self.saveMCPRibbonSnapshot = saveMCPRibbonSnapshot
        self.saveHarnessRibbonSnapshot = saveHarnessRibbonSnapshot
        self.openHarnessFile = openHarnessFile
        self.syncMCPServers = syncMCPServers
        self.saveMCPServer = saveMCPServer
        self.deleteMCPServer = deleteMCPServer
        self.saveMCPSecret = saveMCPSecret
        self.checkMCPServerHealth = checkMCPServerHealth
        self.authenticateMCPServerOAuth = authenticateMCPServerOAuth
        self.deleteMCPSecret = deleteMCPSecret
    }

    package static let noop = Self()
}

/// Узкий ISP-порт графа контекста и навигации в Obsidian.
package struct ContextGraphActionPort: Sendable {
    package var refreshContextGraph: @MainActor @Sendable (_ sessionID: UUID?) async throws -> ContextGraphSnapshot
    package var openContextNodeInObsidian: @MainActor @Sendable (_ canonicalFilePath: String) -> Void

    package init(
        refreshContextGraph: @escaping @MainActor @Sendable (
            _ sessionID: UUID?
        ) async throws -> ContextGraphSnapshot = { _ in .empty },
        openContextNodeInObsidian: @escaping @MainActor @Sendable (_ canonicalFilePath: String) -> Void = { _ in }
    ) {
        self.refreshContextGraph = refreshContextGraph
        self.openContextNodeInObsidian = openContextNodeInObsidian
    }

    package static let noop = Self()
}

/// Узкий ISP-порт загрузки среза оркестрации и телеметрии сессии.
package struct TelemetryActionPort: Sendable {
    package var loadOrchestration: @MainActor @Sendable (_ sessionID: UUID?) async throws -> OrchestrationSnapshot
    package var resetModelDailyQuota: @MainActor @Sendable (_ modelKey: String) async throws -> Void

    package init(
        loadOrchestration: @escaping @MainActor @Sendable (
            _ sessionID: UUID?
        ) async throws -> OrchestrationSnapshot = { _ in .empty },
        resetModelDailyQuota: @escaping @MainActor @Sendable (_ modelKey: String) async throws -> Void = { _ in }
    ) {
        self.loadOrchestration = loadOrchestration
        self.resetModelDailyQuota = resetModelDailyQuota
    }

    package static let noop = Self()
}

/// Композитный гексагональный порт оркестрации, составленный из 4 узких ISP-субпортов.
package struct OrchestrationActionPort: Sendable {
    package typealias AssignSlotHandler = PipelineActionPort.AssignSlotHandler
    package typealias SaveAgentHarnessDefaultsHandler = HarnessActionPort.SaveAgentHarnessDefaultsHandler

    package var pipeline: PipelineActionPort
    package var harness: HarnessActionPort
    package var contextGraph: ContextGraphActionPort
    package var telemetry: TelemetryActionPort

    package init(
        pipeline: PipelineActionPort = .noop,
        harness: HarnessActionPort = .noop,
        contextGraph: ContextGraphActionPort = .noop,
        telemetry: TelemetryActionPort = .noop
    ) {
        self.pipeline = pipeline
        self.harness = harness
        self.contextGraph = contextGraph
        self.telemetry = telemetry
    }

    package var loadOrchestration: @MainActor @Sendable (_ sessionID: UUID?) async throws -> OrchestrationSnapshot {
        telemetry.loadOrchestration
    }

    package var resetModelDailyQuota: @MainActor @Sendable (_ modelKey: String) async throws -> Void {
        telemetry.resetModelDailyQuota
    }

    package var assignModelToSlot: PipelineActionPort.AssignSlotHandler {
        pipeline.assignModelToSlot
    }

    package var removeModelFromSlot: PipelineActionPort.AssignSlotHandler {
        pipeline.removeModelFromSlot
    }

    package var setSubagentOverride: PipelineActionPort.SubagentOverrideHandler {
        pipeline.setSubagentOverride
    }

    package var setSlotModelChain: PipelineActionPort.SetSlotModelChainHandler {
        pipeline.setSlotModelChain
    }

    package var resetSlotToCatalogDefault: PipelineActionPort.ResetSlotHandler {
        pipeline.resetSlotToCatalogDefault
    }

    package var saveSubagentGridSnapshot: PipelineActionPort.SaveSubagentGridHandler {
        pipeline.saveSubagentGridSnapshot
    }

    package var stopMainAgentCascade: @MainActor @Sendable (_ sessionID: UUID?) async throws -> Void {
        pipeline.stopMainAgentCascade
    }

    package var setHarnessEntityEnabled: HarnessActionPort.HarnessToggleHandler {
        harness.setHarnessEntityEnabled
    }

    package var saveAgentHarnessRoleDefaults: HarnessActionPort.SaveAgentHarnessDefaultsHandler {
        harness.saveAgentHarnessRoleDefaults
    }

    package var resetAgentHarnessToRoleDefaults: HarnessActionPort.ResetAgentHarnessDefaultsHandler {
        harness.resetAgentHarnessToRoleDefaults
    }

    package var saveMCPRibbonSnapshot: HarnessActionPort.SaveMCPRibbonHandler {
        harness.saveMCPRibbonSnapshot
    }

    package var saveHarnessRibbonSnapshot: HarnessActionPort.SaveHarnessRibbonHandler {
        harness.saveHarnessRibbonSnapshot
    }

    package var openHarnessFile: @MainActor @Sendable (_ canonicalFilePath: String) -> Void {
        harness.openHarnessFile
    }

    package var syncMCPServers: @MainActor @Sendable (
        _ sessionID: UUID?
    ) async throws -> [String: MCPServerSessionSnapshot] {
        harness.syncMCPServers
    }

    package var saveMCPServer: @MainActor @Sendable (
        _ sessionID: UUID?,
        _ draft: HarnessMCPServerDescriptor
    ) async throws -> MCPServerSessionSnapshot {
        harness.saveMCPServer
    }

    package var deleteMCPServer: @MainActor @Sendable (_ sessionID: UUID?, _ serverID: String) async throws -> Void {
        harness.deleteMCPServer
    }

    package var saveMCPSecret: HarnessActionPort.SaveMCPSecretHandler {
        harness.saveMCPSecret
    }

    package var checkMCPServerHealth: HarnessActionPort.MCPServerActionHandler {
        harness.checkMCPServerHealth
    }

    package var authenticateMCPServerOAuth: HarnessActionPort.MCPServerActionHandler {
        harness.authenticateMCPServerOAuth
    }

    package var deleteMCPSecret: HarnessActionPort.DeleteMCPSecretHandler {
        harness.deleteMCPSecret
    }

    package var refreshContextGraph: @MainActor @Sendable (_ sessionID: UUID?) async throws -> ContextGraphSnapshot {
        contextGraph.refreshContextGraph
    }

    package var openContextNodeInObsidian: @MainActor @Sendable (_ canonicalFilePath: String) -> Void {
        contextGraph.openContextNodeInObsidian
    }

    package static let noop = Self()

    package static let previewMock = Self(
        harness: HarnessActionPort(
            syncMCPServers: { _ in PresentationPreviewSeeds.sampleMCPSnapshotsByServerID },
            saveMCPServer: { _, _ in PresentationPreviewSeeds.sampleMCPServerSnapshot }
        ),
        contextGraph: ContextGraphActionPort(
            refreshContextGraph: { _ in PresentationPreviewSeeds.sampleContextGraph }
        ),
        telemetry: TelemetryActionPort(
            loadOrchestration: { _ in .previewSample }
        )
    )
}
