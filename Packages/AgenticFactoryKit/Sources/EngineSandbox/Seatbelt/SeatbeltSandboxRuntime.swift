// ABOUTME: EngineSandbox/Seatbelt/SeatbeltSandboxRuntime.swift
// ROLE: Реализация OpenSandbox-совместимого порта SandboxRuntimePort для Tier 1 (macOS Seatbelt) поверх SandboxProcessRunner.
// BOUNDARIES: nonisolated; запрещены импорты UI/Virtualization и дублирование логики запуска процессов из SandboxProcessRunner.
// CONTEXT: Управляет жизненным циклом Seatbelt-сессий по доменному контракту SandboxRuntimePort наряду с AppleContainerSandboxRuntime.

package import Domain
import Foundation

/// Акторная реализация Tier 1 песочницы (`Seatbelt`) по унифицированному контракту `SandboxRuntimePort`.
package actor SeatbeltSandboxRuntime: SandboxRuntimePort {
    private struct ActiveSession: Sendable {
        let request: SandboxSessionCreateRequest
    }

    private let processRunner: SandboxProcessRunner
    private var sessions: [SandboxSessionID: ActiveSession] = [:]

    package init(processRunner: SandboxProcessRunner = SandboxProcessRunner()) {
        self.processRunner = processRunner
    }

    package func runtimeStatus() async -> SandboxRuntimeHealthSnapshot {
        await Task.yield()
        let isSeatbeltAvailable = !processRunner.useSeatbeltWrapper
            || FileManager.default.isExecutableFile(atPath: SandboxTokens.sandboxExecBinaryPath)
        return SandboxRuntimeHealthSnapshot(
            tier: .seatbeltProcess,
            isAvailable: isSeatbeltAvailable,
            imageStatus: nil,
            activeSessionCount: sessions.count,
            detailMessage: isSeatbeltAvailable
                ? "Seatbelt sandbox-exec ready"
                : "Missing \(SandboxTokens.sandboxExecBinaryPath)"
        )
    }

    package func createSession(
        _ request: SandboxSessionCreateRequest
    ) async throws(SandboxExecutionError) -> SandboxSessionHandle {
        await Task.yield()
        let canonicalRoot = request.workspaceAuthority.rootDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let handle = SandboxSessionHandle(
            sessionID: request.sessionID,
            tier: .seatbeltProcess,
            workspaceRootPath: canonicalRoot,
            isReadOnlyWorkspace: request.isReadOnlyWorkspace
        )
        sessions[request.sessionID] = ActiveSession(request: request)
        return handle
    }

    package func execute(
        _ request: SandboxExecRequest
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        guard let session = sessions[request.sessionID] else {
            throw .processLaunchFailed(reason: "Seatbelt session \(request.sessionID) is not active.")
        }
        let authority = session.request.workspaceAuthority
        return try await processRunner.execute(
            command: request.commandSpec,
            authority: authority,
            options: SandboxProcessRunner.ExecutionOptions(
                resourceQuota: request.resourceQuota,
                egressProxyEndpoint: session.request.egressProxyEndpoint,
                additionalEnvironment: session.request.zeroSecretEnvironment,
                zeroSecretGatewayPort: session.request.zeroSecretGatewayPort
            )
        )
    }

    // swiftlint:disable:next async_without_await
    package func destroySession(sessionID: SandboxSessionID) async {
        sessions.removeValue(forKey: sessionID)
    }
}
