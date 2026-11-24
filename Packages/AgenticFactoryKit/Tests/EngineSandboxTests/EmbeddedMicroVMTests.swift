// ABOUTME: EngineSandboxTests/EmbeddedMicroVMTests.swift
// ROLE: Модульные тесты встроенного Micro-VM стека (KernelAssetManager, OCIImageManager и AppleContainerSandboxRuntime).
// BOUNDARIES: Изолированные временные директории и мок-провайдеры без реального сетевого трафика и запуска VM.
// CONTEXT: Тестовый таргет EngineSandboxTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
@testable import EngineSandbox
import Foundation
import Synchronization
import Testing

@Suite("Embedded Micro-VM Kernel, OCI Image & Runtime")
struct EmbeddedMicroVMTests {
    private final class MockKernelManager: KernelAssetManaging, @unchecked Sendable {
        private let mutex = Mutex<(supported: Bool, installedURL: URL?)>((true, nil))

        var isSupported: Bool {
            get { mutex.withLock { $0.supported } }
            set { mutex.withLock { $0.supported = newValue } }
        }

        var installedURL: URL? {
            get { mutex.withLock { $0.installedURL } }
            set { mutex.withLock { $0.installedURL = newValue } }
        }

        func isHardwareSupported() -> Bool {
            isSupported
        }

        func installedKernelURL() -> URL? {
            installedURL
        }

        func ensureKernelInstalled(onProgress: (@Sendable (Double) -> Void)?) async throws -> URL {
            await Task.yield()
            guard isSupported else {
                throw SandboxExecutionError.microVMRuntimeUnavailable(reason: "Virtualization unsupported")
            }
            onProgress?(0.5)
            onProgress?(1.0)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("mock-vmlinux")
            mutex.withLock { $0.installedURL = url }
            return url
        }

        func removeKernel() throws {
            mutex.withLock { $0.installedURL = nil }
        }
    }

    private final class MockImageStoreBackend: OCIImageStoreProviding, @unchecked Sendable {
        private let mutex = Mutex<(initfsInstalled: Bool, imageInstalled: Bool)>((false, false))

        func inspectImage(reference: String) async throws -> OCIImageMetadata? {
            await Task.yield()
            let state = mutex.withLock { $0 }
            if reference == SandboxTokens.ociInitfsReference {
                return state.initfsInstalled ? OCIImageMetadata(digest: "sha256:initfs", totalBytes: 1024) : nil
            }
            return state.imageInstalled ? OCIImageMetadata(digest: "sha256:abc123", totalBytes: 4096) : nil
        }

        func pullInitImage(reference: String, onProgress: @escaping @Sendable (Double) -> Void) async throws {
            await Task.yield()
            onProgress(1.0)
            mutex.withLock { $0.initfsInstalled = true }
        }

        func pullImage(
            reference: String,
            onProgress: @escaping @Sendable (Double) -> Void
        ) async throws -> OCIImageMetadata {
            await Task.yield()
            onProgress(0.5)
            onProgress(1.0)
            mutex.withLock { $0.imageInstalled = true }
            return OCIImageMetadata(digest: "sha256:abc123", totalBytes: 4096)
        }

        func deleteImage(reference: String) async throws {
            await Task.yield()
            mutex.withLock { state in
                if reference == SandboxTokens.ociInitfsReference {
                    state.initfsInstalled = false
                } else {
                    state.imageInstalled = false
                }
            }
        }
    }

    private final class MockMicroVMExecutor: MicroVMCommandExecuting, @unchecked Sendable {
        private let mutex = Mutex<[MicroVMExecutionContext]>([])
        var result = SandboxExecutionResult(exitCode: 0, stdout: Data("ok\n".utf8))

        var recordedContexts: [MicroVMExecutionContext] {
            mutex.withLock { $0 }
        }

        func executeCommand(
            _ context: MicroVMExecutionContext,
            imageManager: OCIImageManager
        ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
            await Task.yield()
            mutex.withLock { $0.append(context) }
            return result
        }
    }

    @Test
    func `OCIImageManager and AppleContainerSandboxRuntime fail closed when image is missing and execute when ready`(
    ) async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("oci-rt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let auditStore = SecurityAuditLedgerStore(fileURL: tempRoot.appendingPathComponent("audit.jsonl"))
        let kernelManager = MockKernelManager()
        let imageStoreBackend = MockImageStoreBackend()
        let executor = MockMicroVMExecutor()

        let manager = OCIImageManager(kernelManager: kernelManager, imageStoreBackend: imageStoreBackend)
        let runtime = AppleContainerSandboxRuntime(
            imageManager: manager,
            executor: executor,
            auditLogger: auditStore
        )

        #expect(await manager.inspectStatus() == .notInstalled)

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: tempRoot
        )
        let failClosedRequest = SandboxSessionCreateRequest(workspaceAuthority: authority)
        await #expect(throws: SandboxExecutionError.self) {
            _ = try await runtime.createSession(failClosedRequest)
        }
        let failEvents = await auditStore.loadRecentEvents(limit: 10)
        #expect(failEvents.contains { $0.kind == .microVMFailClosed })

        let recordedProgress = Mutex<[Double]>([])
        let pulled = try await manager.pullImage { value in
            recordedProgress.withLock { $0.append(value) }
        }
        #expect(pulled.isReady)
        #expect(recordedProgress.withLock { $0.last } == 1.0)

        let handle = try await runtime.createSession(failClosedRequest)
        let execResult = try await runtime.execute(
            SandboxExecRequest(
                sessionID: handle.sessionID,
                commandSpec: SandboxCommandSpec(
                    executablePath: "/usr/bin/python3",
                    arguments: ["-c", "print('ok')"],
                    workingDirectoryURL: tempRoot,
                    tier: .microVMContainer
                )
            )
        )
        #expect(execResult.stdoutUTF8 == "ok")
        #expect(executor.recordedContexts.count == 1)
        #expect(executor.recordedContexts.first?.imageReference == SandboxTokens.ociDefaultImageReference)

        await runtime.destroySession(sessionID: handle.sessionID)
        let removed = try await manager.removeImage()
        #expect(removed == .notInstalled)
    }

    @Test
    func `KernelAssetManager rejects unsupported hardware and validates local kernel SHA-256`() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("kernel-mgr-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let kernelURL = tempRoot.appendingPathComponent("vmlinux")
        let unsupportedManager = KernelAssetManager(
            kernelFileURL: kernelURL,
            isVirtualizationSupported: { false }
        )
        #expect(!unsupportedManager.isHardwareSupported())
        #expect(unsupportedManager.installedKernelURL() == nil)
        await #expect(throws: SandboxExecutionError.self) {
            _ = try await unsupportedManager.ensureKernelInstalled()
        }

        let sampleKernelData = Data("valid-kernel-bytes".utf8)
        try sampleKernelData.write(to: kernelURL)
        let sampleDigest = CommonFoundation.SHA256Digest.hex(for: sampleKernelData)
        let validManager = KernelAssetManager(
            kernelFileURL: kernelURL,
            expectedKernelSHA256: sampleDigest,
            isVirtualizationSupported: { true }
        )
        #expect(validManager.installedKernelURL() == kernelURL)
        let resolvedURL = try await validManager.ensureKernelInstalled()
        #expect(resolvedURL == kernelURL)
        try validManager.removeKernel()
        #expect(validManager.installedKernelURL() == nil)
    }

    @Test
    func `OCIProgressTracker avoids premature 100 percent on manifest blobs and stays monotonic`() {
        let samples = Mutex<[Double]>([])
        let tracker = OCIProgressTracker { fraction in
            samples.withLock { $0.append(fraction) }
        }

        // Индекс и платформенный манифест (~1 КБ) не должны прыгать в 100%.
        tracker.addTotalBytes(856)
        tracker.addReceivedBytes(856)
        let afterManifest = samples.withLock { $0.last ?? 0 }
        #expect(afterManifest > 0)
        #expect(afterManifest <= 0.05)

        // Добавление реальных слоёв (10 МБ) не должно откатывать прогресс назад и не должно достигать 1.0 до финала.
        tracker.addTotalBytes(10_000_000)
        let afterLayerDiscovered = samples.withLock { $0.last ?? 0 }
        #expect(afterLayerDiscovered >= afterManifest)

        tracker.addReceivedBytes(5_000_000)
        let midLayer = samples.withLock { $0.last ?? 0 }
        #expect(midLayer > afterLayerDiscovered)
        #expect(midLayer < 0.98)

        tracker.addReceivedBytes(5_000_000)
        let fullLayer = samples.withLock { $0.last ?? 0 }
        #expect(fullLayer <= 0.98)
    }

    @Test
    func `WarmMicroVMContainerPool reuses warm container, evicts on idle TTL, and cleans orphans`() async throws {
        let tempRoot = try SandboxTestHelpers.makeTempDir(prefix: "warm-pool-")
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        let orphanDir = tempRoot.appendingPathComponent("mcp-coop-stale-orphan", isDirectory: true)
        try FileManager.default.createDirectory(at: orphanDir, withIntermediateDirectories: true)

        let spawner = StubWarmMicroVMSpawner()
        let pool = WarmMicroVMContainerPool(
            spawner: spawner,
            maxContainers: 2,
            idleTimeout: .milliseconds(80),
            containersDirectoryURL: tempRoot
        )
        let imageManager = OCIImageManager(
            kernelManager: MockKernelManager(),
            imageStoreBackend: MockImageStoreBackend()
        )
        let chatA = UUID()
        let chatB = UUID()
        let ctxA = makeWarmContext(chatSessionID: chatA, workspacePath: "/tmp/ws-shared")
        let ctxB = makeWarmContext(chatSessionID: chatB, workspacePath: "/tmp/ws-shared")

        _ = try await pool.executeCommand(ctxA, imageManager: imageManager)
        _ = try await pool.executeCommand(ctxA, imageManager: imageManager)
        #expect(!FileManager.default.fileExists(atPath: orphanDir.path))
        #expect(spawner.spawnCount == 1)
        #expect(spawner.totalExecCount == 2)
        #expect(spawner.stoppedContainerIDs.isEmpty)

        // Другой чат в той же папке проекта должен получить отдельную изолированную ВМ.
        _ = try await pool.executeCommand(ctxB, imageManager: imageManager)
        #expect(spawner.spawnCount == 2)

        // Точечное удаление чата A гасит только его ВМ.
        await pool.evictSession(chatSessionID: chatA)
        #expect(spawner.stoppedContainerIDs.count == 1)

        try await Task.sleep(for: .milliseconds(160))
        #expect(spawner.stoppedContainerIDs.count == 2)
    }

    @Test
    func `WarmMicroVMContainerPool enforces maxContainers LRU eviction, crash recovery, and shutdownAll`() async throws {
        let spawner = StubWarmMicroVMSpawner()
        let pool = WarmMicroVMContainerPool(
            spawner: spawner,
            maxContainers: 1,
            idleTimeout: .seconds(60),
            containersDirectoryURL: nil
        )
        let imageManager = OCIImageManager(
            kernelManager: MockKernelManager(),
            imageStoreBackend: MockImageStoreBackend()
        )
        let chat1 = UUID()
        let chat2 = UUID()

        _ = try await pool.executeCommand(
            makeWarmContext(chatSessionID: chat1, workspacePath: "/tmp/ws-1"),
            imageManager: imageManager
        )
        _ = try await pool.executeCommand(
            makeWarmContext(chatSessionID: chat2, workspacePath: "/tmp/ws-2"),
            imageManager: imageManager
        )

        #expect(spawner.spawnCount == 2)
        #expect(spawner.stoppedContainerIDs.count == 1)

        spawner.failNextExecWithUnavailable = true
        await #expect(throws: SandboxExecutionError.self) {
            _ = try await pool.executeCommand(
                makeWarmContext(chatSessionID: chat2, workspacePath: "/tmp/ws-2"),
                imageManager: imageManager
            )
        }
        #expect(spawner.stoppedContainerIDs.count == 2)

        _ = try await pool.executeCommand(
            makeWarmContext(chatSessionID: chat2, workspacePath: "/tmp/ws-2"),
            imageManager: imageManager
        )
        #expect(spawner.spawnCount == 3)

        await pool.shutdownAll()
        #expect(spawner.stoppedContainerIDs.count == 3)
    }

    private func makeWarmContext(chatSessionID: UUID, workspacePath: String) -> MicroVMExecutionContext {
        MicroVMExecutionContext(
            chatSessionID: chatSessionID,
            imageReference: SandboxTokens.ociDefaultImageReference,
            workspaceRootPath: workspacePath,
            isReadOnlyWorkspace: false,
            zeroSecretEnvironment: [:],
            commandSpec: SandboxCommandSpec(
                executablePath: "/bin/bash",
                arguments: ["-lc", "uname -a"],
                workingDirectoryURL: URL(fileURLWithPath: workspacePath),
                tier: .microVMContainer
            ),
            resourceQuota: .defaultValue,
            effectiveTimeoutSeconds: 30
        )
    }
}

private final class StubWarmMicroVMSpawner: WarmMicroVMContainerSpawning, Sendable {
    private struct State: Sendable {
        var spawnCount = 0
        var totalExecCount = 0
        var stoppedIDs: [String] = []
        var failNextExec = false
    }

    private let state = Mutex(State())

    var spawnCount: Int {
        state.withLock { $0.spawnCount }
    }

    var totalExecCount: Int {
        state.withLock { $0.totalExecCount }
    }

    var stoppedContainerIDs: [String] {
        state.withLock { $0.stoppedIDs }
    }

    var failNextExecWithUnavailable: Bool {
        get { state.withLock { $0.failNextExec } }
        set { state.withLock { $0.failNextExec = newValue } }
    }

    func spawnContainer(
        for key: WarmMicroVMPoolKey,
        imageManager: OCIImageManager
    ) async throws(SandboxExecutionError) -> any WarmMicroVMContainerControlling {
        await Task.yield()
        let id = state.withLock { current -> String in
            current.spawnCount += 1
            return "warm-\(current.spawnCount)-\(key.workspaceRootPath)"
        }
        return StubWarmContainerHandle(containerID: id, owner: self)
    }

    fileprivate func recordExec() throws(SandboxExecutionError) -> SandboxExecutionResult {
        let shouldFail = state.withLock { current -> Bool in
            current.totalExecCount += 1
            if current.failNextExec {
                current.failNextExec = false
                return true
            }
            return false
        }
        if shouldFail {
            throw .microVMRuntimeUnavailable(reason: "Simulated warm VM crash")
        }
        return SandboxExecutionResult(exitCode: 0, stdout: Data("Linux\n".utf8), stderr: Data())
    }

    fileprivate func recordStop(id: String) {
        state.withLock { $0.stoppedIDs.append(id) }
    }
}

private final class StubWarmContainerHandle: WarmMicroVMContainerControlling, Sendable {
    let containerID: String
    private let owner: StubWarmMicroVMSpawner

    init(containerID: String, owner: StubWarmMicroVMSpawner) {
        self.containerID = containerID
        self.owner = owner
    }

    func execCommand(
        _ context: MicroVMExecutionContext
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        await Task.yield()
        return try owner.recordExec()
    }

    func stopAndDelete() async {
        await Task.yield()
        owner.recordStop(id: containerID)
    }
}
