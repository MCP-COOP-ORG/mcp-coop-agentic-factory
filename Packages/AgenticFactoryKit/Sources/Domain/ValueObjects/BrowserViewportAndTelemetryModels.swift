// ABOUTME: Domain/ValueObjects/BrowserViewportAndTelemetryModels.swift
// ROLE: Чистые значимые типы режимов взаимодействия, адаптивных вьюпортов, телеметрии страницы и токенов URL-политики браузера.
// BOUNDARIES: Запрещены import WebKit, SwiftUI и AppKit; только Foundation-совместимые Sendable-модели.
// CONTEXT: Доменная модель живого окна браузера для слоёв EngineSandbox, PresentationState и FeatureDiagnostics.

import Foundation

/// Единый источник истины (SSOT) для допустимых сетевых схем и loopback-токенов URL браузерной песочницы.
package enum BrowserURLPolicyTokens: Sendable {
    package static let schemeHTTP = "http"
    package static let schemeHTTPS = "https"
    package static let allowedNetworkSchemes: Set<String> = [schemeHTTPS, schemeHTTP]
    package static let localhostName = "localhost"
    package static let loopbackIPv4Address = SandboxEgressProxyEndpoint.defaultLoopbackHost
    package static let httpSchemePrefix = SandboxSecurityTokens.httpSchemePrefix
    package static let httpsSchemePrefix = SandboxSecurityTokens.httpsSchemePrefix
    package static let schemeSeparator = "://"
    package static let colonCharacter: Character = ":"
}

/// Режим взаимодействия пользователя с окном живого браузера песочницы.
package enum BrowserInteractionMode: String, CaseIterable, Sendable, Equatable, Hashable {
    /// Режим наблюдения: страница видна в реальном времени, клики пользователя заблокированы.
    case observe
    /// Интерактивный перехват: пользователь может кликать, скроллить и вводить данные на странице.
    case takeover
}

/// Пресет адаптивного размера вьюпорта в окне живого браузера.
package enum BrowserViewportPreset: String, CaseIterable, Sendable, Equatable, Hashable {
    private enum ViewportTokens {
        static let tabletWidth: Double = 768
        static let tabletHeight: Double = 1024
        static let mobileWidth: Double = 390
        static let mobileHeight: Double = 844
    }

    case desktop
    case tablet
    case mobile

    /// Целевая ширина рамки вьюпорта (`nil` означает заполнение всей доступной области).
    package var viewportWidth: Double? {
        switch self {
        case .desktop: nil
        case .tablet: ViewportTokens.tabletWidth
        case .mobile: ViewportTokens.mobileWidth
        }
    }

    /// Целевая высота рамки вьюпорта (`nil` означает заполнение всей доступной области).
    package var viewportHeight: Double? {
        switch self {
        case .desktop: nil
        case .tablet: ViewportTokens.tabletHeight
        case .mobile: ViewportTokens.mobileHeight
        }
    }
}

/// Реактивный слепок нативной телеметрии загружаемой страницы (без утечки WebKit).
package struct BrowserPageTelemetrySnapshot: Sendable, Equatable, Hashable {
    package let pageTitle: String?
    package let isLoading: Bool
    package let estimatedProgress: Double
    package let canGoBack: Bool
    package let canGoForward: Bool
    package let hasOnlySecureContent: Bool
    package let lastHTTPStatusCode: Int?
    package let lastLoadDurationMs: Int?

    package init(
        pageTitle: String? = nil,
        isLoading: Bool = false,
        estimatedProgress: Double = 0,
        canGoBack: Bool = false,
        canGoForward: Bool = false,
        hasOnlySecureContent: Bool = false,
        lastHTTPStatusCode: Int? = nil,
        lastLoadDurationMs: Int? = nil
    ) {
        self.pageTitle = pageTitle
        self.isLoading = isLoading
        self.estimatedProgress = estimatedProgress
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.hasOnlySecureContent = hasOnlySecureContent
        self.lastHTTPStatusCode = lastHTTPStatusCode
        self.lastLoadDurationMs = lastLoadDurationMs
    }
}
