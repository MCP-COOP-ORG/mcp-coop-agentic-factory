// ABOUTME: Domain/Errors/AgentArtifactSecurityWarning.swift
// ROLE: Предупреждения безопасности и отказ в прикреплении недоверенных артефактов в карантинное хранилище.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI и текстовые строки AppStrings.
// CONTEXT: Типизированные предупреждения безопасности артефактов для валидации файлов перед сохранением в сессии.

package import Foundation

/// Типизированное предупреждение безопасности при попытке прикрепить или инжестить файл в карантин сессии.
package enum AgentArtifactSecurityWarning: Error, Sendable, Equatable, Hashable, Codable, LocalizedError {
    /// Отклонена символическая ссылка для защиты от Symlink Escape.
    case symlinkRejected(path: String)
    /// Заблокирована попытка прикрепить файл секретов или защищённый системный путь (.env*, .ssh, *.pem, *.key,
    /// .git/config).
    case protectedOrSecretFileBlocked(path: String)
    /// Файл превышает максимальный допустимый размер вложения.
    case fileTooLarge(path: String, byteCount: Int, maxBytes: Int)
    /// Объект не является обычным файлом (директория, сокет, FIFO или пустое имя).
    case invalidFileType(path: String)

    package var errorDescription: String? {
        switch self {
        case let .symlinkRejected(path):
            "Attachment rejected: symbolic link '\(path)' violates Zero-Trust quarantine policy."
        case let .protectedOrSecretFileBlocked(path):
            "Attachment blocked: file '\(path)' contains credentials or matches protected workspace patterns."
        case let .fileTooLarge(path, byteCount, maxBytes):
            "Attachment too large: '\(path)' (\(byteCount) bytes) exceeds max limit of \(maxBytes) bytes."
        case let .invalidFileType(path):
            "Attachment invalid: '\(path)' is not a regular file."
        }
    }
}
