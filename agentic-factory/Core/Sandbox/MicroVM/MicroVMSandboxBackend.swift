//
//  MicroVMSandboxBackend.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/MicroVM
//  Fail-closed адаптер исполнения команд второго контура песочницы (`Tier 2: Micro-VM`) поверх `MicroVMImageStore` и `MicroVMStandbyPool` с инъекцией стерильного окружения `CleanEnvironmentBuilder` и `SandboxEgressProxyEndpoint` (AC-4 / Swift 6 Sendable / Typed Throws)
//

import Foundation

// MARK: - Fail-Closed исполнитель второго контура изоляции (Tier 2: Micro-VM)

/// Исполнитель второго контура изоляции (`SandboxTier.microVMContainer`), соблюдающий строгий инвариант **fail-closed**:
/// при отсутствии верифицированного локального образа в `MicroVMImageStore` немедленно выбрасывает `.microVMRuntimeUnavailable` (`AC-4`).
nonisolated public struct MicroVMSandboxBackend: SandboxExecuting, Sendable {
    /// Каноническое сообщение об отсутствии подключённого локального образа `Micro-VM` для обратной совместимости контрактов.
    public static let runtimeUnavailableReason = "Micro-VM OCI container image is not attached on this host."

    public let imageStore: any MicroVMImageStoring
    public let standbyPool: any MicroVMStandbyPooling
    public let environmentBuilder: CleanEnvironmentBuilder
    public let egressProxyEndpoint: SandboxEgressProxyEndpoint?

    /// Создаёт `MicroVMSandboxBackend` с дефолтными акторами `MicroVMImageStore.shared` и `MicroVMStandbyPool.shared` без обязательных параметров (`AC-4`).
    public init(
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

    /// Выполняет команду внутри `Micro-VM` согласно контракту `SandboxExecuting` (`AC-4`).
    public func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await execute(
            command: command,
            authority: authority,
            egressProxyEndpoint: egressProxyEndpoint
        )
    }

    /// Выполняет команду внутри `Micro-VM` с возможностью переопределения `SandboxEgressProxyEndpoint` на время вызова (`AC-2`, `AC-4`).
    public func execute(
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

    /// Выполняет команду в прогретой `Micro-VM` и при `preserveUpperSnapshot == true` возвращает снимок `upperDir` для расчёта дельты (`AC-2`, `AC-4`).
    public func executeWithOverlay(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint overrideProxyEndpoint: SandboxEgressProxyEndpoint? = nil,
        preserveUpperSnapshot: Bool = false
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        let status = await imageStore.currentStatus()
        guard case .ready = status,
              let installedImage = await imageStore.installedImage() else {
            let unavailableMessage: String
            if case .failed(let message) = status, !message.isEmpty {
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
        let sessionTempURL = try prepareSessionTempDirectory(for: authority)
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

    private func prepareSessionTempDirectory(for authority: WorkspaceAuthority) throws(SandboxExecutionError) -> URL {
        let baseTempURL = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        let sessionTempURL = baseTempURL.appendingPathComponent(
            "\(SandboxTokens.tempDirectoryPrefix)\(authority.sessionID.uuidString)",
            isDirectory: true
        )
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: sessionTempURL)
            return sessionTempURL.resolvingSymlinksInPath().standardizedFileURL
        } catch {
            throw .scratchDirectoryCreationFailed(reason: error.localizedDescription)
        }
    }
}
