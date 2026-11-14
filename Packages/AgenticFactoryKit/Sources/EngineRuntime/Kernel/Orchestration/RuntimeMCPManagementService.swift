// ABOUTME: EngineRuntime/Kernel/Orchestration/RuntimeMCPManagementService.swift
// ROLE: Чистый nonisolated фасад управления жизненным циклом MCP-серверов, секретами Keychain, Progressive Disclosure и ресурсами mcp://.
// BOUNDARIES: Запрещены @MainActor, @Observable, SwiftUI, AppStrings и сторонний импорт MCP вне EngineRuntime/MCP/.
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (Slice 2.7b)

package import Domain
import EngineSandbox
package import Foundation

/// Результат синхронизации каталога Харнеса и живых сессий MCP-пула.
package struct RuntimeMCPSyncOutcome: Sendable, Equatable {
    package let harnessCatalog: HarnessCatalogSnapshot
    package let snapshotsByServerID: [String: MCPServerSessionSnapshot]

    package init(
        harnessCatalog: HarnessCatalogSnapshot,
        snapshotsByServerID: [String: MCPServerSessionSnapshot]
    ) {
        self.harnessCatalog = harnessCatalog
        self.snapshotsByServerID = snapshotsByServerID
    }
}

/// Результат добавления, обновления или удаления конфигурации MCP-сервера.
package struct RuntimeMCPConfigMutationOutcome: Sendable, Equatable {
    package let configFileURL: URL?
    package let updatedHarnessCatalog: HarnessCatalogSnapshot
    package let reconnectedSnapshot: MCPServerSessionSnapshot?
    package let snapshotsByServerID: [String: MCPServerSessionSnapshot]

    package init(
        configFileURL: URL? = nil,
        updatedHarnessCatalog: HarnessCatalogSnapshot,
        reconnectedSnapshot: MCPServerSessionSnapshot? = nil,
        snapshotsByServerID: [String: MCPServerSessionSnapshot]
    ) {
        self.configFileURL = configFileURL
        self.updatedHarnessCatalog = updatedHarnessCatalog
        self.reconnectedSnapshot = reconnectedSnapshot
        self.snapshotsByServerID = snapshotsByServerID
    }
}

/// Чистый `nonisolated` сервис управления конфигурацией, секретами, подключениями и ресурсами MCP-серверов.
package struct RuntimeMCPManagementService: Sendable {
    package let sessionPool: any MCPSessionPooling
    package let configWriter: any MCPConnectorConfigWriting
    package let keychainStore: any MCPKeychainStoring
    package let harnessScanner: any WorkspaceHarnessScanning
    package let disclosureCompiler: MCPProgressiveDisclosureCompiler
    package let resourceAttacher: any MCPResourceAttaching
    package let homeDirectoryURL: URL

    package init(
        sessionPool: any MCPSessionPooling,
        configWriter: any MCPConnectorConfigWriting = HarnessMCPConfigWriter(),
        keychainStore: any MCPKeychainStoring,
        harnessScanner: any WorkspaceHarnessScanning = WorkspaceHarnessScanner(),
        disclosureCompiler: MCPProgressiveDisclosureCompiler = MCPProgressiveDisclosureCompiler(),
        resourceAttacher: any MCPResourceAttaching,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.sessionPool = sessionPool
        self.configWriter = configWriter
        self.keychainStore = keychainStore
        self.harnessScanner = harnessScanner
        self.disclosureCompiler = disclosureCompiler
        self.resourceAttacher = resourceAttacher
        self.homeDirectoryURL = homeDirectoryURL
    }

    /// Синхронизирует `MCP Roots` активной рабочей области, сканирует каталог Харнеса и обновляет живой пул сессий MCP.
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
            harnessCatalog: catalog,
            snapshotsByServerID: snapshots
        )
    }

    /// Подключает или тестирует отдельный MCP-сервер и возвращает актуальный снимок его сессии и инструментов.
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
    @discardableResult
    package func disconnectServer(serverID: String) async -> [String: MCPServerSessionSnapshot] {
        await sessionPool.disconnectServer(serverID: serverID)
        return await sessionPool.currentSnapshots()
    }

    /// Сохраняет или обновляет конфигурацию MCP-сервера на диске, записывает секреты в `Keychain` и переподключает сервер.
    package func saveServerConfiguration(
        _ draft: MCPServerConfigurationDraft,
        secrets: [String: String] = [:],
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> RuntimeMCPConfigMutationOutcome {
        let writtenURL = try configWriter.upsertServer(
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
                configFileURL: writtenURL,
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
            configFileURL: writtenURL,
            updatedHarnessCatalog: updatedCatalog,
            reconnectedSnapshot: reconnected,
            snapshotsByServerID: allSnapshots
        )
    }

    /// Сохраняет недостающие секреты авторизации в `Keychain` и немедленно переподключает сервер.
    @discardableResult
    package func saveQuickAuthSecretsAndReconnect(
        for server: HarnessEntityDescriptor,
        secrets: [String: String],
        workspaceAuthority: WorkspaceAuthority?
    ) async -> MCPServerSessionSnapshot {
        persistSecrets(secrets, for: server.id)
        return await sessionPool.connectOrCheckServer(
            server: server,
            workspaceAuthority: workspaceAuthority
        )
    }

    /// Отключает сервер, очищает его секреты и OAuth-токены из `Keychain` и удаляет запись из файла конфигурации.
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

    /// Компилирует схему `Progressive Disclosure` для привязанных MCP-инструментов выбранного когнитивного модуля.
    package func compileProgressiveDisclosure(
        from snapshots: [MCPServerSessionSnapshot],
        boundServerNames: [String],
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool
    ) -> MCPProgressiveDisclosureResult {
        disclosureCompiler.compileTools(
            from: snapshots,
            boundServerNames: boundServerNames,
            moduleKind: moduleKind,
            isExecutionModuleActive: isExecutionModuleActive
        )
    }

    /// Считывает ресурс `mcp://` через `MCPResourceAttaching`, помещает его в карантин сессии и фиксирует событие в `AgentKernel`.
    package func attachResource(
        serverID: String,
        uri: String,
        actorTag: AgentActorTag = .mainAgent,
        kernel: AgentKernel
    ) async throws -> AgentArtifactItem {
        let authority: WorkspaceAuthority
        if let active = await kernel.state.activeAuthority {
            authority = active
        } else {
            authority = try await kernel.bootstrapSession()
        }

        let item = try await resourceAttacher.attachResource(
            serverID: serverID,
            uri: uri,
            sessionID: authority.sessionID,
            actorTag: actorTag,
            workspaceAuthority: authority
        )
        try await kernel.recordArtifact(item, actorTag: actorTag)
        return item
    }

    /// Разбирает канонический URI `mcp://<serverID>/<resourceURI>` и прикрепляет соответствующий ресурс в карантин сессии.
    package func attachResourceFromCanonicalURI(
        _ canonicalMCPURI: String,
        actorTag: AgentActorTag = .mainAgent,
        kernel: AgentKernel
    ) async throws -> AgentArtifactItem? {
        guard let parsed = MCPResourceAttachmentService.parseMCPURI(canonicalMCPURI) else {
            return nil
        }
        return try await attachResource(
            serverID: parsed.serverID,
            uri: parsed.resourceURI,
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
