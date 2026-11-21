// ABOUTME: AppComposition/LivePorts+HarnessExecution.swift
// ROLE: Фоновые @concurrent хелперы для поагентного харнесса, Role Defaults, ленты MCP и Keychain/Health/OAuth.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Изолирует дисковый I/O (manifest.json, agents.json), Keychain и вызовы MCPSessionPool от @MainActor.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation

extension LiveOrchestrationAndInspectorPorts {
    struct HarnessEntityToggleInput: Sendable {
        let sessionID: UUID?
        let actorTag: AgentActorTag
        let entityID: String
        let isEnabled: Bool
        let harnessCatalog: HarnessCatalogSnapshot?
        let agentCatalogStore: AgentCatalogStore
        let sessionEventStore: JSONLSessionEventStore
    }

    @concurrent
    static func setHarnessEntityEnabledOffMainActor(
        _ input: HarnessEntityToggleInput
    ) async throws {
        let roleDefaults = (try? input.agentCatalogStore.roleDefaultDisabledHarnessIDsByAgent()) ?? [:]
        if let sessionID = input.sessionID,
           var manifest = try await input.sessionEventStore.loadManifest(sessionID: sessionID) {
            var workspace = manifest.workspaceSnapshot ?? SessionWorkspaceSnapshot()
            var rawByAgent = workspace.disabledHarnessIDsByAgent ?? [:]
            var parsedByAgent: [AgentActorTag: Set<String>] = [:]
            for (code, ids) in rawByAgent {
                if let tag = AgentActorTag.parse(code: code) {
                    parsedByAgent[tag] = Set(ids)
                }
            }
            var disabled = HarnessEffectiveStateResolver.effectiveDisabledIDs(
                for: input.actorTag,
                catalog: input.harnessCatalog,
                sessionDisabledByAgent: parsedByAgent,
                roleDefaultDisabledByAgent: roleDefaults
            )
            if input.isEnabled {
                disabled.remove(input.entityID)
            } else {
                disabled.insert(input.entityID)
            }
            rawByAgent[input.actorTag.code] = disabled.sorted()
            workspace.disabledHarnessIDsByAgent = rawByAgent
            manifest.workspaceSnapshot = workspace
            try await input.sessionEventStore.saveManifest(manifest)
            return
        }

        let current = roleDefaults[input.actorTag] ?? HarnessEffectiveStateResolver.baselineDisabledIDs(
            for: input.actorTag,
            catalog: input.harnessCatalog,
            roleDefaultDisabledByAgent: roleDefaults
        )
        var updated = current
        if input.isEnabled {
            updated.remove(input.entityID)
        } else {
            updated.insert(input.entityID)
        }
        try input.agentCatalogStore.saveRoleDefaultDisabledHarnessIDs(updated, for: input.actorTag)
    }

    @concurrent
    static func saveAgentHarnessRoleDefaultsOffMainActor(
        actorTag: AgentActorTag,
        disabledIDs: Set<String>,
        agentCatalogStore: AgentCatalogStore
    ) async throws {
        try agentCatalogStore.saveRoleDefaultDisabledHarnessIDs(disabledIDs, for: actorTag)
    }

    @concurrent
    static func resetAgentHarnessToRoleDefaultsOffMainActor(
        sessionID: UUID?,
        actorTag: AgentActorTag,
        sessionEventStore: JSONLSessionEventStore
    ) async throws {
        guard let sessionID,
              var manifest = try await sessionEventStore.loadManifest(sessionID: sessionID) else {
            return
        }
        var workspace = manifest.workspaceSnapshot ?? SessionWorkspaceSnapshot()
        var rawByAgent = workspace.disabledHarnessIDsByAgent ?? [:]
        rawByAgent.removeValue(forKey: actorTag.code)
        workspace.disabledHarnessIDsByAgent = rawByAgent.isEmpty ? nil : rawByAgent
        manifest.workspaceSnapshot = workspace
        try await sessionEventStore.saveManifest(manifest)
    }

    @concurrent
    static func saveMCPRibbonSnapshotOffMainActor(
        sessionID: UUID?,
        snapshot: SessionTileListSnapshot,
        sessionEventStore: JSONLSessionEventStore
    ) async throws {
        guard let sessionID,
              var manifest = try await sessionEventStore.loadManifest(sessionID: sessionID) else {
            return
        }
        var workspace = manifest.workspaceSnapshot ?? SessionWorkspaceSnapshot()
        workspace.mcpRibbonSnapshot = snapshot
        manifest.workspaceSnapshot = workspace
        try await sessionEventStore.saveManifest(manifest)
    }

    @concurrent
    static func saveHarnessRibbonSnapshotOffMainActor(
        sessionID: UUID?,
        kind: HarnessEntityKind,
        snapshot: SessionTileListSnapshot,
        sessionEventStore: JSONLSessionEventStore
    ) async throws {
        guard let sessionID,
              var manifest = try await sessionEventStore.loadManifest(sessionID: sessionID) else {
            return
        }
        var workspace = manifest.workspaceSnapshot ?? SessionWorkspaceSnapshot()
        var byKind = workspace.harnessRibbonSnapshotsByKind ?? [:]
        byKind[kind.rawValue] = snapshot
        workspace.harnessRibbonSnapshotsByKind = byKind
        manifest.workspaceSnapshot = workspace
        try await sessionEventStore.saveManifest(manifest)
    }

    @concurrent
    static func saveMCPSecretOffMainActor(
        serverID: String,
        envKey: String,
        secretValue: String,
        keychainStore: any MCPKeychainStoring
    ) async throws {
        try keychainStore.saveServerSecret(secretValue, serverID: serverID, keyName: envKey)
    }

    @concurrent
    static func deleteMCPSecretOffMainActor(
        serverID: String,
        envKey: String,
        keychainStore: any MCPKeychainStoring
    ) async throws {
        try keychainStore.deleteServerSecret(serverID: serverID, keyName: envKey)
    }

    @concurrent
    static func connectOrCheckMCPServerOffMainActor(
        serverID: String,
        authority: WorkspaceAuthority?,
        homeDirectoryURL: URL,
        cachedCatalog: HarnessCatalogSnapshot?,
        harnessScanner: WorkspaceHarnessScanner,
        mcpManagementService: RuntimeMCPManagementService
    ) async throws -> MCPServerSessionSnapshot {
        let catalog = cachedCatalog ?? harnessScanner.scanHarness(
            workspaceAuthority: authority,
            homeDirectoryURL: homeDirectoryURL
        )
        guard let descriptor = catalog.mcpServers.first(where: {
            $0.id == serverID || $0.title == serverID
        }) else {
            throw LiveCompositionError.mcpServerSnapshotMissing(serverID)
        }
        return await mcpManagementService.connectOrTestServer(
            descriptor,
            workspaceAuthority: authority
        )
    }

    @concurrent
    static func deleteMCPServerOffMainActor(
        serverID: String,
        authority: WorkspaceAuthority?,
        homeDirectoryURL: URL,
        cachedCatalog: HarnessCatalogSnapshot?,
        harnessScanner: WorkspaceHarnessScanner,
        mcpManagementService: RuntimeMCPManagementService
    ) async throws {
        let scanned = cachedCatalog ?? harnessScanner.scanHarness(
            workspaceAuthority: authority,
            homeDirectoryURL: homeDirectoryURL
        )
        if let entity = scanned.items.first(where: {
            $0.kind == .mcpServer && ($0.id == serverID || $0.title == serverID)
        }) {
            _ = try await mcpManagementService.deleteServerConfiguration(
                entity,
                workspaceAuthority: authority
            )
        } else {
            _ = await mcpManagementService.disconnectServer(serverID: serverID)
        }
    }
}
