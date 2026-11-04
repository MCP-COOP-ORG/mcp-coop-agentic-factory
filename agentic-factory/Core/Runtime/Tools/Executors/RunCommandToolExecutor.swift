//
//  RunCommandToolExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Изолированный исполнитель инструмента run_command(command, working_directory?, timeout_ms?) внутри песочницы Seatbelt (SandboxProcessRunner) со стерильным окружением (SDD AC-5 / SRP / OCP / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель запуска терминальных команд в двухконтурной песочнице `SandboxExecuting` (`run_command` — `AC-5`).
nonisolated public struct RunCommandToolExecutor: AgentToolExecuting, Sendable {
    private enum Labels {
        static let defaultWorkdir = "."
        static let exitCodeLinePrefix = "exit_code: "
        static let durationLinePrefix = "duration_ms: "
        static let timedOutLinePrefix = "timed_out: "
        static let stdoutHeader = "stdout:\n"
        static let stderrHeader = "stderr:\n"
        static let sandboxErrorPrefix = "Sandbox execution failed: "
    }

    public let kind: AgentToolKind = .runCommand
    private let sandboxExecutor: any SandboxExecuting
    private let boundaryValidator: any WorkspaceBoundaryValidating

    public init(
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer()
    ) {
        self.sandboxExecutor = sandboxExecutor
        self.boundaryValidator = boundaryValidator
    }

    public func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        do {
            let args = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            let command = try AgentToolArgumentDecoder.requireString(AgentToolTokens.commandParam, in: args)
            let rawWorkdir = AgentToolArgumentDecoder.optionalString(
                AgentToolTokens.workingDirectoryParam,
                in: args
            ) ?? Labels.defaultWorkdir

            let resolvedWorkdir = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: rawWorkdir,
                intent: .read,
                context: context,
                boundaryValidator: boundaryValidator
            )

            let rawTimeout = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.timeoutMsParam, in: args)
                ?? AgentToolTokens.defaultCommandTimeoutMs
            let clampedTimeout = min(
                AgentToolTokens.maxCommandTimeoutMs,
                max(AgentToolTokens.minCommandTimeoutMs, rawTimeout)
            )

            let spec = SandboxCommandSpec(
                executablePath: AgentToolTokens.defaultShellExecutablePath,
                arguments: [AgentToolTokens.shellCommandFlag, command],
                workingDirectoryURL: resolvedWorkdir.canonicalURL,
                timeoutMilliseconds: clampedTimeout,
                tier: .seatbeltProcess
            )

            do {
                let executionResult = try await sandboxExecutor.execute(
                    command: spec,
                    authority: context.workspaceAuthority
                )

                var lines: [String] = [
                    "\(Labels.exitCodeLinePrefix)\(executionResult.exitCode)",
                    "\(Labels.durationLinePrefix)\(executionResult.durationMilliseconds)",
                    "\(Labels.timedOutLinePrefix)\(executionResult.wasTimedOut)"
                ]

                let stdout = executionResult.stdoutUTF8
                if !stdout.isEmpty {
                    lines.append("\(Labels.stdoutHeader)\(stdout)")
                }

                let stderr = executionResult.stderrUTF8
                if !stderr.isEmpty {
                    lines.append("\(Labels.stderrHeader)\(stderr)")
                }

                let formatted = AgentToolArgumentDecoder.truncateOutputIfNeeded(lines.joined(separator: "\n"))
                let isCommandFailure = (executionResult.exitCode != 0 || executionResult.wasTimedOut)

                return AgentToolResult(
                    toolCallID: callID,
                    toolName: kind.rawValue,
                    content: formatted,
                    isError: isCommandFailure
                )
            } catch {
                return AgentToolResult(
                    toolCallID: callID,
                    toolName: kind.rawValue,
                    content: "\(Labels.sandboxErrorPrefix)\(error)",
                    isError: true
                )
            }
        } catch let validationError {
            return AgentToolResult(
                toolCallID: callID,
                toolName: kind.rawValue,
                content: validationError.message,
                isError: true
            )
        }
    }
}
