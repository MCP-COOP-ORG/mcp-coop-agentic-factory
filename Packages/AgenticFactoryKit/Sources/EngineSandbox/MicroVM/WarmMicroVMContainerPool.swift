// ABOUTME: EngineSandbox/MicroVM/WarmMicroVMContainerPool.swift
// ROLE: Пул тёплых OCI Micro-VM контейнеров с exec-исполнением, idle TTL, LRU-вытеснением и очисткой осиротевших директорий.
// BOUNDARIES: Без импортов UI/AppKit; Containerization изолирован через internal import; все ресурсы освобождаются при простое и остановке.
// CONTEXT: Модуль EngineSandbox (MicroVM) пакета AgenticFactoryKit — обеспечивает быстрый повторный запуск команд без пересборки rootfs.

package import Domain
package import Foundation
internal import Containerization
internal import Synchronization

/// Ключ переиспользования тёплого контейнера Micro-VM для конкретной сессии чата, рабочей области и квоты.
package struct WarmMicroVMPoolKey: Hashable, Sendable {
    package let chatSessionID: UUID
    package let imageReference: String
    package let workspaceRootPath: String
    package let isReadOnlyWorkspace: Bool
    package let maxCPUCount: Int
    package let maxMemoryMB: Int

    package init(context: MicroVMExecutionContext) {
        self.chatSessionID = context.chatSessionID
        self.imageReference = context.imageReference
        self.workspaceRootPath = context.workspaceRootPath
        self.isReadOnlyWorkspace = context.isReadOnlyWorkspace
        self.maxCPUCount = context.resourceQuota.maxCPUCount
        self.maxMemoryMB = context.resourceQuota.maxMemoryMB
    }
}

/// Абстракция запущенного тёплого контейнера Micro-VM для исполнения команд через `exec` и корректной остановки.
package protocol WarmMicroVMContainerControlling: Sendable {
    var containerID: String { get }

    func execCommand(
        _ context: MicroVMExecutionContext
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult

    func stopAndDelete() async
}

/// Фабрика запуска нового тёплого контейнера Micro-VM для заданного ключа пула.
package protocol WarmMicroVMContainerSpawning: Sendable {
    func spawnContainer(
        for key: WarmMicroVMPoolKey,
        imageManager: OCIImageManager
    ) async throws(SandboxExecutionError) -> any WarmMicroVMContainerControlling
}

/// Акторный пул тёплых Micro-VM контейнеров с авто-остановкой по простою, лимитом RAM/слотов и восстановлением после
/// сбоев.
package actor WarmMicroVMContainerPool {
    private struct WarmEntry {
        let container: any WarmMicroVMContainerControlling
        var lastUsedAt: ContinuousClock.Instant
        var activeExecutions: Int
        var idleTask: Task<Void, Never>?
    }

    private enum Limits {
        static let minimumContainerSlots = 1
    }

    private let spawner: any WarmMicroVMContainerSpawning
    private let defaultMaxContainers: Int
    private let idleTimeout: Duration
    private let containersDirectoryURL: URL?
    private var entries: [WarmMicroVMPoolKey: WarmEntry] = [:]
    private var didCleanOrphans = false

    package init(
        spawner: any WarmMicroVMContainerSpawning = NativeWarmMicroVMContainerSpawner(),
        maxContainers: Int = SandboxTokens.ociWarmDefaultMaxContainers,
        idleTimeout: Duration = .seconds(SandboxTokens.ociWarmIdleTimeoutSeconds),
        containersDirectoryURL: URL? = SandboxTokens.sandboxOCIStoreDirectoryURL()
            .appendingPathComponent(SandboxTokens.ociWarmContainersDirectoryName, isDirectory: true)
    ) {
        self.spawner = spawner
        self.defaultMaxContainers = max(Limits.minimumContainerSlots, maxContainers)
        self.idleTimeout = idleTimeout
        self.containersDirectoryURL = containersDirectoryURL
    }

    /// Выполняет команду внутри тёплого контейнера (поднимает новый при холодном старте или после сбоя).
    package func executeCommand(
        _ context: MicroVMExecutionContext,
        imageManager: OCIImageManager
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        cleanOrphanedContainersIfNeeded()
        let key = WarmMicroVMPoolKey(context: context)
        let effectiveLimit = min(
            defaultMaxContainers,
            max(Limits.minimumContainerSlots, context.resourceQuota.maxConcurrentSandboxes)
        )
        let container = try await acquireContainer(
            for: key,
            maxContainers: effectiveLimit,
            imageManager: imageManager
        )

        do {
            let result = try await container.execCommand(context)
            releaseContainer(for: key, containerID: container.containerID)
            return result
        } catch {
            await handleExecutionFailure(
                error,
                key: key,
                containerID: container.containerID
            )
            throw error
        }
    }

    /// Точечно останавливает и удаляет тёплые контейнеры указанного чата.
    package func evictSession(chatSessionID: UUID) async {
        let matchingKeys = entries.keys.filter { $0.chatSessionID == chatSessionID }
        for key in matchingKeys {
            guard let entry = entries.removeValue(forKey: key) else { continue }
            entry.idleTask?.cancel()
            await entry.container.stopAndDelete()
        }
    }

    /// Останавливает и удаляет все активные тёплые контейнеры пула (вызывается при завершении приложения).
    package func shutdownAll() async {
        let currentEntries = Array(entries.values)
        entries.removeAll()
        for entry in currentEntries {
            entry.idleTask?.cancel()
            await entry.container.stopAndDelete()
        }
    }

    private func acquireContainer(
        for key: WarmMicroVMPoolKey,
        maxContainers: Int,
        imageManager: OCIImageManager
    ) async throws(SandboxExecutionError) -> any WarmMicroVMContainerControlling {
        if var existing = entries[key] {
            existing.idleTask?.cancel()
            existing.idleTask = nil
            existing.activeExecutions += 1
            existing.lastUsedAt = ContinuousClock.now
            entries[key] = existing
            return existing.container
        }

        await evictIdleEntriesIfNeeded(keepingBelow: maxContainers)
        let spawned = try await spawner.spawnContainer(for: key, imageManager: imageManager)
        entries[key] = WarmEntry(
            container: spawned,
            lastUsedAt: ContinuousClock.now,
            activeExecutions: 1,
            idleTask: nil
        )
        return spawned
    }

    private func releaseContainer(for key: WarmMicroVMPoolKey, containerID: String) {
        guard var entry = entries[key], entry.container.containerID == containerID else { return }
        entry.activeExecutions = max(0, entry.activeExecutions - 1)
        entry.lastUsedAt = ContinuousClock.now
        if entry.activeExecutions == 0 {
            entry.idleTask?.cancel()
            entry.idleTask = scheduleIdleEviction(for: key, containerID: containerID)
        }
        entries[key] = entry
    }

    private func handleExecutionFailure(
        _ error: SandboxExecutionError,
        key: WarmMicroVMPoolKey,
        containerID: String
    ) async {
        if case .timedOut = error {
            releaseContainer(for: key, containerID: containerID)
        } else {
            await destroyContainer(for: key, expectedID: containerID)
        }
    }

    private func scheduleIdleEviction(for key: WarmMicroVMPoolKey, containerID: String) -> Task<Void, Never> {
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

    private func evictIfIdle(for key: WarmMicroVMPoolKey, expectedID: String) async {
        guard let entry = entries[key],
              entry.container.containerID == expectedID,
              entry.activeExecutions == 0
        else {
            return
        }
        entries.removeValue(forKey: key)
        await entry.container.stopAndDelete()
    }

    private func evictIdleEntriesIfNeeded(keepingBelow limit: Int) async {
        while entries.count >= limit {
            let candidate = entries
                .filter { $0.value.activeExecutions == 0 }
                .min { $0.value.lastUsedAt < $1.value.lastUsedAt }
            guard let (victimKey, victimEntry) = candidate else { break }
            victimEntry.idleTask?.cancel()
            entries.removeValue(forKey: victimKey)
            await victimEntry.container.stopAndDelete()
        }
    }

    private func destroyContainer(for key: WarmMicroVMPoolKey, expectedID: String) async {
        guard let entry = entries[key], entry.container.containerID == expectedID else { return }
        entry.idleTask?.cancel()
        entries.removeValue(forKey: key)
        await entry.container.stopAndDelete()
    }

    private func cleanOrphanedContainersIfNeeded() {
        guard !didCleanOrphans else { return }
        didCleanOrphans = true
        guard let dirURL = containersDirectoryURL,
              let children = try? FileManager.default.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: nil)
        else { return }
        for childURL in children where childURL.lastPathComponent.hasPrefix(SandboxTokens.ociSessionContainerPrefix) {
            try? FileManager.default.removeItem(at: childURL)
        }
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
            try await container.create()
            try await container.start()
            return NativeWarmMicroVMContainerHandle(
                containerID: containerID,
                container: container,
                manager: manager
            )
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
    private enum TimingTokens {
        static let attosecondsPerMillisecond: Int64 = 1_000_000_000_000_000
    }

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
                + Int(elapsed.components.attoseconds / TimingTokens.attosecondsPerMillisecond)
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
        let containerRef = container
        let managerCopy = manager
        let idCopy = containerID
        let performCleanup: @Sendable () async -> Void = {
            try? await containerRef.stop()
            var mutableManager = managerCopy
            try? mutableManager.delete(idCopy)
        }
        if #available(macOS 27.0, *) {
            await withTaskCancellationShield {
                await performCleanup()
            }
        } else {
            await Task.detached {
                await performCleanup()
            }.value
        }
    }

    private func waitProcessWithTimeout(
        process: LinuxProcess,
        timeoutSeconds: Int
    ) async throws(SandboxExecutionError) -> ExitStatus {
        do {
            return try await withThrowingTaskGroup(of: ExitStatus.self) { group in
                group.addTask {
                    try await process.wait()
                }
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
        let canonicalWorkdir = context.commandSpec.workingDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let relative = PathCanonicalizer.relativePath(
            fromRootPath: context.workspaceRootPath,
            toTargetPath: canonicalWorkdir
        )
        guard !relative.isEmpty, relative != "." else {
            return SandboxTokens.ociGuestWorkspaceMountPath
        }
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
