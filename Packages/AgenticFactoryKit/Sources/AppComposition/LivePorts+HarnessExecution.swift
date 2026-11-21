// ABOUTME: AppComposition/LivePorts+HarnessExecution.swift
// ROLE: Фоновые @concurrent хелперы для поагентного харнесса, Role Defaults, ленты MCP и Keychain/Health/OAuth.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Изолирует дисковый I/O (manifest.json, agents.json), Keychain и вызовы MCPSessionPool от @MainActor.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation

extension LiveOrchestrationAndInspectorPorts {
    @concurrent
    // swiftlint:disable:next function_parameter_count
    static func setHarnessEntityEnabledOffMainActor(
        sessionID: UUID?,
        actorTag: AgentActorTag,
        entityID: String,
        isEnabled: Bool,
        harnessCatalog: HarnessCatalogSnapshot?,
        agentCatalogStore: AgentCatalogStore,
        sessionEventStore: JSONLSessionEventStore
    ) async throws {
        let roleDefaults = (try? agentCatalogStore.roleDefaultDisabledHarnessIDsByAgent()) ?? [:]
        if let sessionID,
           var manifest = try await sessionEventStore.loadManifest(sessionID: sessionID) {
            var workspace = manifest.workspaceSnapshot ?? SessionWorkspaceSnapshot()
            var rawByAgent = workspace.disabledHarnessIDsByAgent ?? [:]
            var parsedByAgent: [AgentActorTag: Set<String>] = [:]
            for (code, ids) in rawByAgent {
                if let tag = AgentActorTag.parse(code: code) {
                    parsedByAgent[tag] = Set(ids)
                }
            }
            var disabled = HarnessEffectiveStateResolver.effectiveDisabledIDs(
                for: actorTag,
                catalog: harnessCatalog,
                sessionDisabledByAgent: parsedByAgent,
                roleDefaultDisabledByAgent: roleDefaults
            )
            if isEnabled {
                disabled.remove(entityID)
            } else {
                disabled.insert(entityID)
            }
            rawByAgent[actorTag.code] = disabled.sorted()
            workspace.disabledHarnessIDsByAgent = rawByAgent
            manifest.workspaceSnapshot = workspace
            try await sessionEventStore.saveManifest(manifest)
            return
        }

        let current = roleDefaults[actorTag] ?? HarnessEffectiveStateResolver.baselineDisabledIDs(
            for: actorTag,
            catalog: harnessCatalog,
            roleDefaultDisabledByAgent: roleDefaults
        )
        var updated = current
        if isEnabled {
            updated.remove(entityID)
        } else {
            updated.insert(entityID)
        }
        try agentCatalogStore.saveRoleDefaultDisabledHarnessIDs(updated, for: actorTag)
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
