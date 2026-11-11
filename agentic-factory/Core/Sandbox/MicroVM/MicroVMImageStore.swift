//
//  MicroVMImageStore.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/MicroVM
//  Акторное хранилище гостевых образов Linux Micro-VM (`vmlinuz` + `initramfs` + `rootfs`) с потоковой загрузкой по требованию, строгой проверкой SHA-256 перед атомарной активацией манифеста и правами `0o700` (AC-1 / Swift 6 Sendable)
//

import CryptoKit
import Foundation

// MARK: - Доменные модели образа и статуса Micro-VM Runtime (AC-1)

/// Состояние локальной готовности гостевого рантайма `Micro-VM` (`AC-1`).
nonisolated public enum MicroVMRuntimeStatus: Sendable, Equatable, Hashable {
    case notInstalled
    case downloading(progress: Double)
    case ready(totalBytes: Int64)
    case failed(message: String)

    public var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
}

/// Спецификация отдельного артефакта гостевого образа (`vmlinuz`, `initramfs`, `rootfs`) с ожидаемым `SHA-256` (`AC-1`).
nonisolated public struct MicroVMArtifactDescriptor: Sendable, Equatable, Hashable, Codable {
    public let fileName: String
    public let downloadURL: URL
    public let expectedSHA256: String

    public init(fileName: String, downloadURL: URL, expectedSHA256: String) {
        self.fileName = fileName
        self.downloadURL = downloadURL
        self.expectedSHA256 = expectedSHA256.lowercased()
    }
}

/// Полный дескриптор дистрибутива гостевой `Micro-VM` для on-demand загрузки и криптографической верификации (`AC-1`).
nonisolated public struct MicroVMImageDescriptor: Sendable, Equatable, Hashable, Codable {
    public let version: String
    public let kernel: MicroVMArtifactDescriptor
    public let initramfs: MicroVMArtifactDescriptor?
    public let rootfs: MicroVMArtifactDescriptor

    public init(version: String, kernel: MicroVMArtifactDescriptor, initramfs: MicroVMArtifactDescriptor?, rootfs: MicroVMArtifactDescriptor) {
        self.version = version; self.kernel = kernel; self.initramfs = initramfs; self.rootfs = rootfs
    }

    /// Дефолтный курируемый дескриптор образа Linux Micro-VM (`arm64`) из централизованного реестра `SandboxTokens`.
    public static let defaultDescriptor = MicroVMImageDescriptor(
        version: SandboxTokens.microVMDefaultImageVersion,
        kernel: MicroVMArtifactDescriptor(fileName: SandboxTokens.microVMKernelFileName, downloadURL: URL(string: SandboxTokens.microVMDefaultKernelDownloadURLString)!, expectedSHA256: SandboxTokens.microVMDefaultKernelExpectedSHA256),
        initramfs: MicroVMArtifactDescriptor(fileName: SandboxTokens.microVMInitramfsFileName, downloadURL: URL(string: SandboxTokens.microVMDefaultInitramfsDownloadURLString)!, expectedSHA256: SandboxTokens.microVMDefaultInitramfsExpectedSHA256),
        rootfs: MicroVMArtifactDescriptor(fileName: SandboxTokens.microVMRootfsFileName, downloadURL: URL(string: SandboxTokens.microVMDefaultRootfsDownloadURLString)!, expectedSHA256: SandboxTokens.microVMDefaultRootfsExpectedSHA256)
    )
}

/// Персистентный манифест `runtime-manifest.json` активированного и проверенного локального образа (`AC-1`).
nonisolated public struct MicroVMInstalledManifest: Sendable, Equatable, Hashable, Codable {
    public let version: String
    public let kernelFileName: String, kernelSHA256: String, kernelSizeBytes: Int64
    public let initramfsFileName: String?, initramfsSHA256: String?, initramfsSizeBytes: Int64
    public let rootfsFileName: String, rootfsSHA256: String, rootfsSizeBytes: Int64
    public let totalBytes: Int64
    public let installedAt: Date
}

/// Разрешённые локальные пути установленного образа `Micro-VM` на диске хоста (`AC-1`, `AC-2`).
nonisolated public struct MicroVMInstalledImage: Sendable, Equatable, Hashable {
    public let manifest: MicroVMInstalledManifest
    public let kernelURL: URL, initramfsURL: URL?, rootfsURL: URL

    public init(manifest: MicroVMInstalledManifest, kernelURL: URL, initramfsURL: URL?, rootfsURL: URL) {
        self.manifest = manifest; self.kernelURL = kernelURL; self.initramfsURL = initramfsURL; self.rootfsURL = rootfsURL
    }
}

/// Ошибки загрузки, верификации контрольных сумм и файловых операций `MicroVMImageStore` (`AC-1`).
nonisolated public enum MicroVMImageStoreError: Error, Sendable, Equatable, LocalizedError {
    case downloadFailed(artifactName: String, reason: String)
    case digestMismatch(artifactName: String, expectedSHA256: String, actualSHA256: String)
    case fileSystemFailure(reason: String)
    case installationAlreadyInProgress

    public var errorDescription: String? {
        switch self {
        case .downloadFailed(let name, let reason): "Failed to download Micro-VM artifact '\(name)': \(reason)"
        case .digestMismatch(let name, let expected, let actual): "SHA-256 mismatch for '\(name)': expected \(expected), got \(actual)"
        case .fileSystemFailure(let reason): "Micro-VM storage operation failed: \(reason)"
        case .installationAlreadyInProgress: "Micro-VM runtime installation is already in progress."
        }
    }
}

// MARK: - Протоколы загрузки и управления хранилищем образов (DIP / Sendable)

/// Абстракция сетевой загрузки артефактов образа `Micro-VM` с отчётом прогресса (`AC-1`).
nonisolated public protocol MicroVMImageDownloading: Sendable {
    func downloadArtifact(from sourceURL: URL, to destinationURL: URL, onProgress: (@Sendable (Double) -> Void)?) async throws -> Int64
}

/// Продакшн-загрузчик артефактов `Micro-VM` поверх потокового `URLSession.bytes(from:)` без буферизации всего образа в RAM (`AC-1`).
nonisolated public struct URLSessionMicroVMImageDownloader: MicroVMImageDownloading, Sendable {
    private static let httpSuccessRange = 200..<300
    public let session: URLSession

    public init(session: URLSession = .shared) { self.session = session }

    public func downloadArtifact(from sourceURL: URL, to destinationURL: URL, onProgress: (@Sendable (Double) -> Void)?) async throws -> Int64 {
        let (asyncBytes, response) = try await session.bytes(from: sourceURL)
        if let http = response as? HTTPURLResponse, !Self.httpSuccessRange.contains(http.statusCode) {
            throw MicroVMImageStoreError.downloadFailed(artifactName: destinationURL.lastPathComponent, reason: "HTTP \(http.statusCode)")
        }
        FileManager.default.createFile(atPath: destinationURL.path, contents: nil, attributes: [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions])
        let handle = try FileHandle(forWritingTo: destinationURL)
        defer { try? handle.close() }

        let expectedBytes = response.expectedContentLength
        var writtenBytes: Int64 = 0, buffer = Data()
        buffer.reserveCapacity(SandboxTokens.microVMDownloadChunkBytes)

        for try await byte in asyncBytes {
            try Task.checkCancellation()
            buffer.append(byte)
            if buffer.count >= SandboxTokens.microVMDownloadChunkBytes {
                try handle.write(contentsOf: buffer)
                writtenBytes += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if expectedBytes > 0 { onProgress?(min(1.0, Double(writtenBytes) / Double(expectedBytes))) }
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            writtenBytes += Int64(buffer.count)
        }
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: destinationURL)
        onProgress?(1.0)
        return writtenBytes
    }
}

/// Протокол акторного хранилища локальных образов `Micro-VM` (`AC-1`).
nonisolated public protocol MicroVMImageStoring: Sendable {
    func currentStatus() async -> MicroVMRuntimeStatus
    func installedImage() async -> MicroVMInstalledImage?
    func observeStatus() async -> AsyncStream<MicroVMRuntimeStatus>
    func installImage(descriptor: MicroVMImageDescriptor, onProgress: (@Sendable (Double) -> Void)?) async throws -> MicroVMInstalledImage
    func removeInstalledImage() async throws
}

nonisolated public extension MicroVMImageStoring {
    func installImage(descriptor: MicroVMImageDescriptor = .defaultDescriptor) async throws -> MicroVMInstalledImage {
        try await installImage(descriptor: descriptor, onProgress: nil)
    }
}

// MARK: - Акторное хранилище образов ~/.mcp-coop/sandbox/vm/ (AC-1)

/// Управляет жизненным циклом, проверкой `SHA-256` и атомарной активацией `runtime-manifest.json` в `~/.mcp-coop/sandbox/vm/` (`AC-1`).
public actor MicroVMImageStore: MicroVMImageStoring {
    public static let shared = MicroVMImageStore()

    nonisolated public let vmDirectoryURL: URL
    private let downloader: any MicroVMImageDownloading
    private var status: MicroVMRuntimeStatus = .notInstalled
    private var cachedInstalledImage: MicroVMInstalledImage?
    private var didHydrateFromDisk = false, isInstalling = false
    private var continuations: [UUID: AsyncStream<MicroVMRuntimeStatus>.Continuation] = [:]

    public init(vmDirectoryURL: URL = SandboxTokens.microVMRootURL(), downloader: any MicroVMImageDownloading = URLSessionMicroVMImageDownloader()) {
        self.vmDirectoryURL = vmDirectoryURL
        self.downloader = downloader
    }

    nonisolated public func currentStatus() async -> MicroVMRuntimeStatus { await isolatedCurrentStatus() }
    nonisolated public func installedImage() async -> MicroVMInstalledImage? { await isolatedInstalledImage() }
    nonisolated public func observeStatus() async -> AsyncStream<MicroVMRuntimeStatus> { await isolatedObserveStatus() }
    nonisolated public func removeInstalledImage() async throws { try await isolatedRemoveInstalledImage() }

    nonisolated public func installImage(descriptor: MicroVMImageDescriptor, onProgress: (@Sendable (Double) -> Void)?) async throws -> MicroVMInstalledImage {
        try await isolatedInstallImage(descriptor: descriptor, onProgress: onProgress)
    }

    private func isolatedCurrentStatus() -> MicroVMRuntimeStatus {
        hydrateFromDiskIfNeeded()
        if cachedInstalledImage != nil, !verifiedFilesExistOnDisk() { cachedInstalledImage = nil; status = .notInstalled }
        return status
    }

    private func isolatedInstalledImage() -> MicroVMInstalledImage? {
        hydrateFromDiskIfNeeded()
        guard verifiedFilesExistOnDisk() else {
            cachedInstalledImage = nil
            if case .ready = status { status = .notInstalled }
            return nil
        }
        return cachedInstalledImage
    }

    private func isolatedObserveStatus() -> AsyncStream<MicroVMRuntimeStatus> {
        let initialStatus = isolatedCurrentStatus(), streamID = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: MicroVMRuntimeStatus.self, bufferingPolicy: .bufferingNewest(SandboxTokens.microVMStatusStreamBufferCapacity))
        continuation.yield(initialStatus)
        continuations[streamID] = continuation
        continuation.onTermination = { @Sendable [weak self] _ in
            guard let self else { return }
            Task { await self.removeContinuation(id: streamID) }
        }
        return stream
    }

    private func removeContinuation(id: UUID) { continuations.removeValue(forKey: id) }

    private func broadcast(_ newStatus: MicroVMRuntimeStatus) {
        status = newStatus
        for continuation in continuations.values { continuation.yield(newStatus) }
    }

    private func publishDownloadProgressIfActive(_ progress: Double) {
        if isInstalling { broadcast(.downloading(progress: progress)) }
    }

    private func isolatedInstallImage(descriptor: MicroVMImageDescriptor, onProgress: (@Sendable (Double) -> Void)?) async throws -> MicroVMInstalledImage {
        guard !isInstalling else { throw MicroVMImageStoreError.installationAlreadyInProgress }
        isInstalling = true
        defer { isInstalling = false }

        let stagingURL = vmDirectoryURL.appendingPathComponent("\(SandboxTokens.microVMStagingFolderPrefix)\(UUID().uuidString)", isDirectory: true)
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: vmDirectoryURL)
            try SandboxTokens.ensureOwnerOnlyDirectory(at: stagingURL)
            broadcast(.downloading(progress: 0.0)); onProgress?(0.0)

            let artifacts = [descriptor.kernel, descriptor.initramfs, descriptor.rootfs].compactMap { $0 }
            let totalCount = Double(artifacts.count)
            var sizesByName: [String: Int64] = [:]

            for (index, artifact) in artifacts.enumerated() {
                let stagedFileURL = stagingURL.appendingPathComponent(artifact.fileName, isDirectory: false)
                let baseFraction = Double(index) / totalCount, sliceWeight = 1.0 / totalCount
                let sizeBytes: Int64
                do {
                    sizeBytes = try await downloader.downloadArtifact(from: artifact.downloadURL, to: stagedFileURL) { [weak self] part in
                        let clamped = min(1.0, max(0.0, baseFraction + part * sliceWeight))
                        onProgress?(clamped)
                        Task { await self?.publishDownloadProgressIfActive(clamped) }
                    }
                } catch let storeError as MicroVMImageStoreError { throw storeError }
                catch { throw MicroVMImageStoreError.downloadFailed(artifactName: artifact.fileName, reason: error.localizedDescription) }

                let actualDigest = try Self.computeFileSHA256Hex(at: stagedFileURL)
                guard actualDigest == artifact.expectedSHA256.lowercased() else {
                    throw MicroVMImageStoreError.digestMismatch(artifactName: artifact.fileName, expectedSHA256: artifact.expectedSHA256.lowercased(), actualSHA256: actualDigest)
                }
                sizesByName[artifact.fileName] = sizeBytes
            }

            // Атомарная активация верифицированных файлов перед записью `runtime-manifest.json`
            for artifact in artifacts {
                let sourceURL = stagingURL.appendingPathComponent(artifact.fileName, isDirectory: false)
                let targetURL = vmDirectoryURL.appendingPathComponent(artifact.fileName, isDirectory: false)
                if FileManager.default.fileExists(atPath: targetURL.path) { try FileManager.default.removeItem(at: targetURL) }
                try FileManager.default.moveItem(at: sourceURL, to: targetURL)
                try SandboxTokens.ensureOwnerOnlyFilePermissions(at: targetURL)
            }
            try? FileManager.default.removeItem(at: stagingURL)

            let kBytes = sizesByName[descriptor.kernel.fileName] ?? 0
            let iBytes = descriptor.initramfs.flatMap { sizesByName[$0.fileName] } ?? 0
            let rBytes = sizesByName[descriptor.rootfs.fileName] ?? 0
            let manifest = MicroVMInstalledManifest(
                version: descriptor.version,
                kernelFileName: descriptor.kernel.fileName, kernelSHA256: descriptor.kernel.expectedSHA256.lowercased(), kernelSizeBytes: kBytes,
                initramfsFileName: descriptor.initramfs?.fileName, initramfsSHA256: descriptor.initramfs?.expectedSHA256.lowercased(), initramfsSizeBytes: iBytes,
                rootfsFileName: descriptor.rootfs.fileName, rootfsSHA256: descriptor.rootfs.expectedSHA256.lowercased(), rootfsSizeBytes: rBytes,
                totalBytes: kBytes + iBytes + rBytes, installedAt: Date()
            )
            let manifestURL = vmDirectoryURL.appendingPathComponent(SandboxTokens.microVMManifestFileName, isDirectory: false)
            try SandboxTokens.saveJSONConfig(manifest, to: manifestURL, inDirectory: vmDirectoryURL)
            try SandboxTokens.ensureOwnerOnlyFilePermissions(at: manifestURL)

            let installed = resolveInstalledImage(from: manifest)
            cachedInstalledImage = installed
            didHydrateFromDisk = true
            onProgress?(1.0)
            broadcast(.ready(totalBytes: manifest.totalBytes))
            return installed
        } catch {
            try? FileManager.default.removeItem(at: stagingURL)
            broadcast(.failed(message: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription))
            throw error
        }
    }

    private func isolatedRemoveInstalledImage() throws {
        let fm = FileManager.default
        let manifestURL = vmDirectoryURL.appendingPathComponent(SandboxTokens.microVMManifestFileName, isDirectory: false)
        if fm.fileExists(atPath: manifestURL.path) { try fm.removeItem(at: manifestURL) }
        if fm.fileExists(atPath: vmDirectoryURL.path),
           let items = try? fm.contentsOfDirectory(at: vmDirectoryURL, includingPropertiesForKeys: nil) {
            for itemURL in items where itemURL.lastPathComponent != SandboxTokens.microVMOverlaysFolderName { try? fm.removeItem(at: itemURL) }
        }
        cachedInstalledImage = nil; didHydrateFromDisk = true
        broadcast(.notInstalled)
    }

    private func hydrateFromDiskIfNeeded() {
        guard !didHydrateFromDisk, !isInstalling else { return }
        didHydrateFromDisk = true
        let manifestURL = vmDirectoryURL.appendingPathComponent(SandboxTokens.microVMManifestFileName, isDirectory: false)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else { status = .notInstalled; return }
        do {
            let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
            let manifest = try decoder.decode(MicroVMInstalledManifest.self, from: Data(contentsOf: manifestURL))
            let candidate = resolveInstalledImage(from: manifest)
            guard try Self.verifyCandidateDigests(candidate) else {
                cachedInstalledImage = nil
                status = .failed(message: "Installed Micro-VM image failed SHA-256 integrity verification.")
                return
            }
            cachedInstalledImage = candidate
            status = .ready(totalBytes: manifest.totalBytes)
        } catch {
            cachedInstalledImage = nil
            status = .failed(message: error.localizedDescription)
        }
    }

    private func verifiedFilesExistOnDisk() -> Bool {
        guard let image = cachedInstalledImage else { return false }
        let fm = FileManager.default
        let manifestURL = vmDirectoryURL.appendingPathComponent(SandboxTokens.microVMManifestFileName, isDirectory: false)
        guard fm.fileExists(atPath: manifestURL.path), fm.fileExists(atPath: image.kernelURL.path), fm.fileExists(atPath: image.rootfsURL.path) else { return false }
        if let initramfsURL = image.initramfsURL, !fm.fileExists(atPath: initramfsURL.path) { return false }
        return true
    }

    private func resolveInstalledImage(from manifest: MicroVMInstalledManifest) -> MicroVMInstalledImage {
        MicroVMInstalledImage(
            manifest: manifest,
            kernelURL: vmDirectoryURL.appendingPathComponent(manifest.kernelFileName, isDirectory: false),
            initramfsURL: manifest.initramfsFileName.map { vmDirectoryURL.appendingPathComponent($0, isDirectory: false) },
            rootfsURL: vmDirectoryURL.appendingPathComponent(manifest.rootfsFileName, isDirectory: false)
        )
    }

    private static func verifyCandidateDigests(_ image: MicroVMInstalledImage) throws -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: image.kernelURL.path), fm.fileExists(atPath: image.rootfsURL.path) else { return false }
        guard try computeFileSHA256Hex(at: image.kernelURL) == image.manifest.kernelSHA256.lowercased(),
              try computeFileSHA256Hex(at: image.rootfsURL) == image.manifest.rootfsSHA256.lowercased() else { return false }
        if let initramfsURL = image.initramfsURL, let expected = image.manifest.initramfsSHA256 {
            guard fm.fileExists(atPath: initramfsURL.path), try computeFileSHA256Hex(at: initramfsURL) == expected.lowercased() else { return false }
        }
        return true
    }

    private static func computeFileSHA256Hex(at fileURL: URL) throws -> String {
        SandboxTokens.sha256Hex(for: try Data(contentsOf: fileURL, options: .mappedIfSafe))
    }
}
