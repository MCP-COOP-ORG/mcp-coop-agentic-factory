// ABOUTME: EngineRuntime/Kernel/Orchestration/RuntimeMCPManagementService.swift
// ROLE: Чистый nonisolated фасад управления жизненным циклом MCP-серверов, секретами Keychain, Progressive Disclosure и ресурсами mcp://.
// BOUNDARIES: Запрещены @MainActor, @Observable, SwiftUI, AppStrings и сторонний импорт MCP вне EngineRuntime/MCP/.
// CONTEXT: Объединяет MCPSessionPooling, HarnessMCPConfigWriter и MCPConnectorPresetCatalog для AppComposition и RuntimeTurnOrchestrator.

package import Domain
package import Foundation
import EngineSandbox

/// Результат синхронизации каталога Харнеса и живых сессий MCP-пула.
package struct RuntimeMCPSyncOutcome: Sendable, Equatable {
    package let snapshotsByServerID: [String: MCPServerSessionSnapshot]

    package init(
        snapshotsByServerID: [String: MCPServerSessionSnapshot]
    ) {
        self.snapshotsByServerID = snapshotsByServerID
    }
}

/// Результат добавления, обновления или удаления конфигурации MCP-сервера.
package struct RuntimeMCPConfigMutationOutcome: Sendable, Equatable {
    package let updatedHarnessCatalog: HarnessCatalogSnapshot
    package let reconnectedSnapshot: MCPServerSessionSnapshot?
    package let snapshotsByServerID: [String: MCPServerSessionSnapshot]

    package init(
        updatedHarnessCatalog: HarnessCatalogSnapshot,
        reconnectedSnapshot: MCPServerSessionSnapshot? = nil,
        snapshotsByServerID: [String: MCPServerSessionSnapshot]
    ) {
        self.updatedHarnessCatalog = updatedHarnessCatalog
        self.reconnectedSnapshot = reconnectedSnapshot
        self.snapshotsByServerID = snapshotsByServerID
    }
}

/// Чистый `nonisolated` сервис управления конфигурацией, секретами, подключениями и ресурсами MCP-серверов.
package struct RuntimeMCPManagementService: Sendable {
    package let sessionPool: any MCPSessionPooling
    package let configWriter: HarnessMCPConfigWriter
    package let keychainStore: any MCPKeychainStoring
    package let harnessScanner: WorkspaceHarnessScanner
    package let resourceAttacher: MCPResourceAttachmentService
    package let homeDirectoryURL: URL

    package init(
        sessionPool: any MCPSessionPooling,
        configWriter: HarnessMCPConfigWriter = HarnessMCPConfigWriter(),
        keychainStore: any MCPKeychainStoring,
        harnessScanner: WorkspaceHarnessScanner = WorkspaceHarnessScanner(),
        resourceAttacher: MCPResourceAttachmentService,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.sessionPool = sessionPool
        self.configWriter = configWriter
        self.keychainStore = keychainStore
        self.harnessScanner = harnessScanner
        self.resourceAttacher = resourceAttacher
        self.homeDirectoryURL = homeDirectoryURL
    }

    /// Синхронизирует `MCP Roots` активной рабочей области, сканирует каталог Харнеса и обновляет живой пул сессий MCP.
    @concurrent
    package func synchronizeServersAndRoots(
        workspaceAuthority: WorkspaceAuthority?,
        preScannedCatalog: HarnessCatalogSnapshot? = nil
    ) async -> RuntimeMCPSyncOutcome {
        let roots: [URL] = if let rootURL = workspaceAuthority?.rootDirectoryURL {
            [rootURL.resolvingSymlinksInPath().standardizedFileURL]
        } else {
            []
        }
        await sessionPool.updateActiveRoots(roots)

        let catalog = preScannedCatalog ?? harnessScanner.scanHarness(
            workspaceAuthority: workspaceAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
        let snapshots = await sessionPool.synchronizeCatalog(
            servers: catalog.mcpServers,
            workspaceAuthority: workspaceAuthority
        )
        return RuntimeMCPSyncOutcome(
            snapshotsByServerID: snapshots
        )
    }

    /// Подключает или тестирует отдельный MCP-сервер и возвращает актуальный снимок его сессии и инструментов.
    @concurrent
    @discardableResult
    package func connectOrTestServer(
        _ server: HarnessEntityDescriptor,
        workspaceAuthority: WorkspaceAuthority?
    ) async -> MCPServerSessionSnapshot {
        await sessionPool.connectOrCheckServer(
            server: server,
            workspaceAuthority: workspaceAuthority
        )
    }

    /// Отключает указанный MCP-сервер и возвращает обновлённую карту снимков пула.
    @concurrent
    @discardableResult
    package func disconnectServer(serverID: String) async -> [String: MCPServerSessionSnapshot] {
        await sessionPool.disconnectServer(serverID: serverID)
        return await sessionPool.currentSnapshots()
    }

    /// Сохраняет или обновляет конфигурацию MCP-сервера на диске, записывает секреты в `Keychain` и переподключает
    /// сервер.
    @concurrent
    package func saveServerConfiguration(
        _ draft: MCPServerConfigurationDraft,
        secrets: [String: String] = [:],
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> RuntimeMCPConfigMutationOutcome {
        _ = try configWriter.upsertServer(
            draft,
            workspaceRootURL: workspaceAuthority?.rootDirectoryURL,
            homeDirectoryURL: homeDirectoryURL
        )
        let updatedCatalog = harnessScanner.scanHarness(
            workspaceAuthority: workspaceAuthority,
            homeDirectoryURL: homeDirectoryURL
        )

        guard let savedDescriptor = updatedCatalog.mcpServers.first(where: {
            $0.title == draft.serverKey && $0.scope == draft.scope
        }) ?? updatedCatalog.mcpServers.first(where: { $0.title == draft.serverKey }) else {
            let current = await sessionPool.currentSnapshots()
            return RuntimeMCPConfigMutationOutcome(
                updatedHarnessCatalog: updatedCatalog,
                reconnectedSnapshot: nil,
                snapshotsByServerID: current
            )
        }

        persistSecrets(secrets, for: savedDescriptor.id)
        let reconnected = await sessionPool.connectOrCheckServer(
            server: savedDescriptor,
            workspaceAuthority: workspaceAuthority
        )
        var allSnapshots = await sessionPool.currentSnapshots()
        allSnapshots[savedDescriptor.id] = reconnected

        return RuntimeMCPConfigMutationOutcome(
            updatedHarnessCatalog: updatedCatalog,
            reconnectedSnapshot: reconnected,
            snapshotsByServerID: allSnapshots
        )
    }

    /// Отключает сервер, очищает его секреты и OAuth-токены из `Keychain` и удаляет запись из файла конфигурации.
    @concurrent
    package func deleteServerConfiguration(
        _ server: HarnessEntityDescriptor,
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> RuntimeMCPConfigMutationOutcome {
        await sessionPool.disconnectServer(serverID: server.id)
        if case let .mcpServer(_, envKeys) = server.payload {
            for key in envKeys {
                try? keychainStore.deleteServerSecret(serverID: server.id, keyName: key)
            }
        }
        try? keychainStore.deleteServerSecret(
            serverID: server.id,
            keyName: SandboxTokens.oauthAccessTokenSecretKey
        )
        try configWriter.removeServer(
            serverKey: server.title,
            scope: server.scope,
            workspaceRootURL: workspaceAuthority?.rootDirectoryURL,
            homeDirectoryURL: homeDirectoryURL
        )

        let updatedCatalog = harnessScanner.scanHarness(
            workspaceAuthority: workspaceAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
        var snapshots = await sessionPool.currentSnapshots()
        _ = snapshots.removeValue(forKey: server.id)
        return RuntimeMCPConfigMutationOutcome(
            updatedHarnessCatalog: updatedCatalog,
            snapshotsByServerID: snapshots
        )
    }

    /// Считывает ресурс `mcp://` через `MCPResourceAttachmentService`, помещает его в карантин сессии и фиксирует
    /// событие в
    /// `AgentKernel`.
    @concurrent
    package func attachResource(
        serverID: String,
        uri: String,
        sessionID: UUID,
        actorTag: AgentActorTag = .defaultRoot,
        kernel: AgentKernel
    ) async throws -> AgentArtifactItem {
        let authority: WorkspaceAuthority = if let existing = await kernel.authority(for: sessionID) {
            existing
        } else {
            try await kernel.bootstrapSession(sessionID: sessionID)
        }

        let workspaceRootPath = authority.rootDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let item = try await resourceAttacher.attachResource(
            serverID: serverID,
            uri: uri,
            sessionID: authority.sessionID,
            actorTag: actorTag,
            workspaceRootPath: workspaceRootPath
        )
        try await kernel.recordArtifact(item, sessionID: authority.sessionID, actorTag: actorTag)
        return item
    }

    /// Разбирает канонический URI `mcp://<serverID>/<resourceURI>` и прикрепляет соответствующий ресурс в карантин
    /// сессии.
    @concurrent
    package func attachResourceFromCanonicalURI(
        _ canonicalMCPURI: String,
        sessionID: UUID,
        actorTag: AgentActorTag = .defaultRoot,
        kernel: AgentKernel
    ) async throws -> AgentArtifactItem? {
        guard let parsed = MCPResourceAttachmentService.parseMCPURI(canonicalMCPURI) else {
            return nil
        }
        return try await attachResource(
            serverID: parsed.serverID,
            uri: parsed.resourceURI,
            sessionID: sessionID,
            actorTag: actorTag,
            kernel: kernel
        )
    }

    private func persistSecrets(_ secrets: [String: String], for serverID: String) {
        for (keyName, rawValue) in secrets {
            let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? keychainStore.saveServerSecret(trimmed, serverID: serverID, keyName: keyName)
            }
        }
    }
}
