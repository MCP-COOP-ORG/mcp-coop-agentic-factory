// ABOUTME: AppComposition/RuntimeServiceGraph+EgressPolicy.swift
// ROLE: Тонкий адаптер авторизации исходящих сетевых доменов поверх EngineSandbox.EgressPolicyCoordinator.
// BOUNDARIES: Запрещены публичные объявления (public), UI-вёрстка SwiftUI и блокирующий дисковый I/O на @MainActor.
// CONTEXT: Расширение RuntimeServiceGraph в модуле AppComposition, связывающее EgressPolicyCoordinator с RuntimeEscalationBridge и RuntimeSandboxPolicyService.

package import Foundation
import Domain
import EngineRuntime
import EngineSandbox

extension RuntimeServiceGraph {
    /// Подключает обработчик авторизации доменов `SandboxEgressProxyService` к `EgressPolicyCoordinator`.
    func bindEgressProxyDomainAuthorization() {
        Task { [coordinator = makeEgressPolicyCoordinator()] in
            await coordinator.bindSessionDomainAuthorization()
        }
    }

    /// Проверяет и при необходимости интерактивно подтверждает исходящий домен через `EgressPolicyCoordinator`.
    package func authorizeEgressDomain(
        _ rawDomain: String,
        port: UInt16,
        sessionID: UUID? = nil
    ) async -> Bool {
        await makeEgressPolicyCoordinator().authorizeEgressDomain(
            rawDomain,
            port: port,
            sessionID: sessionID
        )
    }

    private func makeEgressPolicyCoordinator() -> EgressPolicyCoordinator {
        let policyService = sandboxPolicyService
        let catalog = catalogService
        let bridge = escalationBridge
        let hooks = EgressPolicyHooks(
            resolveManifest: { [weak self] sessionID in
                await self?.resolveManifest(for: sessionID)
            },
            cachedDomainResolution: { domain, projectID, sessionID in
                policyService.matchingPermissionResolution(
                    for: .networkDomain(domain),
                    projectID: projectID,
                    sessionID: sessionID
                )
            },
            recordDomainResolution: { resolution, domain, projectID, sessionID in
                let isProjectRule = resolution == .allowForProject && projectID != nil
                policyService.upsertPermissionRule(
                    LocalPermissionRule(
                        scope: isProjectRule ? .project : .session,
                        projectID: projectID,
                        sessionID: isProjectRule ? nil : sessionID,
                        subject: .networkDomain(domain),
                        resolution: resolution
                    )
                )
            },
            resolveEscalation: { request in
                await bridge.resolveCommandEscalation(request)
            },
            persistAllowedDomain: { domain, projectID, sessionID in
                await Self.persistDomainConcurrently(
                    domain,
                    projectID: projectID,
                    sessionID: sessionID,
                    policyService: policyService,
                    catalog: catalog
                )
            }
        )
        return EgressPolicyCoordinator(
            egressProxyService: egressProxyService,
            projectConfigStore: projectConfigStore,
            hooks: hooks
        )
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
