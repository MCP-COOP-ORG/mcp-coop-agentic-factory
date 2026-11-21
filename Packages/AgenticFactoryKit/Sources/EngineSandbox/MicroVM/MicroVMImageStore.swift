// ABOUTME: EngineSandbox/MicroVM/MicroVMImageStore.swift
// ROLE: Акторное хранилище гостевых образов Linux Micro-VM с потоковой загрузкой, верификацией SHA-256 и атомарной активацией манифеста.
// BOUNDARIES: Запрещены импорты AppKit/CryptoKit (используется SandboxTokens.sha256Hex), запуск VM и UI-состояние.
// CONTEXT: Модуль EngineSandbox (MicroVM) пакета AgenticFactoryKit.

package import Foundation

/// Протокол акторного хранилища локальных образов `Micro-VM`.
package protocol MicroVMImageStoring: Sendable {
    func currentStatus() async -> MicroVMRuntimeStatus
    func installedImage() async -> MicroVMInstalledImage?
    // periphery:ignore
    func observeStatus() async -> AsyncStream<MicroVMRuntimeStatus>
    // periphery:ignore
    func installImage(descriptor: MicroVMImageDescriptor, onProgress: (@Sendable (Double) -> Void)?) async throws
        -> MicroVMInstalledImage
    // periphery:ignore
    func removeInstalledImage() async throws
}

package extension MicroVMImageStoring {
    // periphery:ignore
    func installImage(descriptor: MicroVMImageDescriptor = .defaultDescriptor) async throws -> MicroVMInstalledImage {
        try await installImage(descriptor: descriptor, onProgress: nil)
    }
}

// MARK: - Акторное хранилище образов ~/.mcp-coop/sandbox/vm/

/// Управляет жизненным циклом, проверкой `SHA-256` и атомарной активацией `runtime-manifest.json` в
/// `~/.mcp-coop/sandbox/vm/`.
package actor MicroVMImageStore: MicroVMImageStoring {
    private enum StoreTokens {
        static let initialFraction = 0.0
        static let completedFraction = 1.0
        static let integrityFailureMessage = "Installed Micro-VM image failed SHA-256 integrity verification."
    }

    package static let shared = MicroVMImageStore()

    package nonisolated let vmDirectoryURL: URL
    private let downloader: any MicroVMImageDownloading
    private var status: MicroVMRuntimeStatus = .notInstalled
    private var cachedInstalledImage: MicroVMInstalledImage?
    private var didHydrateFromDisk = false
    private var isInstalling = false
    private var continuations: [UUID: AsyncStream<MicroVMRuntimeStatus>.Continuation] = [:]

    package init(
        vmDirectoryURL: URL = SandboxTokens.microVMRootURL(),
        downloader: any MicroVMImageDownloading = URLSessionMicroVMImageDownloader()
    ) {
        self.vmDirectoryURL = vmDirectoryURL
        self.downloader = downloader
    }

    package func currentStatus() -> MicroVMRuntimeStatus {
        hydrateFromDiskIfNeeded()
        if cachedInstalledImage != nil, !verifiedFilesExistOnDisk() {
            cachedInstalledImage = nil
            status = .notInstalled
        }
        return status
    }

    package func installedImage() -> MicroVMInstalledImage? {
        hydrateFromDiskIfNeeded()
        guard verifiedFilesExistOnDisk() else {
            cachedInstalledImage = nil
            if case .ready = status {
                status = .notInstalled
            }
            return nil
        }
        return cachedInstalledImage
    }

    // periphery:ignore
    package func observeStatus() -> AsyncStream<MicroVMRuntimeStatus> {
        let initialStatus = currentStatus()
        let streamID = UUID()
        let (stream, continuation) = AsyncStream.makeStream(
            of: MicroVMRuntimeStatus.self,
            bufferingPolicy: .bufferingNewest(SandboxTokens.microVMStatusStreamBufferCapacity)
        )
        continuation.yield(initialStatus)
        continuations[streamID] = continuation
        continuation.onTermination = { @Sendable [weak self] _ in
            guard let self else { return }
            Task { await self.removeContinuation(id: streamID) }
        }
        return stream
    }

    // periphery:ignore
    package func installImage(
        descriptor: MicroVMImageDescriptor,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> MicroVMInstalledImage {
        guard !isInstalling else { throw MicroVMImageStoreError.installationAlreadyInProgress }
        isInstalling = true
        defer { isInstalling = false }

        let stagingURL = vmDirectoryURL.appendingPathComponent(
            "\(SandboxTokens.microVMStagingFolderPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: vmDirectoryURL)
            try SandboxTokens.ensureOwnerOnlyDirectory(at: stagingURL)
            broadcast(.downloading(progress: StoreTokens.initialFraction))
            onProgress?(StoreTokens.initialFraction)

            let artifacts = [descriptor.kernel, descriptor.initramfs, descriptor.rootfs].compactMap(\.self)
            let sizesByName = try await downloadAndVerifyArtifacts(
                artifacts,
                stagingURL: stagingURL,
                onProgress: onProgress
            )
            try activateDownloadedArtifacts(artifacts, from: stagingURL)

            let manifest = buildInstalledManifest(descriptor: descriptor, sizesByName: sizesByName)
            let manifestURL = vmDirectoryURL.appendingPathComponent(
                SandboxTokens.microVMManifestFileName,
                isDirectory: false
            )
            try SandboxTokens.saveJSONConfig(manifest, to: manifestURL, inDirectory: vmDirectoryURL)
            try SandboxTokens.ensureOwnerOnlyFilePermissions(at: manifestURL)

            let installed = resolveInstalledImage(from: manifest)
            cachedInstalledImage = installed
            didHydrateFromDisk = true
            onProgress?(StoreTokens.completedFraction)
            broadcast(.ready(totalBytes: manifest.totalBytes))
            return installed
        } catch {
            try? FileManager.default.removeItem(at: stagingURL)
            broadcast(.failed(message: (error as? any LocalizedError)?.errorDescription ?? error.localizedDescription))
            throw error
        }
    }

    // periphery:ignore
    package func removeInstalledImage() throws {
        let fileManager = FileManager.default
        let manifestURL = vmDirectoryURL.appendingPathComponent(
            SandboxTokens.microVMManifestFileName,
            isDirectory: false
        )
        if fileManager.fileExists(atPath: manifestURL.path) {
            try fileManager.removeItem(at: manifestURL)
        }
        if fileManager.fileExists(atPath: vmDirectoryURL.path),
           let items = try? fileManager.contentsOfDirectory(at: vmDirectoryURL, includingPropertiesForKeys: nil) {
            for itemURL in items where itemURL.lastPathComponent != SandboxTokens.microVMOverlaysFolderName {
                try? fileManager.removeItem(at: itemURL)
            }
        }
        cachedInstalledImage = nil
        didHydrateFromDisk = true
        broadcast(.notInstalled)
    }

    private func downloadAndVerifyArtifacts(
        _ artifacts: [MicroVMArtifactDescriptor],
        stagingURL: URL,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> [String: Int64] {
        let totalCount = Double(artifacts.count)
        var sizesByName: [String: Int64] = [:]

        for (index, artifact) in artifacts.enumerated() {
            let stagedFileURL = stagingURL.appendingPathComponent(artifact.fileName, isDirectory: false)
            let baseFraction = Double(index) / totalCount
            let sliceWeight = StoreTokens.completedFraction / totalCount
            let sizeBytes: Int64
            do {
                sizeBytes = try await downloader
                    .downloadArtifact(from: artifact.downloadURL, to: stagedFileURL) { [weak self] part in
                        let clamped = min(
                            StoreTokens.completedFraction,
                            max(StoreTokens.initialFraction, baseFraction + part * sliceWeight)
                        )
                        onProgress?(clamped)
                        Task { await self?.publishDownloadProgressIfActive(clamped) }
                    }
            } catch let storeError as MicroVMImageStoreError {
                throw storeError
            } catch {
                throw MicroVMImageStoreError.downloadFailed(
                    artifactName: artifact.fileName,
                    reason: error.localizedDescription
                )
            }

            let actualDigest = try Self.computeFileSHA256Hex(at: stagedFileURL)
            guard actualDigest == artifact.expectedSHA256.lowercased() else {
                throw MicroVMImageStoreError.digestMismatch(
                    artifactName: artifact.fileName,
                    expectedSHA256: artifact.expectedSHA256.lowercased(),
                    actualSHA256: actualDigest
                )
            }
            sizesByName[artifact.fileName] = sizeBytes
        }

        return sizesByName
    }

    private func activateDownloadedArtifacts(
        _ artifacts: [MicroVMArtifactDescriptor],
        from stagingURL: URL
    ) throws {
        // Атомарная активация верифицированных файлов до записи runtime-manifest.json.
        for artifact in artifacts {
            let sourceURL = stagingURL.appendingPathComponent(artifact.fileName, isDirectory: false)
            let targetURL = vmDirectoryURL.appendingPathComponent(artifact.fileName, isDirectory: false)
            if FileManager.default.fileExists(atPath: targetURL.path) {
                try FileManager.default.removeItem(at: targetURL)
            }
            try FileManager.default.moveItem(at: sourceURL, to: targetURL)
            try SandboxTokens.ensureOwnerOnlyFilePermissions(at: targetURL)
        }
        try? FileManager.default.removeItem(at: stagingURL)
    }

    private func buildInstalledManifest(
        descriptor: MicroVMImageDescriptor,
        sizesByName: [String: Int64]
    ) -> MicroVMInstalledManifest {
        let kBytes = sizesByName[descriptor.kernel.fileName] ?? 0
        let iBytes = descriptor.initramfs.flatMap { sizesByName[$0.fileName] } ?? 0
        let rBytes = sizesByName[descriptor.rootfs.fileName] ?? 0
        return MicroVMInstalledManifest(
            version: descriptor.version,
            kernelFileName: descriptor.kernel.fileName,
            kernelSHA256: descriptor.kernel.expectedSHA256.lowercased(),
            kernelSizeBytes: kBytes,
            initramfsFileName: descriptor.initramfs?.fileName,
            initramfsSHA256: descriptor.initramfs?.expectedSHA256.lowercased(),
            initramfsSizeBytes: iBytes,
            rootfsFileName: descriptor.rootfs.fileName,
            rootfsSHA256: descriptor.rootfs.expectedSHA256.lowercased(),
            rootfsSizeBytes: rBytes,
            totalBytes: kBytes + iBytes + rBytes,
            installedAt: Date()
        )
    }

    // periphery:ignore
    private func removeContinuation(id: UUID) {
        continuations.removeValue(forKey: id)
    }

    private func broadcast(_ newStatus: MicroVMRuntimeStatus) {
        status = newStatus
        for continuation in continuations.values {
            continuation.yield(newStatus)
        }
    }

    private func publishDownloadProgressIfActive(_ progress: Double) {
        if isInstalling {
            broadcast(.downloading(progress: progress))
        }
    }

    private func hydrateFromDiskIfNeeded() {
        guard !didHydrateFromDisk, !isInstalling else { return }
        didHydrateFromDisk = true
        let manifestURL = vmDirectoryURL.appendingPathComponent(
            SandboxTokens.microVMManifestFileName,
            isDirectory: false
        )
        guard FileManager.default.fileExists(atPath: manifestURL.path) else { status = .notInstalled; return }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let manifest = try decoder.decode(MicroVMInstalledManifest.self, from: Data(contentsOf: manifestURL))
            let candidate = resolveInstalledImage(from: manifest)
            guard try Self.verifyCandidateDigests(candidate) else {
                cachedInstalledImage = nil
                status = .failed(message: StoreTokens.integrityFailureMessage)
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
        let fileManager = FileManager.default
        let manifestURL = vmDirectoryURL.appendingPathComponent(
            SandboxTokens.microVMManifestFileName,
            isDirectory: false
        )
        guard fileManager.fileExists(atPath: manifestURL.path),
              fileManager.fileExists(atPath: image.kernelURL.path),
              fileManager.fileExists(atPath: image.rootfsURL.path) else { return false }
        if let initramfsURL = image.initramfsURL, !fileManager.fileExists(atPath: initramfsURL.path) {
            return false
        }
        return true
    }

    private func resolveInstalledImage(from manifest: MicroVMInstalledManifest) -> MicroVMInstalledImage {
        MicroVMInstalledImage(
            manifest: manifest,
            kernelURL: vmDirectoryURL.appendingPathComponent(manifest.kernelFileName, isDirectory: false),
            initramfsURL: manifest.initramfsFileName
                .map { vmDirectoryURL.appendingPathComponent($0, isDirectory: false) },
            rootfsURL: vmDirectoryURL.appendingPathComponent(manifest.rootfsFileName, isDirectory: false)
        )
    }

    private static func verifyCandidateDigests(_ image: MicroVMInstalledImage) throws -> Bool {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: image.kernelURL.path),
              fileManager.fileExists(atPath: image.rootfsURL.path),
              try computeFileSHA256Hex(at: image.kernelURL) == image.manifest.kernelSHA256.lowercased(),
              try computeFileSHA256Hex(at: image.rootfsURL) == image.manifest.rootfsSHA256.lowercased()
        else { return false }
        if let initramfsURL = image.initramfsURL, let expected = image.manifest.initramfsSHA256 {
            guard fileManager.fileExists(atPath: initramfsURL.path),
                  try computeFileSHA256Hex(at: initramfsURL) == expected.lowercased() else { return false }
        }
        return true
    }

    private static func computeFileSHA256Hex(at fileURL: URL) throws -> String {
        try SandboxTokens.sha256Hex(for: Data(contentsOf: fileURL, options: .mappedIfSafe))
    }
}
