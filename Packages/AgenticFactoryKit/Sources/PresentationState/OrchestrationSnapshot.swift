// ABOUTME: PresentationState/OrchestrationSnapshot.swift
// ROLE: Консистентный срез оркестрационного состояния сессии для гидратации OrchestrationStore и его под-состояний.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и хранение мутабельного UI-состояния.
// CONTEXT: Выделен из OrchestrationStore+Ports.swift для соблюдения лимита размера файлов и чистоты портов.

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
    package var hiredAgents: [AgentInstanceDescriptor]
    package var sessionPreset: SystemHarnessSessionPreset
    package var handoffChips: [HandoffChipProjection]
    package var squadPlanRoster: SquadPlanRoster?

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
        roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec] = [:],
        hiredAgents: [AgentInstanceDescriptor] = [],
        sessionPreset: SystemHarnessSessionPreset = .defaultPreset,
        handoffChips: [HandoffChipProjection] = [],
        squadPlanRoster: SquadPlanRoster? = nil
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
        self.hiredAgents = hiredAgents
        self.sessionPreset = sessionPreset
        self.handoffChips = handoffChips
        self.squadPlanRoster = squadPlanRoster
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
        roleSpecsByTag: PresentationPreviewSeeds.sampleRoleSpecsByTag,
        hiredAgents: PresentationPreviewSeeds.sampleHiredAgents,
        sessionPreset: PresentationPreviewSeeds.sampleSessionPreset,
        handoffChips: PresentationPreviewSeeds.sampleHandoffChips,
        squadPlanRoster: PresentationPreviewSeeds.sampleSquadPlanRoster
    )
}
