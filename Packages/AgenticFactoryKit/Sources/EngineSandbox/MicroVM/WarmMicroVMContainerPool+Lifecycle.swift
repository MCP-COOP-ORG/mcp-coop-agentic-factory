// ABOUTME: EngineSandbox/MicroVM/WarmMicroVMContainerPool+Lifecycle.swift
// ROLE: Вытеснение по LRU, ожидание свободных слотов пула, одиночный запуск спаунера и обёртка LinuxContainer.
// BOUNDARIES: nonisolated; запрещены импорты UI/AppKit; Containerization изолирован через internal import; очищает контейнеры при ошибке старта и простое.
// CONTEXT: Инкапсулирует NativeWarmMicroVMContainerSpawner, BoundedMicroVMWriter и политику вытеснения для WarmMicroVMContainerPool.

package import Domain
package import Foundation
internal import Containerization
internal import Synchronization

extension WarmMicroVMContainerPool {
    func waitForCapacityOrEvictIdle(
        for key: WarmMicroVMPoolKey,
        keepingBelow limit: Int
    ) async throws(SandboxExecutionError) {
        while entries.count + inFlightSpawns.count >= limit,
              entries[key] == nil,
              inFlightSpawns[key] == nil {
            if let victimKey = oldestIdleEntryKey() {
                await evictEntryNow(for: victimKey)
                signalSlotAvailable()
                continue
            }
            do {
                try await waitForSlotNotification()
            } catch {
                throw .microVMRuntimeUnavailable(reason: error.localizedDescription)
            }
        }
    }

    func startSingleFlightSpawn(
        for key: WarmMicroVMPoolKey,
        imageManager: OCIImageManager
    ) {
        let spawnID = UUID()
        let spawnPoolEpoch = poolEpoch
        let spawnSessionEpoch = sessionEpochs[key.chatSessionID, default: 0]
        let spawnTask = Task<Void, Never> { [weak self, spawner] in
            let outcome: Result<any WarmMicroVMContainerControlling, SandboxExecutionError>
            do {
                let container = try await spawner.spawnContainer(for: key, imageManager: imageManager)
                outcome = .success(container)
            } catch let error as SandboxExecutionError {
                outcome = .failure(error)
            } catch {
                outcome = .failure(.microVMRuntimeUnavailable(reason: error.localizedDescription))
            }
            await self?.finishSingleFlightSpawn(
                id: spawnID,
                for: key,
                outcome: outcome,
                poolEpochAtStart: spawnPoolEpoch,
                sessionEpochAtStart: spawnSessionEpoch
            )
        }
        inFlightSpawns[key] = InFlightSpawn(id: spawnID, task: spawnTask)
    }

    func awaitExistingInFlightSpawn(
        for key: WarmMicroVMPoolKey
    ) async throws(SandboxExecutionError) {
        if entries[key] != nil {
            return
        }
        guard inFlightSpawns[key] != nil else {
            return
        }
        let waiterID = UUID()
        do {
            try Task.checkCancellation()
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    if Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    spawnWaiters[key, default: []].append(SlotWaiter(id: waiterID, continuation: continuation))
                }
            } onCancel: {
                Task { [weak self] in
                    await self?.cancelSpawnWaiter(for: key, id: waiterID)
                }
            }
        } catch let error as SandboxExecutionError {
            throw error
        } catch {
            throw .microVMRuntimeUnavailable(reason: error.localizedDescription)
        }
    }

    private func finishSingleFlightSpawn(
        id spawnID: UUID,
        for key: WarmMicroVMPoolKey,
        outcome: Result<any WarmMicroVMContainerControlling, SandboxExecutionError>,
        poolEpochAtStart: UInt64,
        sessionEpochAtStart: UInt64
    ) async {
        let matchesActiveSpawn = inFlightSpawns[key]?.id == spawnID
        if matchesActiveSpawn {
            inFlightSpawns.removeValue(forKey: key)
        }

        switch outcome {
        case let .success(spawned):
            let wasEvicted = poolEpochAtStart != poolEpoch
                || sessionEpochAtStart != sessionEpochs[key.chatSessionID, default: 0]
            guard matchesActiveSpawn, !wasEvicted else {
                await spawned.stopAndDelete()
                signalSpawnWaiters(
                    for: key,
                    error: .microVMRuntimeUnavailable(reason: "Micro-VM session cancelled or evicted during startup.")
                )
                signalSlotAvailable()
                return
            }

            let containerID = spawned.containerID
            entries[key] = WarmEntry(
                container: spawned,
                lastUsedAt: ContinuousClock.now,
                activeExecutions: 0,
                idleTask: scheduleIdleEviction(for: key, containerID: containerID)
            )
            signalSpawnWaiters(for: key, error: nil)
            signalSlotAvailable()

        case let .failure(error):
            signalSpawnWaiters(for: key, error: error)
            signalSlotAvailable()
        }
    }

    private func cancelSpawnWaiter(for key: WarmMicroVMPoolKey, id waiterID: UUID) {
        guard var waiters = spawnWaiters[key],
              let index = waiters.firstIndex(where: { $0.id == waiterID }) else {
            return
        }
        let waiter = waiters.remove(at: index)
        if waiters.isEmpty {
            spawnWaiters.removeValue(forKey: key)
        } else {
            spawnWaiters[key] = waiters
        }
        waiter.continuation.resume(throwing: CancellationError())
    }

    func signalSpawnWaiters(for key: WarmMicroVMPoolKey, error: SandboxExecutionError?) {
        guard let waiters = spawnWaiters.removeValue(forKey: key) else { return }
        for waiter in waiters {
            if let error {
                waiter.continuation.resume(throwing: error)
            } else {
                waiter.continuation.resume()
            }
        }
    }

    private func oldestIdleEntryKey() -> WarmMicroVMPoolKey? {
        entries
            .filter { $0.value.activeExecutions == 0 && pendingAcquiresByKey[$0.key, default: 0] == 0 }
            .min { $0.value.lastUsedAt < $1.value.lastUsedAt }?
            .key
    }

    private func evictEntryNow(for key: WarmMicroVMPoolKey) async {
        guard let victimEntry = entries.removeValue(forKey: key) else { return }
        victimEntry.idleTask?.cancel()
        await victimEntry.container.stopAndDelete()
    }

    private func waitForSlotNotification() async throws {
        try Task.checkCancellation()
        let waiterID = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                slotWaiters.append(SlotWaiter(id: waiterID, continuation: continuation))
            }
        } onCancel: {
            Task { [weak self] in
                await self?.cancelSlotWaiter(id: waiterID)
            }
        }
    }

    private func cancelSlotWaiter(id: UUID) {
        guard let index = slotWaiters.firstIndex(where: { $0.id == id }) else { return }
        slotWaiters.remove(at: index).continuation.resume(throwing: CancellationError())
    }

    func signalSlotAvailable(error: SandboxExecutionError? = nil) {
        guard !slotWaiters.isEmpty else { return }
        let waiters = slotWaiters
        slotWaiters.removeAll()
        for waiter in waiters {
            if let error {
                waiter.continuation.resume(throwing: error)
            } else {
                waiter.continuation.resume()
            }
        }
    }

    func scheduleIdleEviction(for key: WarmMicroVMPoolKey, containerID: String) -> Task<Void, Never> {
        let timeout = idleTimeout
        return Task { [weak self] in
            do {
                try await Task.sleep(for: timeout)
            } catch {
                return
            }
            await self?.evictIfIdle(for: key, expectedID: containerID)
        }
    }

    func evictIfIdle(for key: WarmMicroVMPoolKey, expectedID: String) async {
        guard let entry = entries[key],
              entry.container.containerID == expectedID,
              entry.activeExecutions == 0 else {
            return
        }
        entries.removeValue(forKey: key)
        await entry.container.stopAndDelete()
        signalSlotAvailable()
    }

    func destroyContainer(for key: WarmMicroVMPoolKey, expectedID: String) async {
        guard let entry = entries[key], entry.container.containerID == expectedID else { return }
        entry.idleTask?.cancel()
        entries.removeValue(forKey: key)
        await entry.container.stopAndDelete()
        signalSlotAvailable()
    }
}

/// Штатная фабрика тёплых Linux-контейнеров поверх `Containerization.ContainerManager` и `LinuxContainer`.
package struct NativeWarmMicroVMContainerSpawner: WarmMicroVMContainerSpawning, Sendable {
    private enum ByteUnits {
        static let bytesPerMiB: UInt64 = 1_048_576
        static let bytesPerGiB: UInt64 = 1_073_741_824
    }

    package init() {}

    package func spawnContainer(
        for key: WarmMicroVMPoolKey,
        imageManager: OCIImageManager
    ) async throws(SandboxExecutionError) -> any WarmMicroVMContainerControlling {
        guard let kernelURL = await imageManager.resolveInstalledKernelURL() else {
            throw .microVMRuntimeUnavailable(reason: "Linux kernel is not installed.")
        }
        let initfsReference = await imageManager.resolvedInitfsReference()
        let containerID = "\(SandboxTokens.ociSessionContainerPrefix)\(UUID().uuidString.lowercased())"
        do {
            let imageStore = try await imageManager.resolveNativeImageStore()
            let kernel = Kernel(path: kernelURL, platform: .linuxArm)
            var manager = try await ContainerManager(
                kernel: kernel,
                initfsReference: initfsReference,
                imageStore: imageStore,
                network: nil
            )
            let container = try await createAnchorContainer(manager: &manager, containerID: containerID, key: key)
            do {
                try await container.create()
                try await container.start()
            } catch {
                await NativeWarmMicroVMContainerHandle.cleanupContainerResources(
                    container: container,
                    manager: manager,
                    containerID: containerID
                )
                throw error
            }
            return NativeWarmMicroVMContainerHandle(containerID: containerID, container: container, manager: manager)
        } catch let error as SandboxExecutionError {
            throw error
        } catch {
            throw .microVMRuntimeUnavailable(reason: error.localizedDescription)
        }
    }

    private func createAnchorContainer(
        manager: inout ContainerManager,
        containerID: String,
        key: WarmMicroVMPoolKey
    ) async throws -> LinuxContainer {
        let totalMemoryMB = key.maxMemoryMB + SandboxTokens.ociVMGuestMemoryOverheadMB
        let vmResources = VMResources(
            cpus: key.maxCPUCount,
            memoryInBytes: UInt64(totalMemoryMB) * ByteUnits.bytesPerMiB
        )
        let mountOptions = key.isReadOnlyWorkspace ? ["ro"] : []
        let workspaceMount = Mount.share(
            source: key.workspaceRootPath,
            destination: SandboxTokens.ociGuestWorkspaceMountPath,
            options: mountOptions
        )

        return try await manager.create(
            containerID,
            reference: key.imageReference,
            rootfsSizeInBytes: SandboxTokens.ociDefaultRootfsSizeGiB * ByteUnits.bytesPerGiB,
            readOnly: false,
            networking: false,
            vm: vmResources
        ) { config in
            config.cpus = key.maxCPUCount
            config.memoryInBytes = UInt64(key.maxMemoryMB) * ByteUnits.bytesPerMiB
            config.mounts.append(workspaceMount)
            config.process.arguments = SandboxTokens.ociWarmAnchorArguments
            config.process.workingDirectory = SandboxTokens.ociGuestWorkspaceMountPath
            config.process.environmentVariables = ["PATH=\(LinuxProcessConfiguration.defaultPath)"]
        }
    }
}

/// Хендл запущенного тёплого `LinuxContainer`, выполняющий команды через `container.exec(...)`.
private final class NativeWarmMicroVMContainerHandle: WarmMicroVMContainerControlling, Sendable {
    let containerID: String
    private let container: LinuxContainer
    private let manager: ContainerManager

    init(containerID: String, container: LinuxContainer, manager: ContainerManager) {
        self.containerID = containerID
        self.container = container
        self.manager = manager
    }

    func execCommand(
        _ context: MicroVMExecutionContext
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        let startedAt = ContinuousClock.now
        let stdoutWriter = BoundedMicroVMWriter(maxBytes: context.resourceQuota.maxOutputBytes)
        let stderrWriter = BoundedMicroVMWriter(maxBytes: context.resourceQuota.maxOutputBytes)
        let execID = "\(SandboxTokens.ociWarmExecIDPrefix)\(UUID().uuidString.lowercased())"
        let guestWorkdir = Self.resolveGuestWorkingDirectory(context: context)
        let envStrings = Self.buildGuestEnvironment(context: context)

        let process: LinuxProcess
        do {
            process = try await container.exec(execID) { config in
                config.arguments = [context.commandSpec.executablePath] + context.commandSpec.arguments
                config.workingDirectory = guestWorkdir
                config.environmentVariables = envStrings
                config.stdout = stdoutWriter
                config.stderr = stderrWriter
            }
            try await process.start()
        } catch {
            throw .microVMRuntimeUnavailable(reason: error.localizedDescription)
        }

        let exitStatus = try await waitProcessWithTimeout(
            process: process,
            timeoutSeconds: context.effectiveTimeoutSeconds
        )
        try? await process.delete()

        let elapsed = startedAt.duration(to: ContinuousClock.now)
        let durationMs = max(
            0,
            Int(elapsed.components.seconds) * SandboxSecurityTokens.millisecondsPerSecond
                + Int(elapsed.components.attoseconds / SharedUnitTokens.attosecondsPerMillisecond)
        )
        let stdoutSnapshot = stdoutWriter.snapshot()
        let stderrSnapshot = stderrWriter.snapshot()
        return SandboxExecutionResult(
            exitCode: exitStatus.exitCode,
            stdout: stdoutSnapshot.data,
            stderr: stderrSnapshot.data,
            durationMilliseconds: durationMs,
            wasOutputTruncated: stdoutSnapshot.wasTruncated || stderrSnapshot.wasTruncated
        )
    }

    func stopAndDelete() async {
        await Self.cleanupContainerResources(container: container, manager: manager, containerID: containerID)
    }

    static func cleanupContainerResources(
        container: LinuxContainer,
        manager: ContainerManager,
        containerID: String
    ) async {
        let performCleanup: @Sendable () async -> Void = {
            try? await container.stop()
            var mutableManager = manager
            try? mutableManager.delete(containerID)
        }
        if #available(macOS 27.0, *) {
            await withTaskCancellationShield { await performCleanup() }
        } else {
            await Task.detached { await performCleanup() }.value
        }
    }

    private func waitProcessWithTimeout(
        process: LinuxProcess,
        timeoutSeconds: Int
    ) async throws(SandboxExecutionError) -> ExitStatus {
        do {
            return try await withThrowingTaskGroup(of: ExitStatus.self) { group in
                group.addTask { try await process.wait() }
                group.addTask {
                    try await Task.sleep(for: .seconds(timeoutSeconds))
                    throw SandboxExecutionError.timedOut(
                        milliseconds: timeoutSeconds * SandboxSecurityTokens.millisecondsPerSecond
                    )
                }
                guard let result = try await group.next() else {
                    throw SandboxExecutionError.microVMRuntimeUnavailable(reason: "Container exec ended unexpectedly.")
                }
                group.cancelAll()
                return result
            }
        } catch let error as SandboxExecutionError {
            if case .timedOut = error {
                try? await process.kill(.kill)
                try? await process.delete()
            }
            throw error
        } catch {
            try? await process.kill(.kill)
            try? await process.delete()
            throw .microVMRuntimeUnavailable(reason: error.localizedDescription)
        }
    }

    private static func resolveGuestWorkingDirectory(context: MicroVMExecutionContext) -> String {
        let canonicalWorkdir = context.commandSpec.workingDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
            .path
        let relative = PathCanonicalizer.relativePath(
            fromRootPath: context.workspaceRootPath,
            toTargetPath: canonicalWorkdir
        )
        guard !relative.isEmpty, relative != "." else { return SandboxTokens.ociGuestWorkspaceMountPath }
        return "\(SandboxTokens.ociGuestWorkspaceMountPath)/\(relative)"
    }

    private static func buildGuestEnvironment(context: MicroVMExecutionContext) -> [String] {
        var merged: [String: String] = [:]
        for (key, value) in context.commandSpec.additionalEnvironment
            where CleanEnvironmentBuilder.isAllowedAdditionalEnvironmentKey(key) {
            merged[key] = value
        }
        for (key, value) in context.zeroSecretEnvironment {
            merged[key] = value
        }
        if merged["PATH"] == nil {
            merged["PATH"] = LinuxProcessConfiguration.defaultPath
        }
        return merged.sorted(by: { $0.key < $1.key }).map { "\($0.key)=\($0.value)" }
    }
}

/// Потокобезопасный буфер захвата stdout/stderr с жёстким лимитом байт для процессов внутри Micro-VM.
private final class BoundedMicroVMWriter: Writer, Sendable {
    private struct BufferState: Sendable {
        var data = Data()
        var wasTruncated = false
    }

    private let maxBytes: Int
    private let state = Mutex(BufferState())

    init(maxBytes: Int) {
        self.maxBytes = max(0, maxBytes)
    }

    func write(_ chunk: Data) throws {
        state.withLock { current in
            let remaining = maxBytes - current.data.count
            guard remaining > 0 else {
                current.wasTruncated = true
                return
            }
            if chunk.count <= remaining {
                current.data.append(chunk)
            } else {
                current.data.append(chunk.prefix(remaining))
                current.wasTruncated = true
            }
        }
    }

    func close() throws {}

    func snapshot() -> (data: Data, wasTruncated: Bool) {
        state.withLock { ($0.data, $0.wasTruncated) }
    }
}
