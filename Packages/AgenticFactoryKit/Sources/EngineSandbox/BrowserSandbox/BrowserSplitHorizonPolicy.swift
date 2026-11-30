// ABOUTME: EngineSandbox/BrowserSandbox/BrowserSplitHorizonPolicy.swift
// ROLE: Политика сетевой изоляции Split-Horizon (External Web vs Local Dev Preview), генератор WKContentRuleList, SSRF-фильтр и детектор Handoff.
// BOUNDARIES: nonisolated; запрещены импорты AppKit/SwiftUI, хранение состояния сессий и выполнение JavaScript.
// CONTEXT: Предоставляет правила фильтрации URL и контента для HardenedWebViewSessionController, Delegates и BrowserSessionRegistry.

package import Domain
package import Foundation
internal import WebKit
import Network

/// Детерминированный движок политик безопасности `Hardened WKWebView`: URL-схемы, `Split-Horizon` правила
/// `WKContentRuleList`, привязка `ProxyConfiguration` и детекция чувствительных страниц.
package enum BrowserSplitHorizonPolicy: Sendable {
    private enum PolicyTokens {
        static let triggerKey = "trigger"
        static let urlFilterKey = "url-filter"
        static let actionKey = "action"
        static let typeKey = "type"
        static let blockAction = "block"
        static let ignorePreviousRulesAction = "ignore-previous-rules"
        static let matchAllPattern = ".*"
        static let aboutBlankPattern = "^about:blank$"
        static let emptyJSONArray = "[]"
        static let localLoopbackIPv4Prefix = "^http://127\\.0\\.0\\.1:"
        static let localLocalhostPrefix = "^http://localhost:"
        static let localURLTailPattern = "([/?#].*)?$"
        static let schemeSeparator = "://"
        static let portSeparator = ":"
        static let ipv6OpenBracket = "["
        static let ipv6CloseBracket = "]"
        static let lineSeparator = "\n"

        static let externalBlockedPatterns: [String] = [
            "^https?://localhost([:/?#].*)?$",
            "^https?://[^/?#]+\\.localhost([:/?#].*)?$",
            "^https?://127\\.[0-9]+\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://0\\.[0-9]+\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://\\[::1\\]([:/?#].*)?$",
            "^https?://[^/?#]+\\.local([:/?#].*)?$",
            "^https?://10\\.[0-9]+\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://192\\.168\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://169\\.254\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://172\\.1[6-9]\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://172\\.2[0-9]\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://172\\.3[0-1]\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://100\\.6[4-9]\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://100\\.[7-9][0-9]\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://100\\.1[0-1][0-9]\\.[0-9]+\\.[0-9]+([:/?#].*)?$",
            "^https?://100\\.12[0-7]\\.[0-9]+\\.[0-9]+([:/?#].*)?$"
        ]

        static let ruleListCompileFailurePrefix = "WebKit failed to compile WKContentRuleList for identifier '"
        static let malformedHostPrefix = "Malformed URL missing valid host: '"
        static let emptyNormalizedHostPrefix = "Normalized host is empty for URL '"
        static let invalidPortPrefix = "Invalid TCP port '"
        static let invalidPortInfix = "' in URL '"
        static let messageQuotedSuffix = "'."
    }

    // MARK: - Идентификаторы и JSON-правила WKContentRuleList

    /// Возвращает стабильный идентификатор списка правил `WKContentRuleList` для выбранного сетевого горизонта.
    package static func contentRuleListIdentifier(for mode: BrowserNetworkHorizonMode) -> String {
        switch mode {
        case .externalWeb:
            SandboxTokens.browserExternalWebContentRuleListID
        case let .localDevPreview(port):
            "\(SandboxTokens.browserLocalPreviewContentRuleListIDPrefix)\(port)"
        }
    }

    /// Генерирует JSON-спецификацию правил `WKContentRuleList`, совместимую с DFA-компилятором WebKit.
    package static func encodedContentRuleListJSON(for mode: BrowserNetworkHorizonMode) -> String {
        let rules: [[String: [String: String]]] = switch mode {
        case .externalWeb:
            PolicyTokens.externalBlockedPatterns.map { pattern in
                [
                    PolicyTokens.triggerKey: [PolicyTokens.urlFilterKey: pattern],
                    PolicyTokens.actionKey: [PolicyTokens.typeKey: PolicyTokens.blockAction]
                ]
            }

        case let .localDevPreview(port):
            [
                [
                    PolicyTokens.triggerKey: [PolicyTokens.urlFilterKey: PolicyTokens.matchAllPattern],
                    PolicyTokens.actionKey: [PolicyTokens.typeKey: PolicyTokens.blockAction]
                ],
                [
                    PolicyTokens.triggerKey: [
                        PolicyTokens.urlFilterKey: "\(PolicyTokens.localLoopbackIPv4Prefix)\(port)\(PolicyTokens.localURLTailPattern)"
                    ],
                    PolicyTokens.actionKey: [PolicyTokens.typeKey: PolicyTokens.ignorePreviousRulesAction]
                ],
                [
                    PolicyTokens.triggerKey: [
                        PolicyTokens.urlFilterKey: "\(PolicyTokens.localLocalhostPrefix)\(port)\(PolicyTokens.localURLTailPattern)"
                    ],
                    PolicyTokens.actionKey: [PolicyTokens.typeKey: PolicyTokens.ignorePreviousRulesAction]
                ],
                [
                    PolicyTokens.triggerKey: [PolicyTokens.urlFilterKey: PolicyTokens.aboutBlankPattern],
                    PolicyTokens.actionKey: [PolicyTokens.typeKey: PolicyTokens.ignorePreviousRulesAction]
                ]
            ]
        }

        guard let data = try? JSONSerialization.data(withJSONObject: rules, options: [.sortedKeys]),
              let jsonString = String(data: data, encoding: .utf8) else {
            return PolicyTokens.emptyJSONArray
        }
        return jsonString
    }

    // MARK: - Компиляция WKContentRuleList и привязка ProxyConfiguration на @MainActor

    @MainActor
    static func compileContentRuleList(
        for mode: BrowserNetworkHorizonMode,
        in store: WKContentRuleListStore? = nil
    ) async throws -> WKContentRuleList {
        let resolvedStore: WKContentRuleListStore = store ?? .default()
        let identifier = contentRuleListIdentifier(for: mode)
        let encodedJSON = encodedContentRuleListJSON(for: mode)
        guard let compiledList = try await resolvedStore.compileContentRuleList(
            forIdentifier: identifier,
            encodedContentRuleList: encodedJSON
        ) else {
            throw BrowserSandboxError.navigationFailed(
                "\(PolicyTokens.ruleListCompileFailurePrefix)\(identifier)\(PolicyTokens.messageQuotedSuffix)"
            )
        }
        return compiledList
    }

    @MainActor
    static func applyProxyPolicy(
        mode: BrowserNetworkHorizonMode,
        proxyEndpoint: SandboxEgressProxyEndpoint?,
        to dataStore: WKWebsiteDataStore
    ) {
        switch mode {
        case .externalWeb:
            guard let proxyEndpoint,
                  let nwPort = NWEndpoint.Port(rawValue: proxyEndpoint.port) else {
                // Fail-closed: при отсутствии валидного прокси направляем трафик на закрытый loopback-порт вместо прямого выхода.
                if let closedPort = NWEndpoint.Port(rawValue: 1) {
                    let closedEndpoint = NWEndpoint.hostPort(
                        host: NWEndpoint.Host(SandboxEgressProxyEndpoint.defaultLoopbackHost),
                        port: closedPort
                    )
                    var closedConfig = ProxyConfiguration(httpCONNECTProxy: closedEndpoint)
                    closedConfig.allowFailover = false
                    dataStore.proxyConfigurations = [closedConfig]
                } else {
                    dataStore.proxyConfigurations = []
                }
                return
            }
            let connectEndpoint = NWEndpoint.hostPort(
                host: NWEndpoint.Host(proxyEndpoint.host),
                port: nwPort
            )
            var proxyConfiguration = ProxyConfiguration(httpCONNECTProxy: connectEndpoint)
            proxyConfiguration.allowFailover = false
            proxyConfiguration.applyCredential(
                username: proxyEndpoint.authUsername,
                password: proxyEndpoint.authToken
            )
            dataStore.proxyConfigurations = [proxyConfiguration]

        case .localDevPreview:
            dataStore.proxyConfigurations = []
        }
    }

    // MARK: - Детерминированная валидация URL, схем и Split-Horizon границ

    /// Проверяет допустимость схемы (`https`, `http`, `about:blank`), соответствие `Split-Horizon` и
    /// `ProjectSecurityPolicy` (blocklist / allowlist).
    package static func validateNavigationURL(
        _ url: URL,
        horizonMode: BrowserNetworkHorizonMode,
        securityPolicy: ProjectSecurityPolicy
    ) -> Result<URL, BrowserSandboxError> {
        let baseResult = validateNavigationURL(url, horizonMode: horizonMode)
        guard case .success = baseResult,
              case .externalWeb = horizonMode,
              let host = url.host,
              !host.isEmpty else {
            return baseResult
        }
        let normalizedHost = SandboxEgressProxyService.normalizeDomain(host)
        if matchesAnyDomainPattern(securityPolicy.browserBlockedDomains, candidate: normalizedHost) {
            return .failure(.navigationFailed("Navigation blocked by project browser blocklist: '\(normalizedHost)'."))
        }
        if !securityPolicy.browserAllowedDomains.isEmpty,
           !matchesAnyDomainPattern(securityPolicy.browserAllowedDomains, candidate: normalizedHost) {
            return .failure(.navigationFailed("Navigation blocked: '\(normalizedHost)' is not in browser allowlist."))
        }
        return .success(url)
    }

    private static func matchesAnyDomainPattern(_ patterns: [String], candidate: String) -> Bool {
        patterns.contains { rawPattern in
            let pattern = LocalPermissionTokens.normalizeDomain(rawPattern)
            guard !pattern.isEmpty else { return false }
            if pattern == candidate {
                return true
            }
            if pattern.hasPrefix("*.") {
                let suffix = String(pattern.dropFirst(1))
                return candidate.hasSuffix(suffix) && candidate.count > suffix.count
            }
            return false
        }
    }

    /// Проверяет допустимость схемы (`https`, `http`, `about:blank`) и соответствие целевого хоста/порта активному
    /// режиму `Split-Horizon`.
    package static func validateNavigationURL(
        _ url: URL,
        horizonMode: BrowserNetworkHorizonMode
    ) -> Result<URL, BrowserSandboxError> {
        let rawAbsolute = url.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
        if rawAbsolute.lowercased() == SandboxTokens.browserAboutBlankURLString {
            return .success(url)
        }

        let scheme = (url.scheme ?? SandboxTokens.emptyEnvironmentValue).lowercased()
        guard SandboxTokens.browserAllowedNetworkSchemes.contains(scheme) else {
            let reportedScheme = scheme.isEmpty ? rawAbsolute : scheme
            return .failure(.blockedScheme(reportedScheme))
        }

        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let rawHost = components.host,
              !rawHost.isEmpty else {
            return .failure(
                .navigationFailed(
                    "\(PolicyTokens.malformedHostPrefix)\(rawAbsolute)\(PolicyTokens.messageQuotedSuffix)"
                )
            )
        }

        let normalizedHost = SandboxEgressProxyService.normalizeDomain(rawHost)
        guard !normalizedHost.isEmpty else {
            return .failure(
                .navigationFailed(
                    "\(PolicyTokens.emptyNormalizedHostPrefix)\(rawAbsolute)\(PolicyTokens.messageQuotedSuffix)"
                )
            )
        }

        let resolvedPort: UInt16
        switch resolveValidatedPort(from: components, scheme: scheme, rawAbsolute: rawAbsolute) {
        case let .success(port):
            resolvedPort = port
        case let .failure(error):
            return .failure(error)
        }

        let originLabel = canonicalOrigin(for: url) ?? "\(scheme)\(PolicyTokens.schemeSeparator)\(normalizedHost)"
        return validateHostForHorizonMode(
            url: url,
            scheme: scheme,
            normalizedHost: normalizedHost,
            port: resolvedPort,
            originLabel: originLabel,
            horizonMode: horizonMode
        )
    }

    private static func resolveValidatedPort(
        from components: URLComponents,
        scheme: String,
        rawAbsolute: String
    ) -> Result<UInt16, BrowserSandboxError> {
        if let explicitPort = components.port {
            guard let validPort = UInt16(exactly: explicitPort), validPort > 0 else {
                return .failure(
                    .navigationFailed(
                        "\(PolicyTokens.invalidPortPrefix)\(explicitPort)\(PolicyTokens.invalidPortInfix)\(rawAbsolute)\(PolicyTokens.messageQuotedSuffix)"
                    )
                )
            }
            return .success(validPort)
        }
        let defaultPort = (scheme == SandboxTokens.browserSchemeHTTPS)
            ? SandboxTokens.browserDefaultHTTPSPort
            : SandboxTokens.browserDefaultHTTPPort
        return .success(defaultPort)
    }

    private static func validateHostForHorizonMode(
        url: URL,
        scheme: String,
        normalizedHost: String,
        port: UInt16,
        originLabel: String,
        horizonMode: BrowserNetworkHorizonMode
    ) -> Result<URL, BrowserSandboxError> {
        switch horizonMode {
        case .externalWeb:
            if isLocalOrBonjourHostname(normalizedHost) {
                return .failure(.blockedHorizonOrigin(originLabel))
            }
            do {
                try PrivateIPRangeGuard.validateIPAddress(
                    normalizedHost,
                    host: normalizedHost,
                    port: port,
                    allowedLoopbackPorts: []
                )
            } catch let guardError {
                switch guardError {
                case .blockedIPAddress:
                    return .failure(.blockedHorizonOrigin(originLabel))
                case .unparseableIPAddress, .emptyHost, .invalidPort, .dnsResolutionFailed:
                    break
                }
            }
            return .success(url)

        case let .localDevPreview(allowedPort):
            guard allowedPort > 0,
                  scheme == SandboxTokens.browserSchemeHTTP,
                  normalizedHost == SandboxTokens.loopbackIPv4Address || normalizedHost == SandboxTokens
                      .browserLocalhostName,
                  port == allowedPort else {
                return .failure(.blockedHorizonOrigin(originLabel))
            }
            return .success(url)
        }
    }

    /// Вычисляет канонический `origin` (`scheme://host` или `scheme://host:port`) для записи в
    /// `BrowserHostFactsSnapshot`.
    package static func canonicalOrigin(for url: URL) -> String? {
        let rawAbsolute = url.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if rawAbsolute == SandboxTokens.browserAboutBlankURLString {
            return nil
        }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let scheme = components.scheme?.lowercased(),
              SandboxTokens.browserAllowedNetworkSchemes.contains(scheme),
              let rawHost = components.host,
              !rawHost.isEmpty else {
            return nil
        }
        let normalizedHost = SandboxEgressProxyService.normalizeDomain(rawHost)
        guard !normalizedHost.isEmpty else { return nil }
        let formattedHost = normalizedHost.contains(PolicyTokens.portSeparator)
            ? "\(PolicyTokens.ipv6OpenBracket)\(normalizedHost)\(PolicyTokens.ipv6CloseBracket)"
            : normalizedHost

        let defaultPort = (scheme == SandboxTokens.browserSchemeHTTPS)
            ? Int(SandboxTokens.browserDefaultHTTPSPort)
            : Int(SandboxTokens.browserDefaultHTTPPort)
        if let port = components.port, port != defaultPort {
            return "\(scheme)\(PolicyTokens.schemeSeparator)\(formattedHost)\(PolicyTokens.portSeparator)\(port)"
        }
        return "\(scheme)\(PolicyTokens.schemeSeparator)\(formattedHost)"
    }

    // MARK: - Детекция чувствительных сценариев Human Handoff и маркеров Prompt Injection

    /// Проверяет URL, заголовок и видимый текст страницы на признаки CAPTCHA/anti-bot, платёжного шлюза или
    /// SSO/OAuth/2FA входа.
    package static func detectHumanHandoff(
        url: URL,
        pageTitle: String,
        visibleTextSnippet: String
    ) -> BrowserHumanHandoffState? {
        let lowerURL = url.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard lowerURL != SandboxTokens.browserAboutBlankURLString else {
            return nil
        }

        let origin = canonicalOrigin(for: url) ?? url.absoluteString
        let combinedSurface = "\(pageTitle.lowercased())\(PolicyTokens.lineSeparator)\(visibleTextSnippet.lowercased())"

        if let signal = firstMatchingSignal(
            inURL: lowerURL,
            urlSignals: SandboxTokens.browserAntiBotHostAndPathSignals,
            inContent: combinedSurface,
            contentSignals: SandboxTokens.browserAntiBotContentSignals
        ) {
            return BrowserHumanHandoffState(
                reason: .botDetectionOrCaptcha,
                origin: origin,
                detectedSignal: signal
            )
        }

        if let signal = firstMatchingSignal(
            inURL: lowerURL,
            urlSignals: SandboxTokens.browserPaymentHostAndPathSignals,
            inContent: combinedSurface,
            contentSignals: SandboxTokens.browserPaymentContentSignals
        ) {
            return BrowserHumanHandoffState(
                reason: .sensitiveFinancialOrPayment,
                origin: origin,
                detectedSignal: signal
            )
        }

        if let signal = firstMatchingSignal(
            inURL: lowerURL,
            urlSignals: SandboxTokens.browserSSOHostAndPathSignals,
            inContent: combinedSurface,
            contentSignals: SandboxTokens.browserSSOContentSignals
        ) {
            return BrowserHumanHandoffState(
                reason: .authenticationOrSSO,
                origin: origin,
                detectedSignal: signal
            )
        }

        return nil
    }

    /// Возвращает упорядоченный список обнаруженных маркеров `Indirect Prompt Injection`.
    package static func detectPromptInjectionSignals(in segments: [String]) -> [String] {
        let combined = segments.joined(separator: PolicyTokens.lineSeparator).lowercased()
        guard !combined.isEmpty else { return [] }
        return SandboxTokens.browserPromptInjectionMarkers.filter { marker in
            combined.contains(marker)
        }
    }

    private static func isLocalOrBonjourHostname(_ normalizedHost: String) -> Bool {
        normalizedHost == SandboxTokens.browserLocalhostName
            || normalizedHost.hasSuffix(SandboxTokens.browserLocalhostSubdomainSuffix)
            || normalizedHost.hasSuffix(SandboxTokens.browserBonjourDomainSuffix)
            || normalizedHost == SandboxTokens.browserUnspecifiedIPv4Address
            || normalizedHost == SandboxTokens.browserLoopbackIPv6Address
    }

    private static func firstMatchingSignal(
        inURL lowerURL: String,
        urlSignals: [String],
        inContent lowerContent: String,
        contentSignals: [String]
    ) -> String? {
        if let urlMatch = urlSignals.first(where: { lowerURL.contains($0) }) {
            return urlMatch
        }
        if let contentMatch = contentSignals.first(where: { lowerContent.contains($0) }) {
            return contentMatch
        }
        return nil
    }
}
