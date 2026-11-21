// ABOUTME: EngineSandbox/MicroVM/MicroVMStandbyPool.swift
// ROLE: Акторный тёплый пул единственного прогретого экземпляра Micro-VM со сбросом эфемерного upperDir (0o700) и гашением по простою.
// BOUNDARIES: Строго запрещены импорты AppKit/SwiftUI; подписка на уведомление завершения создаётся только при переданном имени.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
package import Foundation
import Darwin
import Synchronization

// MARK: - Протокол тёплого пула Micro-VM

/// Протокол пула прогретого гостевого инстанса `Micro-VM` с гарантией сбрасывания `OverlayFS` верхнего слоя между
/// вызовами.
package protocol MicroVMStandbyPooling: Sendable {
    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        installedImage: MicroVMInstalledImage,
        environment: [String: String],
        preserveUpperSnapshot: Bool
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult

    // periphery:ignore
    func warmInstanceCount() async -> Int
    // periphery:ignore
    func shutdownAll() async
}

package extension MicroVMStandbyPooling {
    // periphery:ignore
    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        installedImage: MicroVMInstalledImage,
        environment: [String: String]
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        try await execute(
            command: command,
            authority: authority,
            installedImage: installedImage,
            environment: environment,
            preserveUpperSnapshot: false
        )
    }
}

// MARK: - Актор MicroVMStandbyPool

/// Управляет не более чем `1` прогретым экземпляром `MicroVMInstanceControlling` для активного корня рабочей области.
/// Переиспользует запущенную VM без повторной загрузки ядра, очищает `upperDir` (`0o700`) после каждого вызова
/// (опционально отдавая APFS `clonefile`-снимок `upperDir` для расчёта дельты) и гасит VM по таймауту простоя.
package actor MicroVMStandbyPool: MicroVMStandbyPooling {
    private enum PoolTokens {
        static let minimumIdleTimeoutSeconds: TimeInterval = 0.001
        static let clonefileDefaultFlags: UInt32 = 0
    }

    package static let shared = MicroVMStandbyPool()

    private struct WarmSlot {
        let workspaceRootPath: String
        let installedImage: MicroVMInstalledImage
        let slotDirectoryURL: URL
        let upperDirectoryURL: URL
        let controller: any MicroVMInstanceControlling
    }

    package nonisolated let idleTimeoutSeconds: TimeInterval
    package nonisolated let overlaysRootURL: URL
    private let instanceFactory: @Sendable (MicroVMInstanceSpec) -> any MicroVMInstanceControlling
    private let terminationObserverTask: Mutex<Task<Void, Never>?> = Mutex(nil)

    private var warmSlot: WarmSlot?
    private var isExecutingCommand = false
    private var executionWaiters: [CheckedContinuation<Void, Never>] = []
    private var idleGeneration: UInt64 = 0
    private var idleReclamationTask: Task<Void, Never>?

    package init(
        idleTimeoutSeconds: TimeInterval = SandboxTokens.microVMDefaultIdleTimeoutSeconds,
        overlaysRootURL: URL = SandboxTokens.microVMOverlaysRootURL(),
        notificationCenter: NotificationCenter = .default,
        terminationNotificationName: Notification.Name? = nil,
        instanceFactory: @escaping @Sendable (MicroVMInstanceSpec) -> any MicroVMInstanceControlling = { spec in
            VirtualizationMicroVMInstanceController(spec: spec)
        }
    ) {
        self.idleTimeoutSeconds = max(PoolTokens.minimumIdleTimeoutSeconds, idleTimeoutSeconds)
        self.overlaysRootURL = overlaysRootURL
        self.instanceFactory = instanceFactory

        if let terminationNotificationName {
            let task = Task { [weak self] in
                for await _ in notificationCenter.notifications(named: terminationNotificationName) {
                    guard let self else { break }
                    await self.shutdownAll()
                }
            }
            self.terminationObserverTask.withLock { $0 = task }
        }
    }

    deinit {
        idleReclamationTask?.cancel()
        terminationObserverTask.withLock { $0?.cancel() }
    }

    // periphery:ignore
    package func warmInstanceCount() async -> Int {
        guard let slot = warmSlot else { return 0 }
        guard await slot.controller.isRunning() else {
            await tearDownCurrentWarmSlot()
            return 0
        }
        return 1
    }

    package func shutdownAll() async {
        cancelIdleTimer()
        await tearDownCurrentWarmSlot()
    }

    package func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        installedImage: MicroVMInstalledImage,
        environment: [String: String],
        preserveUpperSnapshot: Bool
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        await acquireExecutionTurn()
        defer { releaseExecutionTurnAndScheduleIdleReclamation() }

        cancelIdleTimer()
        let canonicalWorkspaceURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let slot = try await obtainOrStartWarmSlot(
            for: canonicalWorkspaceURL,
            installedImage: installedImage
        )

        do {
            try Self.scrubAndResetUpperDirectory(at: slot.upperDirectoryURL)
            let rawResult = try await slot.controller.executeGuestCommand(
                command: command,
                environment: environment
            )
            let returnedUpperURL: URL = if preserveUpperSnapshot {
                try captureUpperDirectorySnapshot(from: slot.upperDirectoryURL)
            } else {
                slot.upperDirectoryURL
            }
            try Self.scrubAndResetUpperDirectory(at: slot.upperDirectoryURL)
            return MicroVMCommandResult(
                executionResult: rawResult.executionResult,
                upperDirectoryURL: returnedUpperURL
            )
        } catch {
            try? Self.scrubAndResetUpperDirectory(at: slot.upperDirectoryURL)
            await tearDownCurrentWarmSlot()
            throw error
        }
    }

    private func obtainOrStartWarmSlot(
        for workspaceURL: URL,
        installedImage: MicroVMInstalledImage
    ) async throws(SandboxExecutionError) -> WarmSlot {
        if let existing = warmSlot {
            if existing.workspaceRootPath == workspaceURL.path,
               existing.installedImage == installedImage,
               await existing.controller.isRunning() {
                return existing
            }
            await tearDownCurrentWarmSlot()
        }

        let slotID = UUID()
        let slotDirectoryURL = overlaysRootURL.appendingPathComponent(slotID.uuidString, isDirectory: true)
        let upperDirectoryURL = slotDirectoryURL.appendingPathComponent(
            SandboxTokens.microVMOverlayUpperFolderName,
            isDirectory: true
        )
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: overlaysRootURL)
            try SandboxTokens.ensureOwnerOnlyDirectory(at: slotDirectoryURL)
            try SandboxTokens.ensureOwnerOnlyDirectory(at: upperDirectoryURL)
        } catch {
            throw .scratchDirectoryCreationFailed(reason: error.localizedDescription)
        }

        let spec = MicroVMInstanceSpec(
            workspaceRootURL: workspaceURL,
            upperDirectoryURL: upperDirectoryURL,
            installedImage: installedImage
        )
        let controller = instanceFactory(spec)
        do {
            try await controller.startIfNeeded()
        } catch {
            await controller.shutdown()
            try? FileManager.default.removeItem(at: slotDirectoryURL)
            throw error
        }

        let createdSlot = WarmSlot(
            workspaceRootPath: workspaceURL.path,
            installedImage: installedImage,
            slotDirectoryURL: slotDirectoryURL,
            upperDirectoryURL: upperDirectoryURL,
            controller: controller
        )
        warmSlot = createdSlot
        return createdSlot
    }

    private func tearDownCurrentWarmSlot() async {
        guard let slot = warmSlot else { return }
        warmSlot = nil
        await slot.controller.shutdown()
        try? FileManager.default.removeItem(at: slot.slotDirectoryURL)
    }

    private func acquireExecutionTurn() async {
        if !isExecutingCommand {
            isExecutingCommand = true
            return
        }
        await withCheckedContinuation { continuation in
            executionWaiters.append(continuation)
        }
    }

    private func releaseExecutionTurnAndScheduleIdleReclamation() {
        if !executionWaiters.isEmpty {
            let nextWaiter = executionWaiters.removeFirst()
            nextWaiter.resume()
            return
        }
        isExecutingCommand = false
        guard warmSlot != nil else { return }
        idleGeneration &+= 1
        let expectedGeneration = idleGeneration
        let timeoutMilliseconds = max(
            SandboxTokens.minimumDurationMilliseconds,
            Int((idleTimeoutSeconds * Double(SandboxTokens.millisecondsPerSecondCount)).rounded())
        )
        idleReclamationTask?.cancel()
        idleReclamationTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(timeoutMilliseconds))
            guard !Task.isCancelled, let self else { return }
            await self.reclaimIdleSlotIfUnchanged(expectedGeneration: expectedGeneration)
        }
    }

    private func reclaimIdleSlotIfUnchanged(expectedGeneration: UInt64) async {
        guard expectedGeneration == idleGeneration, !isExecutingCommand else { return }
        await tearDownCurrentWarmSlot()
    }

    private func cancelIdleTimer() {
        idleGeneration &+= 1
        idleReclamationTask?.cancel()
        idleReclamationTask = nil
    }

    private func captureUpperDirectorySnapshot(from upperDirectoryURL: URL) throws(SandboxExecutionError) -> URL {
        let snapshotURL = overlaysRootURL.appendingPathComponent(
            "\(SandboxTokens.microVMOverlaySnapshotPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: overlaysRootURL)
            // Пути C-строк передаются синхронно на время вызова Darwin.clonefile без удержания указателей.
            if unsafe Darwin
                .clonefile(upperDirectoryURL.path, snapshotURL.path, PoolTokens.clonefileDefaultFlags) != 0 {
                try FileManager.default.copyItem(at: upperDirectoryURL, to: snapshotURL)
            }
            try FileManager.default.setAttributes(
                [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions],
                ofItemAtPath: snapshotURL.path
            )
            return snapshotURL
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }
    }

    /// Очищает содержимое эфемерного `upperDir` без разрыва смонтированного корневого inode `VirtioFS` и гарантирует
    /// права `0o700`.
    private static func scrubAndResetUpperDirectory(at upperDirectoryURL: URL) throws(SandboxExecutionError) {
        let fileManager = FileManager.default
        do {
            if fileManager.fileExists(atPath: upperDirectoryURL.path) {
                let children = try fileManager.contentsOfDirectory(
                    at: upperDirectoryURL,
                    includingPropertiesForKeys: nil
                )
                for childURL in children {
                    try fileManager.removeItem(at: childURL)
                }
            }
            try SandboxTokens.ensureOwnerOnlyDirectory(at: upperDirectoryURL, using: fileManager)
        } catch {
            throw .scratchDirectoryCreationFailed(reason: error.localizedDescription)
        }
    }
}
