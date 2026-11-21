// ABOUTME: EngineSandboxTests/MicroVMPoolAndBackendTests+Mocks.swift
// ROLE: Изолированные моки загрузчика образов, контроллера ВМ, пула прогрева и хранилища образов для MicroVM-тестов.
// BOUNDARIES: Запрещены импорты AppKit/CryptoKit, внешние сетевые вызовы и запуск реальной VZVirtualMachine.
// CONTEXT: Вспомогательные тестовые дублёры для MicroVMPoolAndBackendTests в EngineSandboxTests.

import Domain
import EngineSandbox
import Foundation
import Synchronization

// Требования протоколов MicroVMImageDownloading, MicroVMInstanceControlling, MicroVMStandbyPooling,
// MicroVMImageStoring.
// swiftlint:disable async_without_await
struct MockMicroVMImageDownloader: MicroVMImageDownloading {
    let payloadsByURL: [URL: Data]

    func downloadArtifact(
        from sourceURL: URL,
        to destinationURL: URL,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> Int64 {
        guard let data = payloadsByURL[sourceURL] else {
            throw MicroVMImageStoreError.downloadFailed(
                artifactName: sourceURL.lastPathComponent,
                reason: "Missing mock"
            )
        }
        try data.write(to: destinationURL, options: .atomic)
        onProgress?(1.0)
        return Int64(data.count)
    }
}

final class FakeMicroVMInstanceController: MicroVMInstanceControlling, Sendable {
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

    var startCount: Int {
        state.withLock { $0.starts }
    }

    func isRunning() async -> Bool {
        state.withLock { $0.running }
    }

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

actor RecordingMicroVMStandbyPool: MicroVMStandbyPooling {
    private var recordedEnv: [String: String]?

    func lastEnvironment() -> [String: String]? {
        recordedEnv
    }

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

    func warmInstanceCount() async -> Int {
        0
    }

    func shutdownAll() async {}
}

struct PreinstalledMicroVMImageStore: MicroVMImageStoring {
    let image: MicroVMInstalledImage

    func currentStatus() async -> MicroVMRuntimeStatus {
        .ready(totalBytes: image.manifest.totalBytes)
    }

    func installedImage() async -> MicroVMInstalledImage? {
        image
    }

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

// swiftlint:enable async_without_await
