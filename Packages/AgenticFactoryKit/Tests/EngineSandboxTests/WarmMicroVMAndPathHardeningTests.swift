// ABOUTME: EngineSandboxTests/WarmMicroVMAndPathHardeningTests.swift
// ROLE: Модульные тесты усиления WarmMicroVMContainerPool (single-flight, .timedOut destroy, maxContainers waiter, cleanup) и PathCanonicalizer (циклические симлинки).
// BOUNDARIES: Изолированные стаб-контейнеры и временные директории без реальной виртуализации Linux и сетевого I/O.
// CONTEXT: Тестовый сьют EngineSandboxTests пакета AgenticFactoryKit.

import Domain
@testable import EngineSandbox
import Foundation
import Synchronization
import Testing

@Suite("WarmMicroVM Pool Concurrency & Cyclic Symlink Hardening")
struct WarmMicroVMAndPathHardeningTests {
    private enum Fixtures {
        static let tempPrefix = "afkit-hardening-"
        static let imageReference = "ghcr.io/mcp-coop/sandbox-alpine:latest"
    }

    private func makeContext(
        chatSessionID: UUID = UUID(),
        workspacePath: String = "/tmp/ws-hardening",
        maxConcurrentSandboxes: Int = 1
    ) -> MicroVMExecutionContext {
        let authority = WorkspaceAuthority(
            sessionID: chatSessionID,
            mode: .scratch(sessionID: chatSessionID),
            rootDirectoryURL: URL(fileURLWithPath: workspacePath, isDirectory: true)
        )
        let command = SandboxCommandSpec(
            executablePath: "/bin/sh",
            arguments: ["-c", "echo ok"],
            workingDirectoryURL: authority.rootDirectoryURL,
            tier: .microVMContainer
        )
        let quota = SandboxResourceQuota(maxConcurrentSandboxes: maxConcurrentSandboxes)
        return MicroVMExecutionContext(
            chatSessionID: chatSessionID,
            imageReference: Fixtures.imageReference,
            workspaceRootPath: authority.rootDirectoryURL.path,
            isReadOnlyWorkspace: false,
            zeroSecretEnvironment: [:],
            commandSpec: command,
            resourceQuota: quota,
            effectiveTimeoutSeconds: 30
        )
    }

    @Test
    func `WarmMicroVMContainerPool coalesces concurrent cold starts for identical key via single-flight`() async throws {
        let spawner = BlockingWarmSpawner()
        spawner.gateFirstSpawn = true
        let pool = WarmMicroVMContainerPool(spawner: spawner, maxContainers: 2, containersDirectoryURL: nil)
        let imageManager = OCIImageManager(
            kernelManager: HardeningMockKernelManager(),
            imageStoreBackend: HardeningMockImageStoreBackend()
        )
        let context = makeContext()

        async let firstExec = pool.executeCommand(context, imageManager: imageManager)
        async let secondExec = pool.executeCommand(context, imageManager: imageManager)

        try await spawner.waitForSpawnStart()
        spawner.releaseSpawns()

        let (r1, r2) = try await (firstExec, secondExec)
        #expect(r1.exitCode == 0)
        #expect(r2.exitCode == 0)
        #expect(spawner.spawnCount == 1)
    }

    @Test
    func `WarmMicroVMContainerPool destroys container on timedOut instead of returning it to warm pool`() async throws {
        let spawner = BlockingWarmSpawner()
        spawner.nextExecError = .timedOut(milliseconds: 500)
        let pool = WarmMicroVMContainerPool(spawner: spawner, maxContainers: 2, containersDirectoryURL: nil)
        let imageManager = OCIImageManager(
            kernelManager: HardeningMockKernelManager(),
            imageStoreBackend: HardeningMockImageStoreBackend()
        )
        let context = makeContext()

        await #expect(throws: SandboxExecutionError.timedOut(milliseconds: 500)) {
            _ = try await pool.executeCommand(context, imageManager: imageManager)
        }
        #expect(spawner.stoppedIDs.count == 1)

        let second = try await pool.executeCommand(context, imageManager: imageManager)
        #expect(second.exitCode == 0)
        #expect(spawner.spawnCount == 2)
    }

    @Test
    func `WarmMicroVMContainerPool waits on active slot instead of bypassing maxContainers limit`() async throws {
        let spawner = BlockingWarmSpawner()
        spawner.holdFirstExec = true
        let pool = WarmMicroVMContainerPool(spawner: spawner, maxContainers: 1, containersDirectoryURL: nil)
        let imageManager = OCIImageManager(
            kernelManager: HardeningMockKernelManager(),
            imageStoreBackend: HardeningMockImageStoreBackend()
        )
        let ctx1 = makeContext(workspacePath: "/tmp/ws-one", maxConcurrentSandboxes: 1)
        let ctx2 = makeContext(workspacePath: "/tmp/ws-two", maxConcurrentSandboxes: 1)

        let task1 = Task { try await pool.executeCommand(ctx1, imageManager: imageManager) }
        try await spawner.waitForExecEntry()

        let task2 = Task { try await pool.executeCommand(ctx2, imageManager: imageManager) }
        try await Task.sleep(for: .milliseconds(40))
        #expect(spawner.spawnCount == 1)

        spawner.releaseHeldExec()
        let res1 = try await task1.value
        let res2 = try await task2.value
        #expect(res1.exitCode == 0)
        #expect(res2.exitCode == 0)
        #expect(spawner.spawnCount == 2)
        #expect(spawner.maxConcurrentActive == 1)
    }

    @Test
    func `PathCanonicalizer breaks cyclic dangling symlink chains with symlinkEscapeDetected`() throws {
        let tempRoot = try SandboxTestHelpers.makeTempDir(prefix: Fixtures.tempPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let linkA = tempRoot.appendingPathComponent("link-a")
        let linkB = tempRoot.appendingPathComponent("link-b")
        try FileManager.default.createSymbolicLink(atPath: linkA.path, withDestinationPath: "link-b")
        try FileManager.default.createSymbolicLink(atPath: linkB.path, withDestinationPath: "link-a")

        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: tempRoot.path),
            rootDirectoryURL: tempRoot
        )
        let canonicalizer = PathCanonicalizer()

        #expect(throws: SandboxExecutionError.self) {
            _ = try canonicalizer.validatePath(linkA, intent: .read, authority: authority)
        }
    }
}

private final class BlockingWarmSpawner: WarmMicroVMContainerSpawning, @unchecked Sendable {
    private struct State {
        var spawnCount = 0
        var activeCount = 0
        var maxConcurrentActive = 0
        var stoppedIDs: [String] = []
        var nextExecError: SandboxExecutionError?
        var gateFirstSpawn = false
        var holdFirstExec = false
        var spawnStarted = false
        var spawnReleased = false
        var execEntered = false
        var execReleased = false
        var spawnWaiters: [CheckedContinuation<Void, Never>] = []
        var spawnEntryWaiters: [CheckedContinuation<Void, Never>] = []
        var execHoldWaiters: [CheckedContinuation<Void, Never>] = []
        var execEntryWaiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    var spawnCount: Int {
        state.withLock { $0.spawnCount }
    }

    var stoppedIDs: [String] {
        state.withLock { $0.stoppedIDs }
    }

    var maxConcurrentActive: Int {
        state.withLock { $0.maxConcurrentActive }
    }

    var nextExecError: SandboxExecutionError? {
        get { state.withLock { $0.nextExecError } }
        set { state.withLock { $0.nextExecError = newValue } }
    }

    var holdFirstExec: Bool {
        get { state.withLock { $0.holdFirstExec } }
        set { state.withLock { $0.holdFirstExec = newValue } }
    }

    var gateFirstSpawn: Bool {
        get { state.withLock { $0.gateFirstSpawn } }
        set { state.withLock { $0.gateFirstSpawn = newValue } }
    }

    func waitForSpawnStart() async throws {
        await withCheckedContinuation { cont in
            let alreadyStarted = state.withLock { s -> Bool in
                if s.spawnStarted {
                    return true
                }
                s.spawnEntryWaiters.append(cont)
                return false
            }
            if alreadyStarted {
                cont.resume()
            }
        }
    }

    func releaseSpawns() {
        let waiters = state.withLock { s -> [CheckedContinuation<Void, Never>] in
            s.spawnReleased = true
            let list = s.spawnWaiters
            s.spawnWaiters.removeAll()
            return list
        }
        for waiter in waiters {
            waiter.resume()
        }
    }

    func waitForExecEntry() async throws {
        await withCheckedContinuation { cont in
            let alreadyEntered = state.withLock { s -> Bool in
                if s.execEntered {
                    return true
                }
                s.execEntryWaiters.append(cont)
                return false
            }
            if alreadyEntered {
                cont.resume()
            }
        }
    }

    func releaseHeldExec() {
        let waiters = state.withLock { s -> [CheckedContinuation<Void, Never>] in
            s.execReleased = true
            let list = s.execHoldWaiters
            s.execHoldWaiters.removeAll()
            return list
        }
        for waiter in waiters {
            waiter.resume()
        }
    }

    func spawnContainer(
        for key: WarmMicroVMPoolKey,
        imageManager: OCIImageManager
    ) async throws(SandboxExecutionError) -> any WarmMicroVMContainerControlling {
        _ = imageManager
        let (waitForGate, containerID) = state.withLock { s -> (Bool, String) in
            s.spawnCount += 1
            s.activeCount += 1
            s.maxConcurrentActive = max(s.maxConcurrentActive, s.activeCount)
            s.spawnStarted = true
            let waiters = s.spawnEntryWaiters
            s.spawnEntryWaiters.removeAll()
            for w in waiters {
                w.resume()
            }
            return (
                s.gateFirstSpawn && !s.spawnReleased && s.spawnCount == 1,
                "vm-\(s.spawnCount)-\(key.workspaceRootPath)"
            )
        }
        if waitForGate {
            await withCheckedContinuation { cont in
                let shouldResume = state.withLock { s -> Bool in
                    if s.spawnReleased {
                        return true
                    }
                    s.spawnWaiters.append(cont)
                    return false
                }
                if shouldResume {
                    cont.resume()
                }
            }
        }
        return BlockingWarmHandle(containerID: containerID, owner: self)
    }

    fileprivate func performExec() async throws(SandboxExecutionError) -> SandboxExecutionResult {
        let (shouldHold, pendingError) = state.withLock { s -> (Bool, SandboxExecutionError?) in
            s.execEntered = true
            let waiters = s.execEntryWaiters
            s.execEntryWaiters.removeAll()
            for w in waiters {
                w.resume()
            }
            let hold = s.holdFirstExec && !s.execReleased
            s.holdFirstExec = false
            let err = s.nextExecError
            s.nextExecError = nil
            return (hold, err)
        }
        if shouldHold {
            await withCheckedContinuation { cont in
                let shouldResume = state.withLock { s -> Bool in
                    if s.execReleased {
                        return true
                    }
                    s.execHoldWaiters.append(cont)
                    return false
                }
                if shouldResume {
                    cont.resume()
                }
            }
        }
        if let pendingError {
            throw pendingError
        }
        return SandboxExecutionResult(exitCode: 0, stdout: Data("ok\n".utf8), stderr: Data())
    }

    fileprivate func recordStop(id: String) {
        state.withLock { s in
            s.activeCount = max(0, s.activeCount - 1)
            s.stoppedIDs.append(id)
        }
    }
}

private final class BlockingWarmHandle: WarmMicroVMContainerControlling, Sendable {
    let containerID: String
    private let owner: BlockingWarmSpawner

    init(containerID: String, owner: BlockingWarmSpawner) {
        self.containerID = containerID
        self.owner = owner
    }

    func execCommand(_ context: MicroVMExecutionContext) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        _ = context
        return try await owner.performExec()
    }

    func stopAndDelete() async {
        await Task.yield()
        owner.recordStop(id: containerID)
    }
}

private struct HardeningMockKernelManager: KernelAssetManaging {
    func isHardwareSupported() -> Bool {
        true
    }

    func installedKernelURL() -> URL? {
        URL(fileURLWithPath: "/tmp/vmlinux")
    }

    func ensureKernelInstalled(onProgress: (@Sendable (Double) -> Void)?) async throws -> URL {
        await Task.yield()
        onProgress?(1.0)
        return URL(fileURLWithPath: "/tmp/vmlinux")
    }

    func removeKernel() throws {}
}

private struct HardeningMockImageStoreBackend: OCIImageStoreProviding {
    private enum StubMetrics {
        static let sampleImageBytes: Int64 = 100
    }

    func inspectImage(reference _: String) async throws -> OCIImageMetadata? {
        await Task.yield()
        return OCIImageMetadata(digest: "sha256:hardening", totalBytes: StubMetrics.sampleImageBytes)
    }

    func pullInitImage(reference _: String, onProgress: @escaping @Sendable (Double) -> Void) async throws {
        await Task.yield()
        onProgress(1.0)
    }

    func pullImage(reference _: String,
                   onProgress: @escaping @Sendable (Double) -> Void) async throws -> OCIImageMetadata {
        await Task.yield()
        onProgress(1.0)
        return OCIImageMetadata(digest: "sha256:hardening", totalBytes: StubMetrics.sampleImageBytes)
    }

    func deleteImage(reference _: String) async throws {
        await Task.yield()
    }
}
