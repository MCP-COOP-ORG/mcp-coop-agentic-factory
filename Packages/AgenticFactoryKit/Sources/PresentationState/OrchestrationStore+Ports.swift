// ABOUTME: PresentationState/OrchestrationStore+Ports.swift
// ROLE: Снимок состояния оркестрации и ISP-субпорты (PipelineActionPort, HarnessActionPort, ContextGraphActionPort, TelemetryActionPort).
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и хранение мутабельного UI-состояния.
// CONTEXT: Определяет гексагональную границу между OrchestrationStore и фоновыми реализациями портов в AppComposition.

package import Domain
package import Foundation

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
    package typealias DismissAgentHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ agentID: AgentInstanceID
    ) async throws -> Void

    package var assignModelToSlot: AssignSlotHandler
    package var removeModelFromSlot: AssignSlotHandler
    package var setSubagentOverride: SubagentOverrideHandler
    package var setSlotModelChain: SetSlotModelChainHandler
    package var resetSlotToCatalogDefault: ResetSlotHandler
    package var saveSubagentGridSnapshot: SaveSubagentGridHandler
    package var stopMainAgentCascade: @MainActor @Sendable (_ sessionID: UUID?) async throws -> Void
    package var dismissAgent: DismissAgentHandler

    package init(
        assignModelToSlot: @escaping AssignSlotHandler = { _, _, _, _ in },
        removeModelFromSlot: @escaping AssignSlotHandler = { _, _, _, _ in },
        setSubagentOverride: @escaping SubagentOverrideHandler = { _, _, _ in },
        setSlotModelChain: @escaping SetSlotModelChainHandler = { _, _, _, _ in },
        resetSlotToCatalogDefault: @escaping ResetSlotHandler = { _, _, _ in },
        saveSubagentGridSnapshot: @escaping SaveSubagentGridHandler = { _, _ in },
        stopMainAgentCascade: @escaping @MainActor @Sendable (_ sessionID: UUID?) async throws -> Void = { _ in },
        dismissAgent: @escaping DismissAgentHandler = { _, _ in }
    ) {
        self.assignModelToSlot = assignModelToSlot
        self.removeModelFromSlot = removeModelFromSlot
        self.setSubagentOverride = setSubagentOverride
        self.setSlotModelChain = setSlotModelChain
        self.resetSlotToCatalogDefault = resetSlotToCatalogDefault
        self.saveSubagentGridSnapshot = saveSubagentGridSnapshot
        self.stopMainAgentCascade = stopMainAgentCascade
        self.dismissAgent = dismissAgent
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
    package typealias LoadProjectLessonsHandler = @MainActor @Sendable (
        _ sessionID: UUID?
    ) async throws -> [ProjectLessonRecord]
    package typealias ProposeProjectLessonHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ candidate: ProjectLessonRecord
    ) async throws -> [ProjectLessonRecord]
    package typealias UpdateProjectLessonStatusHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ lessonID: UUID,
        _ status: LessonAdmissionStatus
    ) async throws -> [ProjectLessonRecord]
    package typealias DeleteProjectLessonHandler = @MainActor @Sendable (
        _ sessionID: UUID?,
        _ lessonID: UUID
    ) async throws -> [ProjectLessonRecord]

    package typealias LoadGlobalMCPSettingsHandler = @MainActor @Sendable () async throws -> [MCPServerSessionSnapshot]
    package typealias SaveGlobalMCPServerHandler = @MainActor @Sendable (
        _ draft: HarnessMCPServerDescriptor
    ) async throws -> [MCPServerSessionSnapshot]
    package typealias DeleteGlobalMCPServerHandler = @MainActor @Sendable (
        _ serverID: String
    ) async throws -> [MCPServerSessionSnapshot]
    package typealias LoadProjectMCPSettingsHandler = @MainActor @Sendable (
        _ projectID: UUID
    ) async throws -> ProjectMCPSettingsSnapshot
    package typealias SaveProjectMCPServerHandler = @MainActor @Sendable (
        _ projectID: UUID,
        _ draft: HarnessMCPServerDescriptor
    ) async throws -> ProjectMCPSettingsSnapshot
    package typealias DeleteProjectMCPServerHandler = @MainActor @Sendable (
        _ projectID: UUID,
        _ serverKey: String,
        _ serverID: String
    ) async throws -> ProjectMCPSettingsSnapshot
    package typealias CheckProjectMCPServerHealthHandler = @MainActor @Sendable (
        _ projectID: UUID,
        _ serverID: String
    ) async throws -> MCPServerSessionSnapshot?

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
    package var loadProjectLessons: LoadProjectLessonsHandler
    package var proposeProjectLesson: ProposeProjectLessonHandler
    package var updateProjectLessonStatus: UpdateProjectLessonStatusHandler
    package var deleteProjectLesson: DeleteProjectLessonHandler
    package var loadGlobalMCPSettings: LoadGlobalMCPSettingsHandler
    package var saveGlobalMCPServer: SaveGlobalMCPServerHandler
    package var deleteGlobalMCPServer: DeleteGlobalMCPServerHandler
    package var loadProjectMCPSettings: LoadProjectMCPSettingsHandler
    package var saveProjectMCPServer: SaveProjectMCPServerHandler
    package var deleteProjectMCPServer: DeleteProjectMCPServerHandler
    package var checkProjectMCPServerHealth: CheckProjectMCPServerHealthHandler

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
        deleteMCPSecret: @escaping DeleteMCPSecretHandler = { _, _ in },
        loadProjectLessons: @escaping LoadProjectLessonsHandler = { _ in [] },
        proposeProjectLesson: @escaping ProposeProjectLessonHandler = { _, _ in [] },
        updateProjectLessonStatus: @escaping UpdateProjectLessonStatusHandler = { _, _, _ in [] },
        deleteProjectLesson: @escaping DeleteProjectLessonHandler = { _, _ in [] },
        loadGlobalMCPSettings: @escaping LoadGlobalMCPSettingsHandler = { [] },
        saveGlobalMCPServer: @escaping SaveGlobalMCPServerHandler = { _ in [] },
        deleteGlobalMCPServer: @escaping DeleteGlobalMCPServerHandler = { _ in [] },
        loadProjectMCPSettings: @escaping LoadProjectMCPSettingsHandler = { ProjectMCPSettingsSnapshot(projectID: $0) },
        saveProjectMCPServer: @escaping SaveProjectMCPServerHandler = { projectID, _ in
            ProjectMCPSettingsSnapshot(projectID: projectID)
        },
        deleteProjectMCPServer: @escaping DeleteProjectMCPServerHandler = { projectID, _, _ in
            ProjectMCPSettingsSnapshot(projectID: projectID)
        },
        checkProjectMCPServerHealth: @escaping CheckProjectMCPServerHealthHandler = { _, _ in nil }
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
        self.loadProjectLessons = loadProjectLessons
        self.proposeProjectLesson = proposeProjectLesson
        self.updateProjectLessonStatus = updateProjectLessonStatus
        self.deleteProjectLesson = deleteProjectLesson
        self.loadGlobalMCPSettings = loadGlobalMCPSettings
        self.saveGlobalMCPServer = saveGlobalMCPServer
        self.deleteGlobalMCPServer = deleteGlobalMCPServer
        self.loadProjectMCPSettings = loadProjectMCPSettings
        self.saveProjectMCPServer = saveProjectMCPServer
        self.deleteProjectMCPServer = deleteProjectMCPServer
        self.checkProjectMCPServerHealth = checkProjectMCPServerHealth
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

    package var dismissAgent: PipelineActionPort.DismissAgentHandler {
        pipeline.dismissAgent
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

    package var loadProjectLessons: HarnessActionPort.LoadProjectLessonsHandler {
        harness.loadProjectLessons
    }

    package var proposeProjectLesson: HarnessActionPort.ProposeProjectLessonHandler {
        harness.proposeProjectLesson
    }

    package var updateProjectLessonStatus: HarnessActionPort.UpdateProjectLessonStatusHandler {
        harness.updateProjectLessonStatus
    }

    package var deleteProjectLesson: HarnessActionPort.DeleteProjectLessonHandler {
        harness.deleteProjectLesson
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
