// ABOUTME: EngineSandbox/MicroVM/AppleContainerSandboxRuntime.swift
// ROLE: Реализация Tier 2 (OCI Micro-VM) порта SandboxRuntimePort поверх встроенного Apple Containerization (ContainerManager + LinuxContainer).
// BOUNDARIES: nonisolated; строгий fail-closed при неготовности образа или гипервизора; запрещён тихий откат в Seatbelt и внешний CLI.
// CONTEXT: Исполняет команды в аппаратно изолированной Linux Micro-VM через WarmMicroVMContainerPool и OCIImageManager по маршруту SandboxTierRouter.

package import Domain
package import Foundation

/// Запрос на выполнение одной команды внутри тёплой OCI Micro-VM.
package struct MicroVMExecutionContext: Sendable {
    package let chatSessionID: UUID
    package let imageReference: String
    package let workspaceRootPath: String
    package let isReadOnlyWorkspace: Bool
    package let zeroSecretEnvironment: [String: String]
    package let commandSpec: SandboxCommandSpec
    package let resourceQuota: SandboxResourceQuota
    package let effectiveTimeoutSeconds: Int
}

/// Абстракция исполнения команды внутри Micro-VM для изоляции `Containerization` и детерминированного тестирования.
package protocol MicroVMCommandExecuting: Sendable {
    func executeCommand(
        _ context: MicroVMExecutionContext,
        imageManager: OCIImageManager
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult

    func evictSession(chatSessionID: UUID) async

    func shutdownAll() async
}

package extension MicroVMCommandExecuting {
    func evictSession(chatSessionID _: UUID) async {
        await Task.yield()
    }

    func shutdownAll() async {
        await Task.yield()
    }
}

/// Штатный in-process исполнитель команд поверх пула тёплых контейнеров `WarmMicroVMContainerPool`.
package struct NativeContainerizationExecutor: MicroVMCommandExecuting, Sendable {
    private let pool: WarmMicroVMContainerPool

    package init(pool: WarmMicroVMContainerPool = WarmMicroVMContainerPool()) {
        self.pool = pool
    }

    package func executeCommand(
        _ context: MicroVMExecutionContext,
        imageManager: OCIImageManager
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await pool.executeCommand(context, imageManager: imageManager)
    }

    package func evictSession(chatSessionID: UUID) async {
        await pool.evictSession(chatSessionID: chatSessionID)
    }

    package func shutdownAll() async {
        await pool.shutdownAll()
    }
}

/// Акторная реализация Tier 2 песочницы (`OCI Micro-VM`) по контракту `SandboxRuntimePort`.
package actor AppleContainerSandboxRuntime: SandboxRuntimePort {
    private struct ActiveContainerSession: Sendable {
        let chatSessionID: UUID
        let imageReference: String
        let workspaceRootPath: String
        let isReadOnlyWorkspace: Bool
        let zeroSecretEnvironment: [String: String]
    }

    private let imageManager: OCIImageManager
    private let executor: any MicroVMCommandExecuting
    private let auditLogger: any SecurityAuditLogging?
    private var sessions: [SandboxSessionID: ActiveContainerSession] = [:]

    package init(
        imageManager: OCIImageManager = .shared,
        executor: any MicroVMCommandExecuting = NativeContainerizationExecutor(),
        auditLogger: any SecurityAuditLogging? = SecurityAuditLedgerStore.shared
    ) {
        self.imageManager = imageManager
        self.executor = executor
        self.auditLogger = auditLogger
    }

    package func createSession(
        _ request: SandboxSessionCreateRequest
    ) async throws(SandboxExecutionError) -> SandboxSessionHandle {
        let imageReference = request.ociImageReference ?? SandboxTokens.ociDefaultImageReference
        let imageStatus = await imageManager.inspectStatus(reference: imageReference)
        guard imageStatus.isReady else {
            let reason = Self.statusDetail(for: imageStatus)
            await recordAudit(
                sessionID: request.sessionID,
                kind: .microVMFailClosed,
                summary: "Micro-VM fail-closed: \(reason)",
                target: imageReference
            )
            throw .microVMRuntimeUnavailable(reason: reason)
        }

        let canonicalRoot = request.workspaceAuthority.rootDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path

        sessions[request.sessionID] = ActiveContainerSession(
            chatSessionID: request.workspaceAuthority.sessionID,
            imageReference: imageReference,
            workspaceRootPath: canonicalRoot,
            isReadOnlyWorkspace: request.isReadOnlyWorkspace,
            zeroSecretEnvironment: request.zeroSecretEnvironment
        )

        return SandboxSessionHandle(
            sessionID: request.sessionID,
            tier: .microVMContainer,
            workspaceRootPath: canonicalRoot,
            isReadOnlyWorkspace: request.isReadOnlyWorkspace
        )
    }

    package func execute(
        _ request: SandboxExecRequest
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        guard let session = sessions[request.sessionID] else {
            throw .microVMRuntimeUnavailable(reason: "Micro-VM session \(request.sessionID) is not active.")
        }

        let timeoutSeconds = max(
            SandboxSecurityTokens.minTimeoutSeconds,
            (request.commandSpec.timeoutMilliseconds + SandboxSecurityTokens.millisecondsPerSecond - 1)
                / SandboxSecurityTokens.millisecondsPerSecond
        )
        let effectiveTimeout = min(timeoutSeconds, request.resourceQuota.commandTimeoutSeconds)

        let context = MicroVMExecutionContext(
            chatSessionID: session.chatSessionID,
            imageReference: session.imageReference,
            workspaceRootPath: session.workspaceRootPath,
            isReadOnlyWorkspace: session.isReadOnlyWorkspace,
            zeroSecretEnvironment: session.zeroSecretEnvironment,
            commandSpec: request.commandSpec,
            resourceQuota: request.resourceQuota,
            effectiveTimeoutSeconds: effectiveTimeout
        )

        do {
            let result = try await executor.executeCommand(context, imageManager: imageManager)
            if result.wasOutputTruncated {
                await recordAudit(
                    sessionID: request.sessionID,
                    kind: .quotaExceeded,
                    summary: "Micro-VM output truncated at \(request.resourceQuota.maxOutputBytes) bytes.",
                    target: request.commandSpec.executablePath
                )
            }
            return result
        } catch {
            if case .timedOut = error {
                await recordAudit(
                    sessionID: request.sessionID,
                    kind: .quotaExceeded,
                    summary: "Micro-VM command timed out; timed-out process terminated.",
                    target: request.commandSpec.executablePath
                )
            }
            throw error
        }
    }

    package func destroySession(sessionID: SandboxSessionID) async {
        await Task.yield()
        sessions.removeValue(forKey: sessionID)
    }

    /// Точечно останавливает и удаляет тёплую Micro-VM конкретного чата (при удалении сессии).
    package func evictSession(chatSessionID: UUID) async {
        await executor.evictSession(chatSessionID: chatSessionID)
    }

    /// Останавливает и удаляет все тёплые контейнеры Micro-VM (вызывается при выходе из приложения).
    package func shutdownAll() async {
        sessions.removeAll()
        await executor.shutdownAll()
    }

    private func recordAudit(
        sessionID: UUID,
        kind: SecurityAuditEventKind,
        summary: String,
        target: String
    ) async {
        guard let auditLogger else { return }
        await auditLogger.record(
            SecurityAuditEvent(
                sessionID: sessionID,
                kind: kind,
                summary: summary,
                target: target,
                tier: .microVMContainer
            )
        )
    }

    private static func statusDetail(for status: OCIImageStatusSnapshot) -> String {
        switch status {
        case .notInstalled:
            "OCI image is not installed."
        case let .pulling(progress):
            "Pulling OCI image (\(Int(progress * 100))%)."
        case let .ready(reference, _, _):
            "OCI micro-VM ready (\(reference))."
        case let .unavailable(reason):
            reason
        case let .failed(message):
            message
        }
    }
}
