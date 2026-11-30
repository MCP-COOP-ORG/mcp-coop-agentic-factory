// ABOUTME: EngineRuntime/MCP/MCPSandboxStdioTransport.swift
// ROLE: Изолированный Stdio-транспорт MCP поверх дочернего процесса под macOS Seatbelt sandbox-exec.
// BOUNDARIES: Внутренний actor-адаптер транспорта SDK MCP (internal import MCP); запрещено экспортировать типы MCP наружу модуля.
// CONTEXT: Создаётся в MCPSessionPool+Connection для безопасного запуска локальных Stdio MCP-серверов с профилем песочницы EngineSandbox.

internal import Logging
internal import MCP
import Darwin
import Domain
import EngineSandbox
import Foundation
import System

private enum MCPSandboxStdioTransportTokens: Sendable {
    static let defaultLoggerLabel = "mcp.transport.sandbox.stdio"
    static let connectedDebugMessage = "MCPSandboxStdioTransport connected successfully"
    static let disconnectedDebugMessage = "MCPSandboxStdioTransport disconnected"
}

/// Внутренняя реализация `MCP.Transport` поверх долгоживущего канала `SandboxStreamingProcessChannel`.
actor MCPSandboxStdioTransport: Transport {
    nonisolated let logger: Logger

    private let executablePath: String
    private let arguments: [String]
    private let workingDirectoryURL: URL
    private let authority: WorkspaceAuthority
    private let allowedRoots: [URL]
    private let scopedServerSecrets: [String: String]
    private let egressProxyEndpoint: SandboxEgressProxyEndpoint?

    private var channel: SandboxStreamingProcessChannel?
    private var stdioTransport: StdioTransport?
    private var messageStream: AsyncThrowingStream<Data, any Error>?
    private var cachedStderrLines: [String] = []
    private var isConnected: Bool = false

    init(
        executablePath: String,
        arguments: [String] = [],
        workingDirectoryURL: URL,
        authority: WorkspaceAuthority,
        allowedRoots: [URL] = [],
        scopedServerSecrets: [String: String] = [:],
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil,
        logger: Logger? = nil
    ) {
        self.executablePath = executablePath
        self.arguments = arguments
        self.workingDirectoryURL = workingDirectoryURL
        self.authority = authority
        self.allowedRoots = allowedRoots
        self.scopedServerSecrets = scopedServerSecrets
        self.egressProxyEndpoint = egressProxyEndpoint
        self.logger = logger ?? Logger(
            label: MCPSandboxStdioTransportTokens.defaultLoggerLabel,
            factory: { _ in SwiftLogNoOpLogHandler() }
        )
    }

    func connect() async throws {
        guard !isConnected else { return }

        let runningChannel = try SandboxStreamingProcessChannel.launch(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectoryURL: workingDirectoryURL,
            authority: authority,
            allowedRoots: allowedRoots,
            scopedServerSecrets: scopedServerSecrets,
            egressProxyEndpoint: egressProxyEndpoint
        )
        let innerTransport = StdioTransport(
            input: runningChannel.stdoutReadDescriptor,
            output: runningChannel.stdinWriteDescriptor,
            logger: logger
        )
        do {
            try await innerTransport.connect()
        } catch {
            await runningChannel.terminate()
            throw error
        }

        self.channel = runningChannel
        self.stdioTransport = innerTransport
        self.messageStream = await innerTransport.receive()
        self.cachedStderrLines = []
        self.isConnected = true
        logger.debug("\(MCPSandboxStdioTransportTokens.connectedDebugMessage)")
    }

    func disconnect() async {
        guard isConnected else { return }
        isConnected = false

        if let channel {
            cachedStderrLines = channel.recentStderrLines()
        }
        if let stdioTransport {
            await stdioTransport.disconnect()
            self.stdioTransport = nil
        }
        if let channel {
            await channel.terminate()
            self.channel = nil
        }
        messageStream = nil
        logger.debug("\(MCPSandboxStdioTransportTokens.disconnectedDebugMessage)")
    }

    func send(_ data: Data) async throws {
        guard isConnected, let stdioTransport else {
            throw MCPError.transportError(Errno(rawValue: ENOTCONN))
        }
        try await stdioTransport.send(data)
    }

    func receive() -> AsyncThrowingStream<Data, any Error> {
        guard isConnected, let messageStream else {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: MCPError.connectionClosed)
            }
        }
        return messageStream
    }

    /// Возвращает кольцевой буфер последних строк `stderr` изолированного дочернего процесса.
    func recentStderrLines() -> [String] {
        if let channel {
            let liveLines = channel.recentStderrLines()
            cachedStderrLines = liveLines
            return liveLines
        }
        return cachedStderrLines
    }
}
