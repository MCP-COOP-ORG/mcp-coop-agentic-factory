// ABOUTME: EngineSandbox/Seatbelt/SandboxProcessRunner.swift
// ROLE: Исполнитель изолированных процессов под macOS Seatbelt со стерильным Clean ENV, контролем таймаутов и делегированием в Micro-VM.
// BOUNDARIES: Запрещены UI-зависимости, прямые сетевые подключения и исполнение вне корня WorkspaceAuthority.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
import Darwin
import Foundation
import Synchronization

/// Основной исполнитель команд внутри `Seatbelt`-песочницы со стерильным `Clean ENV` и маршрутизацией во второй контур
/// `Micro-VM`.
package struct SandboxProcessRunner: SandboxExecuting, Sendable {
    private struct CaptureState {
        var stdout = Data()
        var stderr = Data()
        var isClosed = false
        var didTimeout = false
        var continuation: CheckedContinuation<Result<Int32, SandboxExecutionError>, Never>?
    }

    package let useSeatbeltWrapper: Bool
    package let throwOnTimeout: Bool
    package let profileBuilder: SeatbeltProfileBuilder
    package let environmentBuilder: CleanEnvironmentBuilder
    package let microVMBackend: MicroVMSandboxBackend
    package let egressProxyEndpoint: SandboxEgressProxyEndpoint?

    package init(
        useSeatbeltWrapper: Bool = true,
        throwOnTimeout: Bool = true,
        profileBuilder: SeatbeltProfileBuilder = SeatbeltProfileBuilder(),
        environmentBuilder: CleanEnvironmentBuilder = CleanEnvironmentBuilder(),
        microVMBackend: MicroVMSandboxBackend = MicroVMSandboxBackend(),
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil
    ) {
        self.useSeatbeltWrapper = useSeatbeltWrapper
        self.throwOnTimeout = throwOnTimeout
        self.profileBuilder = profileBuilder
        self.environmentBuilder = environmentBuilder
        self.microVMBackend = microVMBackend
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
        if command.tier == .microVMContainer {
            return try await microVMBackend.execute(
                command: command,
                authority: authority,
                egressProxyEndpoint: overrideProxyEndpoint ?? egressProxyEndpoint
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

        let effectiveProxyEndpoint = overrideProxyEndpoint ?? egressProxyEndpoint
        let sessionTempURL = try CleanEnvironmentBuilder.prepareSessionTempDirectory(for: authority)
        let process = Process()
        if useSeatbeltWrapper {
            guard FileManager.default.isExecutableFile(atPath: SandboxTokens.sandboxExecBinaryPath) else {
                throw .executableNotFound(path: SandboxTokens.sandboxExecBinaryPath)
            }
            let profile = profileBuilder.buildProfile(
                for: authority,
                sessionTempDirectoryURL: sessionTempURL,
                egressProxyEndpoint: effectiveProxyEndpoint
            )
            process.executableURL = URL(fileURLWithPath: SandboxTokens.sandboxExecBinaryPath)
            process.arguments = [SandboxTokens.seatbeltProfileFlag, profile, command.executablePath] + command.arguments
        } else {
            process.executableURL = URL(fileURLWithPath: command.executablePath)
            process.arguments = command.arguments
        }
        process.currentDirectoryURL = canonicalWorkDirURL
        process.environment = environmentBuilder.buildEnvironment(
            for: authority,
            sessionTempDirectoryURL: sessionTempURL,
            additionalEnvironment: command.additionalEnvironment,
            egressProxyEndpoint: effectiveProxyEndpoint
        )
        return try await runProcess(process, command: command)
    }

    private func runProcess(
        _ process: Process,
        command: SandboxCommandSpec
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
        installPipeHandlers(stdoutHandle: stdoutHandle, stderrHandle: stderrHandle, state: state)

        let clock = ContinuousClock()
        let startInstant = clock.now
        let timeoutTask = scheduleTimeoutTask(for: process, timeoutDuration: command.timeoutDuration, state: state)

        let outcome = await launchAndAwaitProcess(
            process,
            stdinPayload: command.stdinPayload,
            stdinPipe: stdinPipe,
            stdoutHandle: stdoutHandle,
            stderrHandle: stderrHandle,
            state: state
        )

        timeoutTask.cancel()
        let durationMs = SandboxTokens.elapsedMilliseconds(from: startInstant, to: clock.now)
        let exitCode = try outcome.get()
        let (stdoutData, stderrData, wasTimedOut) = state.mutex.withLock { ($0.stdout, $0.stderr, $0.didTimeout) }
        if wasTimedOut, throwOnTimeout {
            throw .timedOut(milliseconds: command.timeoutMilliseconds)
        }
        return SandboxExecutionResult(
            exitCode: exitCode,
            stdout: stdoutData,
            stderr: stderrData,
            durationMilliseconds: durationMs,
            wasTimedOut: wasTimedOut
        )
    }

    private final class CaptureStateBox: Sendable {
        let mutex = Mutex(CaptureState())
    }

    private func installPipeHandlers(
        stdoutHandle: FileHandle,
        stderrHandle: FileHandle,
        state: CaptureStateBox
    ) {
        stdoutHandle.readabilityHandler = { handle in
            state.mutex.withLock { locked in
                if !locked.isClosed {
                    locked.stdout.append(handle.availableData)
                }
            }
        }
        stderrHandle.readabilityHandler = { handle in
            state.mutex.withLock { locked in
                if !locked.isClosed {
                    locked.stderr.append(handle.availableData)
                }
            }
        }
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
            process.terminate()
            if process.isRunning {
                _ = kill(process.processIdentifier, SIGKILL)
            }
        }
    }

    private func launchAndAwaitProcess(
        _ process: Process,
        stdinPayload: Data?,
        stdinPipe: Pipe?,
        stdoutHandle: FileHandle,
        stderrHandle: FileHandle,
        state: CaptureStateBox
    ) async -> Result<Int32, SandboxExecutionError> {
        await withCheckedContinuation { continuation in
            state.mutex.withLock { $0.continuation = continuation }
            process.terminationHandler = { terminated in
                stdoutHandle.readabilityHandler = nil
                stderrHandle.readabilityHandler = nil
                let cont = state.mutex.withLock { locked -> CheckedContinuation<
                    Result<Int32, SandboxExecutionError>,
                    Never
                >? in
                    if !locked.isClosed {
                        locked.isClosed = true
                        if let outTail = try? stdoutHandle.readToEnd() {
                            locked.stdout.append(outTail)
                        }
                        if let errTail = try? stderrHandle.readToEnd() {
                            locked.stderr.append(errTail)
                        }
                    }
                    defer { locked.continuation = nil }
                    return locked.continuation
                }
                cont?.resume(returning: .success(terminated.terminationStatus))
            }
            do {
                try process.run()
                if let payload = stdinPayload, let writeHandle = stdinPipe?.fileHandleForWriting {
                    try? writeHandle.write(contentsOf: payload)
                    try? writeHandle.close()
                }
            } catch {
                stdoutHandle.readabilityHandler = nil
                stderrHandle.readabilityHandler = nil
                let cont = state.mutex.withLock { locked -> CheckedContinuation<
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
    }
}
