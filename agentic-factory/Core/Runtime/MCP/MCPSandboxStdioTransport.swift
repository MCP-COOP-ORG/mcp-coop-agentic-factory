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

    private var channel: SandboxStreamingProcessChannel?
    private var innerTransport: StdioTransport?
    private var innerStream: AsyncThrowingStream<Data, Swift.Error>?
    private var isConnected: Bool = false

    public init(
        executablePath: String,
        arguments: [String] = [],
        workingDirectoryURL: URL,
        authority: WorkspaceAuthority,
        allowedRoots: [URL] = [],
        scopedServerSecrets: [String: String] = [:],
        logger: Logger? = nil
    ) {
        self.executablePath = executablePath
        self.arguments = arguments
        self.workingDirectoryURL = workingDirectoryURL
        self.authority = authority
        self.allowedRoots = allowedRoots
        self.scopedServerSecrets = scopedServerSecrets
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
            scopedServerSecrets: scopedServerSecrets
        )
        self.channel = runningChannel

        let stdio = StdioTransport(
            input: runningChannel.stdoutReadDescriptor,
            output: runningChannel.stdinWriteDescriptor,
            logger: logger
        )
        try await stdio.connect()
        self.innerTransport = stdio
        self.innerStream = await stdio.receive()
        self.isConnected = true
        logger.debug("MCPSandboxStdioTransport connected successfully")
    }

    public func disconnect() async {
        guard isConnected else { return }
        isConnected = false
        innerStream = nil

        if let innerTransport {
            await innerTransport.disconnect()
            self.innerTransport = nil
        }
        if let channel {
            await channel.terminate()
            self.channel = nil
        }
        logger.debug("MCPSandboxStdioTransport disconnected")
    }

    // MARK: - Передача и приём сообщений

    public func send(_ data: Data) async throws {
        guard isConnected, let innerTransport else {
            throw MCPError.transportError(Errno(rawValue: ENOTCONN))
        }
        try await innerTransport.send(data)
    }

    public func receive() -> AsyncThrowingStream<Data, Swift.Error> {
        guard let innerStream else {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: MCPError.transportError(Errno(rawValue: ENOTCONN)))
            }
        }
        return innerStream
    }

    // MARK: - Диагностика

    /// Возвращает кольцевой буфер недавних строк `stderr` дочернего процесса.
    public func recentStderrLines() -> [String] {
        channel?.recentStderrLines() ?? []
    }
}
