//
//  MicroVMStandbyPoolTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные SDD-тесты тёплого пула MicroVMStandbyPool (<= 1 инстанс, очистка upperDir без мутации хоста, снимок оверлея, авто-гашение по idleTimeout и сигналу завершения) и бинарного фрейминга MicroVMGuestFrameCodec (con-runtime-microvm-shadow AC-2, AC-3)
//

import Darwin
import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

// MARK: - Фейковый контроллер Micro-VM для детерминированного тестирования пула

nonisolated private final class FakeMicroVMInstanceController: MicroVMInstanceControlling, Sendable {
    struct Counters: Sendable {
        var isRunning = false
        var startCalls = 0
        var executeCalls = 0
        var shutdownCalls = 0
    }

    let spec: MicroVMInstanceSpec
    private let state = Mutex(Counters())
    var workspaceRootURL: URL { spec.workspaceRootURL }
    var upperDirectoryURL: URL { spec.upperDirectoryURL }

    init(spec: MicroVMInstanceSpec) {
        self.spec = spec
    }

    func counters() -> Counters {
        state.withLock { $0 }
    }

    func isRunning() async -> Bool {
        state.withLock { $0.isRunning }
    }

    func startIfNeeded() async throws(SandboxExecutionError) {
        state.withLock {
            if !$0.isRunning {
                $0.isRunning = true
                $0.startCalls += 1
            }
        }
    }

    func executeGuestCommand(
        command: SandboxCommandSpec,
        environment: [String: String]
    ) async throws(SandboxExecutionError) -> MicroVMCommandResult {
        state.withLock { $0.executeCalls += 1 }
        // Имитация записи гостевым процессом исключительно в эфемерный верхний слой OverlayFS (`upperDirectoryURL`)
        let markerName = command.arguments.last ?? "guest-output.txt"
        let guestFileURL = spec.upperDirectoryURL.appendingPathComponent(markerName, isDirectory: false)
        try? Data("WRITTEN_IN_OVERLAY".utf8).write(to: guestFileURL, options: .atomic)

        let existingUpperFiles = (try? FileManager.default.contentsOfDirectory(atPath: spec.upperDirectoryURL.path)) ?? []
        let stdoutPayload = existingUpperFiles.sorted().joined(separator: ",")
        let execResult = SandboxExecutionResult(
            exitCode: 0,
            stdout: Data(stdoutPayload.utf8),
            stderr: Data(),
            durationMilliseconds: 2,
            wasTimedOut: false
        )
        return MicroVMCommandResult(executionResult: execResult, upperDirectoryURL: spec.upperDirectoryURL)
    }

    func shutdown() async {
        state.withLock {
            $0.isRunning = false
            $0.shutdownCalls += 1
        }
    }
}

// MARK: - Набор SDD-тестов AC-2 и AC-3

@Suite("MicroVMStandbyPool & MicroVMGuestFrameCodec SDD Tests (AC-2, AC-3)")
struct MicroVMStandbyPoolTests {
    private static func makeInstalledImage(in directoryURL: URL) -> MicroVMInstalledImage {
        let manifest = MicroVMInstalledManifest(
            version: "2026.11.test",
            kernelFileName: "vmlinuz",
            kernelSHA256: String(repeating: "a", count: 64),
            kernelSizeBytes: 16,
            initramfsFileName: nil,
            initramfsSHA256: nil,
            initramfsSizeBytes: 0,
            rootfsFileName: "rootfs.ext4",
            rootfsSHA256: String(repeating: "b", count: 64),
            rootfsSizeBytes: 32,
            totalBytes: 48,
            installedAt: Date()
        )
        return MicroVMInstalledImage(
            manifest: manifest,
            kernelURL: directoryURL.appendingPathComponent("vmlinuz"),
            initramfsURL: nil,
            rootfsURL: directoryURL.appendingPathComponent("rootfs.ext4")
        )
    }

    @Test("AC-2 & AC-3: Reuses <= 1 warm VM instance, scrubs upperDir between commands without touching host workspace, and supports upperDir snapshot")
    func reusesSingleWarmInstanceScrubsOverlayAndPreservesHostWorkspace() async throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: "mcpcoop-vmpool-")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let workspaceURL = tempRoot.appendingPathComponent("workspace", isDirectory: true)
        let overlaysURL = tempRoot.appendingPathComponent("overlays", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceURL, withIntermediateDirectories: true)
        let hostSentinelURL = workspaceURL.appendingPathComponent("host-only.txt")
        try Data("IMMUTABLE_HOST_CONTENT".utf8).write(to: hostSentinelURL)

        let createdControllers = Mutex<[FakeMicroVMInstanceController]>([])
        let pool = MicroVMStandbyPool(
            idleTimeoutSeconds: 30.0,
            overlaysRootURL: overlaysURL,
            instanceFactory: { spec in
                let fake = FakeMicroVMInstanceController(spec: spec)
                createdControllers.withLock { $0.append(fake) }
                return fake
            }
        )
        defer { Task { await pool.shutdownAll() } }

        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: workspaceURL)
        let image = Self.makeInstalledImage(in: tempRoot)

        // Вызов 1: создаёт first-run.txt в upperDir, затем пул обязан очистить upperDir
        let cmd1 = SandboxCommandSpec(
            executablePath: "/bin/sh",
            arguments: ["first-run.txt"],
            workingDirectoryURL: workspaceURL,
            tier: .microVMContainer
        )
        let res1 = try await pool.execute(
            command: cmd1,
            authority: authority,
            installedImage: image,
            environment: [:],
            preserveUpperSnapshot: false
        )
        #expect(res1.executionResult.stdoutUTF8 == "first-run.txt")
        let warmAfterFirst = await pool.warmInstanceCount()
        #expect(warmAfterFirst == 1)

        // Вызов 2 на том же воркспейсе: переиспользует ту же VM, не видит first-run.txt и отдаёт снимок при preserveUpperSnapshot == true
        let cmd2 = SandboxCommandSpec(
            executablePath: "/bin/sh",
            arguments: ["second-run.txt"],
            workingDirectoryURL: workspaceURL,
            tier: .microVMContainer
        )
        let res2 = try await pool.execute(
            command: cmd2,
            authority: authority,
            installedImage: image,
            environment: [:],
            preserveUpperSnapshot: true
        )
        defer { try? FileManager.default.removeItem(at: res2.upperDirectoryURL) }

        #expect(res2.executionResult.stdoutUTF8 == "second-run.txt")
        let snapshotFileURL = res2.upperDirectoryURL.appendingPathComponent("second-run.txt")
        #expect(FileManager.default.fileExists(atPath: snapshotFileURL.path))

        let controllers = createdControllers.withLock { $0 }
        #expect(controllers.count == 1)
        #expect(controllers[0].counters().startCalls == 1)
        #expect(controllers[0].counters().executeCalls == 2)

        // Живая папка воркспейса на хосте обязана остаться на 100% нетронутой
        let hostItems = try FileManager.default.contentsOfDirectory(atPath: workspaceURL.path)
        #expect(hostItems == ["host-only.txt"])
        let hostContent = try String(contentsOf: hostSentinelURL, encoding: .utf8)
        #expect(hostContent == "IMMUTABLE_HOST_CONTENT")
    }

    @Test("AC-3: Reclaims warm VM automatically after idleTimeoutSeconds and upon termination notification")
    func reclaimsWarmInstanceAfterIdleTimeoutAndTerminationSignal() async throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: "mcpcoop-vmpool-idle-")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let workspaceURL = tempRoot.appendingPathComponent("workspace", isDirectory: true)
        let overlaysURL = tempRoot.appendingPathComponent("overlays", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceURL, withIntermediateDirectories: true)

        let customCenter = NotificationCenter()
        let termNotification = Notification.Name("com.mcpcoop.tests.willTerminate")
        let controllersBox = Mutex<[FakeMicroVMInstanceController]>([])

        let pool = MicroVMStandbyPool(
            idleTimeoutSeconds: 0.12,
            overlaysRootURL: overlaysURL,
            notificationCenter: customCenter,
            terminationNotificationName: termNotification,
            instanceFactory: { spec in
                let fake = FakeMicroVMInstanceController(spec: spec)
                controllersBox.withLock { $0.append(fake) }
                return fake
            }
        )

        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: workspaceURL)
        let image = Self.makeInstalledImage(in: tempRoot)
        let command = SandboxCommandSpec(
            executablePath: "/bin/sh",
            arguments: ["idle-check.txt"],
            workingDirectoryURL: workspaceURL,
            tier: .microVMContainer
        )

        _ = try await pool.execute(command: command, authority: authority, installedImage: image, environment: [:])
        let warmImmediately = await pool.warmInstanceCount()
        #expect(warmImmediately == 1)

        for _ in 0..<80 {
            if await pool.warmInstanceCount() == 0 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        let warmAfterIdle = await pool.warmInstanceCount()
        let idleShutdownCalls = controllersBox.withLock { $0.first?.counters().shutdownCalls }
        #expect(warmAfterIdle == 0)
        #expect(idleShutdownCalls == 1)

        // Повторный прогрев и мгновенное гашение по сигналу завершения приложения
        _ = try await pool.execute(command: command, authority: authority, installedImage: image, environment: [:])
        let warmReheated = await pool.warmInstanceCount()
        #expect(warmReheated == 1)

        customCenter.post(name: termNotification, object: nil)
        for _ in 0..<80 {
            if await pool.warmInstanceCount() == 0 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        let warmAfterTerm = await pool.warmInstanceCount()
        #expect(warmAfterTerm == 0)
    }

    @Test("AC-2: MicroVMGuestFrameCodec encodes, decodes, and exchanges length-prefixed JSON RPC frames over socketpair")
    func guestFrameCodecRoundTripsOverSocketPair() throws {
        let request = MicroVMGuestCommandRequest(
            executablePath: "/usr/bin/python3",
            arguments: ["-c", "print(42)"],
            workingDirectoryPath: "/mnt/workspace",
            environment: [
                SandboxTokens.envKeyHTTPProxy: "http://coop:tok@127.0.0.1:8080",
                SandboxTokens.envKeyHTTPSProxy: "http://coop:tok@127.0.0.1:8080"
            ],
            stdinPayload: Data("input".utf8),
            timeoutMilliseconds: 5_000
        )
        let encodedRequest = try MicroVMGuestFrameCodec.encodeFrame(request)
        let decodedRequest = try MicroVMGuestFrameCodec.decodeFrame(MicroVMGuestCommandRequest.self, from: encodedRequest)
        #expect(decodedRequest == request)
        #expect(decodedRequest.httpProxy == "http://coop:tok@127.0.0.1:8080")

        var fds: [Int32] = [-1, -1]
        #expect(Darwin.socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0)
        defer {
            Darwin.close(fds[0])
            Darwin.close(fds[1])
        }

        let expectedResponse = MicroVMGuestCommandResponse(
            exitCode: 0,
            stdout: Data("42\n".utf8),
            stderr: Data(),
            wasTimedOut: false
        )
        let responseFrame = try MicroVMGuestFrameCodec.encodeFrame(expectedResponse)
        _ = responseFrame.withUnsafeBytes { raw in
            Darwin.write(fds[1], raw.baseAddress!, responseFrame.count)
        }

        let received = try MicroVMGuestFrameCodec.exchangeFrame(
            requestFrame: encodedRequest,
            overFileDescriptor: fds[0],
            timeoutMilliseconds: 1_000
        )
        #expect(received == expectedResponse)
    }
}
