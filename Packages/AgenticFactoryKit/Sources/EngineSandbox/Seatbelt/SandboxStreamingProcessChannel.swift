// ABOUTME: EngineSandbox/Seatbelt/SandboxStreamingProcessChannel.swift
// ROLE: Потокобезопасный канал двунаправленного потокового ввода-вывода под macOS Seatbelt для долгоживущих Stdio MCP-серверов.
// BOUNDARIES: Запрещены парсинг JSON-RPC протокола MCP, UI-зависимости и блокирующее ожидание чтения stderr.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
package import Foundation
package import System
import Darwin
import Synchronization

/// Потокобезопасный канал долгоживущего подпроцесса MCP-сервера внутри `Seatbelt`-песочницы.
package final class SandboxStreamingProcessChannel: Sendable {
    // MARK: - Константы и ошибки канала

    private enum ChannelTokens {
        static let stderrReadChunkBytes = 4096
        static let launchFailedPrefix = "Failed to launch sandboxed MCP process: "
        static let executableNotFoundPrefix = "Executable for MCP server not found at path: "
    }

    enum ChannelError: Error, LocalizedError, Sendable {
        case launchFailed(reason: String)
        case executableNotFound(path: String)

        var errorDescription: String? {
            switch self {
            case let .launchFailed(reason):
                "\(ChannelTokens.launchFailedPrefix)\(reason)"
            case let .executableNotFound(path):
                "\(ChannelTokens.executableNotFoundPrefix)\(path)"
            }
        }
    }

    private let process: Process
    private let stdinPipe: Pipe
    private let stdoutPipe: Pipe
    private let stderrPipe: Pipe
    package let stdinWriteDescriptor: FileDescriptor
    package let stdoutReadDescriptor: FileDescriptor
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

    /// Создаёт и запускает дочерний подпроцесс под `/usr/bin/sandbox-exec` со строгой изоляцией корней, стерильным
    /// окружением и опциональным loopback-прокси.
    package static func launch(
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
        if executablePath.hasPrefix(SandboxTokens.pathSeparator),
           !FileManager.default.isExecutableFile(atPath: executablePath) {
            throw ChannelError.executableNotFound(path: executablePath)
        }

        let launchSpec = LaunchProcessSpec(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectoryURL: workingDirectoryURL,
            authority: authority,
            allowedRoots: allowedRoots,
            scopedServerSecrets: scopedServerSecrets,
            egressProxyEndpoint: egressProxyEndpoint,
            profileBuilder: profileBuilder,
            environmentBuilder: environmentBuilder
        )
        let process = buildConfiguredProcess(launchSpec)
        return try startProcessAndAttachPipes(process)
    }

    private struct LaunchProcessSpec {
        let executablePath: String
        let arguments: [String]
        let workingDirectoryURL: URL
        let authority: WorkspaceAuthority
        let allowedRoots: [URL]
        let scopedServerSecrets: [String: String]
        let egressProxyEndpoint: SandboxEgressProxyEndpoint?
        let profileBuilder: SeatbeltProfileBuilder
        let environmentBuilder: CleanEnvironmentBuilder
    }

    private static func buildConfiguredProcess(_ spec: LaunchProcessSpec) -> Process {
        let sessionTempURL = (try? CleanEnvironmentBuilder.prepareSessionTempDirectory(for: spec.authority))
            ?? FileManager.default.temporaryDirectory.appendingPathComponent(
                "\(SandboxTokens.tempDirectoryPrefix)\(spec.authority.sessionID.uuidString)",
                isDirectory: true
            )

        let profile = spec.profileBuilder.buildProfile(
            for: spec.authority,
            sessionTempDirectoryURL: sessionTempURL,
            policy: .mcpStdioServer(
                allowedRoots: spec.allowedRoots,
                workspaceReadOnly: false,
                allowedOutboundHostnames: [SandboxTokens.wildcardHostname]
            ),
            egressProxyEndpoint: spec.egressProxyEndpoint
        )

        let process = Process()
        process.executableURL = URL(fileURLWithPath: SandboxTokens.sandboxExecBinaryPath)
        process.arguments = [SandboxTokens.seatbeltProfileFlag, profile, spec.executablePath] + spec.arguments
        process.currentDirectoryURL = spec.workingDirectoryURL
        process.environment = spec.environmentBuilder.buildEnvironment(
            for: spec.authority,
            sessionTempDirectoryURL: sessionTempURL,
            additionalEnvironment: [:],
            scopedServerSecrets: spec.scopedServerSecrets,
            egressProxyEndpoint: spec.egressProxyEndpoint
        )
        return process
    }

    private static func startProcessAndAttachPipes(_ process: Process) throws -> SandboxStreamingProcessChannel {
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

        return SandboxStreamingProcessChannel(
            process: process,
            stdinPipe: inPipe,
            stdoutPipe: outPipe,
            stderrPipe: errPipe,
            stdinWriteDescriptor: inDesc,
            stdoutReadDescriptor: outDesc,
            stderrReadDescriptor: errDesc
        )
    }

    // MARK: - Неблокирующее чтение кольцевого буфера stderr

    private func drainAvailableStderr() {
        guard !isClosed.withLock({ $0 }) else { return }
        var chunkBuffer = [UInt8](repeating: 0, count: ChannelTokens.stderrReadChunkBytes)
        var collected = Data()
        while true {
            // Буфер chunkBuffer фиксированного размера передаётся синхронно на время вызова Darwin.read.
            let bytesRead = unsafe Darwin.read(stderrReadDescriptor.rawValue, &chunkBuffer, chunkBuffer.count)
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

    /// Возвращает последние диагностические строки `stderr` из кольцевого буфера.
    package func recentStderrLines() -> [String] {
        drainAvailableStderr()
        return stderrState.withLock { Array($0.lines) }
    }

    // periphery:ignore
    package var isRunning: Bool {
        process.isRunning
    }

    // MARK: - Детерминированное завершение (SIGTERM -> SIGKILL)

    /// Выполняет корректную остановку подпроцесса внутри щита отмены задачи (`SIGTERM` -> ожидание -> `SIGKILL`).
    package func terminate() async {
        if #available(macOS 27.0, *) {
            await withTaskCancellationShield {
                await performShutdownSequence()
            }
        } else {
            await Task.detached { [self] in
                await self.performShutdownSequence()
            }.value
        }
    }

    private func performShutdownSequence() async {
        drainAvailableStderr()
        let alreadyClosed = isClosed.withLock { closed in
            if closed {
                return true
            }
            closed = true
            return false
        }
        guard !alreadyClosed else { return }

        if process.isRunning {
            process.terminate()
            let graceMs = SandboxTokens.mcpProcessShutdownGraceMilliseconds
            let deadline = ContinuousClock.now + .milliseconds(graceMs)
            while process.isRunning, ContinuousClock.now < deadline {
                try? await Task.sleep(for: .milliseconds(SandboxTokens.mcpProcessTerminationPollMilliseconds))
            }
            if process.isRunning {
                _ = kill(process.processIdentifier, SIGKILL)
            }
        }

        try? stdinPipe.fileHandleForWriting.close()
        try? stdoutPipe.fileHandleForReading.close()
        try? stderrPipe.fileHandleForReading.close()
    }

    deinit {
        if process.isRunning {
            _ = kill(process.processIdentifier, SIGKILL)
        }
        try? stdinPipe.fileHandleForWriting.close()
        try? stdoutPipe.fileHandleForReading.close()
        try? stderrPipe.fileHandleForReading.close()
    }
}
