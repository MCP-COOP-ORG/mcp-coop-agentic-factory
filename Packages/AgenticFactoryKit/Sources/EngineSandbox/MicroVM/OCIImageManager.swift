// ABOUTME: EngineSandbox/MicroVM/OCIImageManager.swift
// ROLE: Встроенный менеджер жизненного цикла ядра Kata, vminit и OCI-образа через Containerization.ImageStore.
// BOUNDARIES: nonisolated; Containerization изолирован через internal import; запрещены импорты UI/AppKit и внешние CLI-процессы container.
// CONTEXT: Управляет загрузкой, проверкой и прогрессом OCI-образов для AppleContainerSandboxRuntime и WarmMicroVMContainerPool.

package import Domain
package import Foundation
internal import Containerization
internal import Synchronization

/// Метаданные локально установленного OCI-образа.
package struct OCIImageMetadata: Sendable, Equatable {
    package let digest: String
    package let totalBytes: Int64

    package init(digest: String, totalBytes: Int64) {
        self.digest = digest
        self.totalBytes = max(0, totalBytes)
    }
}

/// Абстракция хранилища OCI-образов для изоляции `Containerization.ImageStore` и детерминированного тестирования.
package protocol OCIImageStoreProviding: Sendable {
    func inspectImage(reference: String) async throws -> OCIImageMetadata?
    func pullInitImage(reference: String, onProgress: @escaping @Sendable (Double) -> Void) async throws
    func pullImage(
        reference: String,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> OCIImageMetadata
    func deleteImage(reference: String) async throws
}

/// Адаптер нативного `Containerization.ImageStore` с потоковым расчётом прогресса загрузки.
package actor ContainerizationImageStoreAdapter: OCIImageStoreProviding {
    private let storeDirectoryURL: URL
    private var cachedStore: ImageStore?

    package init(storeDirectoryURL: URL = SandboxTokens.sandboxOCIStoreDirectoryURL()) {
        self.storeDirectoryURL = storeDirectoryURL
    }

    func resolveStore() throws -> ImageStore {
        if let cachedStore {
            return cachedStore
        }
        try FileManager.default.createDirectory(
            at: storeDirectoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions]
        )
        let store = try ImageStore(path: storeDirectoryURL)
        cachedStore = store
        return store
    }

    package func inspectImage(reference: String) async throws -> OCIImageMetadata? {
        let store = try resolveStore()
        guard let image = try await store.getOrNil(reference: reference) else {
            return nil
        }
        let totalBytes: Int64 = if let manifest = try? await image.manifest(for: .current) {
            manifest.layers.reduce(0) { $0 + $1.size } + manifest.config.size
        } else {
            0
        }
        return OCIImageMetadata(digest: image.digest, totalBytes: totalBytes)
    }

    package func pullInitImage(
        reference: String,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let store = try resolveStore()
        let tracker = OCIProgressTracker(onProgress: onProgress)
        _ = try await store.getInitImage(reference: reference) { events in
            for event in events {
                switch event {
                case let .addSize(delta):
                    tracker.addReceivedBytes(delta)
                case let .addTotalSize(delta):
                    tracker.addTotalBytes(delta)
                case .addItems, .addTotalItems:
                    break
                }
            }
        }
        onProgress(1.0)
    }

    package func pullImage(
        reference: String,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> OCIImageMetadata {
        let store = try resolveStore()
        let tracker = OCIProgressTracker(onProgress: onProgress)
        let image = try await store.pull(
            reference: reference,
            platform: .current,
            progress: { events in
                for event in events {
                    switch event {
                    case let .addSize(delta):
                        tracker.addReceivedBytes(delta)
                    case let .addTotalSize(delta):
                        tracker.addTotalBytes(delta)
                    case .addItems, .addTotalItems:
                        break
                    }
                }
            }
        )
        let totalBytes: Int64 = if let manifest = try? await image.manifest(for: .current) {
            manifest.layers.reduce(0) { $0 + $1.size } + manifest.config.size
        } else {
            0
        }
        onProgress(1.0)
        return OCIImageMetadata(digest: image.digest, totalBytes: totalBytes)
    }

    package func deleteImage(reference: String) async throws {
        let store = try resolveStore()
        try? await store.delete(reference: reference, performCleanup: true)
    }
}

/// Монотонный трекер прогресса OCI-загрузки, исключающий ложные скачки в 100% на этапе индексов и манифестов.
package final class OCIProgressTracker: Sendable {
    private enum Tokens {
        static let metadataTotalBytesThreshold: Int64 = 65536
        static let metadataStageCap = 0.05
        static let activeStageCap = 0.98
    }

    private struct State: Sendable {
        var receivedBytes: Int64 = 0
        var totalBytes: Int64 = 0
        var maxEmittedFraction: Double = 0
    }

    private let state = Mutex(State())
    private let onProgress: @Sendable (Double) -> Void

    package init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
    }

    package func addReceivedBytes(_ delta: Int64) {
        updateState { $0.receivedBytes += max(0, delta) }
    }

    package func addTotalBytes(_ delta: Int64) {
        updateState { $0.totalBytes += max(0, delta) }
    }

    private func updateState(_ mutate: (inout State) -> Void) {
        let fraction: Double? = state.withLock { current in
            mutate(&current)
            guard current.totalBytes > 0 else { return nil }
            let raw = min(max(Double(current.receivedBytes) / Double(current.totalBytes), 0), 1)
            let mapped: Double
            if current.totalBytes < Tokens.metadataTotalBytesThreshold {
                mapped = raw * Tokens.metadataStageCap
            } else {
                let span = Tokens.activeStageCap - Tokens.metadataStageCap
                mapped = Tokens.metadataStageCap + raw * span
            }
            let monotonic = max(current.maxEmittedFraction, mapped)
            current.maxEmittedFraction = monotonic
            return monotonic
        }
        if let fraction {
            onProgress(fraction)
        }
    }
}

/// Акторный менеджер жизненного цикла OCI-образов, ядра Linux и initfs (`inspectStatus`, `pullImage`, `removeImage`).
package actor OCIImageManager {
    private enum ProgressTokens {
        static let initfsStageStart = SandboxTokens.ociPullKernelProgressWeight
        static let imageStageStart = SandboxTokens.ociPullKernelProgressWeight
            + SandboxTokens.ociPullInitfsProgressWeight
        static let inFlightCeiling = 0.99
        static let completeProgress = 1.0
    }

    package static let shared = OCIImageManager()

    private let kernelManager: any KernelAssetManaging
    private let imageStoreBackend: any OCIImageStoreProviding
    private let initfsReference: String
    private var cachedStatus: OCIImageStatusSnapshot = .notInstalled
    private var isPullInFlight = false

    package init(
        kernelManager: any KernelAssetManaging = KernelAssetManager.shared,
        imageStoreBackend: any OCIImageStoreProviding = ContainerizationImageStoreAdapter(),
        initfsReference: String = SandboxTokens.ociInitfsReference
    ) {
        self.kernelManager = kernelManager
        self.imageStoreBackend = imageStoreBackend
        self.initfsReference = initfsReference
    }

    package func currentStatus() -> OCIImageStatusSnapshot {
        cachedStatus
    }

    func resolveNativeImageStore() async throws -> ImageStore {
        guard let adapter = imageStoreBackend as? ContainerizationImageStoreAdapter else {
            throw SandboxExecutionError.microVMRuntimeUnavailable(
                reason: "Native Containerization ImageStore is unavailable."
            )
        }
        return try await adapter.resolveStore()
    }

    func resolveInstalledKernelURL() -> URL? {
        kernelManager.installedKernelURL()
    }

    func resolvedInitfsReference() -> String {
        initfsReference
    }

    /// Проверяет поддержку Apple Virtualization, наличие ядра Kata, vminit и целевого OCI-образа.
    package func inspectStatus(
        reference: String = SandboxTokens.ociDefaultImageReference
    ) async -> OCIImageStatusSnapshot {
        guard kernelManager.isHardwareSupported() else {
            return updateStatus(
                .unavailable(reason: "Apple Silicon Virtualization is not supported on this host.")
            )
        }
        guard kernelManager.installedKernelURL() != nil else {
            return updateStatus(.notInstalled)
        }
        do {
            guard try await (imageStoreBackend.inspectImage(reference: initfsReference)) != nil,
                  let metadata = try await imageStoreBackend.inspectImage(reference: reference) else {
                return updateStatus(.notInstalled)
            }
            return updateStatus(
                .ready(reference: reference, digest: metadata.digest, totalBytes: metadata.totalBytes)
            )
        } catch {
            return updateStatus(.notInstalled)
        }
    }

    /// Загружает в 1 клик ядро Kata (`0–30%`), `vminit` (`30–50%`) и Wolfi OCI-образ (`50–100%`).
    package func pullImage(
        reference: String = SandboxTokens.ociDefaultImageReference,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> OCIImageStatusSnapshot {
        guard kernelManager.isHardwareSupported() else {
            _ = updateStatus(
                .unavailable(reason: "Apple Silicon Virtualization is not supported on this host.")
            )
            throw SandboxExecutionError.microVMRuntimeUnavailable(reason: "Virtualization unsupported")
        }
        guard !cachedStatus.isBusy, !isPullInFlight else {
            return cachedStatus
        }

        isPullInFlight = true
        defer { isPullInFlight = false }
        reportPullProgress(0, handler: onProgress)
        do {
            _ = try await kernelManager.ensureKernelInstalled { [weak self] fraction in
                let scaled = min(max(fraction, 0), 1) * SandboxTokens.ociPullKernelProgressWeight
                Task { await self?.reportPullProgress(scaled, handler: onProgress) }
            }
            try Task.checkCancellation()

            let initfsRef = initfsReference
            try await imageStoreBackend.pullInitImage(reference: initfsRef) { [weak self] fraction in
                let scaled = ProgressTokens.initfsStageStart
                    + min(max(fraction, 0), 1) * SandboxTokens.ociPullInitfsProgressWeight
                Task { await self?.reportPullProgress(scaled, handler: onProgress) }
            }
            try Task.checkCancellation()

            let metadata = try await imageStoreBackend.pullImage(reference: reference) { [weak self] fraction in
                let scaled = ProgressTokens.imageStageStart
                    + min(max(fraction, 0), 1) * SandboxTokens.ociPullImageProgressWeight
                Task { await self?.reportPullProgress(scaled, handler: onProgress) }
            }
            try Task.checkCancellation()

            onProgress?(ProgressTokens.completeProgress)
            return updateStatus(
                .ready(reference: reference, digest: metadata.digest, totalBytes: metadata.totalBytes)
            )
        } catch let error as SandboxExecutionError {
            _ = updateStatus(.failed(message: error.localizedDescription))
            throw error
        } catch {
            _ = updateStatus(.failed(message: error.localizedDescription))
            throw error
        }
    }

    /// Удаляет локальный OCI-образ, initfs и ядро Linux, возвращая статус `.notInstalled`.
    package func removeImage(
        reference: String = SandboxTokens.ociDefaultImageReference
    ) async throws -> OCIImageStatusSnapshot {
        try? await imageStoreBackend.deleteImage(reference: reference)
        try? await imageStoreBackend.deleteImage(reference: initfsReference)
        try? kernelManager.removeKernel()
        return updateStatus(.notInstalled)
    }

    private func reportPullProgress(_ value: Double, handler: (@Sendable (Double) -> Void)?) {
        guard isPullInFlight else { return }
        let clamped = min(max(value, 0), ProgressTokens.inFlightCeiling)
        _ = updateStatus(.pulling(progress: clamped))
        handler?(clamped)
    }

    private func updateStatus(_ status: OCIImageStatusSnapshot) -> OCIImageStatusSnapshot {
        cachedStatus = status
        return status
    }
}
