//
//  MCPSandboxStdioTransport.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/MCP
//  Изолированный Stdio транспорт для modelcontextprotocol/swift-sdk поверх macOS Seatbelt sandbox-exec (AC-2, AC-3 / Sendable / Zero Magic)
//

import Darwin
import Foundation
import Logging
import MCP
#if canImport(System)
import System
#else
@preconcurrency import SystemPackage
#endif

// MARK: - Изолированный Stdio-транспорт под sandbox-exec (MCPSandboxStdioTransport)

/// Реализация `MCP.Transport` поверх долгоживущего дочернего процесса под управлением `SeatbeltProfileBuilder` (`AC-2`).
public actor MCPSandboxStdioTransport: Transport {
    public nonisolated let logger: Logger

    private let executablePath: String
    private let arguments: [String]
    private let workingDirectoryURL: URL
    private let authority: WorkspaceAuthority
    private let allowedRoots: [URL]
    private let scopedServerSecrets: [String: String]
    private let egressProxyEndpoint: SandboxEgressProxyEndpoint?

    private var channel: SandboxStreamingProcessChannel?
    private var stdioTransport: StdioTransport?
    private var messageStream: AsyncThrowingStream<Data, Swift.Error>?
    private var cachedStderrLines: [String] = []
    private var isConnected: Bool = false

    public init(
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
            label: "mcp.transport.sandbox.stdio",
            factory: { _ in SwiftLogNoOpLogHandler() }
        )
    }

    // MARK: - Жизненный цикл соединения (connect / disconnect)

    public func connect() async throws {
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
        logger.debug("MCPSandboxStdioTransport connected successfully")
    }

    public func disconnect() async {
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
        logger.debug("MCPSandboxStdioTransport disconnected")
    }

    // MARK: - Передача и приём сообщений

    public func send(_ data: Data) async throws {
        guard isConnected, let stdioTransport else {
            throw MCPError.transportError(Errno(rawValue: ENOTCONN))
        }
        try await stdioTransport.send(data)
    }

    public func receive() -> AsyncThrowingStream<Data, Swift.Error> {
        guard isConnected, let messageStream else {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: MCPError.connectionClosed)
            }
        }
        return messageStream
    }

    // MARK: - Диагностика

    /// Возвращает кольцевой буфер недавних строк `stderr` дочернего процесса.
    public func recentStderrLines() -> [String] {
        if let channel {
            let liveLines = channel.recentStderrLines()
            cachedStderrLines = liveLines
            return liveLines
        }
        return cachedStderrLines
    }
}
