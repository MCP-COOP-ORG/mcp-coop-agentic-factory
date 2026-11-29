// ABOUTME: EngineSandbox/Boundary/BoundaryProcessExecutor.swift
// ROLE: Лёгкий не-Seatbelt исполнитель служебных процессов со стерильным Clean ENV для общих примитивов Boundary/MicroVM.
// BOUNDARIES: Запрещены импорты Seatbelt/MicroVM, UI-зависимости и проброс родительского ProcessInfo.environment.
// CONTEXT: Разрывает циклическую связность между EngineSandbox/MicroVM и EngineSandbox/Seatbelt.

import Domain
import Foundation

/// Минималистичный исполнитель служебных команд со стерильным окружением `CleanEnvironmentBuilder` без зависимости от
/// `Seatbelt`.
struct BoundaryProcessExecutor: SandboxExecuting, Sendable {
    private let environmentBuilder: CleanEnvironmentBuilder

    init(environmentBuilder: CleanEnvironmentBuilder = CleanEnvironmentBuilder()) {
        self.environmentBuilder = environmentBuilder
    }

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        guard FileManager.default.isExecutableFile(atPath: command.executablePath) else {
            throw .executableNotFound(path: command.executablePath)
        }
        let sessionTempURL = try CleanEnvironmentBuilder.prepareSessionTempDirectory(for: authority)
        let environment = environmentBuilder.buildEnvironment(
            for: authority,
            sessionTempDirectoryURL: sessionTempURL,
            additionalEnvironment: command.additionalEnvironment
        )
        return try await runProcess(command: command, environment: environment)
    }

    private func runProcess(
        command: SandboxCommandSpec,
        environment: [String: String]
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        do {
            return try await Task.detached {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: command.executablePath)
                process.arguments = command.arguments
                process.currentDirectoryURL = command.workingDirectoryURL
                process.environment = environment

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe

                let startedAt = Date()
                try process.run()

                let stdoutHandle = stdoutPipe.fileHandleForReading
                let stderrHandle = stderrPipe.fileHandleForReading
                async let stdoutTask: Data = Task.detached {
                    let data = stdoutHandle.readDataToEndOfFile()
                    try? stdoutHandle.close()
                    return data
                }.value
                async let stderrTask: Data = Task.detached {
                    let data = stderrHandle.readDataToEndOfFile()
                    try? stderrHandle.close()
                    return data
                }.value

                let (stdoutData, stderrData) = await (stdoutTask, stderrTask)
                process.waitUntilExit()
                let durationMs = max(
                    0,
                    Int(Date().timeIntervalSince(startedAt) * Double(SandboxSecurityTokens.millisecondsPerSecond))
                )
                return SandboxExecutionResult(
                    exitCode: process.terminationStatus,
                    stdout: stdoutData,
                    stderr: stderrData,
                    durationMilliseconds: durationMs,
                    wasTimedOut: false,
                    wasOutputTruncated: false
                )
            }.value
        } catch {
            throw .processLaunchFailed(reason: error.localizedDescription)
        }
    }
}
