// ABOUTME: EngineSandbox/MicroVM/OCIImageManager.swift
// ROLE: Менеджер OCI-образов и проверки готовности Apple Containerization (apple/container) для Tier 2 Micro-VM.
// BOUNDARIES: Запрещены импорты UI, заглушки releases.mcp-coop.dev и прямой запуск гостевых команд.
// CONTEXT: Модуль EngineSandbox (MicroVM) пакета AgenticFactoryKit.

package import Domain
import Foundation
import Virtualization

/// Результат запуска CLI `container` для управления OCI-образами и эфемерными микро-VM.
package protocol OCIContainerCLIRunning: Sendable {
    func resolveBinaryPath() -> String?
    func run(
        arguments: [String],
        timeoutSeconds: Int,
        maxOutputBytes: Int
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult
}

/// Штатный адаптер запуска системного CLI `apple/container`.
package struct SystemOCIContainerCLIRunner: OCIContainerCLIRunning, Sendable {
    private let searchPaths: [String]

    package init(searchPaths: [String] = SandboxTokens.ociContainerBinarySearchPaths) {
        self.searchPaths = searchPaths
    }

    package func resolveBinaryPath() -> String? {
        let fileManager = FileManager.default
        return searchPaths.first { fileManager.isExecutableFile(atPath: $0) }
    }

    package func run(
        arguments: [String],
        timeoutSeconds: Int,
        maxOutputBytes: Int
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        guard let binaryPath = resolveBinaryPath() else {
            throw .microVMRuntimeUnavailable(
                reason: "Apple container CLI binary not found in \(searchPaths.joined(separator: ", "))."
            )
        }
        let command = SandboxCommandSpec(
            executablePath: binaryPath,
            arguments: arguments,
            workingDirectoryURL: FileManager.default.temporaryDirectory,
            timeoutMilliseconds: timeoutSeconds * SandboxSecurityTokens.millisecondsPerSecond,
            tier: .seatbeltProcess
        )
        let runner = SandboxProcessRunner(
            useSeatbeltWrapper: false,
            throwOnTimeout: true,
            defaultQuota: SandboxResourceQuota(
                commandTimeoutSeconds: timeoutSeconds,
                maxOutputBytes: maxOutputBytes
            )
        )
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: FileManager.default.temporaryDirectory
        )
        return try await runner.execute(command: command, authority: authority)
    }
}

/// Акторный менеджер жизненного цикла OCI-образов (`inspectStatus`, `pullImage`, `removeImage`).
package actor OCIImageManager {
    private enum CLITokens {
        static let imageSubcommand = "image"
        static let inspectSubcommand = "inspect"
        static let pullSubcommand = "pull"
        static let removeSubcommand = "rm"
        static let digestPrefix = "sha256:"
        static let pullCompleteProgress = 1.0
    }

    package static let shared = OCIImageManager()

    private let cliRunner: any OCIContainerCLIRunning
    private let isVirtualizationSupported: @Sendable () -> Bool
    private var cachedStatus: OCIImageStatusSnapshot = .notInstalled

    package init(
        cliRunner: any OCIContainerCLIRunning = SystemOCIContainerCLIRunner(),
        isVirtualizationSupported: @escaping @Sendable () -> Bool = { VZVirtualMachine.isSupported }
    ) {
        self.cliRunner = cliRunner
        self.isVirtualizationSupported = isVirtualizationSupported
    }

    package func currentStatus() -> OCIImageStatusSnapshot {
        cachedStatus
    }

    /// Проверяет доступность гипервизора, CLI `container` и наличие OCI-образа локально.
    package func inspectStatus(
        reference: String = SandboxTokens.ociDefaultImageReference
    ) async -> OCIImageStatusSnapshot {
        guard isVirtualizationSupported() else {
            return updateStatus(.unavailable(reason: "Apple Virtualization is not supported on this host."))
        }
        guard cliRunner.resolveBinaryPath() != nil else {
            return updateStatus(.unavailable(reason: "Apple container CLI is not installed."))
        }

        do {
            let result = try await cliRunner.run(
                arguments: [CLITokens.imageSubcommand, CLITokens.inspectSubcommand, reference],
                timeoutSeconds: SandboxSecurityTokens.minTimeoutSeconds,
                maxOutputBytes: SandboxSecurityTokens.defaultOutputBytes
            )
            if result.exitCode == 0 {
                let metadata = Self.parseInspectOutput(result.stdoutUTF8, fallbackReference: reference)
                return updateStatus(
                    .ready(reference: reference, digest: metadata.digest, totalBytes: metadata.sizeBytes)
                )
            }
            return updateStatus(.notInstalled)
        } catch {
            return updateStatus(.notInstalled)
        }
    }

    /// Загружает OCI-образ через `container image pull` с трансляцией прогресса.
    package func pullImage(
        reference: String = SandboxTokens.ociDefaultImageReference,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> OCIImageStatusSnapshot {
        guard isVirtualizationSupported() else {
            _ = updateStatus(.unavailable(reason: "Apple Virtualization is not supported on this host."))
            throw SandboxExecutionError.microVMRuntimeUnavailable(reason: "Virtualization unsupported")
        }
        guard cliRunner.resolveBinaryPath() != nil else {
            _ = updateStatus(.unavailable(reason: "Apple container CLI is not installed."))
            throw SandboxExecutionError.microVMRuntimeUnavailable(reason: "container CLI missing")
        }
        guard !cachedStatus.isBusy else {
            return cachedStatus
        }

        _ = updateStatus(.pulling(progress: 0))
        onProgress?(0)

        do {
            _ = updateStatus(.pulling(progress: SandboxTokens.ociPullHalfwayProgress))
            onProgress?(SandboxTokens.ociPullHalfwayProgress)
            let result = try await cliRunner.run(
                arguments: [CLITokens.imageSubcommand, CLITokens.pullSubcommand, reference],
                timeoutSeconds: SandboxSecurityTokens.maxTimeoutSecondsLimit,
                maxOutputBytes: SandboxSecurityTokens.defaultOutputBytes
            )
            guard result.exitCode == 0 else {
                let message = result.stderrUTF8.isEmpty ? "Failed to pull OCI image \(reference)." : result.stderrUTF8
                _ = updateStatus(.failed(message: message))
                throw SandboxExecutionError.microVMRuntimeUnavailable(reason: message)
            }
            onProgress?(CLITokens.pullCompleteProgress)
            return await inspectStatus(reference: reference)
        } catch let error as SandboxExecutionError {
            _ = updateStatus(.failed(message: error.localizedDescription))
            throw error
        } catch {
            _ = updateStatus(.failed(message: error.localizedDescription))
            throw error
        }
    }

    /// Удаляет локальный OCI-образ через `container image rm`.
    package func removeImage(
        reference: String = SandboxTokens.ociDefaultImageReference
    ) async throws -> OCIImageStatusSnapshot {
        guard cliRunner.resolveBinaryPath() != nil else {
            return updateStatus(.unavailable(reason: "Apple container CLI is not installed."))
        }
        let result = try await cliRunner.run(
            arguments: [CLITokens.imageSubcommand, CLITokens.removeSubcommand, reference],
            timeoutSeconds: SandboxSecurityTokens.minTimeoutSeconds,
            maxOutputBytes: SandboxSecurityTokens.defaultOutputBytes
        )
        guard result.exitCode == 0 else {
            let message = result.stderrUTF8.isEmpty ? "Failed to remove OCI image \(reference)." : result.stderrUTF8
            return updateStatus(.failed(message: message))
        }
        return updateStatus(.notInstalled)
    }

    private func updateStatus(_ status: OCIImageStatusSnapshot) -> OCIImageStatusSnapshot {
        cachedStatus = status
        return status
    }

    private static func parseInspectOutput(
        _ output: String,
        fallbackReference: String
    ) -> (digest: String, sizeBytes: Int64) {
        guard let data = output.data(using: .utf8),
              let jsonObject = try? JSONSerialization.jsonObject(with: data) else {
            return (SandboxTokens.ociDefaultImageDigest, SandboxTokens.ociDefaultImageSizeBytes)
        }
        let dict: [String: Any]? = if let array = jsonObject as? [[String: Any]] {
            array.first
        } else {
            jsonObject as? [String: Any]
        }
        let rawDigest = (dict?["digest"] as? String)
            ?? (dict?["Id"] as? String)
            ?? SandboxTokens.ociDefaultImageDigest
        let digest = rawDigest.hasPrefix(CLITokens.digestPrefix)
            ? rawDigest
            : SandboxTokens.ociDefaultImageDigest
        let sizeBytes = (dict?["size"] as? NSNumber)?.int64Value
            ?? (dict?["Size"] as? NSNumber)?.int64Value
            ?? SandboxTokens.ociDefaultImageSizeBytes
        _ = fallbackReference
        return (digest, max(0, sizeBytes))
    }
}
