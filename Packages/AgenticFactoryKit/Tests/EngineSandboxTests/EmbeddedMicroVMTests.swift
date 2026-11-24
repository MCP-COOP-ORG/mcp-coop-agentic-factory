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
}
