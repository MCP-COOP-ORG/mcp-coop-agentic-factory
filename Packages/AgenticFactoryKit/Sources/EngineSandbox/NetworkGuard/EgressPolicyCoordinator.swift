// ABOUTME: EngineSandbox/NetworkGuard/EgressPolicyCoordinator.swift
// ROLE: Координатор авторизации исходящих доменов с проверкой allowlist проекта, правил сессии и эскалацией.
// BOUNDARIES: Запрещены @MainActor, UI-зависимости и прямые импорты EngineRuntime/AppComposition.
// CONTEXT: Инкапсулирует политику egress-доступа в EngineSandbox поверх SandboxEgressProxyService и ProjectConfigStore.

package import Domain
package import Foundation

/// Набор слабосвязанных обратных вызовов для интеграции `EgressPolicyCoordinator` с манифестом, правилами и эскалацией.
package struct EgressPolicyHooks: Sendable {
    package let resolveManifest: @Sendable (UUID) async -> AgentSessionManifest?
    package let cachedDomainResolution: @Sendable (String, UUID?, UUID?) -> AgentEscalationResolution?
    package let recordDomainResolution: @Sendable (AgentEscalationResolution, String, UUID?, UUID?) -> Void
    package let resolveEscalation: @Sendable (MCPUserEscalationRequest) async -> AgentEscalationResolution
    package let persistAllowedDomain: @Sendable (String, UUID, UUID?) async -> Void

    package init(
        resolveManifest: @escaping @Sendable (UUID) async -> AgentSessionManifest? = { _ in nil },
        cachedDomainResolution: @escaping @Sendable (
            String,
            UUID?,
            UUID?
        ) -> AgentEscalationResolution? = { _, _, _ in nil },
        recordDomainResolution: @escaping @Sendable (
            AgentEscalationResolution,
            String,
            UUID?,
            UUID?
        ) -> Void = { _, _, _, _ in },
        resolveEscalation: @escaping @Sendable (MCPUserEscalationRequest) async -> AgentEscalationResolution = { _ in
            .deny
        },
        persistAllowedDomain: @escaping @Sendable (String, UUID, UUID?) async -> Void = { _, _, _ in }
    ) {
        self.resolveManifest = resolveManifest
        self.cachedDomainResolution = cachedDomainResolution
        self.recordDomainResolution = recordDomainResolution
        self.resolveEscalation = resolveEscalation
        self.persistAllowedDomain = persistAllowedDomain
    }
}

/// Чистый неизолированный координатор авторизации исходящих доменов для `SandboxEgressProxyService`.
package final class EgressPolicyCoordinator: Sendable {
    private enum Tokens {
        static let escalationServerID = "sandbox.egress.proxy"
        static let escalationServerTitle = "Sandbox Egress Proxy"
        static let wwwSubdomainPrefix = "www."
        static let wildcardDomainPrefix = "*."
    }

    private let egressProxyService: SandboxEgressProxyService
    private let projectConfigStore: ProjectConfigStore
    private let hooks: EgressPolicyHooks

    package init(
        egressProxyService: SandboxEgressProxyService,
        projectConfigStore: ProjectConfigStore,
        hooks: EgressPolicyHooks
    ) {
        self.egressProxyService = egressProxyService
        self.projectConfigStore = projectConfigStore
        self.hooks = hooks
    }

    /// Подключает обработчик авторизации доменов `SandboxEgressProxyService` к этому координатору.
    package func bindSessionDomainAuthorization() async {
        await egressProxyService.setSessionDomainAuthorizationHandler { [weak self] domain, port, sessionID in
            guard let self else { return false }
            return await self.authorizeEgressDomain(domain, port: port, sessionID: sessionID)
        }
    }

    /// Проверяет и при необходимости интерактивно подтверждает исходящий домен через allowlist проекта, правила сессии
    /// и эскалацию.
    package func authorizeEgressDomain(
        _ rawDomain: String,
        port: UInt16,
        sessionID: UUID? = nil
    ) async -> Bool {
        let normalizedDomain = LocalPermissionTokens.normalizeDomain(rawDomain)
        guard !normalizedDomain.isEmpty, port > 0 else { return false }

        let activeProjects = await loadProjectConfigs(for: sessionID)
        if activeProjects.contains(where: { Self.isDomainAllowed(normalizedDomain, by: $0) }) {
            await allowDomainAndCompanionInSessionProxy(normalizedDomain, sessionID: sessionID)
            return true
        }

        let primaryProjectID = activeProjects.first?.id
        if let existingResolution = hooks.cachedDomainResolution(normalizedDomain, primaryProjectID, sessionID) {
            guard existingResolution != .deny else { return false }
            await allowDomainAndCompanionInSessionProxy(normalizedDomain, sessionID: sessionID)
            return true
        }

        let escalationRequest = MCPUserEscalationRequest(
            sessionID: sessionID,
            serverID: Tokens.escalationServerID,
            serverTitle: Tokens.escalationServerTitle,
            kind: .networkDomainConfirmation(domain: normalizedDomain, port: port)
        )
        let resolution = await hooks.resolveEscalation(escalationRequest)
        return await handleEgressEscalationResolution(
            resolution,
            normalizedDomain: normalizedDomain,
            activeProjectID: primaryProjectID,
            sessionID: sessionID
        )
    }

    /// Применяет решение пользователя по эскалации домена, обновляя правила сессии/проекта и прокси.
    package func handleEgressEscalationResolution(
        _ resolution: AgentEscalationResolution,
        normalizedDomain: String,
        activeProjectID: UUID?,
        sessionID: UUID?
    ) async -> Bool {
        switch resolution {
        case .deny:
            hooks.recordDomainResolution(.deny, normalizedDomain, activeProjectID, sessionID)
            return false

        case .approveOnce:
            await allowDomainAndCompanionInSessionProxy(normalizedDomain, sessionID: sessionID)
            hooks.recordDomainResolution(.approveOnce, normalizedDomain, activeProjectID, sessionID)
            return true

        case .allowForProject:
            await allowDomainAndCompanionInSessionProxy(normalizedDomain, sessionID: sessionID)
            if let projectID = activeProjectID {
                await hooks.persistAllowedDomain(normalizedDomain, projectID, sessionID)
            }
            hooks.recordDomainResolution(.allowForProject, normalizedDomain, activeProjectID, sessionID)
            return true
        }
    }

    /// Возвращает парный `www.` или корневой домен для совместного разрешения в прокси сессии.
    package static func wwwCompanionDomain(for normalizedDomain: String) -> String? {
        if normalizedDomain.hasPrefix(Tokens.wwwSubdomainPrefix) {
            let apex = String(normalizedDomain.dropFirst(Tokens.wwwSubdomainPrefix.count))
            return apex.contains(".") ? apex : nil
        }
        return normalizedDomain.contains(".") ? "\(Tokens.wwwSubdomainPrefix)\(normalizedDomain)" : nil
    }

    /// Проверяет соответствие домена белому списку проекта (точное совпадение или `*.example.com`).
    package static func isDomainAllowed(_ rawDomain: String, by project: ProjectResourceConfig?) -> Bool {
        guard let project else { return false }
        return project.allowedNetworkDomains.contains { matchesDomainPattern($0, candidateDomain: rawDomain) }
    }

    private static func matchesDomainPattern(_ rawPattern: String, candidateDomain: String) -> Bool {
        let normalized = LocalPermissionTokens.normalizeDomain(candidateDomain)
        let cleanPattern = LocalPermissionTokens.normalizeDomain(rawPattern)
        guard !normalized.isEmpty, !cleanPattern.isEmpty else { return false }
        if cleanPattern == normalized {
            return true
        }
        if cleanPattern.hasPrefix(Tokens.wildcardDomainPrefix) {
            let suffix = String(cleanPattern.dropFirst(1))
            return normalized.hasSuffix(suffix) && normalized.count > suffix.count
        }
        return false
    }

    private func allowDomainAndCompanionInSessionProxy(
        _ normalizedDomain: String,
        sessionID: UUID?
    ) async {
        await egressProxyService.allowDomainForSession(normalizedDomain, sessionID: sessionID)
        if let companion = Self.wwwCompanionDomain(for: normalizedDomain) {
            await egressProxyService.allowDomainForSession(companion, sessionID: sessionID)
        }
    }

    private func loadProjectConfigs(for sessionID: UUID?) async -> [ProjectResourceConfig] {
        guard let sessionID,
              let manifest = await hooks.resolveManifest(sessionID),
              let projectID = manifest.projectID else {
            return []
        }
        return await Self.loadProjectConfigsConcurrently(projectIDs: [projectID], store: projectConfigStore)
    }

    @concurrent
    private static func loadProjectConfigsConcurrently(
        projectIDs: [UUID],
        store: ProjectConfigStore
    ) async -> [ProjectResourceConfig] {
        projectIDs.compactMap { try? store.loadProjectConfig(id: $0) }
    }
}
