// ABOUTME: AppComposition/RuntimeServiceGraph+EgressPolicy.swift
// ROLE: Авторизация исходящих сетевых доменов прокси и браузера с проверкой allowlist проекта, правил сессии и эскалацией пользователю.
// BOUNDARIES: Запрещены публичные объявления (public), UI-вёрстка SwiftUI и блокирующий дисковый I/O на @MainActor.
// CONTEXT: Расширение RuntimeServiceGraph в модуле AppComposition, связывающее SandboxEgressProxyService с RuntimeEscalationBridge и RuntimeSandboxPolicyService.

package import Foundation
import Domain
import EngineRuntime
import EngineSandbox

extension RuntimeServiceGraph {
    private enum EgressPolicyTokens {
        static let escalationServerID = "sandbox.egress.proxy"
        static let escalationServerTitle = "Sandbox Egress Proxy"
        static let wwwSubdomainPrefix = "www."
    }

    /// Подключает обработчик авторизации доменов `SandboxEgressProxyService` к политикам проекта и мосту эскалации.
    func bindEgressProxyDomainAuthorization() {
        Task { [weak self, egressProxyService] in
            await egressProxyService.setSessionDomainAuthorizationHandler { [weak self] domain, port, sessionID in
                guard let self else { return false }
                return await self.authorizeEgressDomain(domain, port: port, sessionID: sessionID)
            }
        }
    }

    /// Проверяет и при необходимости интерактивно подтверждает исходящий домен через allowlist проекта, правила сессии
    /// и `RuntimeEscalationBridge`.
    package func authorizeEgressDomain(
        _ rawDomain: String,
        port: UInt16,
        sessionID: UUID? = nil
    ) async -> Bool {
        let normalizedDomain = LocalPermissionTokens.normalizeDomain(rawDomain)
        guard !normalizedDomain.isEmpty, port > 0 else { return false }

        let activeProjects = await loadProjectConfigsOffMainActor(for: sessionID)
        if activeProjects.contains(where: { RuntimeSandboxPolicyService.isDomainAllowed(normalizedDomain, by: $0) }) {
            await allowDomainAndCompanionInSessionProxy(normalizedDomain, sessionID: sessionID)
            return true
        }

        let primaryProjectID = activeProjects.first?.id
        if let existingResolution = sandboxPolicyService.matchingPermissionResolution(
            for: .networkDomain(normalizedDomain),
            projectID: primaryProjectID,
            sessionID: sessionID
        ) {
            guard existingResolution.isApproved else { return false }
            await allowDomainAndCompanionInSessionProxy(normalizedDomain, sessionID: sessionID)
            return true
        }

        let escalationRequest = MCPUserEscalationRequest(
            sessionID: sessionID,
            serverID: EgressPolicyTokens.escalationServerID,
            serverTitle: EgressPolicyTokens.escalationServerTitle,
            kind: .networkDomainConfirmation(domain: normalizedDomain, port: port)
        )
        let resolution = await escalationBridge.resolveCommandEscalation(escalationRequest)
        return await handleEgressEscalationResolution(
            resolution,
            normalizedDomain: normalizedDomain,
            activeProjectID: primaryProjectID,
            sessionID: sessionID
        )
    }

    private func handleEgressEscalationResolution(
        _ resolution: AgentEscalationResolution,
        normalizedDomain: String,
        activeProjectID: UUID?,
        sessionID: UUID?
    ) async -> Bool {
        switch resolution {
        case .deny:
            sandboxPolicyService.upsertPermissionRule(
                LocalPermissionRule(
                    scope: .session,
                    projectID: activeProjectID,
                    sessionID: sessionID,
                    subject: .networkDomain(normalizedDomain),
                    resolution: .deny
                )
            )
            return false

        case .approveOnce:
            await allowDomainAndCompanionInSessionProxy(normalizedDomain, sessionID: sessionID)
            sandboxPolicyService.upsertPermissionRule(
                LocalPermissionRule(
                    scope: .session,
                    projectID: activeProjectID,
                    sessionID: sessionID,
                    subject: .networkDomain(normalizedDomain),
                    resolution: .approveOnce
                )
            )
            return true

        case .allowForProject:
            await allowDomainAndCompanionInSessionProxy(normalizedDomain, sessionID: sessionID)
            if let projectID = activeProjectID {
                await persistAllowedNetworkDomainOffMainActor(
                    normalizedDomain,
                    projectID: projectID,
                    sessionID: sessionID
                )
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
                        sessionID: sessionID,
                        subject: .networkDomain(normalizedDomain),
                        resolution: .allowForProject
                    )
                )
            }
            return true
        }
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

    private static func wwwCompanionDomain(for normalizedDomain: String) -> String? {
        if normalizedDomain.hasPrefix(EgressPolicyTokens.wwwSubdomainPrefix) {
            let apex = String(normalizedDomain.dropFirst(EgressPolicyTokens.wwwSubdomainPrefix.count))
            return apex.contains(".") ? apex : nil
        }
        return normalizedDomain.contains(".") ? "\(EgressPolicyTokens.wwwSubdomainPrefix)\(normalizedDomain)" : nil
    }

    private func loadProjectConfigsOffMainActor(for sessionID: UUID?) async -> [ProjectResourceConfig] {
        var projectIDs: [UUID] = []
        if let sessionID {
            if let manifest = await resolveManifest(for: sessionID), let projectID = manifest.projectID {
                projectIDs = [projectID]
            }
        } else {
            let activeManifests = await kernel.sessions.values.map(\.manifest)
            let sorted = activeManifests.sorted { $0.updatedAt > $1.updatedAt }
            for manifest in sorted {
                if let projectID = manifest.projectID, !projectIDs.contains(projectID) {
                    projectIDs.append(projectID)
                }
            }
        }
        guard !projectIDs.isEmpty else { return [] }
        return await Self.loadProjectConfigsConcurrently(projectIDs: projectIDs, store: projectConfigStore)
    }

    private func persistAllowedNetworkDomainOffMainActor(
        _ domain: String,
        projectID: UUID,
        sessionID: UUID?
    ) async {
        let policyService = sandboxPolicyService
        let catalog = catalogService
        await Self.persistDomainConcurrently(
            domain,
            projectID: projectID,
            sessionID: sessionID,
            policyService: policyService,
            catalog: catalog
        )
    }

    @concurrent
    private nonisolated static func loadProjectConfigsConcurrently(
        projectIDs: [UUID],
        store: ProjectConfigStore
    ) async -> [ProjectResourceConfig] {
        projectIDs.compactMap { try? store.loadProjectConfig(id: $0) }
    }

    @concurrent
    private nonisolated static func persistDomainConcurrently(
        _ domain: String,
        projectID: UUID,
        sessionID: UUID?,
        policyService: RuntimeSandboxPolicyService,
        catalog: SessionCatalogService
    ) async {
        _ = try? await policyService.addAllowedNetworkDomain(
            domain,
            projectID: projectID,
            sessionID: sessionID,
            allowInActiveSessionProxy: true,
            catalogService: catalog
        )
    }
}
