// ABOUTME: PresentationState/SettingsStore+ZeroTrustSandbox.swift
// ROLE: Расширение SettingsStore для управления OCI Micro-VM, квотами ресурсов, Zero-Secret и политикой браузера/Egress.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; все операции ввода-вывода делегируются через SettingsActionPort.
// CONTEXT: Расширяет SettingsStore реактивным состоянием конфигурации виртуализации, квот и аудита Zero-Trust.

package import Domain
import Foundation

package extension SettingsStore {
    // MARK: - OCI Micro-VM

    /// Обновляет статус OCI-образа и привязок Zero-Secret из хостового рантайма.
    func refreshOCIImageStatus() async {
        ociImageStatus = await port.loadOCIImageStatus()
        await downgradeRoutingPolicyIfMicroVMUnavailable()
    }

    /// Обновляет read-only список сервисных маршрутов Zero-Secret Gateway.
    func refreshZeroSecretBindings() async {
        zeroSecretBindings = await port.loadZeroSecretBindings()
    }

    /// Загружает OCI-образ для Tier 2 Micro-VM с потоковым обновлением прогресса.
    func pullOCIImage() async {
        guard !isOCIOperationInFlight else { return }
        isOCIOperationInFlight = true
        lastErrorMessage = nil
        ociImageStatus = .pulling(progress: 0)
        defer { isOCIOperationInFlight = false }

        do {
            let finalStatus = try await port.pullOCIImage { [weak self] progress in
                guard let self, isOCIOperationInFlight else { return }
                let clamped = min(max(progress, 0), 1)
                ociImageStatus = .pulling(progress: clamped)
            }
            ociImageStatus = finalStatus
        } catch {
            let message = formatError(error)
            ociImageStatus = .failed(message: message)
            lastErrorMessage = message
        }
    }

    /// Удаляет локальный OCI-образ для Tier 2 Micro-VM.
    func removeOCIImage() async {
        guard !isOCIOperationInFlight else { return }
        isOCIOperationInFlight = true
        lastErrorMessage = nil
        defer { isOCIOperationInFlight = false }

        do {
            ociImageStatus = try await port.removeOCIImage()
            await downgradeRoutingPolicyIfMicroVMUnavailable()
        } catch {
            let message = formatError(error)
            ociImageStatus = .failed(message: message)
            lastErrorMessage = message
        }
    }

    private func downgradeRoutingPolicyIfMicroVMUnavailable() async {
        guard !ociImageStatus.isReady, sandboxRoutingPolicy == .preferMicroVM else { return }
        await setSandboxRoutingPolicy(.autoHybrid)
    }

    // MARK: - Квоты ресурсов песочницы

    /// Сохраняет квоты ресурсов с автоматическим приведением к безопасным границам.
    func setSandboxResourceQuota(_ quota: SandboxResourceQuota) async {
        let clamped = quota.clamped()
        guard sandboxResourceQuota != clamped else { return }
        let previous = sandboxResourceQuota
        sandboxResourceQuota = clamped
        await persistOrRollback(restore: { self.sandboxResourceQuota = previous }) {
            try await self.port.saveSandboxResourceQuota(clamped)
        }
    }

    // MARK: - Egress и политика браузера [SA-4]

    /// Отзывает ранее разрешённый исходящий Egress-домен проекта.
    func revokeEgressDomain(_ domain: String) async {
        let normalized = LocalPermissionTokens.normalizeDomain(domain)
        guard !normalized.isEmpty, projectSecurityPolicy.allowedEgressDomains.contains(normalized) else { return }
        let previous = projectSecurityPolicy
        projectSecurityPolicy.allowedEgressDomains.removeAll { $0 == normalized }
        await persistOrRollback(restore: { self.projectSecurityPolicy = previous }) {
            try await self.port.revokeEgressDomain(normalized)
        }
    }

    /// Обновляет списки разрешённых/заблокированных доменов и политику загрузок `[SA-4]` браузера.
    func setBrowserPolicy(
        allowedDomains: [String],
        blockedDomains: [String],
        downloadPolicy: BrowserDownloadPolicy
    ) async {
        let updated = ProjectSecurityPolicy(
            allowedEgressDomains: projectSecurityPolicy.allowedEgressDomains,
            browserAllowedDomains: allowedDomains,
            browserBlockedDomains: blockedDomains,
            browserDownloadPolicy: downloadPolicy
        )
        guard projectSecurityPolicy != updated else { return }
        let previous = projectSecurityPolicy
        projectSecurityPolicy = updated
        await persistOrRollback(restore: { self.projectSecurityPolicy = previous }) {
            try await self.port.saveProjectSecurityPolicy(updated)
        }
    }
}
