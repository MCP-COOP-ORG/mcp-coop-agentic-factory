// ABOUTME: EngineSandbox/MicroVM/MicroVMImageStore+Models.swift
// ROLE: Доменные модели статуса, дескрипторов образов, манифеста, ошибок и потокового загрузчика Linux Micro-VM.
// BOUNDARIES: Запрещены импорты AppKit/CryptoKit, запуск виртуальных машин и состояние акторного хранилища.
// CONTEXT: Модуль EngineSandbox (MicroVM) пакета AgenticFactoryKit.

package import Foundation

// MARK: - Доменные модели образа и статуса Micro-VM Runtime

/// Состояние локальной готовности гостевого рантайма `Micro-VM`.
package enum MicroVMRuntimeStatus: Sendable, Equatable, Hashable {
    case notInstalled
    case downloading(progress: Double)
    case ready(totalBytes: Int64)
    case failed(message: String)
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

    private static func curatedDownloadURL(_ rawURLString: String) -> URL {
        URLComponents(string: rawURLString)?.url ?? URL(fileURLWithPath: SandboxTokens.pathSeparator)
    }

    /// Дефолтный курируемый дескриптор образа Linux Micro-VM (`arm64`) из реестра `SandboxTokens`.
    package static let defaultDescriptor = MicroVMImageDescriptor(
        version: SandboxTokens.microVMDefaultImageVersion,
        kernel: MicroVMArtifactDescriptor(
            fileName: SandboxTokens.microVMKernelFileName,
            downloadURL: curatedDownloadURL(SandboxTokens.microVMDefaultKernelDownloadURLString),
            expectedSHA256: SandboxTokens.microVMDefaultKernelExpectedSHA256
        ),
        initramfs: MicroVMArtifactDescriptor(
            fileName: SandboxTokens.microVMInitramfsFileName,
            downloadURL: curatedDownloadURL(SandboxTokens.microVMDefaultInitramfsDownloadURLString),
            expectedSHA256: SandboxTokens.microVMDefaultInitramfsExpectedSHA256
        ),
        rootfs: MicroVMArtifactDescriptor(
            fileName: SandboxTokens.microVMRootfsFileName,
            downloadURL: curatedDownloadURL(SandboxTokens.microVMDefaultRootfsDownloadURLString),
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

// MARK: - Протоколы и реализация потокового загрузчика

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
