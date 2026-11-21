// ABOUTME: Domain/Entities/BrowserSandboxEntities.swift
// ROLE: Доменные сущности браузерной песочницы: сетевые горизонты, действия [ref=N], слепки DOM и факты хоста.
// BOUNDARIES: Запрещены import WebKit, NSView/WKWebView и сетевые сокеты прокси.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

// MARK: - Синтаксические токены браузерных конвертов

/// Непереводимые теги и ключи детерминированных конвертов `<untrusted_web_content>` и `<browser_host_facts>`.
package enum BrowserEnvelopeSyntaxTokens: Sendable {
    package static let untrustedOpenTag = "<untrusted_web_content>"
    package static let untrustedCloseTag = "</untrusted_web_content>"
    package static let hostFactsOpenTag = "<browser_host_facts>"
    package static let hostFactsCloseTag = "</browser_host_facts>"
    package static let sanitizedAngleOpen = "‹"
    package static let sanitizedAngleClose = "›"
    package static let externalWebLabel = "external_web"
    package static let localDevPreviewModeValue = "local_dev_preview"
    package static let localDevPreviewPrefix = "local_dev_preview:"
    package static let noneLiteral = "none"
    package static let listSeparator = ", "
}

// MARK: - Сетевой горизонт браузерной сессии

/// Взаимоисключающий сетевой режим браузера (Split-Horizon).
package enum BrowserNetworkHorizonMode: Sendable, Codable, Equatable, Hashable {
    case externalWeb
    case localDevPreview(port: UInt16)

    /// Детерминированное строковое представление горизонта для логов и фактов хоста.
    package var canonicalIdentifier: String {
        switch self {
        case .externalWeb:
            BrowserEnvelopeSyntaxTokens.externalWebLabel
        case let .localDevPreview(port):
            "\(BrowserEnvelopeSyntaxTokens.localDevPreviewPrefix)\(port)"
        }
    }

    package var localPreviewPort: UInt16? {
        if case let .localDevPreview(port) = self {
            return port
        }
        return nil
    }
}

// MARK: - Детерминированные действия агента по [ref=N] индексам

/// Допустимые атомарные действия браузерного саб-агента `[SA-4]`.
package enum BrowserActionKind: String, Sendable, Codable, Equatable, Hashable, CaseIterable {
    case click
    case fill
    case select
    case scroll
}

/// Запрос на выполнение детерминированного действия над интерактивным элементом `[ref=N]`.
package struct BrowserActionRequest: Sendable, Codable, Equatable, Hashable {
    package let kind: BrowserActionKind
    package let refIndex: Int?
    package let value: String?
    package let scrollDeltaY: Int?

    package init(
        kind: BrowserActionKind,
        refIndex: Int? = nil,
        value: String? = nil,
        scrollDeltaY: Int? = nil
    ) {
        self.kind = kind
        self.refIndex = refIndex
        self.value = value
        self.scrollDeltaY = scrollDeltaY
    }

    // periphery:ignore
    package static func click(refIndex: Int) -> Self {
        Self(kind: .click, refIndex: refIndex)
    }

    // periphery:ignore
    package static func fill(refIndex: Int, value: String) -> Self {
        Self(kind: .fill, refIndex: refIndex, value: value)
    }

    // periphery:ignore
    package static func select(refIndex: Int, value: String) -> Self {
        Self(kind: .select, refIndex: refIndex, value: value)
    }

    // periphery:ignore
    package static func scroll(deltaY: Int, refIndex: Int? = nil) -> Self {
        Self(kind: .scroll, refIndex: refIndex, scrollDeltaY: deltaY)
    }
}

/// Подтверждённый результат выполнения `BrowserActionRequest`.
package struct BrowserActionExecutionResult: Sendable, Codable, Equatable, Hashable {
    package let action: BrowserActionKind
    package let refIndex: Int?
    package let appliedSummary: String
    package let resultingURL: String?
    package let resultingTitle: String?

    package init(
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

// MARK: - Слепок интерактивного DOM и <untrusted_web_content>

/// Компактный дескриптор видимого интерактивного элемента страницы с номером `[ref=N]`.
package struct BrowserDOMElementRef: Sendable, Codable, Equatable, Hashable, Identifiable {
    package let refIndex: Int
    package let role: String
    package let label: String
    package let tagName: String
    package let valuePreview: String?
    package let isDisabled: Bool

    package var id: Int {
        refIndex
    }

    package init(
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

    /// Форматирует строку `[ref=N] <role> "<label>"` с экранированием управляющих тегов.
    package func formattedReferenceLine() -> String {
        let safeRole = BrowserDOMSnapshot.neutralizeEnvelopeBreakout(role)
        let safeLabel = BrowserDOMSnapshot.neutralizeEnvelopeBreakout(label)
        var parts = ["[ref=\(refIndex)] \(safeRole) \"\(safeLabel)\""]
        if let valuePreview, !valuePreview.isEmpty {
            parts.append("value=\"\(BrowserDOMSnapshot.neutralizeEnvelopeBreakout(valuePreview))\"")
        }
        if isDisabled {
            parts.append("[disabled]")
        }
        return parts.joined(separator: " ")
    }
}

/// Санитизированный слепок веб-страницы без скрытых узлов, скриптов и комментариев.
package struct BrowserDOMSnapshot: Sendable, Codable, Equatable, Hashable {
    package let url: String
    package let title: String
    package let horizonMode: BrowserNetworkHorizonMode
    package let interactiveElements: [BrowserDOMElementRef]
    package let visibleTextExcerpt: String
    package let detectedInjectionSignals: [String]

    package init(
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

    /// Оборачивает недоверенный контент страницы в `<untrusted_web_content>...</untrusted_web_content>`.
    package func formattedUntrustedEnvelope() -> String {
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

    package static func neutralizeEnvelopeBreakout(_ rawText: String) -> String {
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

// MARK: - Верифицируемый хостом реестр фактов <browser_host_facts>

/// Неподделываемый слепок телеметрии хоста о реальных переходах, блокировках и артефактах сессии.
package struct BrowserHostFactsSnapshot: Sendable, Codable, Equatable, Hashable {
    package let horizonMode: BrowserNetworkHorizonMode
    package let currentURL: String?
    package let currentOrigin: String?
    package let visitedOrigins: [String]
    package let blockedOrigins: [String]
    package let latestScreenshotArtifactPath: String?
    package let quarantinedDownloadPaths: [String]
    package let detectedInjectionSignals: [String]
    package let pendingHandoff: BrowserHumanHandoffState?

    package init(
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

    /// Форматирует блок `<browser_host_facts>...</browser_host_facts>`.
    package func formattedHostFactsBlock() -> String {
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
        values.isEmpty ? BrowserEnvelopeSyntaxTokens.noneLiteral : values
            .joined(separator: BrowserEnvelopeSyntaxTokens.listSeparator)
    }
}
