// ABOUTME: PlatformServices/Feedback/FeedbackService.swift
// ROLE: HTTP-клиент отправки обратной связи на Cloudflare Worker, сбор диагностики и хранение последнего контакта.
// BOUNDARIES: Изолирован в PlatformServices; запрещены импорты SwiftUI, AppKit и хранение API-ключей Resend.
// CONTEXT: Реализует сетевой транспорт, системные метаданные и персистенцию контакта для FeedbackActionPort.

package import Domain
package import Foundation

private enum FeedbackServiceConstants {
    static let infoPlistEndpointKey = "MCPCoopFeedbackEndpointURL"
    static let defaultEndpointString = "https://mcp-coop-analytics.mcpcoop-vitali.workers.dev/api/feedback"
    static let savedContactDefaultsKey = "mcp.coop.feedback.savedContact"
    static let appClientHeaderName = "X-App-Client"
    static let appClientHeaderValue = "mcp-coop-macos"
    static let requestTimeoutSeconds: TimeInterval = 15
    static let successStatusRange = 200 ... 299
    static let rateLimitStatusCode = 429
    #if arch(arm64)
        static let currentArchitecture = "arm64"
    #else
        static let currentArchitecture = "x86_64"
    #endif
}

private struct FeedbackWireScreenshot: Encodable {
    let filename: String
    let mimeType: String
    let base64Data: String
}

private struct FeedbackWirePayload: Encodable {
    let category: String
    let message: String
    let contact: String
    let diagnostics: FeedbackDiagnostics?
    let screenshot: FeedbackWireScreenshot?
}

/// Доказательство безопасности: системный класс `Foundation.UserDefaults` потокобезопасен на уровне ОС.
private struct SendableDefaultsHandle: @unchecked Sendable {
    let defaults: UserDefaults
}

/// Сетевой сервис отправки обратной связи через Cloudflare Worker прокси (`Resend` + `Analytics Engine`).
package struct FeedbackService: Sendable {
    private let endpointURL: URL?
    private let session: URLSession
    private let defaultsHandle: SendableDefaultsHandle

    package init(
        endpointURL: URL? = nil,
        session: URLSession = .shared,
        userDefaults: UserDefaults = .standard,
        bundle: Bundle = .main
    ) {
        self.endpointURL = endpointURL ?? Self.resolveEndpointURL(from: bundle)
        self.session = session
        self.defaultsHandle = SendableDefaultsHandle(defaults: userDefaults)
    }

    /// Возвращает ранее сохранённый контакт пользователя для автоподстановки в форму.
    package func loadSavedContact() -> String {
        defaultsHandle.defaults.string(forKey: FeedbackServiceConstants.savedContactDefaultsKey) ?? ""
    }

    /// Сохраняет или очищает контакт пользователя в `UserDefaults`.
    package func saveContact(_ contact: String) {
        let trimmed = contact.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            defaultsHandle.defaults.removeObject(forKey: FeedbackServiceConstants.savedContactDefaultsKey)
        } else {
            defaultsHandle.defaults.set(trimmed, forKey: FeedbackServiceConstants.savedContactDefaultsKey)
        }
    }

    /// Собирает прозрачную диагностику окружения без приватных данных и путей проекта.
    package func collectDiagnostics(
        localeCode: String,
        themeLabel: String,
        bundle: Bundle = .main
    ) -> FeedbackDiagnostics {
        let marketing = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let osVersion = "macOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"

        return FeedbackDiagnostics(
            appVersion: marketing,
            buildNumber: build,
            osVersion: osVersion,
            architecture: FeedbackServiceConstants.currentArchitecture,
            locale: localeCode,
            theme: themeLabel
        )
    }

    /// Валидирует черновик и отправляет отзыв на серверный прокси в фоновом пуле `@concurrent`.
    @concurrent
    package func submit(_ draft: FeedbackDraft) async throws(FeedbackSubmissionError) {
        try draft.validate()
        guard let endpointURL else {
            throw .endpointNotConfigured
        }

        let request = try makeRequest(for: draft, endpointURL: endpointURL)
        let response: URLResponse
        do {
            (_, response) = try await session.data(for: request)
        } catch {
            throw .networkUnavailable
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw .networkUnavailable
        }
        if FeedbackServiceConstants.successStatusRange.contains(httpResponse.statusCode) {
            return
        }
        if httpResponse.statusCode == FeedbackServiceConstants.rateLimitStatusCode {
            throw .rateLimited
        }
        throw .serverRejected(statusCode: httpResponse.statusCode)
    }

    private func makeRequest(
        for draft: FeedbackDraft,
        endpointURL: URL
    ) throws(FeedbackSubmissionError) -> URLRequest {
        let wirePayload = makeWirePayload(from: draft)
        let encodedBody: Data
        do {
            encodedBody = try JSONEncoder().encode(wirePayload)
        } catch {
            throw .networkUnavailable
        }

        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.timeoutInterval = FeedbackServiceConstants.requestTimeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(
            FeedbackServiceConstants.appClientHeaderValue,
            forHTTPHeaderField: FeedbackServiceConstants.appClientHeaderName
        )
        request.httpBody = encodedBody
        return request
    }

    private func makeWirePayload(from draft: FeedbackDraft) -> FeedbackWirePayload {
        let trimmedMessage = draft.message.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedContact = String(
            draft.contact
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(FeedbackLimits.maxContactLength)
        )
        let wireScreenshot = draft.screenshot.map { screenshot in
            FeedbackWireScreenshot(
                filename: screenshot.filename,
                mimeType: screenshot.mimeType,
                base64Data: screenshot.data.base64EncodedString()
            )
        }

        return FeedbackWirePayload(
            category: draft.category.rawValue,
            message: trimmedMessage,
            contact: trimmedContact,
            diagnostics: draft.includeDiagnostics ? draft.diagnostics : nil,
            screenshot: wireScreenshot
        )
    }

    private static func resolveEndpointURL(from bundle: Bundle) -> URL? {
        if let raw = bundle.object(forInfoDictionaryKey: FeedbackServiceConstants.infoPlistEndpointKey) as? String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, let parsed = URL(string: trimmed) {
                return parsed
            }
        }
        return URL(string: FeedbackServiceConstants.defaultEndpointString)
    }
}
