//
//  MicroVMInstanceController.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/MicroVM
//  Контроллер жизненного цикла гостевой Linux Micro-VM на базе `Virtualization.framework` со строгой привязкой к последовательной `vmQueue`, read-only шарой воркспейса `VirtioFS`, эфемерным `upperDir` оверлеем и фреймированным JSON-протоколом поверх `VZVirtioSocketDevice` (AC-2 / Swift 6 Sendable)
//

import Darwin
import Foundation
import Virtualization

// MARK: - Спецификация, RPC-контракт и результат вызова Micro-VM (AC-2)

/// Конфигурация запуска одного экземпляра `Micro-VM` с жёстким разделением `readOnly` воркспейса и `upperDir` оверлея (`AC-2`).
nonisolated public struct MicroVMInstanceSpec: Sendable, Equatable {
    public let workspaceRootURL: URL, upperDirectoryURL: URL
    public let installedImage: MicroVMInstalledImage
    public let cpuCount: Int
    public let memoryBytes: UInt64
    public let guestAgentPort: UInt32

    public init(
        workspaceRootURL: URL, upperDirectoryURL: URL, installedImage: MicroVMInstalledImage,
        cpuCount: Int = SandboxTokens.microVMDefaultCPUCount,
        memoryBytes: UInt64 = SandboxTokens.microVMDefaultMemoryBytes,
        guestAgentPort: UInt32 = SandboxTokens.microVMGuestAgentVsockPort
    ) {
        self.workspaceRootURL = workspaceRootURL.resolvingSymlinksInPath().standardizedFileURL
        self.upperDirectoryURL = upperDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        self.installedImage = installedImage
        self.cpuCount = max(1, cpuCount)
        self.memoryBytes = memoryBytes
        self.guestAgentPort = guestAgentPort
    }
}

/// Результат выполнения команды внутри гостевой `Micro-VM` с путём к эфемерному слою мутаций `upperDirectoryURL` (`AC-2`).
nonisolated public struct MicroVMCommandResult: Sendable, Equatable {
    public let executionResult: SandboxExecutionResult
    public let upperDirectoryURL: URL

    public init(executionResult: SandboxExecutionResult, upperDirectoryURL: URL) {
        self.executionResult = executionResult
        self.upperDirectoryURL = upperDirectoryURL
    }
}

/// JSON-запрос к гостевому агенту внутри `Micro-VM` поверх `VZVirtioSocketDevice` (`AC-2`).
nonisolated public struct MicroVMGuestCommandRequest: Sendable, Equatable, Codable {
    public let executablePath: String
    public let arguments: [String]
    public let workingDirectoryPath: String
    public let environment: [String: String]
    public let httpProxy: String?, httpsProxy: String?, stdinBase64: String?
    public let timeoutMilliseconds: Int

    public init(
        executablePath: String, arguments: [String], workingDirectoryPath: String,
        environment: [String: String], stdinPayload: Data?, timeoutMilliseconds: Int
    ) {
        self.executablePath = executablePath; self.arguments = arguments; self.workingDirectoryPath = workingDirectoryPath
        self.environment = environment
        self.httpProxy = environment[SandboxTokens.envKeyHTTPProxy]
        self.httpsProxy = environment[SandboxTokens.envKeyHTTPSProxy]
        self.stdinBase64 = stdinPayload?.base64EncodedString()
        self.timeoutMilliseconds = timeoutMilliseconds
    }
}

/// JSON-ответ гостевого агента `Micro-VM` с захваченными `stdout`/`stderr` и кодом возврата (`AC-2`).
nonisolated public struct MicroVMGuestCommandResponse: Sendable, Equatable, Codable {
    public let exitCode: Int32
    public let stdoutBase64: String, stderrBase64: String
    public let wasTimedOut: Bool

    public init(exitCode: Int32, stdout: Data = Data(), stderr: Data = Data(), wasTimedOut: Bool = false) {
        self.exitCode = exitCode
        self.stdoutBase64 = stdout.base64EncodedString()
        self.stderrBase64 = stderr.base64EncodedString()
        self.wasTimedOut = wasTimedOut
    }
}

/// Длина-префиксный (`4-byte big-endian UInt32`) JSON-кодек фреймов гостевого протокола `vsock` (`AC-2`).
nonisolated public enum MicroVMGuestFrameCodec: Sendable {
    public static func encodeFrame<T: Encodable>(_ payload: T) throws(SandboxExecutionError) -> Data {
        do {
            let jsonBytes = try JSONEncoder().encode(payload)
            guard jsonBytes.count <= SandboxTokens.microVMMaxFramePayloadBytes else {
                throw SandboxExecutionError.processLaunchFailed(reason: "Micro-VM guest RPC frame exceeds maximum allowed size.")
            }
            var bigEndianLength = UInt32(jsonBytes.count).bigEndian
            var framed = Data(bytes: &bigEndianLength, count: SandboxTokens.microVMFrameHeaderByteCount)
            framed.append(jsonBytes)
            return framed
        } catch let error as SandboxExecutionError { throw error }
        catch { throw .processLaunchFailed(reason: error.localizedDescription) }
    }

    public static func decodeFrame<T: Decodable>(_ type: T.Type, from framedData: Data) throws(SandboxExecutionError) -> T {
        guard framedData.count >= SandboxTokens.microVMFrameHeaderByteCount else {
            throw .processLaunchFailed(reason: "Truncated Micro-VM frame header.")
        }
        let length = framedData.prefix(SandboxTokens.microVMFrameHeaderByteCount).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let start = SandboxTokens.microVMFrameHeaderByteCount, total = start + Int(length)
        guard Int(length) <= SandboxTokens.microVMMaxFramePayloadBytes, framedData.count >= total else {
            throw .processLaunchFailed(reason: "Invalid or incomplete Micro-VM frame payload.")
        }
        do { return try JSONDecoder().decode(type, from: framedData.subdata(in: start..<total)) }
        catch { throw .processLaunchFailed(reason: error.localizedDescription) }
    }

    /// Выполняет неблокирующий обмен фреймами по файловому дескриптору `vsock` с контролем дедлайна через `Darwin.poll`.
    public static func exchangeFrame(requestFrame: Data, overFileDescriptor fd: Int32, timeoutMilliseconds: Int) throws(SandboxExecutionError) -> MicroVMGuestCommandResponse {
        let clock = ContinuousClock(), deadline = clock.now.advanced(by: .milliseconds(max(1, timeoutMilliseconds)))
        try writeExactBytes(requestFrame, to: fd, deadline: deadline, clock: clock, timeoutMs: timeoutMilliseconds)
        let headerData = try readExactBytes(count: SandboxTokens.microVMFrameHeaderByteCount, from: fd, deadline: deadline, clock: clock, timeoutMs: timeoutMilliseconds)
        let bodyLength = Int(headerData.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
        guard bodyLength >= 0, bodyLength <= SandboxTokens.microVMMaxFramePayloadBytes else {
            throw .processLaunchFailed(reason: "Micro-VM guest returned oversized frame (\(bodyLength) bytes).")
        }
        let bodyData = try readExactBytes(count: bodyLength, from: fd, deadline: deadline, clock: clock, timeoutMs: timeoutMilliseconds)
        return try decodeFrame(MicroVMGuestCommandResponse.self, from: headerData + bodyData)
    }

    private static func writeExactBytes(_ data: Data, to fd: Int32, deadline: ContinuousClock.Instant, clock: ContinuousClock, timeoutMs: Int) throws(SandboxExecutionError) {
        var offset = 0
        while offset < data.count {
            try waitForDescriptor(fd: fd, events: Int16(POLLOUT), deadline: deadline, clock: clock, timeoutMs: timeoutMs)
            let written = data.withUnsafeBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return Darwin.write(fd, base.advanced(by: offset), data.count - offset)
            }
            if written < 0 {
                if errno == EINTR || errno == EAGAIN { continue }
                throw .processLaunchFailed(reason: "vsock write failed with errno \(errno)")
            }
            offset += written
        }
    }

    private static func readExactBytes(count: Int, from fd: Int32, deadline: ContinuousClock.Instant, clock: ContinuousClock, timeoutMs: Int) throws(SandboxExecutionError) -> Data {
        guard count > 0 else { return Data() }
        var buffer = Data(count: count), offset = 0
        while offset < count {
            try waitForDescriptor(fd: fd, events: Int16(POLLIN), deadline: deadline, clock: clock, timeoutMs: timeoutMs)
            let bytesRead = buffer.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return Darwin.read(fd, base.advanced(by: offset), count - offset)
            }
            if bytesRead == 0 { throw .processLaunchFailed(reason: "Micro-VM guest socket closed prematurely.") }
            if bytesRead < 0 {
                if errno == EINTR || errno == EAGAIN { continue }
                throw .processLaunchFailed(reason: "vsock read failed with errno \(errno)")
            }
            offset += bytesRead
        }
        return buffer
    }

    private static func waitForDescriptor(fd: Int32, events: Int16, deadline: ContinuousClock.Instant, clock: ContinuousClock, timeoutMs: Int) throws(SandboxExecutionError) {
        while true {
            let remainingMs = SandboxTokens.elapsedMilliseconds(from: clock.now, to: deadline)
            guard clock.now < deadline, remainingMs > 0 else { throw .timedOut(milliseconds: timeoutMs) }
            var pfd = pollfd(fd: fd, events: events, revents: 0)
            let ready = Darwin.poll(&pfd, 1, min(Int32(remainingMs), SandboxTokens.microVMSocketPollSliceMilliseconds))
            if ready > 0 { return }
            if ready < 0 && errno != EINTR { throw .processLaunchFailed(reason: "vsock poll failed with errno \(errno)") }
        }
    }
}

// MARK: - Протокол и продакшн-контроллер Virtualization.framework (AC-2)

/// Протокол управления экземпляром `Micro-VM` для изоляции `Virtualization.framework` и детерминированного модульного тестирования (`AC-2`).
nonisolated public protocol MicroVMInstanceControlling: Sendable {
    var workspaceRootURL: URL { get }
    var upperDirectoryURL: URL { get }
    func isRunning() async -> Bool
    func startIfNeeded() async throws(SandboxExecutionError)
    func executeGuestCommand(command: SandboxCommandSpec, environment: [String: String]) async throws(SandboxExecutionError) -> MicroVMCommandResult
    func shutdown() async
}

/// Продакшн-контроллер `VZVirtualMachine`, сериализующий все вызовы `Virtualization.framework` строго на выделенной `vmQueue` (`AC-2`).
nonisolated public final class VirtualizationMicroVMInstanceController: MicroVMInstanceControlling, Sendable {
    /// Безопасный бокс над `VZVirtualMachine`: `Virtualization.framework` требует обращения к VM и `socketDevices` строго на последовательной `vmQueue`.
    private final class QueueConfinedVMBox: @unchecked Sendable {
        let vmQueue: DispatchQueue
        var virtualMachine: VZVirtualMachine?
        init(queueLabel: String) { self.vmQueue = DispatchQueue(label: queueLabel) }
    }

    private final class ActiveConnectionBox: @unchecked Sendable {
        var connection: VZVirtioSocketConnection?
        func closeAndClear() { connection?.close(); connection = nil }
    }

    public let spec: MicroVMInstanceSpec
    private let vmBox: QueueConfinedVMBox
    public var workspaceRootURL: URL { spec.workspaceRootURL }
    public var upperDirectoryURL: URL { spec.upperDirectoryURL }

    public init(spec: MicroVMInstanceSpec) {
        self.spec = spec
        self.vmBox = QueueConfinedVMBox(queueLabel: "\(SandboxTokens.microVMDispatchQueueLabelPrefix)\(UUID().uuidString)")
    }

    /// Собирает конфигурацию `VZVirtualMachineConfiguration` со строгим `readOnly: true` на воркспейсе хоста и `readOnly: false` на `upperDir` (`AC-2`).
    public static func buildVirtualMachineConfiguration(for spec: MicroVMInstanceSpec) throws(SandboxExecutionError) -> VZVirtualMachineConfiguration {
        let config = VZVirtualMachineConfiguration()
        config.cpuCount = min(max(spec.cpuCount, VZVirtualMachineConfiguration.minimumAllowedCPUCount), VZVirtualMachineConfiguration.maximumAllowedCPUCount)
        config.memorySize = min(max(spec.memoryBytes, VZVirtualMachineConfiguration.minimumAllowedMemorySize), VZVirtualMachineConfiguration.maximumAllowedMemorySize)
        config.platform = VZGenericPlatformConfiguration()

        let bootLoader = VZLinuxBootLoader(kernelURL: spec.installedImage.kernelURL)
        bootLoader.commandLine = SandboxTokens.microVMKernelCommandLine
        if let initramfsURL = spec.installedImage.initramfsURL { bootLoader.initialRamdiskURL = initramfsURL }
        config.bootLoader = bootLoader

        do {
            let rootfsAttachment = try VZDiskImageStorageDeviceAttachment(url: spec.installedImage.rootfsURL, readOnly: true)
            config.storageDevices = [VZVirtioBlockDeviceConfiguration(attachment: rootfsAttachment)]
        } catch { throw .microVMRuntimeUnavailable(reason: error.localizedDescription) }

        config.entropyDevices = [VZVirtioEntropyDeviceConfiguration()]
        let networkDevice = VZVirtioNetworkDeviceConfiguration()
        networkDevice.attachment = VZNATNetworkDeviceAttachment()
        config.networkDevices = [networkDevice]

        let workspaceFS = VZVirtioFileSystemDeviceConfiguration(tag: SandboxTokens.microVMWorkspaceMountTag)
        workspaceFS.share = VZSingleDirectoryShare(directory: VZSharedDirectory(url: spec.workspaceRootURL, readOnly: true))
        let upperOverlayFS = VZVirtioFileSystemDeviceConfiguration(tag: SandboxTokens.microVMOverlayUpperMountTag)
        upperOverlayFS.share = VZSingleDirectoryShare(directory: VZSharedDirectory(url: spec.upperDirectoryURL, readOnly: false))
        config.directorySharingDevices = [workspaceFS, upperOverlayFS]
        config.socketDevices = [VZVirtioSocketDeviceConfiguration()]
        return config
    }

    /// Преобразует путь рабочей директории на хосте в путь внутри гостевой точки монтирования `/mnt/workspace` (`AC-2`).
    public static func resolveGuestWorkingDirectoryPath(hostWorkingDirectoryURL: URL, hostWorkspaceRootURL: URL) throws(SandboxExecutionError) -> String {
        let rootPath = hostWorkspaceRootURL.resolvingSymlinksInPath().standardizedFileURL.path
        let workPath = hostWorkingDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        guard SandboxTokens.isSubpath(workPath, withinRoot: rootPath) else { throw .pathOutsideBoundary(path: workPath, rootPath: rootPath) }
        guard workPath != rootPath else { return SandboxTokens.microVMGuestWorkspaceMountPath }
        let prefixLength = rootPath == SandboxTokens.pathSeparator ? 1 : rootPath.count + 1
        return "\(SandboxTokens.microVMGuestWorkspaceMountPath)/\(workPath.dropFirst(prefixLength))"
    }

    public func isRunning() async -> Bool {
        let box = vmBox
        return await withCheckedContinuation { cont in box.vmQueue.async { cont.resume(returning: box.virtualMachine?.state == .running) } }
    }

    public func startIfNeeded() async throws(SandboxExecutionError) {
        let currentSpec = spec, box = vmBox
        let outcome: Result<Void, SandboxExecutionError> = await withCheckedContinuation { continuation in
            box.vmQueue.async {
                if box.virtualMachine?.state == .running { continuation.resume(returning: .success(())); return }
                do {
                    try SandboxTokens.ensureOwnerOnlyDirectory(at: currentSpec.upperDirectoryURL)
                    let configuration = try Self.buildVirtualMachineConfiguration(for: currentSpec)
                    try configuration.validate()
                    let vm = VZVirtualMachine(configuration: configuration, queue: box.vmQueue)
                    box.virtualMachine = vm
                    vm.start { startResult in
                        switch startResult {
                        case .success: continuation.resume(returning: .success(()))
                        case .failure(let error):
                            box.virtualMachine = nil
                            continuation.resume(returning: .failure(.processLaunchFailed(reason: error.localizedDescription)))
                        }
                    }
                } catch let sandboxError as SandboxExecutionError { continuation.resume(returning: .failure(sandboxError)) }
                catch { continuation.resume(returning: .failure(.microVMRuntimeUnavailable(reason: error.localizedDescription))) }
            }
        }
        try outcome.get()
    }

    public func executeGuestCommand(command: SandboxCommandSpec, environment: [String: String]) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        try await startIfNeeded()
        let guestWorkDir = try Self.resolveGuestWorkingDirectoryPath(hostWorkingDirectoryURL: command.workingDirectoryURL, hostWorkspaceRootURL: spec.workspaceRootURL)
        let request = MicroVMGuestCommandRequest(
            executablePath: command.executablePath, arguments: command.arguments, workingDirectoryPath: guestWorkDir,
            environment: environment, stdinPayload: command.stdinPayload, timeoutMilliseconds: command.timeoutMilliseconds
        )
        let requestFrame = try MicroVMGuestFrameCodec.encodeFrame(request)
        let clock = ContinuousClock(), startInstant = clock.now
        let response = try await sendFrameOverVirtioSocket(requestFrame, timeoutMilliseconds: command.timeoutMilliseconds)
        let durationMs = SandboxTokens.elapsedMilliseconds(from: startInstant, to: clock.now)
        if response.wasTimedOut { throw .timedOut(milliseconds: command.timeoutMilliseconds) }
        let executionResult = SandboxExecutionResult(
            exitCode: response.exitCode, stdout: Data(base64Encoded: response.stdoutBase64) ?? Data(),
            stderr: Data(base64Encoded: response.stderrBase64) ?? Data(), durationMilliseconds: durationMs, wasTimedOut: response.wasTimedOut
        )
        return MicroVMCommandResult(executionResult: executionResult, upperDirectoryURL: spec.upperDirectoryURL)
    }

    public func shutdown() async {
        let box = vmBox
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            box.vmQueue.async {
                guard let vm = box.virtualMachine else { continuation.resume(); return }
                if vm.canStop { vm.stop { _ in box.virtualMachine = nil; continuation.resume() } }
                else {
                    if vm.canRequestStop { try? vm.requestStop() }
                    box.virtualMachine = nil; continuation.resume()
                }
            }
        }
    }

    private func sendFrameOverVirtioSocket(_ requestFrame: Data, timeoutMilliseconds: Int) async throws(SandboxExecutionError) -> MicroVMGuestCommandResponse {
        let box = vmBox, port = spec.guestAgentPort, connectionBox = ActiveConnectionBox()
        let duplicatedFDResult: Result<Int32, SandboxExecutionError> = await withCheckedContinuation { continuation in
            box.vmQueue.async {
                guard let vm = box.virtualMachine, vm.state == .running, let socketDevice = vm.socketDevices.first as? VZVirtioSocketDevice else {
                    continuation.resume(returning: .failure(.microVMRuntimeUnavailable(reason: "Micro-VM VirtioSocket device is not running.")))
                    return
                }
                socketDevice.connect(toPort: port) { result in
                    switch result {
                    case .success(let connection):
                        let rawFD = connection.fileDescriptor, dupFD = rawFD >= 0 ? Darwin.dup(rawFD) : -1
                        guard dupFD >= 0 else {
                            connection.close()
                            continuation.resume(returning: .failure(.processLaunchFailed(reason: "Failed to duplicate vsock file descriptor.")))
                            return
                        }
                        connectionBox.connection = connection
                        continuation.resume(returning: .success(dupFD))
                    case .failure(let error):
                        continuation.resume(returning: .failure(.processLaunchFailed(reason: error.localizedDescription)))
                    }
                }
            }
        }
        let dupFD = try duplicatedFDResult.get()
        defer { _ = Darwin.close(dupFD); box.vmQueue.async { connectionBox.closeAndClear() } }
        return try await runBlockingSocketExchange(requestFrame: requestFrame, fd: dupFD, timeoutMilliseconds: timeoutMilliseconds)
    }

    @concurrent
    private func runBlockingSocketExchange(requestFrame: Data, fd: Int32, timeoutMilliseconds: Int) async throws(SandboxExecutionError) -> MicroVMGuestCommandResponse {
        try MicroVMGuestFrameCodec.exchangeFrame(requestFrame: requestFrame, overFileDescriptor: fd, timeoutMilliseconds: timeoutMilliseconds)
    }
}
