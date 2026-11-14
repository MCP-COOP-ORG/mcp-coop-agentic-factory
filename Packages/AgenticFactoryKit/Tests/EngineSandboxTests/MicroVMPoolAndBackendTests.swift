// ABOUTME: EngineSandboxTests/MicroVMPoolAndBackendTests.swift
// ROLE: Модульные тесты MicroVMImageStore, MicroVMGuestFrameCodec, MicroVMStandbyPool и MicroVMSandboxBackend на изолированных моках.
// BOUNDARIES: Запрещены импорты AppKit/CryptoKit, внешние сетевые вызовы и запуск реальной VZVirtualMachine.
// CONTEXT: spec/phase-2-headless-engine-sdd.md (Раздел 4, Слайс 2.3)

import Darwin
import Domain
import EngineSandbox
import Foundation
import Synchronization
import Testing

@Suite("EngineSandbox MicroVM Store, FrameCodec, StandbyPool & Backend Tests")
struct MicroVMPoolAndBackendTests {
    private enum Fixtures {
        static let tempPrefix = "afkit-microvm-tests-"
        static let version = "test-2026.11"
        static let kernelBytes = Data("synthetic-arm64-kernel-payload".utf8)
        static let initramfsBytes = Data("synthetic-initramfs-payload".utf8)
        static let rootfsBytes = Data("synthetic-ext4-rootfs-payload".utf8)
        static let badExpectedSHA256 = String(repeating: "0", count: 64)
        static let kernelURL = URL(string: "https://artifacts.invalid/vmlinuz")!
        static let initramfsURL = URL(string: "https://artifacts.invalid/initramfs.cpio.gz")!
        static let rootfsURL = URL(string: "https://artifacts.invalid/rootfs.ext4")!
        static let pythonPath = "/usr/bin/python3"
        static let loopbackHost = "127.0.0.1"
        static let testProxyPort: UInt16 = 54_321
        static let testProxyToken = "microvm-proxy-token"
        static let customTerminationNotification = Notification.Name("coop.test.microvm.terminate")
    }

    // MARK: - MicroVMImageStore

    @Test("MicroVMImageStore verifies SHA-256, enforces 0o700/0o600 permissions, rehydrates, and removes cleanly")
    func imageStoreLifecycleAndIntegrity() async throws {
        let rootURL = try makeTempDir()
        defer { _ = try? FileManager.default.removeItem(at: rootURL) }

        let vmDirURL = rootURL.appendingPathComponent("vm", isDirectory: true)
        let downloader = MockMicroVMImageDownloader(payloadsByURL: [
            Fixtures.kernelURL: Fixtures.kernelBytes,
            Fixtures.initramfsURL: Fixtures.initramfsBytes,
            Fixtures.rootfsURL: Fixtures.rootfsBytes
        ])
        let descriptor = MicroVMImageDescriptor(
            version: Fixtures.version,
            kernel: MicroVMArtifactDescriptor(
                fileName: SandboxTokens.microVMKernelFileName,
                downloadURL: Fixtures.kernelURL,
                expectedSHA256: SandboxTokens.sha256Hex(for: Fixtures.kernelBytes)
            ),
            initramfs: MicroVMArtifactDescriptor(
                fileName: SandboxTokens.microVMInitramfsFileName,
                downloadURL: Fixtures.initramfsURL,
                expectedSHA256: SandboxTokens.sha256Hex(for: Fixtures.initramfsBytes)
            ),
            rootfs: MicroVMArtifactDescriptor(
                fileName: SandboxTokens.microVMRootfsFileName,
                downloadURL: Fixtures.rootfsURL,
                expectedSHA256: SandboxTokens.sha256Hex(for: Fixtures.rootfsBytes)
            )
        )

        let store = MicroVMImageStore(vmDirectoryURL: vmDirURL, downloader: downloader)
        #expect(await store.currentStatus() == .notInstalled)

        let installed = try await store.installImage(descriptor: descriptor, onProgress: nil)
        let expectedTotal = Int64(Fixtures.kernelBytes.count + Fixtures.initramfsBytes.count + Fixtures.rootfsBytes.count)
        #expect(await store.currentStatus() == .ready(totalBytes: expectedTotal))
        #expect(installed.manifest.totalBytes == expectedTotal)

        let dirPerms = try posixMode(of: vmDirURL)
        let kernelPerms = try posixMode(of: installed.kernelURL)
        #expect(dirPerms == SandboxTokens.ownerOnlyDirectoryPermissions)
        #expect(kernelPerms == SandboxTokens.ownerOnlyFilePermissions)

        let rehydratedStore = MicroVMImageStore(vmDirectoryURL: vmDirURL, downloader: downloader)
        #expect(await rehydratedStore.currentStatus() == .ready(totalBytes: expectedTotal))
        #expect(await rehydratedStore.installedImage() != nil)

        try await rehydratedStore.removeInstalledImage()
        #expect(await rehydratedStore.currentStatus() == .notInstalled)
        #expect(await rehydratedStore.installedImage() == nil)
    }

    @Test("MicroVMImageStore rejects tampered SHA-256 payload and cleans staging without activating manifest")
    func imageStoreRejectsDigestMismatch() async throws {
        let rootURL = try makeTempDir()
        defer { _ = try? FileManager.default.removeItem(at: rootURL) }

        let vmDirURL = rootURL.appendingPathComponent("vm-tampered", isDirectory: true)
        let downloader = MockMicroVMImageDownloader(payloadsByURL: [
            Fixtures.kernelURL: Fixtures.kernelBytes,
            Fixtures.rootfsURL: Fixtures.rootfsBytes
        ])
        let badDescriptor = MicroVMImageDescriptor(
            version: Fixtures.version,
            kernel: MicroVMArtifactDescriptor(
                fileName: SandboxTokens.microVMKernelFileName,
                downloadURL: Fixtures.kernelURL,
                expectedSHA256: Fixtures.badExpectedSHA256
            ),
            initramfs: nil,
            rootfs: MicroVMArtifactDescriptor(
                fileName: SandboxTokens.microVMRootfsFileName,
                downloadURL: Fixtures.rootfsURL,
                expectedSHA256: SandboxTokens.sha256Hex(for: Fixtures.rootfsBytes)
            )
        )

        let store = MicroVMImageStore(vmDirectoryURL: vmDirURL, downloader: downloader)
        await #expect(throws: MicroVMImageStoreError.self) {
            _ = try await store.installImage(descriptor: badDescriptor, onProgress: nil)
        }
        let manifestURL = vmDirURL.appendingPathComponent(SandboxTokens.microVMManifestFileName)
        #expect(!FileManager.default.fileExists(atPath: manifestURL.path))
    }

    // MARK: - MicroVMGuestFrameCodec

    @Test("MicroVMGuestFrameCodec encodes, decodes, and exchanges framed JSON over non-blocking socketpair")
    func guestFrameCodecRoundTripOverSocketPair() async throws {
        let request = MicroVMGuestCommandRequest(
            executablePath: Fixtures.pythonPath,
            arguments: ["-c", "print('ok')"],
            workingDirectoryPath: "/mnt/workspace/sub",
            environment: [SandboxTokens.envKeyHTTPProxy: "http://127.0.0.1:8080"],
            stdinPayload: Data("in".utf8),
            timeoutMilliseconds: 2_000
        )
        let encodedReq = try MicroVMGuestFrameCodec.encodeFrame(request)
        let decodedReq = try MicroVMGuestFrameCodec.decodeFrame(MicroVMGuestCommandRequest.self, from: encodedReq)
        #expect(decodedReq == request)
        #expect(decodedReq.httpProxy == "http://127.0.0.1:8080")

        #expect(throws: SandboxExecutionError.self) {
            _ = try MicroVMGuestFrameCodec.decodeFrame(MicroVMGuestCommandRequest.self, from: Data([0x00, 0x01]))
        }

        let guestWorkDir = try VirtualizationMicroVMInstanceController.resolveGuestWorkingDirectoryPath(
            hostWorkingDirectoryURL: URL(fileURLWithPath: "/tmp/ws/Sources/App"),
            hostWorkspaceRootURL: URL(fileURLWithPath: "/tmp/ws")
        )
        #expect(guestWorkDir == "/mnt/workspace/Sources/App")

        var fds: [Int32] = [-1, -1]
        #expect(Darwin.socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0)
        let hostFD = fds[0]
        let guestFD = fds[1]
        defer {
            _ = Darwin.close(hostFD)
            _ = Darwin.close(guestFD)
        }

        let serverTask = Task.detached {
            var header = [UInt8](repeating: 0, count: SandboxTokens.microVMFrameHeaderByteCount)
            _ = Darwin.read(guestFD, &header, header.count)
            let bodyLen = Int(header.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
            var body = [UInt8](repeating: 0, count: bodyLen)
            _ = Darwin.read(guestFD, &body, bodyLen)

            let reply = MicroVMGuestCommandResponse(
                exitCode: 0,
                stdout: Data("guest-ok".utf8),
                stderr: Data(),
                wasTimedOut: false
            )
            if let framedReply = try? MicroVMGuestFrameCodec.encodeFrame(reply) {
                framedReply.withUnsafeBytes { rawPtr in
                    if let base = rawPtr.baseAddress {
                        _ = Darwin.write(guestFD, base, rawPtr.count)
                    }
                }
            }
        }

        let response = try MicroVMGuestFrameCodec.exchangeFrame(
            requestFrame: encodedReq,
            overFileDescriptor: hostFD,
            timeoutMilliseconds: 2_000
        )
        await serverTask.value
        #expect(response.exitCode == 0)
        #expect(Data(base64Encoded: response.stdoutBase64) == Data("guest-ok".utf8))
    }

    // MARK: - MicroVMStandbyPool & MicroVMSandboxBackend

    @Test("MicroVMStandbyPool reuses <=1 warm VM, scrubs upperDir, snapshots CoW delta, and reclaims on idle/notification")
    func standbyPoolReuseScrubSnapshotAndReclaim() async throws {
        let rootURL = try makeTempDir()
        defer { _ = try? FileManager.default.removeItem(at: rootURL) }

        let workspaceURL = rootURL.appendingPathComponent("workspace", isDirectory: true)
        let overlaysURL = rootURL.appendingPathComponent("overlays", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceURL, withIntermediateDirectories: true)

        let installedImage = try makeSyntheticInstalledImage(in: rootURL)
        let authority = makeProjectAuthority(rootURL: workspaceURL)
        let createdControllers = Mutex<[FakeMicroVMInstanceController]>([])
        let center = NotificationCenter()

        let pool = MicroVMStandbyPool(
            idleTimeoutSeconds: 0.15,
            overlaysRootURL: overlaysURL,
            notificationCenter: center,
            terminationNotificationName: Fixtures.customTerminationNotification,
            instanceFactory: { spec in
                let controller = FakeMicroVMInstanceController(spec: spec)
                createdControllers.withLock { $0.append(controller) }
                return controller
            }
        )

        let cmd = SandboxCommandSpec(
            executablePath: Fixtures.pythonPath,
            arguments: ["-c", "open('scratch.txt','w').write('1')"],
            workingDirectoryURL: workspaceURL,
            tier: .microVMContainer
        )

        // First execution creates 1 warm VM, snapshots upperDir, and scrubs active upperDir
        let first = try await pool.execute(
            command: cmd,
            authority: authority,
            installedImage: installedImage,
            environment: [:],
            preserveUpperSnapshot: true
        )
        #expect(first.executionResult.exitCode == 0)
        #expect(await pool.warmInstanceCount() == 1)
        let snapshotURL = first.upperDirectoryURL
        defer { _ = try? FileManager.default.removeItem(at: snapshotURL) }
        #expect(FileManager.default.fileExists(atPath: snapshotURL.appendingPathComponent("guest-delta.txt").path))

        let firstController = try #require(createdControllers.withLock { $0.first })
        let activeUpperEntries = try FileManager.default.contentsOfDirectory(atPath: firstController.upperDirectoryURL.path)
        #expect(activeUpperEntries.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: workspaceURL.path).isEmpty)

        // Second execution reuses the exact same warm instance without rebooting
        let second = try await pool.execute(
            command: cmd,
            authority: authority,
            installedImage: installedImage,
            environment: [:]
        )
        #expect(second.executionResult.exitCode == 0)
        #expect(createdControllers.withLock { $0.count } == 1)
        #expect(firstController.startCount == 1)

        // Wait for automatic idle reclamation
        try await Task.sleep(for: .milliseconds(240))
        #expect(await pool.warmInstanceCount() == 0)

        // Re-warm and verify NotificationCenter termination signal shuts down immediately
        _ = try await pool.execute(command: cmd, authority: authority, installedImage: installedImage, environment: [:])
        #expect(await pool.warmInstanceCount() == 1)
        center.post(name: Fixtures.customTerminationNotification, object: nil)
        for _ in 0..<20 where await pool.warmInstanceCount() > 0 {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(await pool.warmInstanceCount() == 0)
    }

    @Test("MicroVMSandboxBackend fails closed when image missing and forwards sterile ENV + proxy when ready")
    func microVMSandboxBackendFailClosedAndEnvForwarding() async throws {
        let rootURL = try makeTempDir()
        defer { _ = try? FileManager.default.removeItem(at: rootURL) }

        let workspaceURL = rootURL.appendingPathComponent("backend-ws", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceURL, withIntermediateDirectories: true)
        let authority = makeProjectAuthority(rootURL: workspaceURL)

        let emptyStore = MicroVMImageStore(
            vmDirectoryURL: rootURL.appendingPathComponent("empty-vm", isDirectory: true),
            downloader: MockMicroVMImageDownloader(payloadsByURL: [:])
        )
        let recordingPool = RecordingMicroVMStandbyPool()
        let missingBackend = MicroVMSandboxBackend(imageStore: emptyStore, standbyPool: recordingPool)

        let endpoint = SandboxEgressProxyEndpoint(
            host: Fixtures.loopbackHost,
            port: Fixtures.testProxyPort,
            authToken: Fixtures.testProxyToken
        )
        let spec = SandboxCommandSpec(
            executablePath: Fixtures.pythonPath,
            arguments: ["-V"],
            workingDirectoryURL: workspaceURL,
            additionalEnvironment: ["OPENAI_API_KEY": "must-strip", "RUST_BACKTRACE": "full"],
            tier: .microVMContainer
        )

        await #expect(throws: SandboxExecutionError.self) {
            _ = try await missingBackend.execute(command: spec, authority: authority, egressProxyEndpoint: endpoint)
        }

        let installed = try makeSyntheticInstalledImage(in: rootURL)
        let readyBackend = MicroVMSandboxBackend(
            imageStore: PreinstalledMicroVMImageStore(image: installed),
            standbyPool: recordingPool
        )
        let result = try await readyBackend.execute(command: spec, authority: authority, egressProxyEndpoint: endpoint)
        #expect(result.exitCode == 0)

        let capturedEnv = try #require(await recordingPool.lastEnvironment())
        #expect(capturedEnv["OPENAI_API_KEY"] == nil)
        #expect(capturedEnv["RUST_BACKTRACE"] == "full")
        #expect(capturedEnv["HTTP_PROXY"] == endpoint.proxyURLString)
        #expect(capturedEnv["HTTPS_PROXY"] == endpoint.proxyURLString)
    }

    // MARK: - Helpers & Mocks

    private func makeProjectAuthority(rootURL: URL) -> WorkspaceAuthority {
        WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL
        )
    }

    private func makeTempDir() throws -> URL {
        let rawURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Fixtures.tempPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rawURL, withIntermediateDirectories: true)
        return rawURL.resolvingSymlinksInPath()
    }

    private func posixMode(of url: URL) throws -> Int {
        let permissionMask = 0o777
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        return ((attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0) & permissionMask
    }

    private func makeSyntheticInstalledImage(in rootURL: URL) throws -> MicroVMInstalledImage {
        let dir = rootURL.appendingPathComponent("installed-image", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let kernelURL = dir.appendingPathComponent(SandboxTokens.microVMKernelFileName)
        let rootfsURL = dir.appendingPathComponent(SandboxTokens.microVMRootfsFileName)
        try Fixtures.kernelBytes.write(to: kernelURL)
        try Fixtures.rootfsBytes.write(to: rootfsURL)
        let manifest = MicroVMInstalledManifest(
            version: Fixtures.version,
            kernelFileName: SandboxTokens.microVMKernelFileName,
            kernelSHA256: SandboxTokens.sha256Hex(for: Fixtures.kernelBytes),
            kernelSizeBytes: Int64(Fixtures.kernelBytes.count),
            initramfsFileName: nil,
            initramfsSHA256: nil,
            initramfsSizeBytes: 0,
            rootfsFileName: SandboxTokens.microVMRootfsFileName,
            rootfsSHA256: SandboxTokens.sha256Hex(for: Fixtures.rootfsBytes),
            rootfsSizeBytes: Int64(Fixtures.rootfsBytes.count),
            totalBytes: Int64(Fixtures.kernelBytes.count + Fixtures.rootfsBytes.count),
            installedAt: Date()
        )
        return MicroVMInstalledImage(manifest: manifest, kernelURL: kernelURL, initramfsURL: nil, rootfsURL: rootfsURL)
    }
}

private struct MockMicroVMImageDownloader: MicroVMImageDownloading {
    let payloadsByURL: [URL: Data]

    func downloadArtifact(
        from sourceURL: URL,
        to destinationURL: URL,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> Int64 {
        guard let data = payloadsByURL[sourceURL] else {
            throw MicroVMImageStoreError.downloadFailed(artifactName: sourceURL.lastPathComponent, reason: "Missing mock")
        }
        try data.write(to: destinationURL, options: .atomic)
        onProgress?(1.0)
        return Int64(data.count)
    }
}

private final class FakeMicroVMInstanceController: MicroVMInstanceControlling, Sendable {
    private struct State {
        var running = false
        var starts = 0
    }

    let workspaceRootURL: URL
    let upperDirectoryURL: URL
    private let state = Mutex(State())

    init(spec: MicroVMInstanceSpec) {
        self.workspaceRootURL = spec.workspaceRootURL
        self.upperDirectoryURL = spec.upperDirectoryURL
    }

    var startCount: Int { state.withLock { $0.starts } }

    func isRunning() async -> Bool { state.withLock { $0.running } }

    func startIfNeeded() async throws(SandboxExecutionError) {
        state.withLock {
            if !$0.running {
                $0.running = true
                $0.starts += 1
            }
        }
    }

    func executeGuestCommand(
        command: SandboxCommandSpec,
        environment: [String: String]
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        let deltaFile = upperDirectoryURL.appendingPathComponent("guest-delta.txt")
        try? Data("cow-mutation".utf8).write(to: deltaFile)
        return MicroVMCommandResult(
            executionResult: SandboxExecutionResult(exitCode: 0, stdout: Data("vm-ok".utf8)),
            upperDirectoryURL: upperDirectoryURL
        )
    }

    func shutdown() async {
        state.withLock { $0.running = false }
    }
}

private actor RecordingMicroVMStandbyPool: MicroVMStandbyPooling {
    private var recordedEnv: [String: String]?

    func lastEnvironment() -> [String: String]? { recordedEnv }

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        installedImage: MicroVMInstalledImage,
        environment: [String: String],
        preserveUpperSnapshot: Bool
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        recordedEnv = environment
        return MicroVMCommandResult(
            executionResult: SandboxExecutionResult(exitCode: 0, stdout: Data("recorded".utf8)),
            upperDirectoryURL: command.workingDirectoryURL
        )
    }

    func warmInstanceCount() async -> Int { 0 }
    func shutdownAll() async {}
}

private struct PreinstalledMicroVMImageStore: MicroVMImageStoring {
    let image: MicroVMInstalledImage

    func currentStatus() async -> MicroVMRuntimeStatus { .ready(totalBytes: image.manifest.totalBytes) }
    func installedImage() async -> MicroVMInstalledImage? { image }
    func observeStatus() async -> AsyncStream<MicroVMRuntimeStatus> {
        AsyncStream { continuation in
            continuation.yield(.ready(totalBytes: image.manifest.totalBytes))
            continuation.finish()
        }
    }
    func installImage(
        descriptor: MicroVMImageDescriptor,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> MicroVMInstalledImage {
        image
    }
    func removeInstalledImage() async throws {}
}
