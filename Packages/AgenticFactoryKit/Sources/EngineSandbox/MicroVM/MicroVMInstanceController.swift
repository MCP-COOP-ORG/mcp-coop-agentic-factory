// ABOUTME: EngineSandbox/MicroVM/MicroVMInstanceController.swift
// ROLE: Контроллер жизненного цикла Linux Micro-VM на базе Virtualization.framework с VirtioFS RO/OverlayFS и vsock RPC-кодеком.
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI, обращения к VZVirtualMachine вне vmQueue и мутации хостового воркспейса.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
package import Foundation
package import Virtualization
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
            var framed = Data(bytes: &bigEndianLength, count: SandboxTokens.microVMFrameHeaderByteCount)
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
            let written = data.withUnsafeBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return Darwin.write(fd, base.advanced(by: offset), data.count - offset)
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
            let bytesRead = buffer.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return Darwin.read(fd, base.advanced(by: offset), count - offset)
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
            let ready = Darwin.poll(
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

// MARK: - Протокол и контроллер Virtualization.framework

/// Протокол управления экземпляром `Micro-VM` для изоляции `Virtualization.framework` и детерминированного модульного
/// тестирования.
package protocol MicroVMInstanceControlling: Sendable {
    var workspaceRootURL: URL { get }
    var upperDirectoryURL: URL { get }
    func isRunning() async -> Bool
    func startIfNeeded() async throws(SandboxExecutionError)
    func executeGuestCommand(command: SandboxCommandSpec,
                             environment: [String: String]) async throws(SandboxExecutionError) -> MicroVMCommandResult
    func shutdown() async
}

/// Продакшн-контроллер `VZVirtualMachine`, сериализующий все вызовы `Virtualization.framework` строго на выделенной
/// `vmQueue`.
package final class VirtualizationMicroVMInstanceController: MicroVMInstanceControlling, Sendable {
    private enum ControllerTokens {
        static let invalidFileDescriptor: Int32 = -1
        static let socketDeviceNotRunningMessage = "Micro-VM VirtioSocket device is not running."
        static let duplicateFDMessage = "Failed to duplicate vsock file descriptor."
    }

    private final class QueueConfinedVMBox: @unchecked Sendable {
        let vmQueue: DispatchQueue
        var virtualMachine: VZVirtualMachine?
        init(queueLabel: String) {
            self.vmQueue = DispatchQueue(label: queueLabel)
        }
    }

    private final class ActiveConnectionBox: @unchecked Sendable {
        var connection: VZVirtioSocketConnection?
        func closeAndClear() {
            connection?.close(); connection = nil
        }
    }

    package let spec: MicroVMInstanceSpec
    private let vmBox: QueueConfinedVMBox
    package var workspaceRootURL: URL {
        spec.workspaceRootURL
    }

    package var upperDirectoryURL: URL {
        spec.upperDirectoryURL
    }

    package init(spec: MicroVMInstanceSpec) {
        self.spec = spec
        self
            .vmBox =
            QueueConfinedVMBox(queueLabel: "\(SandboxTokens.microVMDispatchQueueLabelPrefix)\(UUID().uuidString)")
    }

    /// Собирает конфигурацию `VZVirtualMachineConfiguration` со строгим `readOnly: true` на воркспейсе хоста и
    /// `readOnly: false` на `upperDir`.
    package static func buildVirtualMachineConfiguration(for spec: MicroVMInstanceSpec) throws(SandboxExecutionError)
        -> VZVirtualMachineConfiguration {
        let config = VZVirtualMachineConfiguration()
        config.cpuCount = min(
            max(spec.cpuCount, VZVirtualMachineConfiguration.minimumAllowedCPUCount),
            VZVirtualMachineConfiguration.maximumAllowedCPUCount
        )
        config.memorySize = min(
            max(spec.memoryBytes, VZVirtualMachineConfiguration.minimumAllowedMemorySize),
            VZVirtualMachineConfiguration.maximumAllowedMemorySize
        )
        config.platform = VZGenericPlatformConfiguration()

        let bootLoader = VZLinuxBootLoader(kernelURL: spec.installedImage.kernelURL)
        bootLoader.commandLine = SandboxTokens.microVMKernelCommandLine
        if let initramfsURL = spec.installedImage.initramfsURL {
            bootLoader.initialRamdiskURL = initramfsURL
        }
        config.bootLoader = bootLoader

        do {
            let rootfsAttachment = try VZDiskImageStorageDeviceAttachment(
                url: spec.installedImage.rootfsURL,
                readOnly: true
            )
            config.storageDevices = [VZVirtioBlockDeviceConfiguration(attachment: rootfsAttachment)]
        } catch {
            throw .microVMRuntimeUnavailable(reason: error.localizedDescription)
        }

        config.entropyDevices = [VZVirtioEntropyDeviceConfiguration()]
        let networkDevice = VZVirtioNetworkDeviceConfiguration()
        networkDevice.attachment = VZNATNetworkDeviceAttachment()
        config.networkDevices = [networkDevice]

        let workspaceFS = VZVirtioFileSystemDeviceConfiguration(tag: SandboxTokens.microVMWorkspaceMountTag)
        workspaceFS.share = VZSingleDirectoryShare(directory: VZSharedDirectory(
            url: spec.workspaceRootURL,
            readOnly: true
        ))
        let upperOverlayFS = VZVirtioFileSystemDeviceConfiguration(tag: SandboxTokens.microVMOverlayUpperMountTag)
        upperOverlayFS.share = VZSingleDirectoryShare(directory: VZSharedDirectory(
            url: spec.upperDirectoryURL,
            readOnly: false
        ))
        config.directorySharingDevices = [workspaceFS, upperOverlayFS]
        config.socketDevices = [VZVirtioSocketDeviceConfiguration()]
        return config
    }

    /// Преобразует путь рабочей директории на хосте в путь внутри гостевой точки монтирования `/mnt/workspace`.
    package static func resolveGuestWorkingDirectoryPath(
        hostWorkingDirectoryURL: URL,
        hostWorkspaceRootURL: URL
    ) throws(SandboxExecutionError) -> String {
        let rootPath = hostWorkspaceRootURL.resolvingSymlinksInPath().standardizedFileURL.path
        let workPath = hostWorkingDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        guard SandboxTokens.isSubpath(workPath, withinRoot: rootPath) else {
            throw .pathOutsideBoundary(path: workPath, rootPath: rootPath)
        }
        guard workPath != rootPath else { return SandboxTokens.microVMGuestWorkspaceMountPath }
        let prefixLength = rootPath == SandboxTokens.pathSeparator ? 1 : rootPath.count + 1
        return "\(SandboxTokens.microVMGuestWorkspaceMountPath)\(SandboxTokens.pathSeparator)\(workPath.dropFirst(prefixLength))"
    }

    package func isRunning() async -> Bool {
        let box = vmBox
        return await withCheckedContinuation { cont in
            box.vmQueue.async { cont.resume(returning: box.virtualMachine?.state == .running) }
        }
    }

    package func startIfNeeded() async throws(SandboxExecutionError) {
        let currentSpec = spec
        let box = vmBox
        let outcome: Result<Void, SandboxExecutionError> = await withCheckedContinuation { continuation in
            box.vmQueue.async {
                if box.virtualMachine?.state == .running {
                    continuation.resume(returning: .success(())); return
                }
                do {
                    try SandboxTokens.ensureOwnerOnlyDirectory(at: currentSpec.upperDirectoryURL)
                    let configuration = try Self.buildVirtualMachineConfiguration(for: currentSpec)
                    try configuration.validate()
                    let vm = VZVirtualMachine(configuration: configuration, queue: box.vmQueue)
                    box.virtualMachine = vm
                    vm.start { startResult in
                        switch startResult {
                        case .success: continuation.resume(returning: .success(()))
                        case let .failure(error):
                            box.virtualMachine = nil
                            continuation
                                .resume(returning: .failure(.processLaunchFailed(reason: error.localizedDescription)))
                        }
                    }
                } catch let sandboxError as SandboxExecutionError {
                    continuation.resume(returning: .failure(sandboxError))
                } catch {
                    continuation
                        .resume(returning: .failure(.microVMRuntimeUnavailable(reason: error.localizedDescription)))
                }
            }
        }
        try outcome.get()
    }

    package func executeGuestCommand(
        command: SandboxCommandSpec,
        environment: [String: String]
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        try await startIfNeeded()
        let guestWorkDir = try Self.resolveGuestWorkingDirectoryPath(
            hostWorkingDirectoryURL: command.workingDirectoryURL,
            hostWorkspaceRootURL: spec.workspaceRootURL
        )
        let request = MicroVMGuestCommandRequest(
            executablePath: command.executablePath,
            arguments: command.arguments,
            workingDirectoryPath: guestWorkDir,
            environment: environment,
            stdinPayload: command.stdinPayload,
            timeoutMilliseconds: command.timeoutMilliseconds
        )
        let requestFrame = try MicroVMGuestFrameCodec.encodeFrame(request)
        let clock = ContinuousClock()
        let startInstant = clock.now
        let response = try await sendFrameOverVirtioSocket(
            requestFrame,
            timeoutMilliseconds: command.timeoutMilliseconds
        )
        let durationMs = SandboxTokens.elapsedMilliseconds(from: startInstant, to: clock.now)
        if response.wasTimedOut {
            throw .timedOut(milliseconds: command.timeoutMilliseconds)
        }
        let executionResult = SandboxExecutionResult(
            exitCode: response.exitCode,
            stdout: Data(base64Encoded: response.stdoutBase64) ?? Data(),
            stderr: Data(base64Encoded: response.stderrBase64) ?? Data(),
            durationMilliseconds: durationMs,
            wasTimedOut: response.wasTimedOut
        )
        return MicroVMCommandResult(executionResult: executionResult, upperDirectoryURL: spec.upperDirectoryURL)
    }

    package func shutdown() async {
        let box = vmBox
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            box.vmQueue.async {
                guard let vm = box.virtualMachine else { continuation.resume(); return }
                if vm.canStop {
                    vm.stop { _ in box.virtualMachine = nil; continuation.resume() }
                } else {
                    if vm.canRequestStop {
                        try? vm.requestStop()
                    }
                    box.virtualMachine = nil
                    continuation.resume()
                }
            }
        }
    }

    private func sendFrameOverVirtioSocket(_ requestFrame: Data,
                                           timeoutMilliseconds: Int) async throws(SandboxExecutionError)
        -> MicroVMGuestCommandResponse {
        let box = vmBox, port = spec.guestAgentPort, connectionBox = ActiveConnectionBox()
        let duplicatedFDResult: Result<Int32, SandboxExecutionError> = await withCheckedContinuation { continuation in
            box.vmQueue.async {
                guard let vm = box.virtualMachine, vm.state == .running,
                      let socketDevice = vm.socketDevices.first as? VZVirtioSocketDevice else {
                    continuation
                        .resume(returning: .failure(.microVMRuntimeUnavailable(reason: ControllerTokens
                                .socketDeviceNotRunningMessage)))
                    return
                }
                socketDevice.connect(toPort: port) { result in
                    switch result {
                    case let .success(connection):
                        let rawFD = connection.fileDescriptor
                        let dupFD = rawFD >= 0 ? Darwin.dup(rawFD) : ControllerTokens.invalidFileDescriptor
                        guard dupFD >= 0 else {
                            connection.close()
                            continuation
                                .resume(returning: .failure(.processLaunchFailed(reason: ControllerTokens
                                        .duplicateFDMessage)))
                            return
                        }
                        connectionBox.connection = connection
                        continuation.resume(returning: .success(dupFD))
                    case let .failure(error):
                        continuation
                            .resume(returning: .failure(.processLaunchFailed(reason: error.localizedDescription)))
                    }
                }
            }
        }
        let dupFD = try duplicatedFDResult.get()
        defer {
            _ = Darwin.close(dupFD)
            box.vmQueue.async { connectionBox.closeAndClear() }
        }
        return try await runBlockingSocketExchange(
            requestFrame: requestFrame,
            fd: dupFD,
            timeoutMilliseconds: timeoutMilliseconds
        )
    }

    @concurrent
    private func runBlockingSocketExchange(
        requestFrame: Data, fd: Int32, timeoutMilliseconds: Int
    ) async throws(SandboxExecutionError) -> MicroVMGuestCommandResponse {
        try MicroVMGuestFrameCodec.exchangeFrame(
            requestFrame: requestFrame,
            overFileDescriptor: fd,
            timeoutMilliseconds: timeoutMilliseconds
        )
    }
}
