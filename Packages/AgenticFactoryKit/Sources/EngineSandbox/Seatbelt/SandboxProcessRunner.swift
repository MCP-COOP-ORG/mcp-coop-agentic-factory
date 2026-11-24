// ABOUTME: EngineSandbox/Seatbelt/SandboxProcessRunner.swift
// ROLE: Исполнитель изолированных процессов под macOS Seatbelt со стерильным Clean ENV, квотами ресурсов и teardown процесс-группы.
// BOUNDARIES: Запрещены UI-зависимости, прямые сетевые подключения и исполнение вне корня WorkspaceAuthority.
// CONTEXT: Модуль EngineSandbox (Seatbelt) пакета AgenticFactoryKit.

package import Domain
import Darwin
import Foundation
import Synchronization

/// Основной исполнитель команд внутри `Seatbelt`-песочницы со стерильным `Clean ENV` и квотами `SandboxResourceQuota`.
package struct SandboxProcessRunner: SandboxExecuting, Sendable {
    private struct CaptureState {
        var stdout = Data()
        var stderr = Data()
        var totalCapturedBytes = 0
        var isClosed = false
        var didTimeout = false
        var wasOutputTruncated = false
        var processGroupID: pid_t = 0
        var continuation: CheckedContinuation<Result<Int32, SandboxExecutionError>, Never>?
    }

    private final class CaptureStateBox: Sendable {
        let mutex = Mutex(CaptureState())
    }

    private struct ProcessBuildInput {
        let command: SandboxCommandSpec
        let authority: WorkspaceAuthority
        let workingDirectoryURL: URL
        let sessionTempURL: URL
        let additionalEnvironment: [String: String]
        let proxyEndpoint: SandboxEgressProxyEndpoint?
    }

    private struct ProcessLaunchContext {
        let stdinPayload: Data?
        let stdinPipe: Pipe?
        let stdoutHandle: FileHandle
        let stderrHandle: FileHandle
        let maxOutputBytes: Int
        let state: CaptureStateBox
    }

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

        let effectiveQuota = resolveEffectiveQuota(for: command, overrideQuota: resourceQuota)
        let effectiveProxyEndpoint = overrideProxyEndpoint ?? egressProxyEndpoint
        let sessionTempURL = try CleanEnvironmentBuilder.prepareSessionTempDirectory(for: authority)
        let mergedEnv = command.additionalEnvironment.merging(additionalEnvironment) { _, new in new }

        let process = try buildConfiguredProcess(
            ProcessBuildInput(
                command: command,
                authority: authority,
                workingDirectoryURL: canonicalWorkDirURL,
                sessionTempURL: sessionTempURL,
                additionalEnvironment: mergedEnv,
                proxyEndpoint: effectiveProxyEndpoint
            )
        )
        return try await runProcess(process, command: command, quota: effectiveQuota, sessionID: authority.sessionID)
    }

    private func resolveEffectiveQuota(
        for command: SandboxCommandSpec,
        overrideQuota: SandboxResourceQuota?
    ) -> SandboxResourceQuota {
        if let overrideQuota {
            return overrideQuota.clamped()
        }
        if command.timeoutMilliseconds != SandboxCommandSpec.defaultTimeoutMilliseconds {
            let seconds = max(
                SandboxSecurityTokens.minTimeoutSeconds,
                (command.timeoutMilliseconds + SandboxSecurityTokens.millisecondsPerSecond - 1)
                    / SandboxSecurityTokens.millisecondsPerSecond
            )
            return SandboxResourceQuota(
                maxCPUCount: defaultQuota.maxCPUCount,
                maxMemoryMB: defaultQuota.maxMemoryMB,
                commandTimeoutSeconds: seconds,
                maxOutputBytes: defaultQuota.maxOutputBytes,
                maxConcurrentSandboxes: defaultQuota.maxConcurrentSandboxes
            ).clamped()
        }
        return defaultQuota
    }

    private func buildConfiguredProcess(_ input: ProcessBuildInput) throws(SandboxExecutionError) -> Process {
        let process = Process()
        if useSeatbeltWrapper {
            guard FileManager.default.isExecutableFile(atPath: SandboxTokens.sandboxExecBinaryPath) else {
                throw .executableNotFound(path: SandboxTokens.sandboxExecBinaryPath)
            }
            let profile = profileBuilder.buildProfile(
                for: input.authority,
                sessionTempDirectoryURL: input.sessionTempURL,
                egressProxyEndpoint: input.proxyEndpoint
            )
            process.executableURL = URL(fileURLWithPath: SandboxTokens.sandboxExecBinaryPath)
            process.arguments = [
                SandboxTokens.seatbeltProfileFlag,
                profile,
                input.command.executablePath
            ] + input.command.arguments
        } else {
            process.executableURL = URL(fileURLWithPath: input.command.executablePath)
            process.arguments = input.command.arguments
        }
        process.currentDirectoryURL = input.workingDirectoryURL
        process.environment = environmentBuilder.buildEnvironment(
            for: input.authority,
            sessionTempDirectoryURL: input.sessionTempURL,
            additionalEnvironment: input.additionalEnvironment,
            egressProxyEndpoint: input.proxyEndpoint
        )
        return process
    }

    private func runProcess(
        _ process: Process,
        command: SandboxCommandSpec,
        quota: SandboxResourceQuota,
        sessionID: UUID
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        let stdinPipe = command.stdinPayload != nil ? Pipe() : nil
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        if let stdinPipe {
            process.standardInput = stdinPipe
        }

        let stdoutHandle = stdoutPipe.fileHandleForReading
        let stderrHandle = stderrPipe.fileHandleForReading
        let state = CaptureStateBox()
        installPipeHandlers(
            stdoutHandle: stdoutHandle,
            stderrHandle: stderrHandle,
            maxOutputBytes: quota.maxOutputBytes,
            state: state
        )

        let timeoutMs = command.timeoutMilliseconds != SandboxCommandSpec.defaultTimeoutMilliseconds
            ? command.timeoutMilliseconds
            : quota.commandTimeoutMilliseconds
        let timeoutDuration = Duration.milliseconds(max(1, timeoutMs))

        let clock = ContinuousClock()
        let startInstant = clock.now
        let timeoutTask = scheduleTimeoutTask(for: process, timeoutDuration: timeoutDuration, state: state)

        let launchContext = ProcessLaunchContext(
            stdinPayload: command.stdinPayload,
            stdinPipe: stdinPipe,
            stdoutHandle: stdoutHandle,
            stderrHandle: stderrHandle,
            maxOutputBytes: quota.maxOutputBytes,
            state: state
        )
        let outcome = await runWithCancellation(process, context: launchContext)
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
        _ process: Process,
        context: ProcessLaunchContext
    ) async -> Result<Int32, SandboxExecutionError> {
        await withTaskCancellationHandler {
            await launchAndAwaitProcess(process, context: context)
        } onCancel: {
            Task.detached {
                await Self.terminateProcessGroup(process: process, state: context.state)
            }
        }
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

    private func installPipeHandlers(
        stdoutHandle: FileHandle,
        stderrHandle: FileHandle,
        maxOutputBytes: Int,
        state: CaptureStateBox
    ) {
        stdoutHandle.readabilityHandler = { handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            state.mutex.withLock { locked in
                Self.appendChunk(chunk, toStdout: true, maxOutputBytes: maxOutputBytes, state: &locked)
            }
        }
        stderrHandle.readabilityHandler = { handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            state.mutex.withLock { locked in
                Self.appendChunk(chunk, toStdout: false, maxOutputBytes: maxOutputBytes, state: &locked)
            }
        }
    }

    private static func appendChunk(
        _ chunk: Data,
        toStdout: Bool,
        maxOutputBytes: Int,
        state: inout CaptureState
    ) {
        guard !state.isClosed, !chunk.isEmpty else { return }
        let remaining = max(0, maxOutputBytes - state.totalCapturedBytes)
        guard remaining > 0 else {
            state.wasOutputTruncated = true
            return
        }
        let slice = chunk.count > remaining ? chunk.prefix(remaining) : chunk[...]
        if chunk.count > remaining {
            state.wasOutputTruncated = true
        }
        if toStdout {
            state.stdout.append(contentsOf: slice)
        } else {
            state.stderr.append(contentsOf: slice)
        }
        state.totalCapturedBytes += slice.count
    }

    private func scheduleTimeoutTask(
        for process: Process,
        timeoutDuration: Duration,
        state: CaptureStateBox
    ) -> Task<Void, Never> {
        Task.detached {
            try? await Task.sleep(for: timeoutDuration)
            guard !Task.isCancelled, process.isRunning else { return }
            state.mutex.withLock { $0.didTimeout = true }
            await Self.terminateProcessGroup(process: process, state: state)
        }
    }

    private static func terminateProcessGroup(process: Process, state: CaptureStateBox) async {
        let pid = process.processIdentifier
        guard pid > 0 else { return }
        let trackedPGID = state.mutex.withLock { $0.processGroupID }
        let pgid = trackedPGID > 0 ? trackedPGID : Darwin.getpgid(pid)

        if pgid > 0, pgid == pid {
            _ = Darwin.kill(-pgid, SIGTERM)
        } else {
            process.terminate()
        }

        if #available(macOS 27.0, *) {
            await withTaskCancellationShield {
                try? await Task.sleep(for: .milliseconds(SandboxTokens.processTerminationGraceMilliseconds))
            }
        } else {
            await Task.detached {
                try? await Task.sleep(for: .milliseconds(SandboxTokens.processTerminationGraceMilliseconds))
            }.value
        }

        if process.isRunning {
            if pgid > 0, pgid == pid {
                _ = Darwin.kill(-pgid, SIGKILL)
            }
            _ = Darwin.kill(pid, SIGKILL)
        }
    }

    private func launchAndAwaitProcess(
        _ process: Process,
        context: ProcessLaunchContext
    ) async -> Result<Int32, SandboxExecutionError> {
        await withCheckedContinuation { continuation in
            context.state.mutex.withLock { $0.continuation = continuation }
            process.terminationHandler = { terminated in
                Self.handleProcessTermination(terminated, context: context)
            }
            do {
                try process.run()
                Self.trackProcessGroup(for: process, state: context.state)
                if let payload = context.stdinPayload, let writeHandle = context.stdinPipe?.fileHandleForWriting {
                    try? writeHandle.write(contentsOf: payload)
                    try? writeHandle.close()
                }
            } catch {
                Self.handleProcessLaunchFailure(error, context: context)
            }
        }
    }

    private static func handleProcessTermination(_ terminated: Process, context: ProcessLaunchContext) {
        context.stdoutHandle.readabilityHandler = nil
        context.stderrHandle.readabilityHandler = nil
        let cont = context.state.mutex.withLock { locked -> CheckedContinuation<
            Result<Int32, SandboxExecutionError>,
            Never
        >? in
            if !locked.isClosed {
                if let outTail = try? context.stdoutHandle.readToEnd() {
                    appendChunk(outTail, toStdout: true, maxOutputBytes: context.maxOutputBytes, state: &locked)
                }
                if let errTail = try? context.stderrHandle.readToEnd() {
                    appendChunk(errTail, toStdout: false, maxOutputBytes: context.maxOutputBytes, state: &locked)
                }
                locked.isClosed = true
            }
            defer { locked.continuation = nil }
            return locked.continuation
        }
        cont?.resume(returning: .success(terminated.terminationStatus))
    }

    private static func trackProcessGroup(for process: Process, state: CaptureStateBox) {
        let pid = process.processIdentifier
        guard pid > 0 else { return }
        if Darwin.setpgid(pid, pid) == 0 {
            state.mutex.withLock { $0.processGroupID = pid }
        } else {
            let currentPGID = Darwin.getpgid(pid)
            if currentPGID > 0 {
                state.mutex.withLock { $0.processGroupID = currentPGID }
            }
        }
    }

    private static func handleProcessLaunchFailure(_ error: any Error, context: ProcessLaunchContext) {
        context.stdoutHandle.readabilityHandler = nil
        context.stderrHandle.readabilityHandler = nil
        let cont = context.state.mutex.withLock { locked -> CheckedContinuation<
            Result<Int32, SandboxExecutionError>,
            Never
        >? in
            locked.isClosed = true
            defer { locked.continuation = nil }
            return locked.continuation
        }
        cont?.resume(returning: .failure(.processLaunchFailed(reason: error.localizedDescription)))
    }
}
