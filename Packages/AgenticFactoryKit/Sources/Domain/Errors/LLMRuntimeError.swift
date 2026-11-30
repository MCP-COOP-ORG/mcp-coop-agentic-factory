// ABOUTME: Domain/Errors/LLMRuntimeError.swift
// ROLE: Исчерпывающий каталог ошибок взаимодействия с LLM-провайдерами с признаком необходимости переключения фолбэка.
// BOUNDARIES: Запрещено использовать UI-локализацию AppStrings и сырые строковые ключи ошибок без типизации.
// CONTEXT: Ошибки сетевого взаимодействия и квот LLM-провайдеров для логики повторов и деградации модели.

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
    /// Для `.noModelConfigured` фолбэк невозможен (`false`), для сетевых, серверных и квотных ошибок — обязателен
    /// (`true`).
    package var shouldTriggerFallback: Bool {
        switch self {
        case .noModelConfigured:
            false
        case .missingAPIKey,
             .invalidEndpoint,
             .authenticationFailed,
             .rateLimitedOrQuotaExhausted,
             .serverError,
             .networkFailure:
            true
        }
    }

    package var errorDescription: String? {
        switch self {
        case let .noModelConfigured(module):
            "No active model configured for module [\(module.rawValue)]."
        case let .missingAPIKey(modelTitle):
            "API Key is missing in Keychain for model \"\(modelTitle)\"."
        case let .invalidEndpoint(provider):
            "Invalid or unsupported LLM endpoint provider: \"\(provider)\"."
        case let .authenticationFailed(modelTitle, message):
            "Authentication failed for \"\(modelTitle)\": \(message)"
        case let .rateLimitedOrQuotaExhausted(statusCode, message):
            "Rate limited or quota exhausted (status \(statusCode)): \(message)"
        case let .serverError(statusCode, message):
            "Provider server error (status \(statusCode)): \(message)"
        case let .networkFailure(message):
            "Network connection failed: \(message)"
        }
    }
}
