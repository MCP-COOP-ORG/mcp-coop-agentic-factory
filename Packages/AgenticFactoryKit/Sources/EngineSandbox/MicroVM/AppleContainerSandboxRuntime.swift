// ABOUTME: EngineSandbox/MicroVM/AppleContainerSandboxRuntime.swift
// ROLE: Реализация Tier 2 (OCI Micro-VM) порта SandboxRuntimePort поверх Apple Containerization / apple/container CLI.
// BOUNDARIES: Строгий fail-closed при неготовности образа или гипервизора; запрещён тихий откат в Seatbelt.
// CONTEXT: Модуль EngineSandbox (MicroVM) пакета AgenticFactoryKit.

package import Domain
import Foundation

/// Акторная реализация Tier 2 песочницы (`OCI Micro-VM`) по контракту `SandboxRuntimePort`.
package actor AppleContainerSandboxRuntime: SandboxRuntimePort {
    private enum ContainerTokens {
        static let runSubcommand = "run"
        static let execSubcommand = "exec"
        static let removeSubcommand = "rm"
        static let forceFlag = "-f"
        static let detachedFlag = "-d"
        static let nameFlag = "--name"
        static let cpusFlag = "--cpus"
        static let memoryFlag = "--memory"
        static let memorySuffix = "m"
        static let volumeFlag = "--volume"
        static let envFlag = "--env"
        static let workdirFlag = "-w"
        static let readOnlyMountSuffix = ":ro"
        static let sleepCommand = "sleep"
        static let sleepInfinityArg = "infinity"
    }

    private struct ActiveContainerSession: Sendable {
        let containerName: String
    }

    private let imageManager: OCIImageManager
    private let cliRunner: any OCIContainerCLIRunning
    private let auditLogger: any SecurityAuditLogging?
    private var sessions: [SandboxSessionID: ActiveContainerSession] = [:]

    package init(
        imageManager: OCIImageManager = .shared,
        cliRunner: any OCIContainerCLIRunning = SystemOCIContainerCLIRunner(),
        auditLogger: any SecurityAuditLogging? = SecurityAuditLedgerStore.shared
    ) {
        self.imageManager = imageManager
        self.cliRunner = cliRunner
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
        let containerName = "\(SandboxTokens.ociSessionContainerPrefix)\(request.sessionID.uuidString.lowercased())"
        let arguments = buildRunArguments(
            containerName: containerName,
            workspacePath: canonicalRoot,
            imageReference: imageReference,
            request: request
        )

        let result = try await cliRunner.run(
            arguments: arguments,
            timeoutSeconds: request.resourceQuota.commandTimeoutSeconds,
            maxOutputBytes: request.resourceQuota.maxOutputBytes
        )
        guard result.exitCode == 0 else {
            let message = result.stderrUTF8.isEmpty ? "Failed to start OCI micro-VM container." : result.stderrUTF8
            await recordAudit(
                sessionID: request.sessionID,
                kind: .microVMFailClosed,
                summary: "Micro-VM container start failed: \(message)",
                target: containerName
            )
            throw .microVMRuntimeUnavailable(reason: message)
        }

        let handle = SandboxSessionHandle(
            sessionID: request.sessionID,
            tier: .microVMContainer,
            workspaceRootPath: canonicalRoot,
            isReadOnlyWorkspace: request.isReadOnlyWorkspace
        )
        sessions[request.sessionID] = ActiveContainerSession(
            containerName: containerName
        )
        return handle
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
        var arguments = [
            ContainerTokens.execSubcommand,
            ContainerTokens.workdirFlag,
            SandboxTokens.ociGuestWorkspaceMountPath,
            session.containerName,
            request.commandSpec.executablePath
        ]
        arguments.append(contentsOf: request.commandSpec.arguments)

        do {
            let result = try await cliRunner.run(
                arguments: arguments,
                timeoutSeconds: effectiveTimeout,
                maxOutputBytes: request.resourceQuota.maxOutputBytes
            )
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
                    summary: "Micro-VM command timed out; destroying ephemeral container.",
                    target: request.commandSpec.executablePath
                )
                await destroySession(sessionID: request.sessionID)
            }
            throw error
        }
    }

    package func destroySession(sessionID: SandboxSessionID) async {
        guard let session = sessions.removeValue(forKey: sessionID) else { return }
        let runner = cliRunner
        let containerName = session.containerName
        if #available(macOS 27.0, *) {
            await withTaskCancellationShield {
                await Self.forceRemoveContainer(named: containerName, using: runner)
            }
        } else {
            await Task.detached {
                await Self.forceRemoveContainer(named: containerName, using: runner)
            }.value
        }
    }

    private static func forceRemoveContainer(
        named containerName: String,
        using runner: any OCIContainerCLIRunning
    ) async {
        _ = try? await runner.run(
            arguments: [ContainerTokens.removeSubcommand, ContainerTokens.forceFlag, containerName],
            timeoutSeconds: SandboxSecurityTokens.minTimeoutSeconds,
            maxOutputBytes: SandboxSecurityTokens.minOutputBytes
        )
    }

    private func buildRunArguments(
        containerName: String,
        workspacePath: String,
        imageReference: String,
        request: SandboxSessionCreateRequest
    ) -> [String] {
        let mountSpec = request.isReadOnlyWorkspace
            ? "\(workspacePath):\(SandboxTokens.ociGuestWorkspaceMountPath)\(ContainerTokens.readOnlyMountSuffix)"
            : "\(workspacePath):\(SandboxTokens.ociGuestWorkspaceMountPath)"

        var args = [
            ContainerTokens.runSubcommand,
            ContainerTokens.detachedFlag,
            ContainerTokens.nameFlag, containerName,
            ContainerTokens.cpusFlag, String(request.resourceQuota.maxCPUCount),
            ContainerTokens.memoryFlag, "\(request.resourceQuota.maxMemoryMB)\(ContainerTokens.memorySuffix)",
            ContainerTokens.volumeFlag, mountSpec
        ]
        for (key, value) in request.zeroSecretEnvironment.sorted(by: { $0.key < $1.key }) {
            args.append(contentsOf: [ContainerTokens.envFlag, "\(key)=\(value)"])
        }
        args.append(contentsOf: [
            imageReference,
            ContainerTokens.sleepCommand,
            ContainerTokens.sleepInfinityArg
        ])
        return args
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
