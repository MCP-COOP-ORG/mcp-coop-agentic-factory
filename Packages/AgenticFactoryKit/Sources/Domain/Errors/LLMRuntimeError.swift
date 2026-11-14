// ABOUTME: Domain/Errors/LLMRuntimeError.swift
// ROLE: Исчерпывающий каталог ошибок взаимодействия с LLM-провайдерами с признаком необходимости переключения фолбэка.
// BOUNDARIES: Запрещено использовать UI-локализацию AppStrings и сырые строковые ключи ошибок без типизации.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Ошибки взаимодействия с LLM, определяющие необходимость переключения на следующий фолбэк в цепочке.
package enum LLMRuntimeError: Error, Sendable, Equatable, LocalizedError {
    case noModelConfigured(module: AgentModelModuleKind)
    case missingAPIKey(modelTitle: String)
    case invalidEndpoint(provider: String)
    case authenticationFailed(modelTitle: String, message: String)
    case rateLimitedOrQuotaExhausted(statusCode: Int, message: String)
    case serverError(statusCode: Int, message: String)
    case networkFailure(message: String)

    /// Флаг, определяющий допустимость автоматического переключения на следующую модель в цепочке фолбэка.
    /// Для `.noModelConfigured` фолбэк невозможен (`false`), для сетевых, серверных и квотных ошибок — обязателен (`true`).
    package var shouldTriggerFallback: Bool {
        switch self {
        case .noModelConfigured:
            return false
        case .missingAPIKey,
             .invalidEndpoint,
             .authenticationFailed,
             .rateLimitedOrQuotaExhausted,
             .serverError,
             .networkFailure:
            return true
        }
    }

    package var errorDescription: String? {
        switch self {
        case let .noModelConfigured(module):
            return "No active model configured for module [\(module.rawValue)]."
        case let .missingAPIKey(modelTitle):
            return "API Key is missing in Keychain for model \"\(modelTitle)\"."
        case let .invalidEndpoint(provider):
            return "Invalid or unsupported LLM endpoint provider: \"\(provider)\"."
        case let .authenticationFailed(modelTitle, message):
            return "Authentication failed for \"\(modelTitle)\": \(message)"
        case let .rateLimitedOrQuotaExhausted(statusCode, message):
            return "Rate limited or quota exhausted (status \(statusCode)): \(message)"
        case let .serverError(statusCode, message):
            return "Provider server error (status \(statusCode)): \(message)"
        case let .networkFailure(message):
            return "Network connection failed: \(message)"
        }
    }
}
