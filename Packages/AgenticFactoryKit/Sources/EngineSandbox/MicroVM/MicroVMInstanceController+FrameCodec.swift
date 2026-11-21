// ABOUTME: EngineSandbox/MicroVM/MicroVMInstanceController+FrameCodec.swift
// ROLE: Спецификация инстанса, RPC-контракты и фреймированный JSON-кодек гостевого протокола vsock с poll/read/write.
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI/Virtualization и удержание сырых указателей за пределами синхронных вызовов.
// CONTEXT: Модуль EngineSandbox (MicroVM) пакета AgenticFactoryKit.

package import Domain
package import Foundation
import Darwin

// MARK: - Спецификация, RPC-контракт и результат вызова Micro-VM

/// Конфигурация запуска одного экземпляра `Micro-VM` с жёстким разделением `readOnly` воркспейса и `upperDir` оверлея.
package struct MicroVMInstanceSpec: Sendable, Equatable {
    private static let minimumCPUCount = 1

    package let workspaceRootURL: URL
    package let upperDirectoryURL: URL
    package let installedImage: MicroVMInstalledImage
    package let cpuCount: Int
    package let memoryBytes: UInt64
    package let guestAgentPort: UInt32

    package init(
        workspaceRootURL: URL,
        upperDirectoryURL: URL,
        installedImage: MicroVMInstalledImage,
        cpuCount: Int = SandboxTokens.microVMDefaultCPUCount,
        memoryBytes: UInt64 = SandboxTokens.microVMDefaultMemoryBytes,
        guestAgentPort: UInt32 = SandboxTokens.microVMGuestAgentVsockPort
    ) {
        self.workspaceRootURL = workspaceRootURL.resolvingSymlinksInPath().standardizedFileURL
        self.upperDirectoryURL = upperDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        self.installedImage = installedImage
        self.cpuCount = max(Self.minimumCPUCount, cpuCount)
        self.memoryBytes = memoryBytes
        self.guestAgentPort = guestAgentPort
    }
}

/// Результат выполнения команды внутри гостевой `Micro-VM` с путём к эфемерному слою мутаций `upperDirectoryURL`.
package struct MicroVMCommandResult: Sendable, Equatable {
    package let executionResult: SandboxExecutionResult
    // periphery:ignore
    package let upperDirectoryURL: URL

    package init(executionResult: SandboxExecutionResult, upperDirectoryURL: URL) {
        self.executionResult = executionResult
        self.upperDirectoryURL = upperDirectoryURL
    }
}

/// JSON-запрос к гостевому агенту внутри `Micro-VM` поверх `VZVirtioSocketDevice`.
package struct MicroVMGuestCommandRequest: Sendable, Equatable, Codable {
    package let executablePath: String
    package let arguments: [String]
    package let workingDirectoryPath: String
    package let environment: [String: String]
    package let httpProxy: String?, httpsProxy: String?, stdinBase64: String?
    package let timeoutMilliseconds: Int

    package init(
        executablePath: String,
        arguments: [String],
        workingDirectoryPath: String,
        environment: [String: String],
        stdinPayload: Data?,
        timeoutMilliseconds: Int
    ) {
        self.executablePath = executablePath
        self.arguments = arguments
        self.workingDirectoryPath = workingDirectoryPath
        self.environment = environment
        self.httpProxy = environment[SandboxTokens.envKeyHTTPProxy]
        self.httpsProxy = environment[SandboxTokens.envKeyHTTPSProxy]
        self.stdinBase64 = stdinPayload?.base64EncodedString()
        self.timeoutMilliseconds = timeoutMilliseconds
    }
}

/// JSON-ответ гостевого агента `Micro-VM` с захваченными `stdout`/`stderr` и кодом возврата.
package struct MicroVMGuestCommandResponse: Sendable, Equatable, Codable {
    package let exitCode: Int32
    package let stdoutBase64: String, stderrBase64: String
    package let wasTimedOut: Bool

    // periphery:ignore
    package init(exitCode: Int32, stdout: Data = Data(), stderr: Data = Data(), wasTimedOut: Bool = false) {
        self.exitCode = exitCode
        self.stdoutBase64 = stdout.base64EncodedString()
        self.stderrBase64 = stderr.base64EncodedString()
        self.wasTimedOut = wasTimedOut
    }
}

// MARK: - Фреймированный JSON-кодек гостевого протокола vsock

/// Длина-префиксный (`4-byte big-endian UInt32`) JSON-кодек фреймов гостевого протокола `vsock`.
package enum MicroVMGuestFrameCodec: Sendable {
    private enum CodecTokens {
        static let byteShiftBits: UInt32 = 8
        static let singlePollDescriptorCount: nfds_t = 1
        static let frameTooLargeMessage = "Micro-VM guest RPC frame exceeds maximum allowed size."
        static let truncatedHeaderMessage = "Truncated Micro-VM frame header."
        static let incompletePayloadMessage = "Invalid or incomplete Micro-VM frame payload."
        static let oversizedResponsePrefix = "Micro-VM guest returned oversized frame ("
        static let oversizedResponseSuffix = " bytes)."
        static let socketClosedMessage = "Micro-VM guest socket closed prematurely."
        static let writeErrnoPrefix = "vsock write failed with errno "
        static let readErrnoPrefix = "vsock read failed with errno "
        static let pollErrnoPrefix = "vsock poll failed with errno "
    }

    package static func encodeFrame(_ payload: some Encodable) throws(SandboxExecutionError) -> Data {
        do {
            let jsonBytes = try JSONEncoder().encode(payload)
            guard jsonBytes.count <= SandboxTokens.microVMMaxFramePayloadBytes else {
                throw SandboxExecutionError.processLaunchFailed(reason: CodecTokens.frameTooLargeMessage)
            }
            var bigEndianLength = UInt32(jsonBytes.count).bigEndian
            // Передача локального UInt32 по адресу валидна на время синхронного копирования Data(bytes:count:).
            var framed = unsafe Data(bytes: &bigEndianLength, count: SandboxTokens.microVMFrameHeaderByteCount)
            framed.append(jsonBytes)
            return framed
        } catch let error as SandboxExecutionError {
            throw error
        } catch {
            throw .processLaunchFailed(reason: error.localizedDescription)
        }
    }

    package static func decodeFrame<T: Decodable>(_ type: T.Type,
                                                  from framedData: Data) throws(SandboxExecutionError) -> T {
        guard framedData.count >= SandboxTokens.microVMFrameHeaderByteCount else {
            throw .processLaunchFailed(reason: CodecTokens.truncatedHeaderMessage)
        }
        let length = framedData.prefix(SandboxTokens.microVMFrameHeaderByteCount).reduce(UInt32(0)) {
            ($0 << CodecTokens.byteShiftBits) | UInt32($1)
        }
        let start = SandboxTokens.microVMFrameHeaderByteCount
        let total = start + Int(length)
        guard Int(length) <= SandboxTokens.microVMMaxFramePayloadBytes, framedData.count >= total else {
            throw .processLaunchFailed(reason: CodecTokens.incompletePayloadMessage)
        }
        do {
            return try JSONDecoder().decode(type, from: framedData.subdata(in: start ..< total))
        } catch {
            throw .processLaunchFailed(reason: error.localizedDescription)
        }
    }

    /// Выполняет неблокирующий обмен фреймами по файловому дескриптору `vsock` с контролем дедлайна через
    /// `Darwin.poll`.
    package static func exchangeFrame(
        requestFrame: Data,
        overFileDescriptor fd: Int32,
        timeoutMilliseconds: Int
    ) throws(SandboxExecutionError) -> MicroVMGuestCommandResponse {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .milliseconds(max(
            SandboxTokens.minimumDurationMilliseconds,
            timeoutMilliseconds
        )))
        try writeExactBytes(requestFrame, to: fd, deadline: deadline, clock: clock, timeoutMs: timeoutMilliseconds)
        let headerData = try readExactBytes(
            count: SandboxTokens.microVMFrameHeaderByteCount,
            from: fd,
            deadline: deadline,
            clock: clock,
            timeoutMs: timeoutMilliseconds
        )
        let bodyLength = Int(headerData.reduce(UInt32(0)) { ($0 << CodecTokens.byteShiftBits) | UInt32($1) })
        guard bodyLength >= 0, bodyLength <= SandboxTokens.microVMMaxFramePayloadBytes else {
            throw .processLaunchFailed(
                reason: "\(CodecTokens.oversizedResponsePrefix)\(bodyLength)\(CodecTokens.oversizedResponseSuffix)"
            )
        }
        let bodyData = try readExactBytes(
            count: bodyLength,
            from: fd,
            deadline: deadline,
            clock: clock,
            timeoutMs: timeoutMilliseconds
        )
        return try decodeFrame(MicroVMGuestCommandResponse.self, from: headerData + bodyData)
    }

    private static func writeExactBytes(
        _ data: Data, to fd: Int32, deadline: ContinuousClock.Instant, clock: ContinuousClock, timeoutMs: Int
    ) throws(SandboxExecutionError) {
        var offset = 0
        while offset < data.count {
            try waitForDescriptor(
                fd: fd,
                events: Int16(POLLOUT),
                deadline: deadline,
                clock: clock,
                timeoutMs: timeoutMs
            )
            // Указатель на байты Data валиден в пределах синхронного блока withUnsafeBytes и вызова Darwin.write.
            let written = unsafe data.withUnsafeBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return unsafe Darwin.write(fd, base.advanced(by: offset), data.count - offset)
            }
            if written < 0 {
                if errno == EINTR || errno == EAGAIN {
                    continue
                }
                throw .processLaunchFailed(reason: "\(CodecTokens.writeErrnoPrefix)\(errno)")
            }
            offset += written
        }
    }

    private static func readExactBytes(
        count: Int, from fd: Int32, deadline: ContinuousClock.Instant, clock: ContinuousClock, timeoutMs: Int
    ) throws(SandboxExecutionError) -> Data {
        guard count > 0 else { return Data() }
        var buffer = Data(count: count)
        var offset = 0
        while offset < count {
            try waitForDescriptor(fd: fd, events: Int16(POLLIN), deadline: deadline, clock: clock, timeoutMs: timeoutMs)
            // Изменяемый указатель Data валиден в пределах синхронного блока withUnsafeMutableBytes и вызова
            // Darwin.read.
            let bytesRead = unsafe buffer.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return unsafe Darwin.read(fd, base.advanced(by: offset), count - offset)
            }
            if bytesRead == 0 {
                throw .processLaunchFailed(reason: CodecTokens.socketClosedMessage)
            }
            if bytesRead < 0 {
                if errno == EINTR || errno == EAGAIN {
                    continue
                }
                throw .processLaunchFailed(reason: "\(CodecTokens.readErrnoPrefix)\(errno)")
            }
            offset += bytesRead
        }
        return buffer
    }

    private static func waitForDescriptor(
        fd: Int32, events: Int16, deadline: ContinuousClock.Instant, clock: ContinuousClock, timeoutMs: Int
    ) throws(SandboxExecutionError) {
        while true {
            let remainingMs = SandboxTokens.elapsedMilliseconds(from: clock.now, to: deadline)
            guard clock.now < deadline, remainingMs > 0 else { throw .timedOut(milliseconds: timeoutMs) }
            var pfd = pollfd(fd: fd, events: events, revents: 0)
            // Передача локальной структуры pollfd по адресу валидна на время синхронного вызова Darwin.poll.
            let ready = unsafe Darwin.poll(
                &pfd,
                CodecTokens.singlePollDescriptorCount,
                min(Int32(remainingMs), SandboxTokens.microVMSocketPollSliceMilliseconds)
            )
            if ready > 0 {
                return
            }
            if ready < 0,
               errno != EINTR {
                throw .processLaunchFailed(reason: "\(CodecTokens.pollErrnoPrefix)\(errno)")
            }
        }
    }
}
