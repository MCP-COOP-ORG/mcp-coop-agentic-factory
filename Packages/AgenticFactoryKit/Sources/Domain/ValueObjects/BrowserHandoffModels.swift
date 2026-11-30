// ABOUTME: Domain/ValueObjects/BrowserHandoffModels.swift
// ROLE: Значимые модели эскалации handoff браузера, режимы takeover и полезная нагрузка передачи сессии.
// BOUNDARIES: Запрещены импорты WebKit, AppKit и системные вызовы открытия внешних приложений.
// CONTEXT: Модели передачи управления веб-сессией между автоматическим агентом и ручным режимом пользователя.

package import Foundation

/// Причины запроса ручного вмешательства пользователя в изолированном браузере.
package enum BrowserHumanHandoffReason: String, Sendable, Codable, Equatable, Hashable, CaseIterable {
    case botDetectionOrCaptcha = "bot_detection_or_captcha"
    case authenticationOrSSO = "authentication_or_sso"
    case sensitiveFinancialOrPayment = "sensitive_financial_or_payment"
    case explicitlyRequestedByAgent = "explicitly_requested_by_agent"
}

/// Состояние ожидающего ручного вмешательства человека в браузерную сессию.
package struct BrowserHumanHandoffState: Sendable, Codable, Equatable, Hashable {
    package let reason: BrowserHumanHandoffReason
    package let origin: String
    package let detectedSignal: String
    package let timestamp: Date

    package init(
        reason: BrowserHumanHandoffReason,
        origin: String,
        detectedSignal: String,
        timestamp: Date = Date()
    ) {
        self.reason = reason
        self.origin = origin
        self.detectedSignal = detectedSignal
        self.timestamp = timestamp
    }
}
