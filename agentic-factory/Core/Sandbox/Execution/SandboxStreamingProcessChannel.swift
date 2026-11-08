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
    private let stderrLines = Mutex<[String]>([])
    private let isClosed = Mutex<Bool>(false)

    private init(
        process: Process,
        stdinPipe: Pipe,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        stdinWriteDescriptor: FileDescriptor,
        stdoutReadDescriptor: FileDescriptor
    ) {
        self.process = process
        self.stdinPipe = stdinPipe
        self.stdoutPipe = stdoutPipe
        self.stderrPipe = stderrPipe
        self.stdinWriteDescriptor = stdinWriteDescriptor
        self.stdoutReadDescriptor = stdoutReadDescriptor
    }

    // MARK: - Фабричный запуск процесса под sandbox-exec

    /// Создаёт и запускает дочерний подпроцесс под `/usr/bin/sandbox-exec` со строгой изоляцией корней и стерильным окружением.
    public static func launch(
        executablePath: String,
        arguments: [String],
        workingDirectoryURL: URL,
        authority: WorkspaceAuthority,
        allowedRoots: [URL] = [],
        scopedServerSecrets: [String: String] = [:],
        profileBuilder: SeatbeltProfileBuilder = SeatbeltProfileBuilder(),
        environmentBuilder: CleanEnvironmentBuilder = CleanEnvironmentBuilder()
    ) throws -> SandboxStreamingProcessChannel {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.sandboxExecBinaryPath) else {
            throw ChannelError.executableNotFound(path: SandboxTokens.sandboxExecBinaryPath)
        }
        if executablePath.hasPrefix("/"), !FileManager.default.isExecutableFile(atPath: executablePath) {
            throw ChannelError.executableNotFound(path: executablePath)
        }

        let sessionTempURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(SandboxTokens.tempDirectoryPrefix)\(authority.sessionID.uuidString)", isDirectory: true
        )
        try? SandboxTokens.ensureOwnerOnlyDirectory(at: sessionTempURL)

        let profile = profileBuilder.buildProfile(
            for: authority,
            sessionTempDirectoryURL: sessionTempURL,
            policy: .mcpStdioServer(allowedRoots: allowedRoots, workspaceReadOnly: false, allowedOutboundHostnames: ["*"])
        )

        let process = Process()
        process.executableURL = URL(fileURLWithPath: SandboxTokens.sandboxExecBinaryPath)
        process.arguments = [SandboxTokens.seatbeltProfileFlag, profile, executablePath] + arguments
        process.currentDirectoryURL = workingDirectoryURL
        process.environment = environmentBuilder.buildEnvironment(
            for: authority,
            sessionTempDirectoryURL: sessionTempURL,
            additionalEnvironment: [:],
            scopedServerSecrets: scopedServerSecrets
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

        let channel = SandboxStreamingProcessChannel(
            process: process,
            stdinPipe: inPipe,
            stdoutPipe: outPipe,
            stderrPipe: errPipe,
            stdinWriteDescriptor: inDesc,
            stdoutReadDescriptor: outDesc
        )

        // Асинхронный захват диагностического потока stderr в кольцевой буфер
        let errHandle = errPipe.fileHandleForReading
        errHandle.readabilityHandler = { [weak channel] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            channel?.appendStderr(text)
        }

        return channel
    }

    // MARK: - Кольцевой буфер stderr

    private func appendStderr(_ text: String) {
        let lines = text.components(separatedBy: .newlines).filter { !$0.isEmpty }
        guard !lines.isEmpty else { return }

        stderrLines.withLock { ring in
            ring.append(contentsOf: lines)
            if ring.count > SandboxTokens.mcpStderrRingBufferMaxLines {
                let excess = ring.count - SandboxTokens.mcpStderrRingBufferMaxLines
                ring.removeFirst(excess)
            }
        }
    }

    /// Возвращает последние диагностические строки `stderr` для панели инспектора.
    public func recentStderrLines() -> [String] {
        stderrLines.withLock { Array($0) }
    }

    public var isRunning: Bool {
        process.isRunning
    }

    // MARK: - Детерминированное завершение (SIGTERM -> SIGKILL)

    /// Выполняет корректную остановку процесса внутри защищённого щита отмены задачи.
    public func terminate() async {
        await withTaskCancellationShield {
            let alreadyClosed = isClosed.withLock { closed in
                if closed { return true }
                closed = true
                return false
            }
            guard !alreadyClosed else { return }

            stderrPipe.fileHandleForReading.readabilityHandler = nil

            if process.isRunning {
                process.terminate()
                let graceMs = SandboxTokens.mcpProcessShutdownGraceMilliseconds
                let deadline = ContinuousClock.now + .milliseconds(graceMs)
                while process.isRunning && ContinuousClock.now < deadline {
                    try? await Task.sleep(for: .milliseconds(25))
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
        stderrPipe.fileHandleForReading.readabilityHandler = nil
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
        }
        try? stdinPipe.fileHandleForWriting.close()
        try? stdoutPipe.fileHandleForReading.close()
        try? stderrPipe.fileHandleForReading.close()
    }
}
