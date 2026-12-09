// ABOUTME: EngineSandbox/Seatbelt/SandboxProcessRunner.swift
// ROLE: Исполнитель изолированных процессов под macOS Seatbelt со стерильным Clean ENV, квотами ресурсов и teardown процесс-группы.
// BOUNDARIES: nonisolated, SE-0458; запрещены UI-зависимости, прямые сетевые подключения и исполнение вне корня WorkspaceAuthority.
// CONTEXT: Реализует SandboxExecuting поверх SeatbeltProfileBuilder, CleanEnvironmentBuilder и posix_spawn для SeatbeltSandboxRuntime и EngineRuntime.

package import Domain
import Darwin
import Foundation
import Synchronization

/// Основной исполнитель команд внутри `Seatbelt`-песочницы со стерильным `Clean ENV` и квотами `SandboxResourceQuota`.
package struct SandboxProcessRunner: SandboxExecuting, Sendable {
    struct CaptureState {
        var stdout = Data()
        var stderr = Data()
        var totalCapturedBytes = 0
        var isClosed = false
        var isCancelled = false
        var didTimeout = false
        var wasOutputTruncated = false
        var processID: pid_t = 0
        var processGroupID: pid_t = 0
        var didReap = false
        var stdoutReachedEOF = false
        var stderrReachedEOF = false
        var exitSource: any DispatchSourceProcess?
        var stdoutReadSource: any DispatchSourceRead?
        var stderrReadSource: any DispatchSourceRead?
        var continuation: CheckedContinuation<Result<Int32, SandboxExecutionError>, Never>?
    }

    final class CaptureStateBox: Sendable {
        let mutex = Mutex(CaptureState())
    }

    struct SpawnSpecification {
        let executablePath: String
        let arguments: [String]
        let workingDirectoryPath: String
        let environment: [String: String]
    }

    package struct ExecutionOptions: Sendable {
        package let resourceQuota: SandboxResourceQuota?
        package let egressProxyEndpoint: SandboxEgressProxyEndpoint?
        package let additionalEnvironment: [String: String]
        package let zeroSecretGatewayPort: UInt16?

        package init(
            resourceQuota: SandboxResourceQuota? = nil,
            egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil,
            additionalEnvironment: [String: String] = [:],
            zeroSecretGatewayPort: UInt16? = nil
        ) {
            self.resourceQuota = resourceQuota
            self.egressProxyEndpoint = egressProxyEndpoint
            self.additionalEnvironment = additionalEnvironment
            self.zeroSecretGatewayPort = zeroSecretGatewayPort
        }
    }

    struct ProcessBuildInput {
        let command: SandboxCommandSpec
        let authority: WorkspaceAuthority
        let workingDirectoryURL: URL
        let sessionTempURL: URL
        let additionalEnvironment: [String: String]
        let proxyEndpoint: SandboxEgressProxyEndpoint?
        let zeroSecretGatewayPort: UInt16?
    }

    struct ProcessLaunchContext: Sendable {
        let stdinPayload: Data?
        let stdinPipe: Pipe?
        let stdoutHandle: FileHandle
        let stderrHandle: FileHandle
        let pipeQueue: DispatchQueue
        let maxOutputBytes: Int
        let state: CaptureStateBox
    }

    private struct ResultFinalizationInput {
        let exitCode: Int32
        let durationMs: Int
        let timeoutMs: Int
        let quota: SandboxResourceQuota
        let executablePath: String
        let sessionID: UUID
        let state: CaptureStateBox
    }

    static let processMonitorQueue = DispatchQueue(
        label: SandboxTokens.processMonitorQueueLabel,
        qos: .userInitiated,
        attributes: .concurrent
    )

    static let pipeDrainQueue = DispatchQueue(
        label: SandboxTokens.pipeDrainQueueLabel,
        qos: .userInitiated,
        attributes: .concurrent
    )

    package let useSeatbeltWrapper: Bool
    package let throwOnTimeout: Bool
    package let defaultQuota: SandboxResourceQuota
    package let profileBuilder: SeatbeltProfileBuilder
    package let environmentBuilder: CleanEnvironmentBuilder
    package let egressProxyEndpoint: SandboxEgressProxyEndpoint?
    package let auditLogger: any SecurityAuditLogging?

    package init(
        useSeatbeltWrapper: Bool = true,
        throwOnTimeout: Bool = true,
        defaultQuota: SandboxResourceQuota = .defaultValue,
        profileBuilder: SeatbeltProfileBuilder = SeatbeltProfileBuilder(),
        environmentBuilder: CleanEnvironmentBuilder = CleanEnvironmentBuilder(),
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil,
        auditLogger: any SecurityAuditLogging? = nil
    ) {
        self.useSeatbeltWrapper = useSeatbeltWrapper
        self.throwOnTimeout = throwOnTimeout
        self.defaultQuota = defaultQuota.clamped()
        self.profileBuilder = profileBuilder
        self.environmentBuilder = environmentBuilder
        self.egressProxyEndpoint = egressProxyEndpoint
        self.auditLogger = auditLogger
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
        try await execute(
            command: command,
            authority: authority,
            resourceQuota: nil,
            egressProxyEndpoint: overrideProxyEndpoint,
            additionalEnvironment: [:]
        )
    }

    /// Выполняет команду с явными квотами `SandboxResourceQuota` и дополнительным окружением.
    package func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        resourceQuota: SandboxResourceQuota?,
        egressProxyEndpoint overrideProxyEndpoint: SandboxEgressProxyEndpoint?,
        additionalEnvironment: [String: String] = [:]
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await execute(
            command: command,
            authority: authority,
            options: ExecutionOptions(
                resourceQuota: resourceQuota,
                egressProxyEndpoint: overrideProxyEndpoint,
                additionalEnvironment: additionalEnvironment
            )
        )
    }

    /// Выполняет команду с типизированным набором опций (`ExecutionOptions`) и необязательным портом Zero-Secret.
    package func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        options: ExecutionOptions
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        if command.tier == .microVMContainer {
            throw .microVMRuntimeUnavailable(
                reason: "Tier 2 command must be dispatched through AppleContainerSandboxRuntime."
            )
        }
        guard FileManager.default.isExecutableFile(atPath: command.executablePath) else {
            throw .executableNotFound(path: command.executablePath)
        }

        let canonicalRootPath = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        let canonicalWorkDirURL = command.workingDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        guard SandboxTokens.isSubpath(canonicalWorkDirURL.path, withinRoot: canonicalRootPath) else {
            throw .pathOutsideBoundary(path: command.workingDirectoryPath, rootPath: canonicalRootPath)
        }

        let effectiveQuota = resolveEffectiveQuota(overrideQuota: options.resourceQuota)
        let effectiveProxyEndpoint = options.egressProxyEndpoint ?? egressProxyEndpoint
        let sessionTempURL = try CleanEnvironmentBuilder.prepareSessionTempDirectory(for: authority)
        let mergedEnv = command.additionalEnvironment.merging(options.additionalEnvironment) { _, new in new }

        let spawnSpec = try buildSpawnSpecification(
            ProcessBuildInput(
                command: command,
                authority: authority,
                workingDirectoryURL: canonicalWorkDirURL,
                sessionTempURL: sessionTempURL,
                additionalEnvironment: mergedEnv,
                proxyEndpoint: effectiveProxyEndpoint,
                zeroSecretGatewayPort: options.zeroSecretGatewayPort
            )
        )
        return try await runSpawnedProcess(
            spawnSpec,
            command: command,
            quota: effectiveQuota,
            sessionID: authority.sessionID
        )
    }

    private func resolveEffectiveQuota(overrideQuota: SandboxResourceQuota?) -> SandboxResourceQuota {
        overrideQuota?.clamped() ?? defaultQuota
    }

    private func buildSpawnSpecification(_ input: ProcessBuildInput) throws(SandboxExecutionError)
        -> SpawnSpecification {
        let executablePath: String
        let arguments: [String]
        if useSeatbeltWrapper {
            guard FileManager.default.isExecutableFile(atPath: SandboxTokens.sandboxExecBinaryPath) else {
                throw .executableNotFound(path: SandboxTokens.sandboxExecBinaryPath)
            }
            let profile = profileBuilder.buildProfile(
                SeatbeltProfileBuilder.ProfileBuildInput(
                    authority: input.authority,
                    sessionTempDirectoryURL: input.sessionTempURL,
                    egressProxyEndpoint: input.proxyEndpoint,
                    zeroSecretGatewayPort: input.zeroSecretGatewayPort
                )
            )
            executablePath = SandboxTokens.sandboxExecBinaryPath
            arguments = [
                SandboxTokens.sandboxExecBinaryPath,
                SandboxTokens.seatbeltProfileFlag,
                profile,
                input.command.executablePath
            ] + input.command.arguments
        } else {
            executablePath = input.command.executablePath
            arguments = [input.command.executablePath] + input.command.arguments
        }

        let environment = environmentBuilder.buildEnvironment(
            for: input.authority,
            sessionTempDirectoryURL: input.sessionTempURL,
            additionalEnvironment: input.additionalEnvironment,
            egressProxyEndpoint: input.proxyEndpoint
        )
        return SpawnSpecification(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectoryPath: input.workingDirectoryURL.path,
            environment: environment
        )
    }

    private func runSpawnedProcess(
        _ spec: SpawnSpecification,
        command: SandboxCommandSpec,
        quota: SandboxResourceQuota,
        sessionID: UUID
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        let stdinPipe = command.stdinPayload != nil ? Pipe() : nil

        let stdoutHandle = stdoutPipe.fileHandleForReading
        let stderrHandle = stderrPipe.fileHandleForReading
        let pipeQueue = DispatchQueue(label: SandboxTokens.pipeDrainQueueLabel, qos: .userInitiated)
        let state = CaptureStateBox()
        installPipeHandlers(
            stdoutHandle: stdoutHandle,
            stderrHandle: stderrHandle,
            pipeQueue: pipeQueue,
            maxOutputBytes: quota.maxOutputBytes,
            state: state
        )

        let timeoutMs = max(1, min(command.timeoutMilliseconds, quota.commandTimeoutMilliseconds))
        let timeoutDuration = Duration.milliseconds(timeoutMs)

        let clock = ContinuousClock()
        let startInstant = clock.now
        let timeoutTask = scheduleTimeoutTask(timeoutDuration: timeoutDuration, state: state)

        let launchContext = ProcessLaunchContext(
            stdinPayload: command.stdinPayload,
            stdinPipe: stdinPipe,
            stdoutHandle: stdoutHandle,
            stderrHandle: stderrHandle,
            pipeQueue: pipeQueue,
            maxOutputBytes: quota.maxOutputBytes,
            state: state
        )
        let outcome = await runWithCancellation(
            spec: spec,
            stdoutPipe: stdoutPipe,
            stderrPipe: stderrPipe,
            context: launchContext
        )
        timeoutTask.cancel()
        let durationMs = SandboxTokens.elapsedMilliseconds(from: startInstant, to: clock.now)
        let exitCode = try outcome.get()
        return try await finalizeExecutionResult(
            ResultFinalizationInput(
                exitCode: exitCode,
                durationMs: durationMs,
                timeoutMs: timeoutMs,
                quota: quota,
                executablePath: command.executablePath,
                sessionID: sessionID,
                state: state
            )
        )
    }

    private func runWithCancellation(
        spec: SpawnSpecification,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        context: ProcessLaunchContext
    ) async -> Result<Int32, SandboxExecutionError> {
        await withTaskCancellationHandler {
            await launchAndAwaitProcess(
                spec: spec,
                stdoutPipe: stdoutPipe,
                stderrPipe: stderrPipe,
                context: context
            )
        } onCancel: {
            context.state.mutex.withLock { $0.isCancelled = true }
            Task.detached {
                await Self.terminateProcessGroup(state: context.state)
            }
        }
    }

    private func finalizeExecutionResult(
        _ input: ResultFinalizationInput
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        let snapshot = input.state.mutex.withLock {
            ($0.stdout, $0.stderr, $0.didTimeout, $0.wasOutputTruncated)
        }
        if snapshot.2 {
            await recordQuotaEvent(
                sessionID: input.sessionID,
                summary: "Seatbelt command timed out after \(input.timeoutMs) ms and process group was killed.",
                target: input.executablePath
            )
            if throwOnTimeout {
                throw .timedOut(milliseconds: input.timeoutMs)
            }
        } else if snapshot.3 {
            await recordQuotaEvent(
                sessionID: input.sessionID,
                summary: "Seatbelt command output truncated at \(input.quota.maxOutputBytes) bytes.",
                target: input.executablePath
            )
        }
        return SandboxExecutionResult(
            exitCode: input.exitCode,
            stdout: snapshot.0,
            stderr: snapshot.1,
            durationMilliseconds: input.durationMs,
            wasTimedOut: snapshot.2,
            wasOutputTruncated: snapshot.3
        )
    }

    private func recordQuotaEvent(sessionID: UUID, summary: String, target: String) async {
        guard let auditLogger else { return }
        await auditLogger.record(
            SecurityAuditEvent(
                sessionID: sessionID,
                kind: .quotaExceeded,
                summary: summary,
                target: target,
                tier: .seatbeltProcess
            )
        )
    }
}
