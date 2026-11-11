//
//  BrowserSandboxModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели и протоколы песочницы браузера Hardened WKWebView: Split-Horizon изоляция, детерминированные [ref=N] действия, <untrusted_web_content> и host-verified <browser_host_facts> без зависимости от WebKit (AC-1 .. AC-8 / Pure Foundation / Sendable)
//

import Foundation

/// Непереводимые теги и ключи детерминированных конвертов `<untrusted_web_content>` и `<browser_host_facts>` (`AC-4`, `AC-6`).
nonisolated public enum BrowserEnvelopeSyntaxTokens: Sendable {
    public static let untrustedOpenTag = "<untrusted_web_content>"
    public static let untrustedCloseTag = "</untrusted_web_content>"
    public static let hostFactsOpenTag = "<browser_host_facts>"
    public static let hostFactsCloseTag = "</browser_host_facts>"
    public static let sanitizedAngleOpen = "‹"
    public static let sanitizedAngleClose = "›"
    public static let externalWebLabel = "external_web"
    public static let localDevPreviewModeValue = "local_dev_preview"
    public static let localDevPreviewPrefix = "local_dev_preview:"
    public static let noneLiteral = "none"
    public static let listSeparator = ", "
}

// MARK: - Сетевой горизонт браузерной сессии (AC-3: Split-Horizon)

/// Взаимоисключающий сетевой режим браузера (`External Web` через `SandboxEgressProxyService` против однопортового `Local Dev Preview` — `AC-3`).
nonisolated public enum BrowserNetworkHorizonMode: Sendable, Codable, Equatable, Hashable {
    case externalWeb
    case localDevPreview(port: UInt16)

    /// Детерминированное строковое представление горизонта для логов и `<browser_host_facts>`.
    public var canonicalIdentifier: String {
        switch self {
        case .externalWeb: BrowserEnvelopeSyntaxTokens.externalWebLabel
        case let .localDevPreview(port): "\(BrowserEnvelopeSyntaxTokens.localDevPreviewPrefix)\(port)"
        }
    }

    public var localPreviewPort: UInt16? {
        if case let .localDevPreview(port) = self { return port }
        return nil
    }
}

// MARK: - Детерминированные действия агента по [ref=N] индексам (AC-4)

/// Допустимые атомарные действия браузерного саб-агента `[SA-4]` внутри изолированного `WKContentWorld` (`AC-4`).
nonisolated public enum BrowserActionKind: String, Sendable, Codable, Equatable, Hashable, CaseIterable {
    case click
    case fill
    case select
    case scroll
}

/// Запрос на выполнение детерминированного действия над интерактивным элементом `[ref=N]` или окном прокрутки (`AC-4`).
nonisolated public struct BrowserActionRequest: Sendable, Codable, Equatable, Hashable {
    public let kind: BrowserActionKind
    public let refIndex: Int?
    public let value: String?
    public let scrollDeltaY: Int?

    public init(kind: BrowserActionKind, refIndex: Int? = nil, value: String? = nil, scrollDeltaY: Int? = nil) {
        self.kind = kind
        self.refIndex = refIndex
        self.value = value
        self.scrollDeltaY = scrollDeltaY
    }

    public static func click(refIndex: Int) -> Self { Self(kind: .click, refIndex: refIndex) }
    public static func fill(refIndex: Int, value: String) -> Self { Self(kind: .fill, refIndex: refIndex, value: value) }
    public static func select(refIndex: Int, value: String) -> Self { Self(kind: .select, refIndex: refIndex, value: value) }
    public static func scroll(deltaY: Int, refIndex: Int? = nil) -> Self { Self(kind: .scroll, refIndex: refIndex, scrollDeltaY: deltaY) }
}

/// Подтверждённый результат выполнения `BrowserActionRequest` в изолированном мире контента (`AC-4`).
nonisolated public struct BrowserActionExecutionResult: Sendable, Codable, Equatable, Hashable {
    public let action: BrowserActionKind
    public let refIndex: Int?
    public let appliedSummary: String
    public let resultingURL: String?
    public let resultingTitle: String?

    public init(
        action: BrowserActionKind,
        refIndex: Int? = nil,
        appliedSummary: String,
        resultingURL: String? = nil,
        resultingTitle: String? = nil
    ) {
        self.action = action
        self.refIndex = refIndex
        self.appliedSummary = appliedSummary
        self.resultingURL = resultingURL
        self.resultingTitle = resultingTitle
    }
}

// MARK: - Очищенный слепок интерактивного DOM и <untrusted_web_content> (AC-4)

/// Компактный дескриптор видимого интерактивного элемента страницы с номером `[ref=N]` (`AC-4`).
nonisolated public struct BrowserDOMElementRef: Sendable, Codable, Equatable, Hashable, Identifiable {
    public let refIndex: Int
    public let role: String
    public let label: String
    public let tagName: String
    public let valuePreview: String?
    public let isDisabled: Bool

    public var id: Int { refIndex }

    public init(
        refIndex: Int,
        role: String,
        label: String,
        tagName: String,
        valuePreview: String? = nil,
        isDisabled: Bool = false
    ) {
        self.refIndex = refIndex
        self.role = role
        self.label = label
        self.tagName = tagName
        self.valuePreview = valuePreview
        self.isDisabled = isDisabled
    }

    /// Форматирует строку `[ref=N] <role> "<label>"` с экранированием управляющих тегов конверта.
    public func formattedReferenceLine() -> String {
        let safeRole = BrowserDOMSnapshot.neutralizeEnvelopeBreakout(role)
        let safeLabel = BrowserDOMSnapshot.neutralizeEnvelopeBreakout(label)
        var parts: [String] = ["[ref=\(refIndex)] \(safeRole) \"\(safeLabel)\""]
        if let valuePreview, !valuePreview.isEmpty {
            parts.append("value=\"\(BrowserDOMSnapshot.neutralizeEnvelopeBreakout(valuePreview))\"")
        }
        if isDisabled { parts.append("[disabled]") }
        return parts.joined(separator: " ")
    }
}

/// Санитизированный слепок веб-страницы без скрытых узлов, скриптов и комментариев (`AC-4`).
nonisolated public struct BrowserDOMSnapshot: Sendable, Codable, Equatable, Hashable {
    public let url: String
    public let title: String
    public let horizonMode: BrowserNetworkHorizonMode
    public let interactiveElements: [BrowserDOMElementRef]
    public let visibleTextExcerpt: String
    public let detectedInjectionSignals: [String]

    public init(
        url: String,
        title: String,
        horizonMode: BrowserNetworkHorizonMode,
        interactiveElements: [BrowserDOMElementRef],
        visibleTextExcerpt: String,
        detectedInjectionSignals: [String] = []
    ) {
        self.url = url
        self.title = title
        self.horizonMode = horizonMode
        self.interactiveElements = interactiveElements
        self.visibleTextExcerpt = visibleTextExcerpt
        self.detectedInjectionSignals = detectedInjectionSignals
    }

    /// Оборачивает недоверенный контент страницы в `<untrusted_web_content>...</untrusted_web_content>` (`AC-4`, `OWASP ASI01`),
    /// нейтрализуя попытки веб-страницы закрыть конверт или подделать `<browser_host_facts>`.
    public func formattedUntrustedEnvelope() -> String {
        let elementsLines = interactiveElements.isEmpty
            ? BrowserEnvelopeSyntaxTokens.noneLiteral
            : interactiveElements.map { $0.formattedReferenceLine() }.joined(separator: "\n")
        let signalsLine = detectedInjectionSignals.isEmpty
            ? BrowserEnvelopeSyntaxTokens.noneLiteral
            : detectedInjectionSignals.joined(separator: BrowserEnvelopeSyntaxTokens.listSeparator)

        return [
            BrowserEnvelopeSyntaxTokens.untrustedOpenTag,
            "url: \(Self.neutralizeEnvelopeBreakout(url))",
            "title: \(Self.neutralizeEnvelopeBreakout(title))",
            "horizon: \(horizonMode.canonicalIdentifier)",
            "injection_signals: \(signalsLine)",
            "interactive_elements:",
            elementsLines,
            "visible_text:",
            Self.neutralizeEnvelopeBreakout(visibleTextExcerpt),
            BrowserEnvelopeSyntaxTokens.untrustedCloseTag
        ].joined(separator: "\n")
    }

    internal static func neutralizeEnvelopeBreakout(_ rawText: String) -> String {
        guard !rawText.isEmpty else { return "" }
        let guardedTags = [
            BrowserEnvelopeSyntaxTokens.untrustedOpenTag,
            BrowserEnvelopeSyntaxTokens.untrustedCloseTag,
            BrowserEnvelopeSyntaxTokens.hostFactsOpenTag,
            BrowserEnvelopeSyntaxTokens.hostFactsCloseTag
        ]
        var result = rawText
        for tag in guardedTags {
            let safeTag = tag
                .replacingOccurrences(of: "<", with: BrowserEnvelopeSyntaxTokens.sanitizedAngleOpen)
                .replacingOccurrences(of: ">", with: BrowserEnvelopeSyntaxTokens.sanitizedAngleClose)
            result = result.replacingOccurrences(of: tag, with: safeTag, options: [.caseInsensitive])
        }
        return result
    }
}

// MARK: - Причины и состояние передачи управления человеку (AC-7: Human Handoff)

/// Категория чувствительного веб-сценария, требующего паузы `[SA-4]` и ручного прохождения пользователем (`AC-7`).
nonisolated public enum BrowserHumanHandoffReason: String, Sendable, Codable, Equatable, Hashable, CaseIterable {
    case authenticationOrSSO
    case paymentRequired
    case antiBotChallenge
}

/// Неизменяемое описание активного запроса на ручной перехват браузера пользователем (`AC-7`).
nonisolated public struct BrowserHumanHandoffState: Sendable, Codable, Equatable, Hashable {
    public let reason: BrowserHumanHandoffReason
    public let origin: String
    public let url: String
    public let detectedSignal: String
    public let createdAt: Date

    public init(
        reason: BrowserHumanHandoffReason,
        origin: String,
        url: String,
        detectedSignal: String,
        createdAt: Date = Date()
    ) {
        self.reason = reason
        self.origin = origin
        self.url = url
        self.detectedSignal = detectedSignal
        self.createdAt = createdAt
    }
}

// MARK: - Верифицируемый хостом реестр фактов <browser_host_facts> (AC-6)

/// Неподделываемый слепок телеметрии хоста о реальных переходах, блокировках и артефактах браузерной сессии (`AC-6`).
nonisolated public struct BrowserHostFactsSnapshot: Sendable, Codable, Equatable, Hashable {
    public let horizonMode: BrowserNetworkHorizonMode
    public let currentURL: String?
    public let currentOrigin: String?
    public let visitedOrigins: [String]
    public let blockedOrigins: [String]
    public let latestScreenshotArtifactPath: String?
    public let quarantinedDownloadPaths: [String]
    public let detectedInjectionSignals: [String]
    public let pendingHandoff: BrowserHumanHandoffState?

    public init(
        horizonMode: BrowserNetworkHorizonMode = .externalWeb,
        currentURL: String? = nil,
        currentOrigin: String? = nil,
        visitedOrigins: [String] = [],
        blockedOrigins: [String] = [],
        latestScreenshotArtifactPath: String? = nil,
        quarantinedDownloadPaths: [String] = [],
        detectedInjectionSignals: [String] = [],
        pendingHandoff: BrowserHumanHandoffState? = nil
    ) {
        self.horizonMode = horizonMode
        self.currentURL = currentURL
        self.currentOrigin = currentOrigin
        self.visitedOrigins = visitedOrigins
        self.blockedOrigins = blockedOrigins
        self.latestScreenshotArtifactPath = latestScreenshotArtifactPath
        self.quarantinedDownloadPaths = quarantinedDownloadPaths
        self.detectedInjectionSignals = detectedInjectionSignals
        self.pendingHandoff = pendingHandoff
    }

    /// Детерминированно форматирует блок `<browser_host_facts>...</browser_host_facts>` для вывода каждого `browser_*` инструмента (`AC-6`).
    public func formattedHostFactsBlock() -> String {
        let handoffText = pendingHandoff.map {
            "\($0.reason.rawValue) (\($0.origin), signal: \($0.detectedSignal))"
        } ?? BrowserEnvelopeSyntaxTokens.noneLiteral

        return [
            BrowserEnvelopeSyntaxTokens.hostFactsOpenTag,
            "horizon_mode: \(horizonMode.canonicalIdentifier)",
            "current_url: \(currentURL ?? BrowserEnvelopeSyntaxTokens.noneLiteral)",
            "current_origin: \(currentOrigin ?? BrowserEnvelopeSyntaxTokens.noneLiteral)",
            "visited_origins: \(Self.formatList(visitedOrigins))",
            "blocked_origins: \(Self.formatList(blockedOrigins))",
            "latest_screenshot_artifact: \(latestScreenshotArtifactPath ?? BrowserEnvelopeSyntaxTokens.noneLiteral)",
            "quarantined_downloads: \(Self.formatList(quarantinedDownloadPaths))",
            "detected_injection_signals: \(Self.formatList(detectedInjectionSignals))",
            "pending_handoff: \(handoffText)",
            BrowserEnvelopeSyntaxTokens.hostFactsCloseTag
        ].joined(separator: "\n")
    }

    private static func formatList(_ values: [String]) -> String {
        values.isEmpty ? BrowserEnvelopeSyntaxTokens.noneLiteral : values.joined(separator: BrowserEnvelopeSyntaxTokens.listSeparator)
    }
}

// MARK: - Ошибки песочницы браузера и чистый доменный протокол сессии

/// Типизированные ошибки политик безопасности, карантина и handoff-гейтов браузера (`AC-2 .. AC-7`).
nonisolated public enum BrowserSandboxError: Error, LocalizedError, Sendable, Equatable {
    case blockedScheme(String)
    case blockedHorizonOrigin(String)
    case downloadExceedsSizeLimit(Int64)
    case invalidElementReference(Int)
    case navigationFailed(String)
    case humanHandoffRequired(BrowserHumanHandoffState)

    public var errorDescription: String? {
        switch self {
        case let .blockedScheme(scheme):
            "Navigation blocked: URL scheme '\(scheme)' is prohibited by Hardened Browser policy."
        case let .blockedHorizonOrigin(origin):
            "Navigation blocked: target '\(origin)' violates active Split-Horizon network policy."
        case let .downloadExceedsSizeLimit(byteCount):
            "Download cancelled: payload size (\(byteCount) bytes) exceeds the 10 MB quarantine limit."
        case let .invalidElementReference(refIndex):
            "Browser action failed: element [ref=\(refIndex)] does not exist or is no longer visible."
        case let .navigationFailed(reason):
            "Browser navigation failed: \(reason)"
        case let .humanHandoffRequired(handoff):
            "Human handoff required (\(handoff.reason.rawValue)) at '\(handoff.origin)' due to signal '\(handoff.detectedSignal)'."
        }
    }
}

/// Доменный контракт управления эфемерной сессией браузера без `import WebKit` (100% Pure Foundation в `Domain` — `AC-2 .. AC-8`).
@MainActor
public protocol HardenedWebViewSessionControlling: AnyObject, Sendable {
    var hostFacts: BrowserHostFactsSnapshot { get }
    var isInteractiveTakeoverEnabled: Bool { get }

    func navigate(to url: URL, horizonMode: BrowserNetworkHorizonMode?) async throws -> BrowserDOMSnapshot
    func loadHTMLString(_ html: String, baseURL: URL?) async throws -> BrowserDOMSnapshot
    func captureDOMSnapshot() async throws -> BrowserDOMSnapshot
    func performAction(_ request: BrowserActionRequest) async throws -> BrowserActionExecutionResult
    func captureScreenshotToArtifacts(sessionID: UUID) async throws -> AgentArtifactItem
    @discardableResult
    func stageUploadFiles(_ fileURLs: [URL]) throws -> [URL]
    func setHorizonMode(_ mode: BrowserNetworkHorizonMode) async throws
    func setInteractiveTakeoverEnabled(_ isEnabled: Bool)
    func clearPendingHandoff()
}

@MainActor
public extension HardenedWebViewSessionControlling {
    func navigate(to url: URL) async throws -> BrowserDOMSnapshot {
        try await navigate(to: url, horizonMode: nil)
    }

    func loadHTMLString(_ html: String) async throws -> BrowserDOMSnapshot {
        try await loadHTMLString(html, baseURL: nil)
    }
}
