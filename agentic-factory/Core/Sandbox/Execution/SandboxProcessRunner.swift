//
//  SandboxProcessRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Execution
//  Исполнитель изолированных процессов на базе macOS Seatbelt (`sandbox-exec`) со стерильным окружением Clean ENV, потокобезопасным захватом stdout/stderr через Synchronization.Mutex, контролем таймаутов и адаптером Micro-VM (AC-5, AC-6 / Sendable / Typed Throws)
//

import Darwin
import Foundation
import Synchronization

/// Адаптер второго контура изоляции (`Micro-VM / Virtualization.framework`), возвращающий типизированную ошибку до подключения OCI-образа (`AC-5`).
nonisolated public struct MicroVMSandboxBackend: SandboxExecuting, Sendable {
    public static let runtimeUnavailableReason = "Micro-VM OCI container image is not attached on this host."
    public init() {}

    public func execute(command: SandboxCommandSpec, authority: WorkspaceAuthority) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        throw .microVMRuntimeUnavailable(reason: Self.runtimeUnavailableReason)
    }
}

/// Основной исполнитель команд внутри `Seatbelt`-песочницы со стерильным `Clean ENV` и контролем границ рабочей директории (`AC-5`, `AC-6`).
nonisolated public struct SandboxProcessRunner: SandboxExecuting, Sendable {
    private struct CaptureState {
        var stdout = Data(), stderr = Data(), isClosed = false, didTimeout = false
        var continuation: CheckedContinuation<Result<Int32, SandboxExecutionError>, Never>?
    }

    public let useSeatbeltWrapper: Bool
    public let throwOnTimeout: Bool
    public let profileBuilder: SeatbeltProfileBuilder
    public let environmentBuilder: CleanEnvironmentBuilder
    public let microVMBackend: MicroVMSandboxBackend
    public let egressProxyEndpoint: SandboxEgressProxyEndpoint?

    public init(
        useSeatbeltWrapper: Bool = true, throwOnTimeout: Bool = true,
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

    public func execute(command: SandboxCommandSpec, authority: WorkspaceAuthority) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await execute(command: command, authority: authority, egressProxyEndpoint: egressProxyEndpoint)
    }

    public func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint overrideProxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        if command.tier == .microVMContainer {
            return try await microVMBackend.execute(command: command, authority: authority)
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
        let sessionTempURL = try prepareSessionTempDirectory(for: authority)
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

    private func runProcess(_ process: Process, command: SandboxCommandSpec) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        let stdoutPipe = Pipe(), stderrPipe = Pipe(), stdinPipe = command.stdinPayload != nil ? Pipe() : nil
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        if let stdinPipe { process.standardInput = stdinPipe }

        let stdoutHandle = stdoutPipe.fileHandleForReading, stderrHandle = stderrPipe.fileHandleForReading
        let state = Mutex(CaptureState())
        stdoutHandle.readabilityHandler = { h in state.withLock { if !$0.isClosed { $0.stdout.append(h.availableData) } } }
        stderrHandle.readabilityHandler = { h in state.withLock { if !$0.isClosed { $0.stderr.append(h.availableData) } } }

        let clock = ContinuousClock(), startInstant = clock.now
        let timeoutTask = Task.detached {
            try? await Task.sleep(for: command.timeoutDuration)
            guard !Task.isCancelled, process.isRunning else { return }
            state.withLock { $0.didTimeout = true }
            process.terminate()
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }

        let outcome: Result<Int32, SandboxExecutionError> = await withCheckedContinuation { continuation in
            state.withLock { $0.continuation = continuation }
            process.terminationHandler = { terminated in
                stdoutHandle.readabilityHandler = nil
                stderrHandle.readabilityHandler = nil
                let cont = state.withLock { locked -> CheckedContinuation<Result<Int32, SandboxExecutionError>, Never>? in
                    if !locked.isClosed {
                        locked.isClosed = true
                        if let outTail = try? stdoutHandle.readToEnd() { locked.stdout.append(outTail) }
                        if let errTail = try? stderrHandle.readToEnd() { locked.stderr.append(errTail) }
                    }
                    defer { locked.continuation = nil }
                    return locked.continuation
                }
                cont?.resume(returning: .success(terminated.terminationStatus))
            }
            do {
                try process.run()
                if let payload = command.stdinPayload, let writeHandle = stdinPipe?.fileHandleForWriting {
                    try? writeHandle.write(contentsOf: payload)
                    try? writeHandle.close()
                }
            } catch {
                stdoutHandle.readabilityHandler = nil
                stderrHandle.readabilityHandler = nil
                let cont = state.withLock { locked -> CheckedContinuation<Result<Int32, SandboxExecutionError>, Never>? in
                    locked.isClosed = true
                    defer { locked.continuation = nil }
                    return locked.continuation
                }
                cont?.resume(returning: .failure(.processLaunchFailed(reason: error.localizedDescription)))
            }
        }

        timeoutTask.cancel()
        let durationMs = SandboxTokens.elapsedMilliseconds(from: startInstant, to: clock.now)
        let exitCode = try outcome.get()
        let (stdoutData, stderrData, wasTimedOut) = state.withLock { ($0.stdout, $0.stderr, $0.didTimeout) }
        if wasTimedOut && throwOnTimeout { throw .timedOut(milliseconds: command.timeoutMilliseconds) }
        return SandboxExecutionResult(exitCode: exitCode, stdout: stdoutData, stderr: stderrData, durationMilliseconds: durationMs, wasTimedOut: wasTimedOut)
    }

    private func prepareSessionTempDirectory(for authority: WorkspaceAuthority) throws(SandboxExecutionError) -> URL {
        let baseTempURL = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        let sessionTempURL = baseTempURL.appendingPathComponent("\(SandboxTokens.tempDirectoryPrefix)\(authority.sessionID.uuidString)", isDirectory: true)
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: sessionTempURL)
            return sessionTempURL.resolvingSymlinksInPath().standardizedFileURL
        } catch { throw .scratchDirectoryCreationFailed(reason: error.localizedDescription) }
    }
}
