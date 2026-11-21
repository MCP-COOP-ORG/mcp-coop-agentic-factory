// ABOUTME: EngineSandbox/MicroVM/MicroVMInstanceController.swift
// ROLE: Контроллер жизненного цикла Linux Micro-VM на базе Virtualization.framework с VirtioFS RO/OverlayFS и vsock-транспортом.
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI, обращения к VZVirtualMachine вне vmQueue и мутации хостового воркспейса.
// CONTEXT: Модуль EngineSandbox (MicroVM) пакета AgenticFactoryKit.

package import Domain
package import Foundation
package import Virtualization
import Darwin

// MARK: - Протокол и контроллер Virtualization.framework

/// Протокол управления экземпляром `Micro-VM` для изоляции `Virtualization.framework` и детерминированного модульного
/// тестирования.
package protocol MicroVMInstanceControlling: Sendable {
    // periphery:ignore
    var workspaceRootURL: URL { get }
    // periphery:ignore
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
    // periphery:ignore
    package var workspaceRootURL: URL {
        spec.workspaceRootURL
    }

    // periphery:ignore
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
