//
//  WorkspaceRuntimeCoordinator+MCPConnectors.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Координатор живого жизненного цикла MCP-серверов, коннекторов, синхронизации MCP Roots, карантина ресурсов и баннеров эскалации (SDD AC-1, AC-7..AC-12 / SRP / DIP / Sendable / Zero Magic)
//

import Foundation

extension WorkspaceRuntimeCoordinator {
    /// Привязывает обработчик интерактивной эскалации (`Elicitation` / `Sampling`) к актору `MCPSessionPool` (`AC-9`).
    func configureMCPEscalationHandlerIfNeeded() {
        guard let concretePool = mcpSessionPool as? MCPSessionPool else { return }
        Task { [weak self] in
            await concretePool.setEscalationHandler { [weak self] request in
                guard let self else { return false }
                return await self.presentMCPEscalationRequest(request)
            }
        }
    }

    /// Планирует асинхронную синхронизацию живого пула сессий MCP и активных `MCP Roots` после обновления каталога харнеса (`AC-1`, `AC-7`).
    func scheduleMCPRuntimeSync() {
        Task { @MainActor [weak self] in
            await self?.synchronizeMCPServersAndRoots()
        }
    }

    /// Синхронизирует `MCP Roots` (корень активной рабочей области) и подключает/проверяет обнаруженные MCP-серверы (`AC-1`, `AC-7`).
    public func synchronizeMCPServersAndRoots() async {
        let roots: [URL] = if let rootURL = activeAuthority?.rootDirectoryURL {
            [rootURL.resolvingSymlinksInPath().standardizedFileURL]
        } else {
            []
        }
        await mcpSessionPool.updateActiveRoots(roots)

        let updatedSnapshots = await mcpSessionPool.synchronizeCatalog(
            servers: activeHarnessCatalog.mcpServers,
            workspaceAuthority: activeAuthority
        )
        mcpServerSnapshots = updatedSnapshots
        onMCPServerSnapshotsDidChange?(updatedSnapshots)
    }

    /// Переподключает или тестирует отдельный MCP-сервер и обновляет живую телеметрию (`AC-10`, `AC-11`).
    @discardableResult
    public func connectOrTestMCPServer(_ server: HarnessEntityDescriptor) async -> MCPServerSessionSnapshot {
        let snapshot = await mcpSessionPool.connectOrCheckServer(
            server: server,
            workspaceAuthority: activeAuthority
        )
        mcpServerSnapshots[server.id] = snapshot
        onMCPServerSnapshotsDidChange?(mcpServerSnapshots)
        return snapshot
    }

    /// Отключает указанный MCP-сервер и синхронизирует снимок состояния (`AC-10`).
    public func disconnectMCPServer(serverID: String) async {
        await mcpSessionPool.disconnectServer(serverID: serverID)
        mcpServerSnapshots = await mcpSessionPool.currentSnapshots()
        onMCPServerSnapshotsDidChange?(mcpServerSnapshots)
    }

    /// Сохраняет или обновляет конфигурацию MCP-сервера в `mcp_config.json` / `.mcp.json`, записывает секреты в `Keychain` и переподключает сервер (`AC-10`).
    @discardableResult
    public func saveMCPServerConfiguration(
        _ draft: MCPServerConfigurationDraft,
        secrets: [String: String] = [:]
    ) async throws -> MCPServerSessionSnapshot? {
        _ = try mcpConfigWriter.upsertServer(
            draft,
            workspaceRootURL: activeAuthority?.rootDirectoryURL,
            homeDirectoryURL: homeDirectoryURL
        )

        refreshActiveSessionHarness()

        guard let savedDescriptor = activeHarnessCatalog.mcpServers.first(where: {
            $0.title == draft.serverKey && $0.scope == draft.scope
        }) ?? activeHarnessCatalog.mcpServers.first(where: { $0.title == draft.serverKey }) else {
            return nil
        }

        for (keyName, rawValue) in secrets {
            let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? mcpKeychainStore.saveServerSecret(trimmed, serverID: savedDescriptor.id, keyName: keyName)
            }
        }

        return await connectOrTestMCPServer(savedDescriptor)
    }

    /// Удаляет конфигурацию MCP-сервера из `.mcp.json` / `mcp_config.json`, очищает секреты в `Keychain` и останавливает процесс (`AC-10`).
    public func deleteMCPServerConfiguration(_ server: HarnessEntityDescriptor) async throws {
        await mcpSessionPool.disconnectServer(serverID: server.id)
        if case let .mcpServer(_, envKeys) = server.payload {
            for key in envKeys {
                try? mcpKeychainStore.deleteServerSecret(serverID: server.id, keyName: key)
            }
        }
        try? mcpKeychainStore.deleteServerSecret(serverID: server.id, keyName: SandboxTokens.oauthAccessTokenSecretKey)
        try mcpConfigWriter.removeServer(
            serverKey: server.title,
            scope: server.scope,
            workspaceRootURL: activeAuthority?.rootDirectoryURL,
            homeDirectoryURL: homeDirectoryURL
        )
        refreshActiveSessionHarness()
        mcpServerSnapshots.removeValue(forKey: server.id)
        onMCPServerSnapshotsDidChange?(mcpServerSnapshots)
    }

    /// Сохраняет недостающие секреты из быстрой карточки авторизации в `Workspace` и немедленно переподключает сервер (`AC-11`).
    @discardableResult
    public func saveQuickAuthSecretsAndReconnect(
        for server: HarnessEntityDescriptor,
        secrets: [String: String]
    ) async -> MCPServerSessionSnapshot {
        for (keyName, rawValue) in secrets {
            let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? mcpKeychainStore.saveServerSecret(trimmed, serverID: server.id, keyName: keyName)
            }
        }
        return await connectOrTestMCPServer(server)
    }

    /// Считывает ресурс с подключённого MCP-сервера (`readResource`), помещает его в карантин артефактов сессии и возвращает `AgentArtifactItem` (`AC-12`).
    @discardableResult
    public func attachMCPResourceToActiveSession(
        serverID: String,
        uri: String,
        actorTag: AgentActorTag = .mainAgent
    ) async -> AgentArtifactItem? {
        if activeAuthority == nil {
            _ = try? await startNewSession()
        }
        guard let sessionID = activeSessionID else { return nil }
        guard let artifact = try? await mcpResourceAttachmentService.attachResource(
            serverID: serverID,
            uri: uri,
            sessionID: sessionID,
            actorTag: actorTag,
            workspaceAuthority: activeAuthority
        ) else {
            return nil
        }
        await refreshActiveSessionArtifacts()
        await refreshSidebarCatalog()
        return artifact
    }

    // MARK: - Неблокирующий баннер эскалации MCP (Elicitation / Sampling — AC-9)

    /// Публикует запрос подтверждения в UI-баннере `Workspace` и асинхронно ждёт решения пользователя (`Approve` / `Decline`).
    public func presentMCPEscalationRequest(_ request: MCPUserEscalationRequest) async -> Bool {
        activeMCPEscalationRequest = request
        onMCPEscalationRequestDidChange?(request)
        return await withCheckedContinuation { continuation in
            pendingMCPEscalationContinuations[request.id] = continuation
        }
    }

    /// Разрешает текущий активный запрос эскалации по нажатию `Approve` или `Decline` в баннере (`AC-9`).
    public func resolveActiveMCPEscalation(approved: Bool) {
        guard let current = activeMCPEscalationRequest else { return }
        activeMCPEscalationRequest = nil
        onMCPEscalationRequestDidChange?(nil)
        if let continuation = pendingMCPEscalationContinuations.removeValue(forKey: current.id) {
            continuation.resume(returning: approved)
        }
    }
}
