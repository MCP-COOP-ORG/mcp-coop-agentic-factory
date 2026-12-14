// ABOUTME: Domain/Entities/FeedbackModels.swift
// ROLE: Доменные сущности, лимиты валидации и типизированные ошибки формы обратной связи.
// BOUNDARIES: Чистый Foundation + Sendable; запрещены импорты SwiftUI, AppKit, Engine* и PlatformServices.
// CONTEXT: Единый источник истины (SSOT) для контракта отправки отзывов между UI, портом и HTTP-клиентом.

package import Foundation

/// Единые лимиты валидации формы обратной связи (SSOT между UI и HTTP-клиентом).
package enum FeedbackLimits {
    package static let maxMessageLength = 4000
    package static let maxContactLength = 200
    package static let maxScreenshotBytes = 3_145_728
    package static let maxScreenshotDimension = 1920
}

/// Категория пользовательского отзыва во время беты.
package enum FeedbackCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case bug
    case feature
    case ux

    package var id: String {
        rawValue
    }
}

/// Безопасная диагностическая сводка окружения без приватных данных, ключей и путей проектов.
package struct FeedbackDiagnostics: Equatable, Codable, Sendable {
    package let appVersion: String
    package let buildNumber: String
    package let osVersion: String
    package let architecture: String
    package let locale: String
    package let theme: String

    package init(
        appVersion: String,
        buildNumber: String,
        osVersion: String,
        architecture: String,
        locale: String = "en",
        theme: String = "system"
    ) {
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.osVersion = osVersion
        self.architecture = architecture
        self.locale = locale
        self.theme = theme
    }

    /// Краткая однострочная сводка для прозрачного показа пользователю перед отправкой.
    package var compactSummary: String {
        "v\(appVersion) (\(buildNumber)) · \(osVersion) · \(architecture) · \(locale.uppercased())"
    }
}

/// Подготовленное вложение скриншота для отправки вместе с отзывом.
package struct FeedbackScreenshot: Equatable, Sendable {
    package let filename: String
    package let mimeType: String
    package let data: Data

    package var byteCount: Int {
        data.count
    }

    package init(filename: String, mimeType: String, data: Data) {
        self.filename = filename
        self.mimeType = mimeType
        self.data = data
    }
}

/// Черновик отзыва, передаваемый из UI в гексагональный порт отправки.
package struct FeedbackDraft: Equatable, Sendable {
    package let category: FeedbackCategory
    package let message: String
    package let contact: String
    package let includeDiagnostics: Bool
    package let diagnostics: FeedbackDiagnostics?
    package let screenshot: FeedbackScreenshot?

    package init(
        category: FeedbackCategory,
        message: String,
        contact: String = "",
        includeDiagnostics: Bool = true,
        diagnostics: FeedbackDiagnostics? = nil,
        screenshot: FeedbackScreenshot? = nil
    ) {
        self.category = category
        self.message = message
        self.contact = contact
        self.includeDiagnostics = includeDiagnostics
        self.diagnostics = diagnostics
        self.screenshot = screenshot
    }

    /// Проверяет базовые доменные инварианты черновика до сетевого запроса.
    package func validate() throws(FeedbackSubmissionError) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw .emptyMessage
        }
        guard trimmed.count <= FeedbackLimits.maxMessageLength else {
            throw .messageTooLong
        }
        if let screenshot, screenshot.byteCount > FeedbackLimits.maxScreenshotBytes {
            throw .screenshotTooLarge
        }
    }
}

/// Типизированные ошибки подготовки и отправки обратной связи.
package enum FeedbackSubmissionError: Error, Equatable, Sendable {
    case emptyMessage
    case messageTooLong
    case screenshotTooLarge
    case unsupportedImageFormat
    case clipboardHasNoImage
    case endpointNotConfigured
    case rateLimited
    case serverRejected(statusCode: Int)
    case networkUnavailable
}
