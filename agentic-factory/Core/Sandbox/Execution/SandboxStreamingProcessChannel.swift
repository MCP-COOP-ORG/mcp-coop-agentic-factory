//
//  SandboxStreamingProcessChannel.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Execution
//  Потокобезопасный канал двунаправленного потокового ввода-вывода под macOS Seatbelt sandbox-exec для Stdio MCP-серверов (AC-2, AC-3 / Sendable / Zero Magic)
//

import Darwin
import Foundation
import Synchronization
#if canImport(System)
import System
#else
@preconcurrency import SystemPackage
#endif

/// Потокобезопасный канал долгоживущего подпроцесса MCP-сервера в `Seatbelt`-песочнице (`AC-2`, `AC-3`).
nonisolated public final class SandboxStreamingProcessChannel: Sendable {
    // MARK: - Ошибки запуска канала (ChannelError)

    public enum ChannelError: Error, LocalizedError, Sendable {
        case launchFailed(reason: String)
        case executableNotFound(path: String)

        public var errorDescription: String? {
            switch self {
            case let .launchFailed(reason):
                return "Failed to launch sandboxed MCP process: \(reason)"
            case let .executableNotFound(path):
                return "Executable for MCP server not found at path: \(path)"
            }
        }
    }

    private let process: Process
    private let stdinPipe: Pipe
    private let stdoutPipe: Pipe
    private let stderrPipe: Pipe
    public let stdinWriteDescriptor: FileDescriptor
    public let stdoutReadDescriptor: FileDescriptor
    private let stderrReadDescriptor: FileDescriptor
    private let stderrState = Mutex<(lines: [String], remainder: Data)>(([], Data()))
    private let isClosed = Mutex<Bool>(false)

    private init(
        process: Process,
        stdinPipe: Pipe,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        stdinWriteDescriptor: FileDescriptor,
        stdoutReadDescriptor: FileDescriptor,
        stderrReadDescriptor: FileDescriptor
    ) {
        self.process = process
        self.stdinPipe = stdinPipe
        self.stdoutPipe = stdoutPipe
        self.stderrPipe = stderrPipe
        self.stdinWriteDescriptor = stdinWriteDescriptor
        self.stdoutReadDescriptor = stdoutReadDescriptor
        self.stderrReadDescriptor = stderrReadDescriptor
    }

    // MARK: - Фабричный запуск процесса под sandbox-exec

    /// Создаёт и запускает дочерний подпроцесс под `/usr/bin/sandbox-exec` со строгой изоляцией корней, стерильным окружением и опциональным loopback-прокси (`AC-2`, `AC-3`, `AC-7`).
    public static func launch(
        executablePath: String,
        arguments: [String],
        workingDirectoryURL: URL,
        authority: WorkspaceAuthority,
        allowedRoots: [URL] = [],
        scopedServerSecrets: [String: String] = [:],
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil,
        profileBuilder: SeatbeltProfileBuilder = SeatbeltProfileBuilder(),
        environmentBuilder: CleanEnvironmentBuilder = CleanEnvironmentBuilder()
    ) throws -> SandboxStreamingProcessChannel {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.sandboxExecBinaryPath) else {
            throw ChannelError.executableNotFound(path: SandboxTokens.sandboxExecBinaryPath)
        }
        if executablePath.hasPrefix(SandboxTokens.pathSeparator), !FileManager.default.isExecutableFile(atPath: executablePath) {
            throw ChannelError.executableNotFound(path: executablePath)
        }

        let sessionTempURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(SandboxTokens.tempDirectoryPrefix)\(authority.sessionID.uuidString)", isDirectory: true
        )
        try? SandboxTokens.ensureOwnerOnlyDirectory(at: sessionTempURL)

        let profile = profileBuilder.buildProfile(
            for: authority,
            sessionTempDirectoryURL: sessionTempURL,
            policy: .mcpStdioServer(
                allowedRoots: allowedRoots,
                workspaceReadOnly: false,
                allowedOutboundHostnames: [SandboxTokens.wildcardHostname]
            ),
            egressProxyEndpoint: egressProxyEndpoint
        )

        let process = Process()
        process.executableURL = URL(fileURLWithPath: SandboxTokens.sandboxExecBinaryPath)
        process.arguments = [SandboxTokens.seatbeltProfileFlag, profile, executablePath] + arguments
        process.currentDirectoryURL = workingDirectoryURL
        process.environment = environmentBuilder.buildEnvironment(
            for: authority,
            sessionTempDirectoryURL: sessionTempURL,
            additionalEnvironment: [:],
            scopedServerSecrets: scopedServerSecrets,
            egressProxyEndpoint: egressProxyEndpoint
        )

        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()

        process.standardInput = inPipe
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            throw ChannelError.launchFailed(reason: error.localizedDescription)
        }

        let inDesc = FileDescriptor(rawValue: inPipe.fileHandleForWriting.fileDescriptor)
        let outDesc = FileDescriptor(rawValue: outPipe.fileHandleForReading.fileDescriptor)
        let errDesc = FileDescriptor(rawValue: errPipe.fileHandleForReading.fileDescriptor)

        let errFlags = fcntl(errDesc.rawValue, F_GETFL)
        if errFlags >= 0 {
            _ = fcntl(errDesc.rawValue, F_SETFL, errFlags | O_NONBLOCK)
        }

        let channel = SandboxStreamingProcessChannel(
            process: process,
            stdinPipe: inPipe,
            stdoutPipe: outPipe,
            stderrPipe: errPipe,
            stdinWriteDescriptor: inDesc,
            stdoutReadDescriptor: outDesc,
            stderrReadDescriptor: errDesc
        )

        return channel
    }

    // MARK: - Неблокирующее чтение кольцевого буфера stderr

    private func drainAvailableStderr() {
        guard !isClosed.withLock({ $0 }) else { return }
        var chunkBuffer = [UInt8](repeating: 0, count: 4096)
        var collected = Data()
        while true {
            let bytesRead = Darwin.read(stderrReadDescriptor.rawValue, &chunkBuffer, chunkBuffer.count)
            if bytesRead > 0 {
                collected.append(contentsOf: chunkBuffer[..<bytesRead])
            } else {
                break
            }
        }
        guard !collected.isEmpty else { return }

        stderrState.withLock { state in
            state.remainder.append(collected)
            guard let text = String(data: state.remainder, encoding: .utf8) else { return }
            state.remainder.removeAll(keepingCapacity: true)
            let newLines = text.components(separatedBy: .newlines).filter { !$0.isEmpty }
            guard !newLines.isEmpty else { return }
            state.lines.append(contentsOf: newLines)
            if state.lines.count > SandboxTokens.mcpStderrRingBufferMaxLines {
                let excess = state.lines.count - SandboxTokens.mcpStderrRingBufferMaxLines
                state.lines.removeFirst(excess)
            }
        }
    }

    /// Возвращает последние диагностические строки `stderr` для панели инспектора.
    public func recentStderrLines() -> [String] {
        drainAvailableStderr()
        return stderrState.withLock { Array($0.lines) }
    }

    public var isRunning: Bool {
        process.isRunning
    }

    // MARK: - Детерминированное завершение (SIGTERM -> SIGKILL)

    /// Выполняет корректную остановку процесса внутри защищённого щита отмены задачи.
    public func terminate() async {
        await withTaskCancellationShield {
            drainAvailableStderr()
            let alreadyClosed = isClosed.withLock { closed in
                if closed { return true }
                closed = true
                return false
            }
            guard !alreadyClosed else { return }

            if process.isRunning {
                process.terminate()
                let graceMs = SandboxTokens.mcpProcessShutdownGraceMilliseconds
                let deadline = ContinuousClock.now + .milliseconds(graceMs)
                while process.isRunning && ContinuousClock.now < deadline {
                    try? await Task.sleep(for: .milliseconds(SandboxTokens.mcpProcessTerminationPollMilliseconds))
                }
                if process.isRunning {
                    kill(process.processIdentifier, SIGKILL)
                }
            }

            try? stdinPipe.fileHandleForWriting.close()
            try? stdoutPipe.fileHandleForReading.close()
            try? stderrPipe.fileHandleForReading.close()
        }
    }

    deinit {
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
        }
        try? stdinPipe.fileHandleForWriting.close()
        try? stdoutPipe.fileHandleForReading.close()
        try? stderrPipe.fileHandleForReading.close()
    }
}
