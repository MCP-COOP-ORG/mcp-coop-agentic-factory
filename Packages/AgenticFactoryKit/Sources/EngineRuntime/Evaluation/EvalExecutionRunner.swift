// ABOUTME: EngineRuntime/Evaluation/EvalExecutionRunner.swift
// ROLE: Изолированный раннер верификационных команд в APFS CoW-копии рабочей директории с гарантированной очисткой.
// BOUNDARIES: Nonisolated Sendable-раннер; запрещена мутация исходной рабочей директории и любые UI-зависимости.
// CONTEXT: Выполняет execution-проверки для EvalCLI и тестов в изолированном временном клоне с контролем таймаута и отмены.

package import Domain
import CommonFoundation
import Darwin
import Foundation

/// Изолированный раннер верификационных команд в копии рабочей директории без мутации оригинала.
package struct EvalExecutionRunner: Sendable {
    private enum Tokens {
        static let zshPath = "/bin/zsh"
        static let shellFlag = "-c"
        static let tempDirectoryPrefix = "mcp-coop-eval-"
        static let workspaceCloneFolderName = "workspace"
        static let maxFailureOutputCharacters = 300
        static let minTimeoutSeconds: Double = 0.5
        static let defaultTimeoutSeconds: Double = 60.0
        static let stepCountSingleCommand = 1
        static let successExitCode: Int32 = 0
        static let cancelledReason = "Execution verification cancelled."
        static let timeoutReason = "Execution verification timed out."
        static let safeEnvironmentKeys: [String] = [
            "PATH",
            "HOME",
            "TMPDIR",
            "LANG",
            "USER",
            "DEVELOPER_DIR"
        ]
    }

    private struct ExecutionTimeoutError: Error {}

    private struct CommandOutput: Sendable {
        let exitCode: Int32
        let combinedOutput: String
    }

    /// Спецификация изолированной задачи верификации для `EvalExecutionRunner`.
    package struct ExecutionTaskSpec: Identifiable, Sendable, Equatable, Codable {
        package let id: String
        package let title: String
        package let sourceWorkspacePath: String
        package let verificationCommand: String
        package let timeoutSeconds: Double

        package init(
            id: String,
            title: String,
            sourceWorkspacePath: String,
            verificationCommand: String,
            timeoutSeconds: Double = 60.0
        ) {
            self.id = id
            self.title = title
            self.sourceWorkspacePath = sourceWorkspacePath
            self.verificationCommand = verificationCommand
            self.timeoutSeconds = timeoutSeconds
        }
    }

    package init() {}

    /// Клонирует `sourceWorkspacePath` во временный каталог, выполняет команду верификации и удаляет клон.
    package func runIsolatedVerification(_ task: ExecutionTaskSpec) async -> EvalCaseOutcome {
        let clock = ContinuousClock()
        let start = clock.now
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent(Tokens.tempDirectoryPrefix + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        do {
            try Task.checkCancellation()
            let clonedWorkspaceURL = try cloneWorkspace(from: task.sourceWorkspacePath, into: tempRoot)
            let timeout = clampedTimeout(task.timeoutSeconds)
            let output = try await runCommandWithTimeout(
                command: task.verificationCommand,
                workingDirectory: clonedWorkspaceURL,
                timeoutSeconds: timeout
            )
            let elapsedMs = LLMModelFailoverChainRunner.elapsedMilliseconds(from: start, using: clock)
            return buildOutcome(task: task, output: output, latencyMs: elapsedMs)
        } catch is ExecutionTimeoutError {
            return makeFailedOutcome(
                task: task,
                reason: Tokens.timeoutReason,
                latencyMs: LLMModelFailoverChainRunner.elapsedMilliseconds(from: start, using: clock)
            )
        } catch {
            let reason = (Task.isCancelled || LLMModelFailoverChainRunner.isCancellationError(error))
                ? Tokens.cancelledReason
                : LLMModelFailoverChainRunner.describeError(error)
            return makeFailedOutcome(
                task: task,
                reason: reason,
                latencyMs: LLMModelFailoverChainRunner.elapsedMilliseconds(from: start, using: clock)
            )
        }
    }

    private func cloneWorkspace(from sourcePath: String, into tempRoot: URL) throws -> URL {
        let fileManager = FileManager.default
        let sourceURL = URL(fileURLWithPath: sourcePath, isDirectory: true)
        try fileManager.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        let cloneURL = tempRoot.appendingPathComponent(Tokens.workspaceCloneFolderName, isDirectory: true)
        try fileManager.copyItem(at: sourceURL, to: cloneURL)
        return cloneURL
    }

    private func runCommandWithTimeout(
        command: String,
        workingDirectory: URL,
        timeoutSeconds: Double
    ) async throws -> CommandOutput {
        try await withThrowingTaskGroup(of: CommandOutput.self) { group in
            group.addTask {
                try await Self.executeShellCommand(command: command, workingDirectory: workingDirectory)
            }
            group.addTask {
                try await Task.sleep(for: .seconds(timeoutSeconds))
                throw ExecutionTimeoutError()
            }
            guard let first = try await group.next() else {
                throw CancellationError()
            }
            group.cancelAll()
            return first
        }
    }

    private struct ProcessExitState {
        var didExit = false
        var status: Int32 = 1
        var continuation: CheckedContinuation<Int32, Never>?
    }

    private static func executeShellCommand(
        command: String,
        workingDirectory: URL
    ) async throws -> CommandOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Tokens.zshPath)
        process.arguments = [Tokens.shellFlag, command]
        process.currentDirectoryURL = workingDirectory
        process.environment = makeSanitizedEnvironment()

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let stdoutBox = MutexBox(Data())
        let stderrBox = MutexBox(Data())
        attachPipeDrain(stdoutPipe.fileHandleForReading, into: stdoutBox)
        attachPipeDrain(stderrPipe.fileHandleForReading, into: stderrBox)

        let pidBox = MutexBox<(pid: pid_t, pgid: pid_t)>((0, 0))
        let exitStateBox = MutexBox(ProcessExitState())
        process.terminationHandler = { terminated in
            let pending: CheckedContinuation<Int32, Never>? = exitStateBox.withLock { state in
                state.didExit = true
                state.status = terminated.terminationStatus
                let cont = state.continuation
                state.continuation = nil
                return cont
            }
            pending?.resume(returning: terminated.terminationStatus)
        }

        do {
            try process.run()
            let pid = process.processIdentifier
            let pgid: pid_t = Darwin.setpgid(pid, pid) == 0 ? pid : 0
            pidBox.value = (pid, pgid)
        } catch {
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            process.terminationHandler = nil
            throw error
        }

        let exitCode = await awaitProcessExit(pidBox: pidBox, exitStateBox: exitStateBox)
        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        stderrPipe.fileHandleForReading.readabilityHandler = nil
        if !Task.isCancelled {
            appendCappedData(stdoutPipe.fileHandleForReading.readDataToEndOfFile(), into: stdoutBox)
            appendCappedData(stderrPipe.fileHandleForReading.readDataToEndOfFile(), into: stderrBox)
        }
        try Task.checkCancellation()
        let combined = [
            String(decoding: stdoutBox.value, as: UTF8.self),
            String(decoding: stderrBox.value, as: UTF8.self)
        ].compactMap(\.trimmedNonEmpty).joined(separator: "\n")
        return CommandOutput(exitCode: exitCode, combinedOutput: combined)
    }

    private static let maxCapturedOutputBytes = 262_144
    private static let sigkillGraceMilliseconds = 100

    private static func attachPipeDrain(_ handle: FileHandle, into box: MutexBox<Data>) {
        handle.readabilityHandler = { readable in
            let chunk = readable.availableData
            guard !chunk.isEmpty else {
                readable.readabilityHandler = nil
                return
            }
            appendCappedData(chunk, into: box)
        }
    }

    private static func appendCappedData(_ chunk: Data, into box: MutexBox<Data>) {
        guard !chunk.isEmpty else { return }
        box.withLock { buffer in
            let remaining = maxCapturedOutputBytes - buffer.count
            guard remaining > 0 else { return }
            buffer.append(chunk.prefix(remaining))
        }
    }

    private static func awaitProcessExit(
        pidBox: MutexBox<(pid: pid_t, pgid: pid_t)>,
        exitStateBox: MutexBox<ProcessExitState>
    ) async -> Int32 {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let immediateStatus: Int32? = exitStateBox.withLock { state in
                    if state.didExit {
                        return state.status
                    }
                    state.continuation = continuation
                    return nil
                }
                if let immediateStatus {
                    continuation.resume(returning: immediateStatus)
                }
            }
        } onCancel: {
            let (pid, pgid) = pidBox.value
            if pid > 0, !exitStateBox.read({ $0.didExit }) {
                signalProcessTree(pid: pid, pgid: pgid, signal: SIGTERM)
                Task.detached {
                    try? await Task.sleep(for: .milliseconds(sigkillGraceMilliseconds))
                    if !exitStateBox.read({ $0.didExit }) {
                        signalProcessTree(pid: pid, pgid: pgid, signal: SIGKILL)
                    }
                }
            }
        }
    }

    private static func signalProcessTree(pid: pid_t, pgid: pid_t, signal: Int32) {
        if pgid > 0 {
            _ = Darwin.kill(-pgid, signal)
        }
        _ = Darwin.kill(pid, signal)
    }

    private func buildOutcome(
        task: ExecutionTaskSpec,
        output: CommandOutput,
        latencyMs: Int
    ) -> EvalCaseOutcome {
        if output.exitCode == Tokens.successExitCode {
            return EvalCaseOutcome(
                id: task.id,
                title: task.title,
                passed: true,
                stepCount: Tokens.stepCountSingleCommand,
                totalTokens: 0,
                latencyMs: latencyMs,
                failureReasons: []
            )
        }
        let snippet = output.combinedOutput.count > Tokens.maxFailureOutputCharacters
            ? String(output.combinedOutput.prefix(Tokens.maxFailureOutputCharacters))
            : output.combinedOutput
        let reason = snippet.isEmpty
            ? "Command exited with status \(output.exitCode)."
            : "Command exited with status \(output.exitCode): \(snippet)"
        return makeFailedOutcome(task: task, reason: reason, latencyMs: latencyMs)
    }

    private func makeFailedOutcome(
        task: ExecutionTaskSpec,
        reason: String,
        latencyMs: Int
    ) -> EvalCaseOutcome {
        EvalCaseOutcome(
            id: task.id,
            title: task.title,
            passed: false,
            stepCount: Tokens.stepCountSingleCommand,
            totalTokens: 0,
            latencyMs: latencyMs,
            failureReasons: [reason]
        )
    }

    private static func makeSanitizedEnvironment() -> [String: String] {
        let hostEnv = ProcessInfo.processInfo.environment
        var sanitized: [String: String] = [:]
        for key in Tokens.safeEnvironmentKeys {
            if let value = hostEnv[key] {
                sanitized[key] = value
            }
        }
        return sanitized
    }

    private func clampedTimeout(_ raw: Double) -> Double {
        guard raw.isFinite, raw > 0 else { return Tokens.defaultTimeoutSeconds }
        return max(raw, Tokens.minTimeoutSeconds)
    }
}
