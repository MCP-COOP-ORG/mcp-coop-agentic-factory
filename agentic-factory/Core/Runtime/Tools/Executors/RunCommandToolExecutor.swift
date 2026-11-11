//
//  RunCommandToolExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Изолированный исполнитель инструмента run_command(command, working_directory?, timeout_ms?) внутри песочницы Seatbelt (SandboxProcessRunner) со стерильным окружением (SDD AC-5 / SRP / OCP / DRY / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель запуска терминальных команд в двухконтурной песочнице `SandboxExecuting` (`run_command` — `AC-5`).
nonisolated public struct RunCommandToolExecutor: AgentToolExecuting, Sendable {
    private enum Labels {
        static let exitCodeLinePrefix = "exit_code: "
        static let durationLinePrefix = "duration_ms: "
        static let timedOutLinePrefix = "timed_out: "
        static let stdoutHeader = "stdout:\n"
        static let stderrHeader = "stderr:\n"
        static let sandboxErrorPrefix = "Sandbox execution failed: "
    }

    public typealias EgressProxyEndpointProvider = @Sendable () async -> SandboxEgressProxyEndpoint?

    public let kind: AgentToolKind = .runCommand
    private let sandboxExecutor: any SandboxExecuting
    private let boundaryValidator: any WorkspaceBoundaryValidating
    private let permissionGate: (any CommandPermissionGating)?
    private let egressProxyEndpointProvider: EgressProxyEndpointProvider?

    public init(
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer(),
        permissionGate: (any CommandPermissionGating)? = nil,
        egressProxyEndpointProvider: EgressProxyEndpointProvider? = nil
    ) {
        self.sandboxExecutor = sandboxExecutor
        self.boundaryValidator = boundaryValidator
        self.permissionGate = permissionGate
        self.egressProxyEndpointProvider = egressProxyEndpointProvider
    }

    public func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(callID: callID, argumentsJSON: argumentsJSON) { args throws(AgentToolValidationError) in
            let command = try AgentToolArgumentDecoder.requireString(AgentToolTokens.commandParam, in: args)
            let rawWorkdir = AgentToolArgumentDecoder.optionalString(
                AgentToolTokens.workingDirectoryParam,
                in: args
            ) ?? AgentToolTokens.currentDirectoryDot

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

            if let permissionGate {
                let gateDecision = await permissionGate.evaluate(
                    commandLine: command,
                    workingDirectoryURL: resolvedWorkdir.canonicalURL,
                    context: context
                )
                if case let .deny(reason) = gateDecision {
                    return errorResult(callID: callID, content: reason)
                }
            }

            let spec = SandboxCommandSpec(
                executablePath: AgentToolTokens.defaultShellExecutablePath,
                arguments: [AgentToolTokens.shellCommandFlag, command],
                workingDirectoryURL: resolvedWorkdir.canonicalURL,
                timeoutMilliseconds: clampedTimeout,
                tier: .seatbeltProcess
            )

            let proxyEndpoint = await egressProxyEndpointProvider?()

            do {
                let executionResult = try await sandboxExecutor.execute(
                    command: spec,
                    authority: context.workspaceAuthority,
                    egressProxyEndpoint: proxyEndpoint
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

                let formatted = AgentToolArgumentDecoder.truncateOutputIfNeeded(
                    lines.joined(separator: AgentToolTokens.newlineString)
                )
                if executionResult.exitCode != 0 || executionResult.wasTimedOut {
                    return errorResult(callID: callID, content: formatted)
                }
                return successResult(callID: callID, content: formatted)
            } catch {
                return errorResult(callID: callID, content: "\(Labels.sandboxErrorPrefix)\(error)")
            }
        }
    }
}
