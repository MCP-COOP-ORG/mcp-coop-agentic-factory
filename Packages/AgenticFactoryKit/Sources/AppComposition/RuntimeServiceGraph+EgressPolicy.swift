// ABOUTME: AppComposition/RuntimeServiceGraph+EgressPolicy.swift
// ROLE: Авторизация исходящих сетевых доменов прокси и браузера с проверкой allowlist проекта, правил сессии и эскалацией пользователю.
// BOUNDARIES: Запрещены публичные объявления (public), UI-вёрстка SwiftUI и блокирующий дисковый I/O на @MainActor.
// CONTEXT: Расширение RuntimeServiceGraph в модуле AppComposition, связывающее SandboxEgressProxyService с RuntimeEscalationBridge и RuntimeSandboxPolicyService.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation

extension RuntimeServiceGraph {
    private enum EgressPolicyTokens {
        static let escalationServerID = "sandbox.egress.proxy"
        static let escalationServerTitle = "Sandbox Egress Proxy"
        static let wwwSubdomainPrefix = "www."
    }

    /// Подключает обработчик авторизации доменов `SandboxEgressProxyService` к политикам проекта и мосту эскалации.
    func bindEgressProxyDomainAuthorization() {
        Task { [weak self, egressProxyService] in
            await egressProxyService.setDomainAuthorizationHandler { [weak self] domain, port in
                guard let self else { return false }
                return await self.authorizeEgressDomain(domain, port: port)
            }
        }
    }

    /// Проверяет и при необходимости интерактивно подтверждает исходящий домен через allowlist проекта, правила сессии
    /// и `RuntimeEscalationBridge`.
    package func authorizeEgressDomain(_ rawDomain: String, port: UInt16) async -> Bool {
        let normalizedDomain = LocalPermissionTokens.normalizeDomain(rawDomain)
        guard !normalizedDomain.isEmpty, port > 0 else { return false }

        let activeProject = await loadActiveProjectConfigOffMainActor()
        if RuntimeSandboxPolicyService.isDomainAllowed(normalizedDomain, by: activeProject) {
            await allowDomainAndCompanionInSessionProxy(normalizedDomain)
            return true
        }

        if let existingResolution = sandboxPolicyService.matchingPermissionResolution(
            for: .networkDomain(normalizedDomain),
            projectID: activeProject?.id
        ) {
            guard existingResolution.isApproved else { return false }
            await allowDomainAndCompanionInSessionProxy(normalizedDomain)
            return true
        }

        let escalationRequest = MCPUserEscalationRequest(
            serverID: EgressPolicyTokens.escalationServerID,
            serverTitle: EgressPolicyTokens.escalationServerTitle,
            kind: .networkDomainConfirmation(domain: normalizedDomain, port: port)
        )
        let resolution = await escalationBridge.resolveCommandEscalation(escalationRequest)
        return await handleEgressEscalationResolution(
            resolution,
            normalizedDomain: normalizedDomain,
            activeProjectID: activeProject?.id
        )
    }

    private func handleEgressEscalationResolution(
        _ resolution: AgentEscalationResolution,
        normalizedDomain: String,
        activeProjectID: UUID?
    ) async -> Bool {
        switch resolution {
        case .deny:
            sandboxPolicyService.upsertPermissionRule(
                LocalPermissionRule(
                    scope: .session,
                    projectID: activeProjectID,
                    subject: .networkDomain(normalizedDomain),
                    resolution: .deny
                )
            )
            return false

        case .approveOnce:
            await allowDomainAndCompanionInSessionProxy(normalizedDomain)
            sandboxPolicyService.upsertPermissionRule(
                LocalPermissionRule(
                    scope: .session,
                    projectID: activeProjectID,
                    subject: .networkDomain(normalizedDomain),
                    resolution: .approveOnce
                )
            )
            return true

        case .allowForProject:
            await allowDomainAndCompanionInSessionProxy(normalizedDomain)
            if let projectID = activeProjectID {
                await persistAllowedNetworkDomainOffMainActor(normalizedDomain, projectID: projectID)
                sandboxPolicyService.upsertPermissionRule(
                    LocalPermissionRule(
                        scope: .project,
                        projectID: projectID,
                        subject: .networkDomain(normalizedDomain),
                        resolution: .allowForProject
                    )
                )
            } else {
                sandboxPolicyService.upsertPermissionRule(
                    LocalPermissionRule(
                        scope: .session,
                        projectID: nil,
                        subject: .networkDomain(normalizedDomain),
                        resolution: .allowForProject
                    )
                )
            }
            return true
        }
    }

    private func allowDomainAndCompanionInSessionProxy(_ normalizedDomain: String) async {
        await egressProxyService.allowDomainForSession(normalizedDomain)
        if let companion = Self.wwwCompanionDomain(for: normalizedDomain) {
            await egressProxyService.allowDomainForSession(companion)
        }
    }

    private static func wwwCompanionDomain(for normalizedDomain: String) -> String? {
        if normalizedDomain.hasPrefix(EgressPolicyTokens.wwwSubdomainPrefix) {
            let apex = String(normalizedDomain.dropFirst(EgressPolicyTokens.wwwSubdomainPrefix.count))
            return apex.contains(".") ? apex : nil
        }
        return normalizedDomain.contains(".") ? "\(EgressPolicyTokens.wwwSubdomainPrefix)\(normalizedDomain)" : nil
    }

    private func loadActiveProjectConfigOffMainActor() async -> ProjectResourceConfig? {
        guard let sessionID = activeKernelSessionID,
              let manifest = await resolveManifest(for: sessionID),
              let projectID = manifest.projectID else {
            return nil
        }
        let store = projectConfigStore
        return await Self.loadProjectConfigConcurrently(projectID: projectID, store: store)
    }

    private func persistAllowedNetworkDomainOffMainActor(_ domain: String, projectID: UUID) async {
        let policyService = sandboxPolicyService
        let catalog = catalogService
        await Self.persistDomainConcurrently(
            domain,
            projectID: projectID,
            policyService: policyService,
            catalog: catalog
        )
    }

    @concurrent
    private nonisolated static func loadProjectConfigConcurrently(
        projectID: UUID,
        store: ProjectConfigStore
    ) async -> ProjectResourceConfig? {
        try? store.loadProjectConfig(id: projectID)
    }

    @concurrent
    private nonisolated static func persistDomainConcurrently(
        _ domain: String,
        projectID: UUID,
        policyService: RuntimeSandboxPolicyService,
        catalog: SessionCatalogService
    ) async {
        _ = try? await policyService.addAllowedNetworkDomain(
            domain,
            projectID: projectID,
            allowInActiveSessionProxy: true,
            catalogService: catalog
        )
    }
}
