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
        Task { [coordinator = egressPolicyCoordinator] in
            await coordinator.bindSessionDomainAuthorization()
        }
    }

    /// Проверяет и при необходимости интерактивно подтверждает исходящий домен через `EgressPolicyCoordinator`.
    package func authorizeEgressDomain(
        _ rawDomain: String,
        port: UInt16,
        sessionID: UUID? = nil
    ) async -> Bool {
        await egressPolicyCoordinator.authorizeEgressDomain(
            rawDomain,
            port: port,
            sessionID: sessionID
        )
    }

    static func makeEgressPolicyCoordinator(
        ws: WorkspaceServicesBundle,
        exec: RuntimeExecutionBundle,
        bridge: RuntimeEscalationBridge
    ) -> EgressPolicyCoordinator {
        let policyService = exec.sandboxPolicyService
        let catalog = exec.catalogService
        let eventStore = ws.sessionEventStore
        let hooks = EgressPolicyHooks(
            resolveManifest: { sessionID in
                try? await eventStore.loadManifest(sessionID: sessionID)
            },
            cachedDomainResolution: { domain, projectID, sessionID in
                let resolution = policyService.matchingPermissionResolution(
                    for: .networkDomain(domain),
                    projectID: projectID,
                    sessionID: sessionID
                )
                return resolution == .approveOnce ? nil : resolution
            },
            recordDomainResolution: { resolution, domain, projectID, sessionID in
                guard resolution != .approveOnce else { return }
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
            egressProxyService: ws.egressProxyService,
            projectConfigStore: ws.projectConfigStore,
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
