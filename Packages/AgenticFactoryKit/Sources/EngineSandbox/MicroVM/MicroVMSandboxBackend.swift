// ABOUTME: EngineSandbox/MicroVM/MicroVMSandboxBackend.swift
// ROLE: Fail-closed адаптер исполнения команд второго контура песочницы (Tier 2: Micro-VM) поверх MicroVMImageStore и MicroVMStandbyPool.
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI и неявный откат в Seatbelt при отсутствии локального образа Micro-VM.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
import Foundation

/// Исполнитель второго контура изоляции (`SandboxTier.microVMContainer`), соблюдающий инвариант **fail-closed**:
/// при отсутствии верифицированного локального образа в `MicroVMImageStore` немедленно выбрасывает `.microVMRuntimeUnavailable`.
package struct MicroVMSandboxBackend: SandboxExecuting, Sendable {
    package static let runtimeUnavailableReason = "Micro-VM OCI container image is not attached on this host."

    package let imageStore: any MicroVMImageStoring
    package let standbyPool: any MicroVMStandbyPooling
    package let environmentBuilder: CleanEnvironmentBuilder
    package let egressProxyEndpoint: SandboxEgressProxyEndpoint?

    package init(
        imageStore: any MicroVMImageStoring = MicroVMImageStore.shared,
        standbyPool: any MicroVMStandbyPooling = MicroVMStandbyPool.shared,
        environmentBuilder: CleanEnvironmentBuilder = CleanEnvironmentBuilder(),
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil
    ) {
        self.imageStore = imageStore
        self.standbyPool = standbyPool
        self.environmentBuilder = environmentBuilder
        self.egressProxyEndpoint = egressProxyEndpoint
    }

    package func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await execute(
            command: command,
            authority: authority,
            egressProxyEndpoint: egressProxyEndpoint
        )
    }

    package func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint overrideProxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        let outcome = try await executeWithOverlay(
            command: command,
            authority: authority,
            egressProxyEndpoint: overrideProxyEndpoint,
            preserveUpperSnapshot: false
        )
        return outcome.executionResult
    }

    /// Выполняет команду в прогретой `Micro-VM` и при `preserveUpperSnapshot == true` возвращает снимок `upperDir` для расчёта дельты.
    package func executeWithOverlay(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint overrideProxyEndpoint: SandboxEgressProxyEndpoint? = nil,
        preserveUpperSnapshot: Bool = false
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        let status = await imageStore.currentStatus()
        guard case .ready = status,
              let installedImage = await imageStore.installedImage() else {
            let unavailableMessage: String
            if case let .failed(message) = status, !message.isEmpty {
                unavailableMessage = message
            } else {
                unavailableMessage = Self.runtimeUnavailableReason
            }
            throw .microVMRuntimeUnavailable(reason: unavailableMessage)
        }

        guard !command.executablePath.isEmpty,
              command.executablePath.hasPrefix(SandboxTokens.pathSeparator) else {
            throw .executableNotFound(path: command.executablePath)
        }

        let canonicalRootPath = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        let canonicalWorkDirPath = command.workingDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        guard SandboxTokens.isSubpath(canonicalWorkDirPath, withinRoot: canonicalRootPath) else {
            throw .pathOutsideBoundary(path: command.workingDirectoryPath, rootPath: canonicalRootPath)
        }

        let effectiveProxyEndpoint = overrideProxyEndpoint ?? egressProxyEndpoint
        let sessionTempURL = try CleanEnvironmentBuilder.prepareSessionTempDirectory(for: authority)
        let guestEnvironment = environmentBuilder.buildEnvironment(
            for: authority,
            sessionTempDirectoryURL: sessionTempURL,
            additionalEnvironment: command.additionalEnvironment,
            egressProxyEndpoint: effectiveProxyEndpoint
        )

        return try await standbyPool.execute(
            command: command,
            authority: authority,
            installedImage: installedImage,
            environment: guestEnvironment,
            preserveUpperSnapshot: preserveUpperSnapshot
        )
    }
}
