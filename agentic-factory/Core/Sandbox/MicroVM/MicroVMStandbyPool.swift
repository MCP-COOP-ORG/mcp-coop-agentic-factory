//
//  MicroVMStandbyPool.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/MicroVM
//  Акторный тёплый пул единственного прогретого экземпляра `Micro-VM` (`<= 1` инстанс, `< 10 ms` переиспользование), сбрасывающий эфемерный `upperDir` (`0o700`) после каждого вызова и гасящий VM по `idleTimeoutSeconds` или завершению приложения (AC-3 / Swift 6 Sendable)
//

import AppKit
import Darwin
import Foundation
import Synchronization

// MARK: - Протокол тёплого пула Micro-VM (AC-3 / DIP)

/// Протокол пула прогретого гостевого инстанса `Micro-VM` с гарантией сбрасывания `OverlayFS` верхнего слоя между вызовами (`AC-3`).
nonisolated public protocol MicroVMStandbyPooling: Sendable {
    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        installedImage: MicroVMInstalledImage,
        environment: [String: String],
        preserveUpperSnapshot: Bool
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult

    func warmInstanceCount() async -> Int
    func shutdownAll() async
}

nonisolated public extension MicroVMStandbyPooling {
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

// MARK: - Актор MicroVMStandbyPool (AC-3)

/// Управляет не более чем `1` прогретым экземпляром `MicroVMInstanceControlling` для активного корня рабочей области (`AC-3`).
/// Переиспользует запущенную VM без повторной загрузки ядра (`< 10 ms`), очищает `upperDir` (`0o700`) после каждого вызова
/// (опционально отдавая APFS `clonefile`-снимок `upperDir` для расчёта дельты) и освобождает ресурсы по простою или выходу из приложения.
public actor MicroVMStandbyPool: MicroVMStandbyPooling {
    public static let shared = MicroVMStandbyPool()

    private struct WarmSlot {
        let slotID: UUID
        let workspaceRootPath: String
        let installedImage: MicroVMInstalledImage
        let slotDirectoryURL: URL
        let upperDirectoryURL: URL
        let controller: any MicroVMInstanceControlling
    }

    nonisolated public let idleTimeoutSeconds: TimeInterval
    nonisolated public let overlaysRootURL: URL
    private let instanceFactory: @Sendable (MicroVMInstanceSpec) -> any MicroVMInstanceControlling
    private let terminationObserverTask: Mutex<Task<Void, Never>?> = Mutex(nil)

    private var warmSlot: WarmSlot?
    private var isExecutingCommand = false
    private var executionWaiters: [CheckedContinuation<Void, Never>] = []
    private var idleGeneration: UInt64 = 0
    private var idleReclamationTask: Task<Void, Never>?

    public init(
        idleTimeoutSeconds: TimeInterval = SandboxTokens.microVMDefaultIdleTimeoutSeconds,
        overlaysRootURL: URL = SandboxTokens.microVMOverlaysRootURL(),
        notificationCenter: NotificationCenter = .default,
        terminationNotificationName: Notification.Name = NSApplication.willTerminateNotification,
        instanceFactory: @escaping @Sendable (MicroVMInstanceSpec) -> any MicroVMInstanceControlling = { spec in
            VirtualizationMicroVMInstanceController(spec: spec)
        }
    ) {
        self.idleTimeoutSeconds = max(0.001, idleTimeoutSeconds)
        self.overlaysRootURL = overlaysRootURL
        self.instanceFactory = instanceFactory

        let task = Task { [weak self] in
            for await _ in notificationCenter.notifications(named: terminationNotificationName) {
                guard let self else { break }
                await self.shutdownAll()
            }
        }
        self.terminationObserverTask.withLock { $0 = task }
    }

    deinit {
        idleReclamationTask?.cancel()
        terminationObserverTask.withLock { $0?.cancel() }
    }

    nonisolated public func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        installedImage: MicroVMInstalledImage,
        environment: [String: String],
        preserveUpperSnapshot: Bool
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        try await isolatedExecute(
            command: command,
            authority: authority,
            installedImage: installedImage,
            environment: environment,
            preserveUpperSnapshot: preserveUpperSnapshot
        )
    }

    nonisolated public func warmInstanceCount() async -> Int {
        await isolatedWarmInstanceCount()
    }

    nonisolated public func shutdownAll() async {
        await isolatedShutdownAll()
    }

    private func isolatedWarmInstanceCount() async -> Int {
        guard let slot = warmSlot else { return 0 }
        guard await slot.controller.isRunning() else {
            await tearDownCurrentWarmSlot()
            return 0
        }
        return 1
    }

    private func isolatedShutdownAll() async {
        cancelIdleTimer()
        await tearDownCurrentWarmSlot()
    }

    private func isolatedExecute(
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
            let returnedUpperURL: URL
            if preserveUpperSnapshot {
                returnedUpperURL = try captureUpperDirectorySnapshot(from: slot.upperDirectoryURL)
            } else {
                returnedUpperURL = slot.upperDirectoryURL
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
            slotID: slotID,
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
        let timeoutMilliseconds = max(1, Int((idleTimeoutSeconds * Double(SandboxTokens.millisecondsPerSecondCount)).rounded()))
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
            if Darwin.clonefile(upperDirectoryURL.path, snapshotURL.path, 0) != 0 {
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

    /// Очищает содержимое эфемерного `upperDir` без разрыва смонтированного корневого inode `VirtioFS` и гарантирует права `0o700`.
    private static func scrubAndResetUpperDirectory(at upperDirectoryURL: URL) throws(SandboxExecutionError) {
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: upperDirectoryURL.path) {
                let children = try fm.contentsOfDirectory(at: upperDirectoryURL, includingPropertiesForKeys: nil)
                for childURL in children {
                    try fm.removeItem(at: childURL)
                }
            }
            try SandboxTokens.ensureOwnerOnlyDirectory(at: upperDirectoryURL, using: fm)
        } catch {
            throw .scratchDirectoryCreationFailed(reason: error.localizedDescription)
        }
    }
}
