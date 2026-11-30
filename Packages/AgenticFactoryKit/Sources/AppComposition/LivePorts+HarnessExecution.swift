// ABOUTME: AppComposition/LivePorts+HarnessExecution.swift
// ROLE: Фоновые @concurrent хелперы для поагентного харнесса, Role Defaults, ленты MCP и Keychain/Health/OAuth.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Изолирует дисковый I/O (manifest.json, agents.json), Keychain и вызовы MCPSessionPool от @MainActor.

import Domain
import EngineRuntime
import Foundation
import PlatformServices

extension LiveOrchestrationAndInspectorPorts {
    @concurrent
    static func saveMCPSecretOffMainActor(
        serverID: String,
        envKey: String,
        secretValue: String,
        keychainStore: any MCPKeychainStoring
    ) async throws {
        try await keychainStore.saveServerSecretNonBlocking(secretValue, serverID: serverID, keyName: envKey)
    }

    @concurrent
    static func deleteMCPSecretOffMainActor(
        serverID: String,
        envKey: String,
        keychainStore: any MCPKeychainStoring
    ) async throws {
        try await keychainStore.deleteServerSecretNonBlocking(serverID: serverID, keyName: envKey)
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
