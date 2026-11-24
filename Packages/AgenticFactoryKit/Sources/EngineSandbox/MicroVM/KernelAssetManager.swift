// ABOUTME: EngineSandbox/MicroVM/KernelAssetManager.swift
// ROLE: Менеджер проверки аппаратной виртуализации, загрузки и SHA-256 верификации Linux-ядра Kata Containers для Micro-VM.
// BOUNDARIES: Запрещены импорты UI, прямой запуск гостевых команд и обход проверки контрольных сумм SHA-256.
// CONTEXT: Модуль EngineSandbox (MicroVM) пакета AgenticFactoryKit.

package import Foundation
internal import Virtualization
import CommonFoundation
import Domain

/// Контракт управления локальным Linux-ядром (`vmlinux`) для Tier 2 Micro-VM.
package protocol KernelAssetManaging: Sendable {
    func isHardwareSupported() -> Bool
    func installedKernelURL() -> URL?
    func ensureKernelInstalled(onProgress: (@Sendable (Double) -> Void)?) async throws -> URL
    func removeKernel() throws
}

/// Акторный менеджер загрузки, SHA-256 верификации и безопасного хранения Linux-ядра Kata ARM64.
package actor KernelAssetManager: KernelAssetManaging {
    package typealias DownloadHandler = @Sendable (
        _ sourceURL: URL,
        _ destinationURL: URL,
        _ onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Void

    package static let shared = KernelAssetManager()

    private let kernelFileURL: URL
    private let releaseURL: URL
    private let expectedArchiveSHA256: String
    private let expectedKernelSHA256: String
    private let archiveMemberPath: String
    private let isVirtualizationSupported: @Sendable () -> Bool
    private let downloadHandler: DownloadHandler

    package init(
        kernelFileURL: URL = SandboxTokens.sandboxKernelFileURL(),
        releaseURL: URL? = URL(string: SandboxTokens.kataKernelReleaseURL),
        expectedArchiveSHA256: String = SandboxTokens.kataKernelArchiveSHA256,
        expectedKernelSHA256: String = SandboxTokens.kataKernelBinarySHA256,
        archiveMemberPath: String = SandboxTokens.kataKernelArchiveMemberPath,
        isVirtualizationSupported: @escaping @Sendable () -> Bool = { VZVirtualMachine.isSupported },
        downloadHandler: @escaping DownloadHandler = KernelAssetManager.defaultDownload
    ) {
        self.kernelFileURL = kernelFileURL
        self.releaseURL = releaseURL ?? URL(fileURLWithPath: SandboxTokens.kataKernelReleaseURL)
        self.expectedArchiveSHA256 = expectedArchiveSHA256
        self.expectedKernelSHA256 = expectedKernelSHA256
        self.archiveMemberPath = archiveMemberPath
        self.isVirtualizationSupported = isVirtualizationSupported
        self.downloadHandler = downloadHandler
    }

    package nonisolated func isHardwareSupported() -> Bool {
        isVirtualizationSupported()
    }

    package nonisolated func installedKernelURL() -> URL? {
        guard FileManager.default.fileExists(atPath: kernelFileURL.path) else {
            return nil
        }
        let isValid = (try? CommonFoundation.SHA256Digest.verify(
            fileAt: kernelFileURL,
            expectedHex: expectedKernelSHA256
        )) ?? false
        return isValid ? kernelFileURL : nil
    }

    package func ensureKernelInstalled(
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> URL {
        guard isHardwareSupported() else {
            throw SandboxExecutionError.microVMRuntimeUnavailable(
                reason: "Apple Silicon Virtualization is not supported on this host."
            )
        }
        if let existingURL = installedKernelURL() {
            onProgress?(1.0)
            return existingURL
        }

        let stagingRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("mcp-coop-kernel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: stagingRoot,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions]
        )
        defer { try? FileManager.default.removeItem(at: stagingRoot) }

        let archiveURL = stagingRoot.appendingPathComponent("kata-kernel.tar.xz", isDirectory: false)
        try await downloadHandler(releaseURL, archiveURL) { fraction in
            let clamped = min(max(fraction, 0), 1)
            onProgress?(clamped * SandboxTokens.kernelDownloadProgressShare)
        }
        try Task.checkCancellation()

        try verifySHA256(at: archiveURL, expectedHex: expectedArchiveSHA256, label: "Kata kernel archive")
        let extractedKernelURL = try await extractKernelBinary(from: archiveURL, in: stagingRoot)
        try verifySHA256(at: extractedKernelURL, expectedHex: expectedKernelSHA256, label: "Kata vmlinux binary")

        try installVerifiedKernel(from: extractedKernelURL)
        onProgress?(1.0)
        return kernelFileURL
    }

    package nonisolated func removeKernel() throws {
        guard FileManager.default.fileExists(atPath: kernelFileURL.path) else { return }
        try FileManager.default.removeItem(at: kernelFileURL)
    }

    private func verifySHA256(at fileURL: URL, expectedHex: String, label: String) throws {
        let isValid = try CommonFoundation.SHA256Digest.verify(fileAt: fileURL, expectedHex: expectedHex)
        guard isValid else {
            throw SandboxExecutionError.microVMRuntimeUnavailable(
                reason: "\(label) failed SHA-256 verification."
            )
        }
    }

    private func extractKernelBinary(from archiveURL: URL, in stagingRoot: URL) async throws -> URL {
        let extractDir = stagingRoot.appendingPathComponent("extracted", isDirectory: true)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: stagingRoot
        )
        let command = SandboxCommandSpec(
            executablePath: SandboxTokens.tarExecutablePath,
            arguments: ["-xf", archiveURL.path, "-C", extractDir.path, archiveMemberPath],
            workingDirectoryURL: stagingRoot,
            timeoutMilliseconds: SandboxTokens.kernelExtractionTimeoutSeconds
                * SandboxSecurityTokens.millisecondsPerSecond,
            tier: .seatbeltProcess
        )
        let runner = SandboxProcessRunner(
            useSeatbeltWrapper: false,
            throwOnTimeout: true,
            defaultQuota: SandboxResourceQuota(
                commandTimeoutSeconds: SandboxTokens.kernelExtractionTimeoutSeconds,
                maxOutputBytes: SandboxSecurityTokens.defaultOutputBytes
            )
        )
        let result = try await runner.execute(command: command, authority: authority)
        guard result.exitCode == 0 else {
            throw SandboxExecutionError.microVMRuntimeUnavailable(
                reason: "Failed to extract Linux kernel archive: \(result.stderrUTF8)"
            )
        }

        let normalizedMember = archiveMemberPath.hasPrefix("./")
            ? String(archiveMemberPath.dropFirst(2))
            : archiveMemberPath
        let extractedURL = extractDir.appendingPathComponent(normalizedMember, isDirectory: false)
        guard FileManager.default.fileExists(atPath: extractedURL.path) else {
            throw SandboxExecutionError.microVMRuntimeUnavailable(
                reason: "Extracted vmlinux binary not found in Kata archive."
            )
        }
        return extractedURL
    }

    private func installVerifiedKernel(from sourceURL: URL) throws {
        let fileManager = FileManager.default
        let kernelDir = kernelFileURL.deletingLastPathComponent()
        try fileManager.createDirectory(
            at: kernelDir,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions]
        )
        if fileManager.fileExists(atPath: kernelFileURL.path) {
            try fileManager.removeItem(at: kernelFileURL)
        }
        try fileManager.moveItem(at: sourceURL, to: kernelFileURL)
        try fileManager.setAttributes(
            [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions],
            ofItemAtPath: kernelFileURL.path
        )
    }

    package static func defaultDownload(
        sourceURL: URL,
        destinationURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        enum HTTPStatusTokens {
            static let minSuccess = 200
            static let maxSuccess = 299
        }

        let (byteStream, response) = try await URLSession.shared.bytes(from: sourceURL)
        if let httpResponse = response as? HTTPURLResponse,
           !(HTTPStatusTokens.minSuccess ... HTTPStatusTokens.maxSuccess).contains(httpResponse.statusCode) {
            throw SandboxExecutionError.microVMRuntimeUnavailable(
                reason: "Kernel download returned HTTP \(httpResponse.statusCode)."
            )
        }
        let expectedBytes = max(response.expectedContentLength, 0)
        FileManager.default.createFile(
            atPath: destinationURL.path,
            contents: nil,
            attributes: [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions]
        )
        let handle = try FileHandle(forWritingTo: destinationURL)
        defer { try? handle.close() }

        var buffer = Data()
        buffer.reserveCapacity(SandboxTokens.kernelDownloadChunkFlushBytes)
        var receivedBytes: Int64 = 0

        for try await byte in byteStream {
            try Task.checkCancellation()
            buffer.append(byte)
            receivedBytes += 1
            if buffer.count >= SandboxTokens.kernelDownloadChunkFlushBytes {
                try handle.write(contentsOf: buffer)
                buffer.removeAll(keepingCapacity: true)
                if expectedBytes > 0 {
                    onProgress(Double(receivedBytes) / Double(expectedBytes))
                }
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
        }
        onProgress(1.0)
    }
}
