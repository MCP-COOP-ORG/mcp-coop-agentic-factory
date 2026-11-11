//
//  WorkspaceRuntimeCoordinator+LocalPermissions.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Координация 4 локальных режимов разрешений AgentLocalPermissionMode, единой FIFO-очереди эскалаций AgentEscalationResolution, сессионного loopback-прокси SandboxEgressProxying и белого списка сетевых доменов проекта (SDD con-runtime-local-permissions AC-1, AC-3..AC-8 / SRP / DRY / Sendable)
//

import Foundation

extension WorkspaceRuntimeCoordinator {

    // MARK: - Управление локальным режимом разрешений сессии (AC-1, AC-8)

    /// Переключает локальный режим разрешений терминала для активного чата, сохраняет его в `SessionWorkspaceSnapshot`
    /// и уведомляет UI композера без модификации определений `LLMToolDefinition` (`AC-1` KV-cache invariance).
    public func setLocalPermissionMode(_ mode: AgentLocalPermissionMode) {
        let didChange = (activeLocalPermissionMode != mode)
        activeLocalPermissionMode = mode

        var defaultWorkspace = defaultSceneStateConfiguration.workspaceSnapshot
            ?? SessionWorkspaceSnapshot(selectedAgentCode: AgentActorTag.mainAgent.code)
        defaultWorkspace.localPermissionMode = mode
        defaultSceneStateConfiguration.workspaceSnapshot = defaultWorkspace

        if let sessionID = activeSessionID {
            var sessionWorkspace = pendingWorkspaceSnapshotBySession[sessionID] ?? defaultWorkspace
            sessionWorkspace.localPermissionMode = mode
            pendingWorkspaceSnapshotBySession[sessionID] = sessionWorkspace
        }

        scheduleManifestSnapshotPersistence()
        if didChange {
            onLocalPermissionModeDidChange?(mode)
        }
    }

    // MARK: - Управление белым списком исходящих сетевых доменов проекта (AC-7, AC-8)

    /// Добавляет нормализованный домен в паспорт проекта `~/.mcp-coop/config/projects/<id>.json` и обновляет состояние UI (`AC-7`).
    @discardableResult
    public func addAllowedNetworkDomain(
        _ domain: String,
        for projectID: UUID
    ) async -> ProjectResourceConfig? {
        let normalized = LocalPermissionTokens.normalizeDomain(domain)
        guard !normalized.isEmpty else {
            return projects.first(where: { $0.id == projectID })
        }
        let updated = try? catalogService.addAllowedNetworkDomain(normalized, projectID: projectID)
        if activeProjectConfig?.id == projectID {
            await egressProxyService.allowDomainForSession(normalized)
        }
        await refreshSidebarCatalog()
        return updated
    }

    /// Добавляет нормализованный домен в паспорт текущего открытого проекта (`nil` для `Scratch`-сессии — `AC-7`).
    @discardableResult
    public func addAllowedNetworkDomainForActiveProject(_ domain: String) async -> ProjectResourceConfig? {
        guard let projectID = activeProjectConfig?.id else {
            return nil
        }
        return await addAllowedNetworkDomain(domain, for: projectID)
    }

    /// Удаляет домен из паспорта проекта `~/.mcp-coop/config/projects/<id>.json` и синхронизирует UI настроек проекта (`AC-8`).
    @discardableResult
    public func removeAllowedNetworkDomain(
        _ domain: String,
        for projectID: UUID
    ) async -> ProjectResourceConfig? {
        let normalized = LocalPermissionTokens.normalizeDomain(domain)
        guard !normalized.isEmpty else {
            return projects.first(where: { $0.id == projectID })
        }
        let updated = try? catalogService.removeAllowedNetworkDomain(normalized, projectID: projectID)
        await refreshSidebarCatalog()
        return updated
    }

    /// Удаляет домен из паспорта текущего открытого проекта (`AC-8`).
    @discardableResult
    public func removeAllowedNetworkDomainFromActiveProject(_ domain: String) async -> ProjectResourceConfig? {
        guard let projectID = activeProjectConfig?.id else {
            return nil
        }
        return await removeAllowedNetworkDomain(domain, for: projectID)
    }

    /// Проверяет, входит ли домен в сохранённый белый список активного проекта (поддерживает точное совпадение и `*.example.com` — `AC-7`).
    public func isDomainAllowedByActiveProject(_ rawDomain: String) -> Bool {
        let normalized = LocalPermissionTokens.normalizeDomain(rawDomain)
        guard !normalized.isEmpty, let project = activeProjectConfig else {
            return false
        }
        for pattern in project.allowedNetworkDomains {
            let cleanPattern = LocalPermissionTokens.normalizeDomain(pattern)
            if cleanPattern == normalized {
                return true
            }
            if cleanPattern.hasPrefix("*.") {
                let suffix = String(cleanPattern.dropFirst(1))
                if normalized.hasSuffix(suffix), normalized.count > suffix.count {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Жизненный цикл сессионного loopback-прокси (AC-5, AC-7)

    /// Лениво запускает или возвращает активный эндпоинт сессионного loopback-прокси `127.0.0.1:<port>` (`AC-5`, `AC-7`).
    public func ensureEgressProxyEndpoint() async -> SandboxEgressProxyEndpoint? {
        if let existing = await egressProxyService.currentEndpoint() {
            return existing
        }
        return try? await egressProxyService.start()
    }

    /// Останавливает сессионный loopback-прокси и закрывает активные проксируемые соединения.
    public func stopEgressProxy() async {
        await egressProxyService.stop()
    }

    // MARK: - Единая FIFO-очередь контролируемой эскалации (AgentEscalationResolution — DRY / AC-4, AC-7, AC-8)

    /// Публикует запрос эскалации (MCP, `run_command` или исходящий сетевой домен) в баннере `Workspace`
    /// с FIFO-очередью и автоматическим освобождением `CheckedContinuation` при отмене задачи (`AC-4`, `AC-7`, `AC-8`).
    public func presentEscalationRequest(_ request: MCPUserEscalationRequest) async -> AgentEscalationResolution {
        if Task.isCancelled {
            return .deny
        }
        let requestID = request.id
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if activeMCPEscalationRequest == nil {
                    activeMCPEscalationRequest = request
                    activeEscalationContinuation = (id: requestID, continuation: continuation)
                    onMCPEscalationRequestDidChange?(request)
                } else {
                    queuedEscalationRequests.append((request: request, continuation: continuation))
                }
            }
        } onCancel: { [weak self] in
            Task { @MainActor [weak self] in
                self?.cancelEscalationRequest(id: requestID)
            }
        }
    }

    /// Разрешает текущий активный баннер эскалации выбранной резолюцией (`.deny`, `.approveOnce`, `.allowForProject`)
    /// и автоматически продвигает следующий ожидающий запрос из FIFO-очереди (`AC-7`, `AC-8`).
    public func resolveActiveMCPEscalation(resolution: AgentEscalationResolution) {
        guard let current = activeMCPEscalationRequest else {
            return
        }
        let finishedContinuation: CheckedContinuation<AgentEscalationResolution, Never>?
        if let active = activeEscalationContinuation, active.id == current.id {
            finishedContinuation = active.continuation
        } else {
            finishedContinuation = nil
        }
        activeEscalationContinuation = nil
        advanceEscalationQueueOrClearBanner()
        finishedContinuation?.resume(returning: resolution)
    }

    /// Отменяет конкретный ожидающий запрос эскалации (например, при отмене дочернего `Task` кнопкой `Stop`).
    func cancelEscalationRequest(id: UUID) {
        if activeMCPEscalationRequest?.id == id {
            let active = activeEscalationContinuation
            activeEscalationContinuation = nil
            advanceEscalationQueueOrClearBanner()
            active?.continuation.resume(returning: .deny)
            return
        }
        if let queuedIndex = queuedEscalationRequests.firstIndex(where: { $0.request.id == id }) {
            let removed = queuedEscalationRequests.remove(at: queuedIndex)
            removed.continuation.resume(returning: .deny)
        }
    }

    /// Отменяет все активные и стоящие в очереди запросы эскалации при остановке сессии или переключении чата.
    func cancelAllPendingEscalations() {
        let active = activeEscalationContinuation
        let queued = queuedEscalationRequests
        activeEscalationContinuation = nil
        queuedEscalationRequests.removeAll()
        if activeMCPEscalationRequest != nil {
            activeMCPEscalationRequest = nil
            onMCPEscalationRequestDidChange?(nil)
        }
        active?.continuation.resume(returning: .deny)
        for item in queued {
            item.continuation.resume(returning: .deny)
        }
    }

    private func advanceEscalationQueueOrClearBanner() {
        if queuedEscalationRequests.isEmpty {
            activeMCPEscalationRequest = nil
            onMCPEscalationRequestDidChange?(nil)
        } else {
            let next = queuedEscalationRequests.removeFirst()
            activeMCPEscalationRequest = next.request
            activeEscalationContinuation = (id: next.request.id, continuation: next.continuation)
            onMCPEscalationRequestDidChange?(next.request)
        }
    }

    // MARK: - Связка прокси и безконтекстного классификатора [DEC] с координатором

    /// Вычисляет активную цепочку моделей `.decision` (`[DEC]`) для классификатора команд с наследованием от `[MA]` у саб-агентов (`AC-3`).
    func resolvedDecisionChainForClassifier(for actorTag: AgentActorTag) -> [LLMModelDescriptor] {
        let direct = modelCatalogConfiguration.resolvedActiveChain(for: actorTag, module: .decision)
        if !direct.isEmpty || actorTag == .mainAgent {
            return direct
        }
        return modelCatalogConfiguration.resolvedActiveChain(for: .mainAgent, module: .decision)
    }

    /// Привязывает обработчик авторизации доменов к `SandboxEgressProxying` и провайдер эндпоинта к `MCPSessionPooling` (`AC-5`, `AC-7`).
    func configureLocalPermissionsAndProxyHandlers(using box: WeakWorkspaceCoordinatorBox) {
        let proxy = egressProxyService
        let pool = mcpSessionPool
        Task {
            await proxy.setDomainAuthorizationHandler { rawDomain, port in
                let normalizedDomain = LocalPermissionTokens.normalizeDomain(rawDomain)
                guard !normalizedDomain.isEmpty else { return false }

                let isProjectAllowed = await MainActor.run {
                    box.coordinator?.isDomainAllowedByActiveProject(normalizedDomain) ?? false
                }
                if isProjectAllowed {
                    await proxy.allowDomainForSession(normalizedDomain)
                    return true
                }

                let request = MCPUserEscalationRequest(
                    serverID: LocalPermissionTokens.networkEscalationServerID,
                    serverTitle: LocalPermissionTokens.networkEscalationTitle,
                    kind: .networkDomainConfirmation(domain: normalizedDomain, port: port)
                )
                guard let coordinator = await MainActor.run(body: { box.coordinator }) else {
                    return false
                }
                let resolution = await coordinator.presentEscalationRequest(request)
                switch resolution {
                case .deny:
                    return false
                case .approveOnce:
                    await proxy.allowDomainForSession(normalizedDomain)
                    return true
                case .allowForProject:
                    await proxy.allowDomainForSession(normalizedDomain)
                    _ = await coordinator.addAllowedNetworkDomainForActiveProject(normalizedDomain)
                    return true
                }
            }

            await pool.setEgressProxyEndpointProvider {
                guard let coordinator = await MainActor.run(body: { box.coordinator }) else {
                    return nil
                }
                return await coordinator.ensureEgressProxyEndpoint()
            }
        }
    }

    /// Конструирует живой `CommandPermissionExecutionGate`, слабосвязанный с `@MainActor`-координатором через `WeakWorkspaceCoordinatorBox` (`AC-3`, `AC-4`).
    static func makeDefaultCommandPermissionGate(
        box: WeakWorkspaceCoordinatorBox,
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        homeDirectoryURL: URL
    ) -> CommandPermissionExecutionGate {
        let classifier = StatelessCommandSafetyClassifier(
            keychainStore: keychainStore,
            llmClient: llmClient
        )
        return CommandPermissionExecutionGate(
            safetyClassifier: classifier,
            permissionModeProvider: {
                await MainActor.run {
                    box.coordinator?.activeLocalPermissionMode ?? .defaultValue
                }
            },
            decisionChainProvider: { actorTag in
                await MainActor.run {
                    box.coordinator?.resolvedDecisionChainForClassifier(for: actorTag) ?? []
                }
            },
            stickyReadOnlyChecker: { actorTag in
                await MainActor.run {
                    box.coordinator?.activeStickyModeByAgent[actorTag.code] != nil
                }
            },
            homeDirectoryURL: homeDirectoryURL,
            escalationHandler: { request in
                guard let coordinator = await MainActor.run(body: { box.coordinator }) else {
                    return .deny
                }
                return await coordinator.presentEscalationRequest(request)
            }
        )
    }
}
