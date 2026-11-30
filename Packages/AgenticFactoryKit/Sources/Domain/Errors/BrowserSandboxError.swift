// ABOUTME: Domain/Errors/BrowserSandboxError.swift
// ROLE: Типизированные ошибки безопасности, политик Split-Horizon, квот загрузок и handoff браузерной песочницы.
// BOUNDARIES: Запрещены импорты WebKit и AppStrings (чистый Foundation-совместимый контракт).
// CONTEXT: Ошибки политик безопасности браузерной песочницы для трансляции в события диагностики.

package import Foundation

/// Типизированные ошибки политик безопасности, карантина и handoff-гейтов браузера.
package enum BrowserSandboxError: Error, LocalizedError, Sendable, Equatable {
    case blockedScheme(String)
    case blockedHorizonOrigin(String)
    case downloadExceedsSizeLimit(Int64)
    case invalidElementReference(Int)
    case navigationFailed(String)
    case humanHandoffRequired(BrowserHumanHandoffState)

    package var errorDescription: String? {
        switch self {
        case let .blockedScheme(scheme):
            "Navigation blocked: URL scheme '\(scheme)' is prohibited by Hardened Browser policy."
        case let .blockedHorizonOrigin(origin):
            "Navigation blocked: target '\(origin)' violates active Split-Horizon network policy."
        case let .downloadExceedsSizeLimit(byteCount):
            "Download cancelled: payload size (\(byteCount) bytes) exceeds the quarantine limit."
        case let .invalidElementReference(refIndex):
            "Browser action failed: element [ref=\(refIndex)] does not exist or is no longer visible."
        case let .navigationFailed(reason):
            "Browser navigation failed: \(reason)"
        case let .humanHandoffRequired(handoff):
            "Human handoff required (\(handoff.reason.rawValue)) at '\(handoff.origin)' due to signal '\(handoff.detectedSignal)'."
        }
    }
}
