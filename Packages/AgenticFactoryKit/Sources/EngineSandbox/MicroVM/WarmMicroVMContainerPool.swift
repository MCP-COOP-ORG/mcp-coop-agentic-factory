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
    struct WarmEntry {
        let container: any WarmMicroVMContainerControlling
        var lastUsedAt: ContinuousClock.Instant
        var activeExecutions: Int
        var idleTask: Task<Void, Never>?
    }

    struct InFlightSpawn {
        let id: UUID
        let task: Task<Void, Never>
    }

    struct SlotWaiter {
        let id: UUID
        let continuation: CheckedContinuation<Void, any Error>
    }

    private enum Limits {
        static let minimumContainerSlots = 1
    }

    let spawner: any WarmMicroVMContainerSpawning
    private let defaultMaxContainers: Int
    let idleTimeout: Duration
    private let containersDirectoryURL: URL?
    var entries: [WarmMicroVMPoolKey: WarmEntry] = [:]
    var inFlightSpawns: [WarmMicroVMPoolKey: InFlightSpawn] = [:]
    var spawnWaiters: [WarmMicroVMPoolKey: [SlotWaiter]] = [:]
    var pendingAcquiresByKey: [WarmMicroVMPoolKey: Int] = [:]
    var slotWaiters: [SlotWaiter] = []
    var poolEpoch: UInt64 = 0
    var sessionEpochs: [UUID: UInt64] = [:]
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
        sessionEpochs[chatSessionID, default: 0] &+= 1
        let matchingInFlight = inFlightSpawns.keys.filter { $0.chatSessionID == chatSessionID }
        for key in matchingInFlight {
            inFlightSpawns.removeValue(forKey: key)?.task.cancel()
            signalSpawnWaiters(
                for: key,
                error: .microVMRuntimeUnavailable(reason: "Micro-VM session evicted during startup.")
            )
        }
        let matchingKeys = entries.keys.filter { $0.chatSessionID == chatSessionID }
        for key in matchingKeys {
            guard let entry = entries.removeValue(forKey: key) else { continue }
            entry.idleTask?.cancel()
            await entry.container.stopAndDelete()
        }
        signalSlotAvailable()
    }

    /// Останавливает и удаляет все активные тёплые контейнеры пула (вызывается при завершении приложения).
    package func shutdownAll() async {
        poolEpoch &+= 1
        let activeSpawns = inFlightSpawns
        inFlightSpawns.removeAll()
        for (key, spawn) in activeSpawns {
            spawn.task.cancel()
            signalSpawnWaiters(
                for: key,
                error: .microVMRuntimeUnavailable(reason: "Micro-VM pool shut down during startup.")
            )
        }
        let currentEntries = Array(entries.values)
        entries.removeAll()
        for entry in currentEntries {
            entry.idleTask?.cancel()
            await entry.container.stopAndDelete()
        }
        signalSlotAvailable(error: .microVMRuntimeUnavailable(reason: "Micro-VM pool shut down."))
    }

    private func acquireContainer(
        for key: WarmMicroVMPoolKey,
        maxContainers: Int,
        imageManager: OCIImageManager
    ) async throws(SandboxExecutionError) -> any WarmMicroVMContainerControlling {
        let acquirePoolEpoch = poolEpoch
        pendingAcquiresByKey[key, default: 0] += 1
        defer {
            let nextCount = pendingAcquiresByKey[key, default: 1] - 1
            if nextCount > 0 {
                pendingAcquiresByKey[key] = nextCount
            } else {
                pendingAcquiresByKey.removeValue(forKey: key)
            }
        }

        while true {
            guard poolEpoch == acquirePoolEpoch else {
                throw .microVMRuntimeUnavailable(reason: "Micro-VM pool shut down.")
            }
            if var existing = entries[key] {
                existing.idleTask?.cancel()
                existing.idleTask = nil
                existing.activeExecutions += 1
                existing.lastUsedAt = ContinuousClock.now
                entries[key] = existing
                return existing.container
            }

            if inFlightSpawns[key] != nil {
                try await awaitExistingInFlightSpawn(for: key)
                continue
            }

            try await waitForCapacityOrEvictIdle(for: key, keepingBelow: maxContainers)

            guard poolEpoch == acquirePoolEpoch else {
                throw .microVMRuntimeUnavailable(reason: "Micro-VM pool shut down.")
            }
            if entries[key] != nil || inFlightSpawns[key] != nil {
                continue
            }

            startSingleFlightSpawn(for: key, imageManager: imageManager)
            try await awaitExistingInFlightSpawn(for: key)
        }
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
        signalSlotAvailable()
    }

    private func handleExecutionFailure(
        _ error: SandboxExecutionError,
        key: WarmMicroVMPoolKey,
        containerID: String
    ) async {
        _ = error
        await destroyContainer(for: key, expectedID: containerID)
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
