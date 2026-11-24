// ABOUTME: EngineSandbox/MicroVM/AppleContainerSandboxRuntime.swift
// ROLE: Реализация Tier 2 (OCI Micro-VM) порта SandboxRuntimePort поверх встроенного Apple Containerization (ContainerManager + LinuxContainer).
// BOUNDARIES: Строгий fail-closed при неготовности образа или гипервизора; запрещён тихий откат в Seatbelt и использование внешнего CLI.
// CONTEXT: Модуль EngineSandbox (MicroVM) пакета AgenticFactoryKit.

package import Domain
package import Foundation
internal import Containerization
internal import Synchronization

/// Запрос на выполнение одной команды внутри эфемерной OCI Micro-VM.
package struct MicroVMExecutionContext: Sendable {
    package let containerID: String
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
}

/// Штатный in-process исполнитель команд поверх `Containerization.ContainerManager` и `LinuxContainer`.
package struct NativeContainerizationExecutor: MicroVMCommandExecuting, Sendable {
    private enum ByteUnits {
        static let bytesPerMiB: UInt64 = 1_048_576
        static let bytesPerGiB: UInt64 = 1_073_741_824
    }

    package init() {}

    package func executeCommand(
        _ context: MicroVMExecutionContext,
        imageManager: OCIImageManager
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        guard let kernelURL = await imageManager.resolveInstalledKernelURL() else {
            throw .microVMRuntimeUnavailable(reason: "Linux kernel is not installed.")
        }
        let initfsReference = await imageManager.resolvedInitfsReference()
        let imageStore: ImageStore
        do {
            imageStore = try await imageManager.resolveNativeImageStore()
        } catch let error as SandboxExecutionError {
            throw error
        } catch {
            throw .microVMRuntimeUnavailable(reason: error.localizedDescription)
        }

        return try await runInContainer(
            context: context,
            kernelURL: kernelURL,
            initfsReference: initfsReference,
            imageStore: imageStore
        )
    }

    private func runInContainer(
        context: MicroVMExecutionContext,
        kernelURL: URL,
        initfsReference: String,
        imageStore: ImageStore
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        let stdoutWriter = BoundedMemoryWriter(maxBytes: context.resourceQuota.maxOutputBytes)
        let stderrWriter = BoundedMemoryWriter(maxBytes: context.resourceQuota.maxOutputBytes)

        var manager: ContainerManager
        let container: LinuxContainer
        do {
            let kernel = Kernel(path: kernelURL, platform: .linuxArm)
            manager = try await ContainerManager(
                kernel: kernel,
                initfsReference: initfsReference,
                imageStore: imageStore,
                network: nil
            )
            container = try await createLinuxContainer(
                manager: &manager,
                context: context,
                stdoutWriter: stdoutWriter,
                stderrWriter: stderrWriter
            )
        } catch let error as SandboxExecutionError {
            throw error
        } catch {
            throw .microVMRuntimeUnavailable(reason: error.localizedDescription)
        }

        return try await startAndAwaitContainer(
            container: container,
            manager: manager,
            context: context,
            stdoutWriter: stdoutWriter,
            stderrWriter: stderrWriter
        )
    }

    private func createLinuxContainer(
        manager: inout ContainerManager,
        context: MicroVMExecutionContext,
        stdoutWriter: BoundedMemoryWriter,
        stderrWriter: BoundedMemoryWriter
    ) async throws -> LinuxContainer {
        let totalMemoryMB = context.resourceQuota.maxMemoryMB + SandboxTokens.ociVMGuestMemoryOverheadMB
        let vmResources = VMResources(
            cpus: context.resourceQuota.maxCPUCount,
            memoryInBytes: UInt64(totalMemoryMB) * ByteUnits.bytesPerMiB
        )
        let mountOptions = context.isReadOnlyWorkspace ? ["ro"] : []
        let workspaceMount = Mount.share(
            source: context.workspaceRootPath,
            destination: SandboxTokens.ociGuestWorkspaceMountPath,
            options: mountOptions
        )
        let envStrings = buildGuestEnvironment(context: context)

        return try await manager.create(
            context.containerID,
            reference: context.imageReference,
            rootfsSizeInBytes: SandboxTokens.ociDefaultRootfsSizeGiB * ByteUnits.bytesPerGiB,
            readOnly: false,
            networking: false,
            vm: vmResources
        ) { config in
            config.cpus = context.resourceQuota.maxCPUCount
            config.memoryInBytes = UInt64(context.resourceQuota.maxMemoryMB) * ByteUnits.bytesPerMiB
            config.mounts.append(workspaceMount)
            config.process.arguments = [context.commandSpec.executablePath] + context.commandSpec.arguments
            config.process.workingDirectory = SandboxTokens.ociGuestWorkspaceMountPath
            config.process.environmentVariables = envStrings
            config.process.stdout = stdoutWriter
            config.process.stderr = stderrWriter
        }
    }

    private func startAndAwaitContainer(
        container: LinuxContainer,
        manager: ContainerManager,
        context: MicroVMExecutionContext,
        stdoutWriter: BoundedMemoryWriter,
        stderrWriter: BoundedMemoryWriter
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        do {
            try await container.create()
            try await container.start()
            let exitStatus = try await waitWithTimeout(
                container: container,
                timeoutSeconds: context.effectiveTimeoutSeconds
            )
            await cleanupContainer(container: container, manager: manager, containerID: context.containerID)
            let stdoutSnapshot = stdoutWriter.snapshot()
            let stderrSnapshot = stderrWriter.snapshot()
            return SandboxExecutionResult(
                exitCode: exitStatus.exitCode,
                stdout: stdoutSnapshot.data,
                stderr: stderrSnapshot.data,
                wasOutputTruncated: stdoutSnapshot.wasTruncated || stderrSnapshot.wasTruncated
            )
        } catch let error as SandboxExecutionError {
            await cleanupContainer(container: container, manager: manager, containerID: context.containerID)
            throw error
        } catch {
            await cleanupContainer(container: container, manager: manager, containerID: context.containerID)
            throw .microVMRuntimeUnavailable(reason: error.localizedDescription)
        }
    }

    private func waitWithTimeout(
        container: LinuxContainer,
        timeoutSeconds: Int
    ) async throws(SandboxExecutionError) -> ExitStatus {
        do {
            return try await withThrowingTaskGroup(of: ExitStatus.self) { group in
                group.addTask {
                    try await container.wait()
                }
                group.addTask {
                    try await Task.sleep(for: .seconds(timeoutSeconds))
                    throw SandboxExecutionError.timedOut(
                        milliseconds: timeoutSeconds * SandboxSecurityTokens.millisecondsPerSecond
                    )
                }
                guard let result = try await group.next() else {
                    throw SandboxExecutionError.microVMRuntimeUnavailable(reason: "Container wait ended unexpectedly.")
                }
                group.cancelAll()
                return result
            }
        } catch let error as SandboxExecutionError {
            throw error
        } catch {
            throw .microVMRuntimeUnavailable(reason: error.localizedDescription)
        }
    }

    private func cleanupContainer(
        container: LinuxContainer,
        manager: ContainerManager,
        containerID: String
    ) async {
        let performCleanup: @Sendable () async -> Void = {
            try? await container.stop()
            var mutableManager = manager
            try? mutableManager.delete(containerID)
        }
        if #available(macOS 27.0, *) {
            await withTaskCancellationShield {
                await performCleanup()
            }
        } else {
            await Task.detached {
                await performCleanup()
            }.value
        }
    }

    private func buildGuestEnvironment(context: MicroVMExecutionContext) -> [String] {
        var merged: [String: String] = [:]
        for (key, value) in context.commandSpec.additionalEnvironment
            where CleanEnvironmentBuilder.isAllowedAdditionalEnvironmentKey(key) {
            merged[key] = value
        }
        for (key, value) in context.zeroSecretEnvironment {
            merged[key] = value
        }
        if merged["PATH"] == nil {
            merged["PATH"] = LinuxProcessConfiguration.defaultPath
        }
        return merged.sorted(by: { $0.key < $1.key }).map { "\($0.key)=\($0.value)" }
    }
}

private final class BoundedMemoryWriter: Writer, Sendable {
    private struct BufferState: Sendable {
        var data = Data()
        var wasTruncated = false
    }

    private let maxBytes: Int
    private let state = Mutex(BufferState())

    init(maxBytes: Int) {
        self.maxBytes = max(0, maxBytes)
    }

    func write(_ chunk: Data) throws {
        state.withLock { current in
            let remaining = maxBytes - current.data.count
            guard remaining > 0 else {
                current.wasTruncated = true
                return
            }
            if chunk.count <= remaining {
                current.data.append(chunk)
            } else {
                current.data.append(chunk.prefix(remaining))
                current.wasTruncated = true
            }
        }
    }

    func close() throws {}

    func snapshot() -> (data: Data, wasTruncated: Bool) {
        state.withLock { ($0.data, $0.wasTruncated) }
    }
}

/// Акторная реализация Tier 2 песочницы (`OCI Micro-VM`) по контракту `SandboxRuntimePort`.
package actor AppleContainerSandboxRuntime: SandboxRuntimePort {
    private struct ActiveContainerSession: Sendable {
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
        let containerID = "\(SandboxTokens.ociSessionContainerPrefix)\(UUID().uuidString.lowercased())"

        let context = MicroVMExecutionContext(
            containerID: containerID,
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
                    summary: "Micro-VM command timed out; ephemeral VM destroyed.",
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
