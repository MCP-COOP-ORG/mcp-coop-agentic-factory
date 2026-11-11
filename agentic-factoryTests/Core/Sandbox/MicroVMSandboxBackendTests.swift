//
//  MicroVMSandboxBackendTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные SDD-тесты хранилища гостевых образов MicroVMImageStore (SHA-256 верификация, права 0o700, очистка staging при ошибке, удаление) и fail-closed адаптера MicroVMSandboxBackend с инжекцией прокси-окружения (con-runtime-microvm-shadow AC-1, AC-4)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

// MARK: - Потокобезопасные тестовые двойники (Swift 6 Sendable + Mutex)

nonisolated private final class MockMicroVMImageDownloader: MicroVMImageDownloading, Sendable {
    private let payloadsByURL: [URL: Data]

    init(payloadsByURL: [URL: Data]) {
        self.payloadsByURL = payloadsByURL
    }

    func downloadArtifact(
        from sourceURL: URL,
        to destinationURL: URL,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> Int64 {
        guard let data = payloadsByURL[sourceURL] else {
            throw MicroVMImageStoreError.downloadFailed(
                artifactName: destinationURL.lastPathComponent,
                reason: "Missing mock payload for \(sourceURL.absoluteString)"
            )
        }
        onProgress?(0.5)
        try data.write(to: destinationURL, options: .atomic)
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: destinationURL)
        onProgress?(1.0)
        return Int64(data.count)
    }
}

nonisolated private final class RecordingMicroVMStandbyPool: MicroVMStandbyPooling, Sendable {
    struct RecordedInvocation: Sendable {
        let command: SandboxCommandSpec
        let environment: [String: String]
        let preserveUpperSnapshot: Bool
    }

    private let state = Mutex<[RecordedInvocation]>([])
    private let resultURL: URL

    init(resultURL: URL) {
        self.resultURL = resultURL
    }

    func invocations() -> [RecordedInvocation] {
        state.withLock { $0 }
    }

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        installedImage: MicroVMInstalledImage,
        environment: [String: String],
        preserveUpperSnapshot: Bool
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        state.withLock {
            $0.append(
                RecordedInvocation(
                    command: command,
                    environment: environment,
                    preserveUpperSnapshot: preserveUpperSnapshot
                )
            )
        }
        let result = SandboxExecutionResult(
            exitCode: 0,
            stdout: Data("MICROVM_OK".utf8),
            stderr: Data(),
            durationMilliseconds: 4,
            wasTimedOut: false
        )
        return MicroVMCommandResult(executionResult: result, upperDirectoryURL: resultURL)
    }

    func warmInstanceCount() async -> Int { 1 }
    func shutdownAll() async {}
}

// MARK: - Набор SDD-тестов AC-1 и AC-4

@Suite("MicroVMImageStore & MicroVMSandboxBackend SDD Tests (AC-1, AC-4)")
struct MicroVMSandboxBackendTests {
    private static let kernelURL = URL(string: "https://downloads.mcpcoop.test/vm/vmlinuz")!
    private static let initramfsURL = URL(string: "https://downloads.mcpcoop.test/vm/initramfs.cpio.gz")!
    private static let rootfsURL = URL(string: "https://downloads.mcpcoop.test/vm/rootfs.ext4")!

    private static func makeSampleDescriptor(
        kernelData: Data,
        initramfsData: Data,
        rootfsData: Data,
        overrideRootfsHash: String? = nil
    ) -> MicroVMImageDescriptor {
        MicroVMImageDescriptor(
            version: "2026.11.test",
            kernel: MicroVMArtifactDescriptor(
                fileName: SandboxTokens.microVMKernelFileName,
                downloadURL: kernelURL,
                expectedSHA256: SandboxTokens.sha256Hex(for: kernelData)
            ),
            initramfs: MicroVMArtifactDescriptor(
                fileName: SandboxTokens.microVMInitramfsFileName,
                downloadURL: initramfsURL,
                expectedSHA256: SandboxTokens.sha256Hex(for: initramfsData)
            ),
            rootfs: MicroVMArtifactDescriptor(
                fileName: SandboxTokens.microVMRootfsFileName,
                downloadURL: rootfsURL,
                expectedSHA256: overrideRootfsHash ?? SandboxTokens.sha256Hex(for: rootfsData)
            )
        )
    }

    @Test("AC-1: Installs Micro-VM artifacts with verified SHA-256 digests, enforces 0o700 permissions, rehydrates manifest, and removes cleanly")
    func installsVerifiesPermissionsRehydratesAndRemovesImage() async throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: "mcpcoop-vmstore-")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let vmDirURL = tempRoot.appendingPathComponent(SandboxTokens.vmDirectoryName, isDirectory: true)
        let kernelBytes = Data("FAKE_ARM64_VMLINUZ_IMAGE".utf8)
        let initramfsBytes = Data("FAKE_ARM64_INITRAMFS".utf8)
        let rootfsBytes = Data("FAKE_ARM64_EXT4_ROOTFS_PAYLOAD".utf8)

        let downloader = MockMicroVMImageDownloader(payloadsByURL: [
            Self.kernelURL: kernelBytes,
            Self.initramfsURL: initramfsBytes,
            Self.rootfsURL: rootfsBytes
        ])
        let descriptor = Self.makeSampleDescriptor(
            kernelData: kernelBytes,
            initramfsData: initramfsBytes,
            rootfsData: rootfsBytes
        )

        let store = MicroVMImageStore(vmDirectoryURL: vmDirURL, downloader: downloader)
        let initialStatus = await store.currentStatus()
        #expect(initialStatus == .notInstalled)

        let progressSamples = Mutex<[Double]>([])
        let installed = try await store.installImage(descriptor: descriptor) { fraction in
            progressSamples.withLock { $0.append(fraction) }
        }

        let expectedTotalBytes = Int64(kernelBytes.count + initramfsBytes.count + rootfsBytes.count)
        let readyStatus = await store.currentStatus()
        let recordedProgress = progressSamples.withLock { $0 }
        #expect(readyStatus == .ready(totalBytes: expectedTotalBytes))
        #expect(installed.manifest.totalBytes == expectedTotalBytes)
        #expect(!recordedProgress.isEmpty)

        let attrs = try FileManager.default.attributesOfItem(atPath: vmDirURL.path)
        let rawPosix = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
        #expect((rawPosix & SandboxTestSupport.permissionMask) == SandboxTokens.ownerOnlyDirectoryPermissions)

        // Повторная гидратация состояния с диска новым экземпляром актора
        let reloadedStore = MicroVMImageStore(vmDirectoryURL: vmDirURL, downloader: downloader)
        let rehydratedStatus = await reloadedStore.currentStatus()
        #expect(rehydratedStatus == .ready(totalBytes: expectedTotalBytes))

        try await reloadedStore.removeInstalledImage()
        let postRemoveStatus = await reloadedStore.currentStatus()
        let postRemoveImage = await reloadedStore.installedImage()
        #expect(postRemoveStatus == .notInstalled)
        #expect(postRemoveImage == nil)
    }

    @Test("AC-1: Rejects tampered artifact on SHA-256 mismatch, cleans staging directory, and never activates manifest")
    func rejectsTamperedArtifactAndCleansStagingDirectory() async throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: "mcpcoop-vmstore-tamper-")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let vmDirURL = tempRoot.appendingPathComponent(SandboxTokens.vmDirectoryName, isDirectory: true)
        let kernelBytes = Data("KERNEL_OK".utf8)
        let initramfsBytes = Data("INITRAMFS_OK".utf8)
        let rootfsBytes = Data("CORRUPTED_ROOTFS_BYTES".utf8)

        let downloader = MockMicroVMImageDownloader(payloadsByURL: [
            Self.kernelURL: kernelBytes,
            Self.initramfsURL: initramfsBytes,
            Self.rootfsURL: rootfsBytes
        ])
        let wrongHash = String(repeating: "f", count: 64)
        let descriptor = Self.makeSampleDescriptor(
            kernelData: kernelBytes,
            initramfsData: initramfsBytes,
            rootfsData: rootfsBytes,
            overrideRootfsHash: wrongHash
        )

        let store = MicroVMImageStore(vmDirectoryURL: vmDirURL, downloader: downloader)
        var didCatchDigestMismatch = false
        do {
            _ = try await store.installImage(descriptor: descriptor, onProgress: nil)
        } catch let error as MicroVMImageStoreError {
            if case .digestMismatch = error {
                didCatchDigestMismatch = true
            }
        }
        #expect(didCatchDigestMismatch)

        let statusAfterFailure = await store.currentStatus()
        #expect(!statusAfterFailure.isReady)

        let remainingEntries = (try? FileManager.default.contentsOfDirectory(atPath: vmDirURL.path)) ?? []
        let leftoverStagingEntries = remainingEntries.filter { $0.hasPrefix(SandboxTokens.microVMStagingFolderPrefix) }
        let manifestURL = vmDirURL.appendingPathComponent(SandboxTokens.microVMManifestFileName, isDirectory: false)
        #expect(leftoverStagingEntries.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: manifestURL.path))
    }

    @Test("AC-4: Enforces fail-closed .microVMRuntimeUnavailable when image is absent, and forwards sterile env + HTTP_PROXY/HTTPS_PROXY when ready")
    func enforcesFailClosedAndForwardsProxyEnvironmentWhenReady() async throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: "mcpcoop-vmbackend-")
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let vmDirURL = workspaceURL.appendingPathComponent("vm-store", isDirectory: true)
        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: workspaceURL)
        let command = SandboxCommandSpec(
            executablePath: "/bin/sh",
            arguments: ["-c", "python3 --version"],
            workingDirectoryURL: workspaceURL,
            additionalEnvironment: ["OPENAI_API_KEY": "sk-secret-must-be-stripped"],
            tier: .microVMContainer
        )

        let kernelBytes = Data("K".utf8)
        let initramfsBytes = Data("I".utf8)
        let rootfsBytes = Data("R".utf8)
        let downloader = MockMicroVMImageDownloader(payloadsByURL: [
            Self.kernelURL: kernelBytes,
            Self.initramfsURL: initramfsBytes,
            Self.rootfsURL: rootfsBytes
        ])
        let store = MicroVMImageStore(vmDirectoryURL: vmDirURL, downloader: downloader)
        let pool = RecordingMicroVMStandbyPool(resultURL: workspaceURL)
        let backend = MicroVMSandboxBackend(
            imageStore: store,
            standbyPool: pool,
            environmentBuilder: CleanEnvironmentBuilder(userHomeDirectoryURL: workspaceURL)
        )
        let processRunner = SandboxProcessRunner(microVMBackend: backend)

        // 1. Fail-closed при отсутствии установленного образа
        var caughtUnavailable = false
        do {
            _ = try await processRunner.execute(command: command, authority: authority)
        } catch {
            if case .microVMRuntimeUnavailable = error {
                caughtUnavailable = true
            }
        }
        #expect(caughtUnavailable)
        #expect(pool.invocations().isEmpty)

        // 2. Успешное выполнение через пул после установки образа с передачей HTTP_PROXY / HTTPS_PROXY
        let descriptor = Self.makeSampleDescriptor(
            kernelData: kernelBytes,
            initramfsData: initramfsBytes,
            rootfsData: rootfsBytes
        )
        _ = try await store.installImage(descriptor: descriptor)

        let proxyEndpoint = SandboxEgressProxyEndpoint(port: 54_321, authToken: "vm-session-token")
        let result = try await processRunner.execute(
            command: command,
            authority: authority,
            egressProxyEndpoint: proxyEndpoint
        )
        #expect(result.exitCode == 0)
        #expect(result.stdoutUTF8 == "MICROVM_OK")

        let recorded = pool.invocations()
        #expect(recorded.count == 1)
        let env = try #require(recorded.first?.environment)
        let expectedProxyURL = "http://coop:vm-session-token@127.0.0.1:54321"
        #expect(env["HTTP_PROXY"] == expectedProxyURL)
        #expect(env["HTTPS_PROXY"] == expectedProxyURL)
        #expect(env["OPENAI_API_KEY"] == nil)
    }
}
