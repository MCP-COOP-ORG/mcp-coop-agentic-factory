// ABOUTME: Domain/Errors/SandboxExecutionError.swift
// ROLE: Типизированный закрытый перечень ошибок файловой границы, песочницы Seatbelt и Micro-VM.
// BOUNDARIES: Запрещено использовать неструктурированный boxing в any Error и UI-строки AppStrings.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Закрытый перечень ошибок безопасности файловой границы и песочницы исполнения.
package enum SandboxExecutionError: Error, Sendable, Equatable, Hashable, Codable, LocalizedError {
    /// Попытка обращения к пути за пределами канонического корня WorkspaceAuthority.
    case pathOutsideBoundary(path: String, rootPath: String)
    /// Обнаружен символический линк, уводящий за пределы WorkspaceAuthority.
    case symlinkEscapeDetected(symlinkPath: String, resolvedTarget: String)
    /// Попытка записи или удаления в защищённой зоне (.git/hooks, .git/config, .agents, .env*).
    case protectedPathMutationAttempt(relativePath: String)
    /// У сессии отсутствует требуемое право (WorkspaceCapability) для выполнения операции.
    case capabilityDenied(required: WorkspaceCapability)
    /// Не удалось создать или провалидировать POSIX-права 0o700 у Scratch-директории.
    case scratchDirectoryCreationFailed(reason: String)
    /// Не удалось создать изолированный снапшот (git worktree или APFS clonefile).
    case snapshotCreationFailed(reason: String)
    /// Исполняемый файл не найден или не обладает правом запуска.
    case executableNotFound(path: String)
    /// Внешний скрипт хука не прошёл проверку доверенного хэша SHA-256.
    case untrustedHookScriptDigest(scriptPath: String, actualSHA256: String)
    /// Процесс превысил лимит времени выполнения и был принудительно остановлен.
    case timedOut(milliseconds: Int)
    /// Ошибка запуска или отклонения профиля Seatbelt (sandbox-exec).
    case processLaunchFailed(reason: String)
    /// Контур Micro-VM запрошен, но образ/рантайм контейнеризации не сконфигурирован на хосте.
    case microVMRuntimeUnavailable(reason: String)

    package var errorDescription: String? {
        switch self {
        case let .pathOutsideBoundary(path, rootPath):
            return "Access denied: path '\(path)' is outside workspace root '\(rootPath)'."
        case let .symlinkEscapeDetected(symlinkPath, resolvedTarget):
            return "Symlink escape blocked: '\(symlinkPath)' targets outside boundary ('\(resolvedTarget)')."
        case let .protectedPathMutationAttempt(relativePath):
            return "Write blocked: path '\(relativePath)' is in protected system area."
        case let .capabilityDenied(required):
            return "Capability denied: session lacks required capability bitmask [\(required.rawValue)]."
        case let .scratchDirectoryCreationFailed(reason):
            return "Failed to initialize secure scratch directory: \(reason)"
        case let .snapshotCreationFailed(reason):
            return "Failed to create isolated workspace snapshot: \(reason)"
        case let .executableNotFound(path):
            return "Executable not found or lacks execution permissions: '\(path)'."
        case let .untrustedHookScriptDigest(scriptPath, actualSHA256):
            return "Hook script '\(scriptPath)' rejected: untrusted SHA-256 digest (\(actualSHA256))."
        case let .timedOut(milliseconds):
            return "Process execution timed out after \(milliseconds) ms and was killed."
        case let .processLaunchFailed(reason):
            return "Process launch failed under Seatbelt isolation: \(reason)"
        case let .microVMRuntimeUnavailable(reason):
            return "Micro-VM containerization runtime is unavailable: \(reason)"
        }
    }
}
