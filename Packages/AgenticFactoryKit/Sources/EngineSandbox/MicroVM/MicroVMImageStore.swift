// ABOUTME: EngineSandbox/MicroVM/MicroVMImageStore.swift
// ROLE: Акторное хранилище гостевых образов Linux Micro-VM с потоковой загрузкой, верификацией SHA-256 и атомарной активацией манифеста.
// BOUNDARIES: Запрещены импорты AppKit/CryptoKit (используется SandboxTokens.sha256Hex), запуск VM и UI-состояние.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Foundation

// MARK: - Доменные модели образа и статуса Micro-VM Runtime

/// Состояние локальной готовности гостевого рантайма `Micro-VM`.
package enum MicroVMRuntimeStatus: Sendable, Equatable, Hashable {
    case notInstalled
    case downloading(progress: Double)
    case ready(totalBytes: Int64)
    case failed(message: String)

    package var isReady: Bool {
        if case .ready = self {
            return true
        }
        return false
    }
}

/// Спецификация отдельного артефакта гостевого образа (`vmlinuz`, `initramfs`, `rootfs`) с ожидаемым `SHA-256`.
package struct MicroVMArtifactDescriptor: Sendable, Equatable, Hashable, Codable {
    package let fileName: String
    package let downloadURL: URL
    package let expectedSHA256: String

    package init(fileName: String, downloadURL: URL, expectedSHA256: String) {
        self.fileName = fileName
        self.downloadURL = downloadURL
        self.expectedSHA256 = expectedSHA256.lowercased()
    }
}

/// Полный дескриптор дистрибутива гостевой `Micro-VM` для on-demand загрузки и криптографической верификации.
package struct MicroVMImageDescriptor: Sendable, Equatable, Hashable, Codable {
    package let version: String
    package let kernel: MicroVMArtifactDescriptor
    package let initramfs: MicroVMArtifactDescriptor?
    package let rootfs: MicroVMArtifactDescriptor

    package init(
        version: String,
        kernel: MicroVMArtifactDescriptor,
        initramfs: MicroVMArtifactDescriptor?,
        rootfs: MicroVMArtifactDescriptor
    ) {
        self.version = version
        self.kernel = kernel
        self.initramfs = initramfs
        self.rootfs = rootfs
    }

    /// Дефолтный курируемый дескриптор образа Linux Micro-VM (`arm64`) из реестра `SandboxTokens`.
    package static let defaultDescriptor = MicroVMImageDescriptor(
        version: SandboxTokens.microVMDefaultImageVersion,
        kernel: MicroVMArtifactDescriptor(
            fileName: SandboxTokens.microVMKernelFileName,
            downloadURL: URL(string: SandboxTokens.microVMDefaultKernelDownloadURLString)!,
            expectedSHA256: SandboxTokens.microVMDefaultKernelExpectedSHA256
        ),
        initramfs: MicroVMArtifactDescriptor(
            fileName: SandboxTokens.microVMInitramfsFileName,
            downloadURL: URL(string: SandboxTokens.microVMDefaultInitramfsDownloadURLString)!,
            expectedSHA256: SandboxTokens.microVMDefaultInitramfsExpectedSHA256
        ),
        rootfs: MicroVMArtifactDescriptor(
            fileName: SandboxTokens.microVMRootfsFileName,
            downloadURL: URL(string: SandboxTokens.microVMDefaultRootfsDownloadURLString)!,
            expectedSHA256: SandboxTokens.microVMDefaultRootfsExpectedSHA256
        )
    )
}

/// Персистентный манифест `runtime-manifest.json` активированного и проверенного локального образа.
package struct MicroVMInstalledManifest: Sendable, Equatable, Hashable, Codable {
    package let version: String
    package let kernelFileName: String, kernelSHA256: String, kernelSizeBytes: Int64
    package let initramfsFileName: String?, initramfsSHA256: String?, initramfsSizeBytes: Int64
    package let rootfsFileName: String, rootfsSHA256: String, rootfsSizeBytes: Int64
    package let totalBytes: Int64
    package let installedAt: Date

    package init(
        version: String,
        kernelFileName: String, kernelSHA256: String, kernelSizeBytes: Int64,
        initramfsFileName: String?, initramfsSHA256: String?, initramfsSizeBytes: Int64,
        rootfsFileName: String, rootfsSHA256: String, rootfsSizeBytes: Int64,
        totalBytes: Int64, installedAt: Date
    ) {
        self.version = version
        self.kernelFileName = kernelFileName
        self.kernelSHA256 = kernelSHA256
        self.kernelSizeBytes = kernelSizeBytes
        self.initramfsFileName = initramfsFileName
        self.initramfsSHA256 = initramfsSHA256
        self.initramfsSizeBytes = initramfsSizeBytes
        self.rootfsFileName = rootfsFileName
        self.rootfsSHA256 = rootfsSHA256
        self.rootfsSizeBytes = rootfsSizeBytes
        self.totalBytes = totalBytes
        self.installedAt = installedAt
    }
}

/// Разрешённые локальные пути установленного образа `Micro-VM` на диске хоста.
package struct MicroVMInstalledImage: Sendable, Equatable, Hashable {
    package let manifest: MicroVMInstalledManifest
    package let kernelURL: URL, initramfsURL: URL?, rootfsURL: URL

    package init(manifest: MicroVMInstalledManifest, kernelURL: URL, initramfsURL: URL?, rootfsURL: URL) {
        self.manifest = manifest
        self.kernelURL = kernelURL
        self.initramfsURL = initramfsURL
        self.rootfsURL = rootfsURL
    }
}

/// Ошибки загрузки, верификации контрольных сумм и файловых операций `MicroVMImageStore`.
package enum MicroVMImageStoreError: Error, Sendable, Equatable, LocalizedError {
    private enum Messages {
        static let downloadPrefix = "Failed to download Micro-VM artifact '"
        static let reasonSeparator = "': "
        static let digestPrefix = "SHA-256 mismatch for '"
        static let expectedInfix = "': expected "
        static let actualInfix = ", got "
        static let storagePrefix = "Micro-VM storage operation failed: "
        static let alreadyInProgress = "Micro-VM runtime installation is already in progress."
    }

    case downloadFailed(artifactName: String, reason: String)
    case digestMismatch(artifactName: String, expectedSHA256: String, actualSHA256: String)
    case fileSystemFailure(reason: String)
    case installationAlreadyInProgress

    package var errorDescription: String? {
        switch self {
        case let .downloadFailed(name, reason):
            "\(Messages.downloadPrefix)\(name)\(Messages.reasonSeparator)\(reason)"
        case let .digestMismatch(name, expected, actual):
            "\(Messages.digestPrefix)\(name)\(Messages.expectedInfix)\(expected)\(Messages.actualInfix)\(actual)"
        case let .fileSystemFailure(reason):
            "\(Messages.storagePrefix)\(reason)"
        case .installationAlreadyInProgress:
            Messages.alreadyInProgress
        }
    }
}

// MARK: - Протоколы загрузки и управления хранилищем образов

/// Абстракция сетевой загрузки артефактов образа `Micro-VM` с отчётом прогресса.
package protocol MicroVMImageDownloading: Sendable {
    func downloadArtifact(
        from sourceURL: URL,
        to destinationURL: URL,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> Int64
}

/// Потоковый загрузчик артефактов `Micro-VM` поверх `URLSession.bytes(from:)` без буферизации всего образа в RAM.
package struct URLSessionMicroVMImageDownloader: MicroVMImageDownloading, Sendable {
    private enum DownloadTokens {
        static let httpSuccessRange = 200 ..< 300
        static let httpStatusPrefix = "HTTP "
        static let completedFraction = 1.0
    }

    package let session: URLSession

    package init(session: URLSession = .shared) {
        self.session = session
    }

    package func downloadArtifact(
        from sourceURL: URL,
        to destinationURL: URL,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> Int64 {
        let (asyncBytes, response) = try await session.bytes(from: sourceURL)
        if let http = response as? HTTPURLResponse, !DownloadTokens.httpSuccessRange.contains(http.statusCode) {
            throw MicroVMImageStoreError.downloadFailed(
                artifactName: destinationURL.lastPathComponent,
                reason: "\(DownloadTokens.httpStatusPrefix)\(http.statusCode)"
            )
        }
        FileManager.default.createFile(
            atPath: destinationURL.path,
            contents: nil,
            attributes: [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions]
        )
        let handle = try FileHandle(forWritingTo: destinationURL)
        defer { try? handle.close() }

        let expectedBytes = response.expectedContentLength
        var writtenBytes: Int64 = 0
        var buffer = Data()
        buffer.reserveCapacity(SandboxTokens.microVMDownloadChunkBytes)

        for try await byte in asyncBytes {
            try Task.checkCancellation()
            buffer.append(byte)
            if buffer.count >= SandboxTokens.microVMDownloadChunkBytes {
                try handle.write(contentsOf: buffer)
                writtenBytes += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if expectedBytes > 0 {
                    onProgress?(min(DownloadTokens.completedFraction, Double(writtenBytes) / Double(expectedBytes)))
                }
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            writtenBytes += Int64(buffer.count)
        }
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: destinationURL)
        onProgress?(DownloadTokens.completedFraction)
        return writtenBytes
    }
}

/// Протокол акторного хранилища локальных образов `Micro-VM`.
package protocol MicroVMImageStoring: Sendable {
    func currentStatus() async -> MicroVMRuntimeStatus
    func installedImage() async -> MicroVMInstalledImage?
    func observeStatus() async -> AsyncStream<MicroVMRuntimeStatus>
    func installImage(descriptor: MicroVMImageDescriptor, onProgress: (@Sendable (Double) -> Void)?) async throws
        -> MicroVMInstalledImage
    func removeInstalledImage() async throws
}

package extension MicroVMImageStoring {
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

            // Атомарная активация верифицированных файлов до записи runtime-manifest.json.
            for artifact in artifacts {
                let sourceURL = stagingURL.appendingPathComponent(artifact.fileName, isDirectory: false)
                let targetURL = vmDirectoryURL.appendingPathComponent(artifact.fileName, isDirectory: false)
                if FileManager.default
                    .fileExists(atPath: targetURL.path) {
                    try FileManager.default.removeItem(at: targetURL)
                }
                try FileManager.default.moveItem(at: sourceURL, to: targetURL)
                try SandboxTokens.ensureOwnerOnlyFilePermissions(at: targetURL)
            }
            try? FileManager.default.removeItem(at: stagingURL)

            let kBytes = sizesByName[descriptor.kernel.fileName] ?? 0
            let iBytes = descriptor.initramfs.flatMap { sizesByName[$0.fileName] } ?? 0
            let rBytes = sizesByName[descriptor.rootfs.fileName] ?? 0
            let manifest = MicroVMInstalledManifest(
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
