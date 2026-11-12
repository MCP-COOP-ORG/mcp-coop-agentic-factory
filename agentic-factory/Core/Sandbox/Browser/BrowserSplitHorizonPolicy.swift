//
//  BrowserSplitHorizonPolicy.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Browser
//  Политика сетевой изоляции Split-Horizon (External Web через ProxyConfiguration против однопортового Local Dev Preview), генератор WKContentRuleList, валидатор схем/IP и детектор SSO/Payment/CAPTCHA handoff (AC-2, AC-3, AC-4, AC-7 / Sendable)
//

import Foundation
import Network
import WebKit

/// Детерминированный движок политик безопасности `Hardened WKWebView`: URL-схемы, `Split-Horizon` правила `WKContentRuleList`, привязка `ProxyConfiguration` и детекция чувствительных страниц (`AC-2`, `AC-3`, `AC-7`).
nonisolated public enum BrowserSplitHorizonPolicy: Sendable {
    // MARK: - Идентификаторы и JSON-правила WKContentRuleList (AC-3)

    /// Возвращает стабильный идентификатор списка правил `WKContentRuleList` для выбранного сетевого горизонта.
    public static func contentRuleListIdentifier(for mode: BrowserNetworkHorizonMode) -> String {
        switch mode {
        case .externalWeb:
            return SandboxTokens.browserExternalWebContentRuleListID
        case let .localDevPreview(port):
            return "\(SandboxTokens.browserLocalPreviewContentRuleListIDPrefix)\(port)"
        }
    }

    /// Генерирует JSON-спецификацию правил `WKContentRuleList` (совместимую с DFA-компилятором WebKit без оператора `|` и `\d`).
    /// - В `.externalWeb` блокирует все подресурсы и переходы к `localhost`, `127.0.0.0/8`, `0.0.0.0`, `[::1]`, `.local` и приватным подсетям RFC1918/CGNAT/link-local.
    /// - В `.localDevPreview(port:)` блокирует весь внешний трафик (`.*`), разрешая (`ignore-previous-rules`) строго `http://127.0.0.1:<port>`, `http://localhost:<port>` и `about:blank`.
    public static func encodedContentRuleListJSON(for mode: BrowserNetworkHorizonMode) -> String {
        let rules: [[String: [String: String]]]
        switch mode {
        case .externalWeb:
            let blockedPatterns: [String] = [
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
            rules = blockedPatterns.map { pattern in
                [
                    "trigger": ["url-filter": pattern],
                    "action": ["type": "block"]
                ]
            }

        case let .localDevPreview(port):
            rules = [
                [
                    "trigger": ["url-filter": ".*"],
                    "action": ["type": "block"]
                ],
                [
                    "trigger": ["url-filter": "^http://127\\.0\\.0\\.1:\(port)([/?#].*)?$"],
                    "action": ["type": "ignore-previous-rules"]
                ],
                [
                    "trigger": ["url-filter": "^http://localhost:\(port)([/?#].*)?$"],
                    "action": ["type": "ignore-previous-rules"]
                ],
                [
                    "trigger": ["url-filter": "^about:blank$"],
                    "action": ["type": "ignore-previous-rules"]
                ]
            ]
        }

        guard let data = try? JSONSerialization.data(withJSONObject: rules, options: [.sortedKeys]),
              let jsonString = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return jsonString
    }

    // MARK: - Компиляция WKContentRuleList и привязка ProxyConfiguration на @MainActor (AC-3)

    /// Компилирует `WKContentRuleList` для заданного режима `Split-Horizon` в системном хранилище WebKit.
    @MainActor
    public static func compileContentRuleList(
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
                "WebKit failed to compile WKContentRuleList for identifier '\(identifier)'."
            )
        }
        return compiledList
    }

    /// Применяет политику проксирования `Network.ProxyConfiguration` на эфемерном `WKWebsiteDataStore`.
    /// В режиме `.externalWeb` при наличии `SandboxEgressProxyEndpoint` принудительно маршрутизирует весь трафик через `HTTP CONNECT` прокси без права прямого фолбэка (`allowFailover = false`).
    @MainActor
    public static func applyProxyPolicy(
        mode: BrowserNetworkHorizonMode,
        proxyEndpoint: SandboxEgressProxyEndpoint?,
        to dataStore: WKWebsiteDataStore
    ) {
        switch mode {
        case .externalWeb:
            guard let proxyEndpoint,
                  let nwPort = NWEndpoint.Port(rawValue: proxyEndpoint.port) else {
                dataStore.proxyConfigurations = []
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

    // MARK: - Детерминированная валидация URL, схем и Split-Horizon границ (AC-2, AC-3)

    /// Проверяет допустимость схемы (`https`, `http`, `about:blank`) и соответствие целевого хоста/порта активному режиму `Split-Horizon`.
    public static func validateNavigationURL(
        _ url: URL,
        horizonMode: BrowserNetworkHorizonMode
    ) -> Result<URL, BrowserSandboxError> {
        let rawAbsolute = url.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
        if rawAbsolute.lowercased() == SandboxTokens.browserAboutBlankURLString {
            return .success(url)
        }

        let scheme = (url.scheme ?? "").lowercased()
        guard SandboxTokens.browserAllowedNetworkSchemes.contains(scheme) else {
            let reportedScheme = scheme.isEmpty ? rawAbsolute : scheme
            return .failure(.blockedScheme(reportedScheme))
        }

        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let rawHost = components.host,
              !rawHost.isEmpty else {
            return .failure(.navigationFailed("Malformed URL missing valid host: '\(rawAbsolute)'."))
        }

        let normalizedHost = SandboxEgressProxyService.normalizeDomain(rawHost)
        guard !normalizedHost.isEmpty else {
            return .failure(.navigationFailed("Normalized host is empty for URL '\(rawAbsolute)'."))
        }

        let resolvedPort: UInt16
        if let explicitPort = components.port {
            guard let validPort = UInt16(exactly: explicitPort), validPort > 0 else {
                return .failure(.navigationFailed("Invalid TCP port '\(explicitPort)' in URL '\(rawAbsolute)'."))
            }
            resolvedPort = validPort
        } else {
            resolvedPort = (scheme == SandboxTokens.browserSchemeHTTPS)
                ? SandboxTokens.browserDefaultHTTPSPort
                : SandboxTokens.browserDefaultHTTPPort
        }

        let originLabel = canonicalOrigin(for: url) ?? "\(scheme)://\(normalizedHost)"

        switch horizonMode {
        case .externalWeb:
            if isLocalOrBonjourHostname(normalizedHost) {
                return .failure(.blockedHorizonOrigin(originLabel))
            }
            // Если хост задан IPv4/IPv6-литералом, проверяем его через PrivateIPRangeGuard (блокирует 127.0.0.0/8, 10/8, 172.16/12, 192.168/16, 169.254/16, ::1, fc00::/7, fe80::/10).
            do {
                try PrivateIPRangeGuard.validateIPAddress(
                    normalizedHost,
                    host: normalizedHost,
                    port: resolvedPort,
                    allowedLoopbackPorts: []
                )
            } catch let guardError {
                switch guardError {
                case .blockedIPAddress:
                    return .failure(.blockedHorizonOrigin(originLabel))
                case .unparseableIPAddress, .emptyHost, .invalidPort, .dnsResolutionFailed:
                    // Обычное доменное имя не является IP-литералом; его пост-DNS проверка выполняется в SandboxEgressProxyService.
                    break
                }
            }
            return .success(url)

        case let .localDevPreview(allowedPort):
            guard allowedPort > 0,
                  scheme == SandboxTokens.browserSchemeHTTP,
                  (normalizedHost == SandboxTokens.loopbackIPv4Address || normalizedHost == SandboxTokens.browserLocalhostName),
                  resolvedPort == allowedPort else {
                return .failure(.blockedHorizonOrigin(originLabel))
            }
            return .success(url)
        }
    }

    /// Вычисляет канонический `origin` (`scheme://host` или `scheme://host:port`) для записи в `BrowserHostFactsSnapshot`.
    public static func canonicalOrigin(for url: URL) -> String? {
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
        let formattedHost = normalizedHost.contains(":") ? "[\(normalizedHost)]" : normalizedHost

        let defaultPort = (scheme == SandboxTokens.browserSchemeHTTPS)
            ? Int(SandboxTokens.browserDefaultHTTPSPort)
            : Int(SandboxTokens.browserDefaultHTTPPort)
        if let port = components.port, port != defaultPort {
            return "\(scheme)://\(formattedHost):\(port)"
        }
        return "\(scheme)://\(formattedHost)"
    }

    // MARK: - Детекция чувствительных сценариев Human Handoff и маркеров Prompt Injection (AC-4, AC-7)

    /// Проверяет URL, заголовок и видимый фрагмент страницы на признаки CAPTCHA/anti-bot, платёжного шлюза или SSO/OAuth/2FA входа (`AC-7`).
    public static func detectHumanHandoff(
        url: URL,
        pageTitle: String,
        visibleTextSnippet: String
    ) -> BrowserHumanHandoffState? {
        let lowerURL = url.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard lowerURL != SandboxTokens.browserAboutBlankURLString else {
            return nil
        }

        let origin = canonicalOrigin(for: url) ?? url.absoluteString
        let combinedSurface = "\(pageTitle.lowercased())\n\(visibleTextSnippet.lowercased())"

        if let signal = firstMatchingSignal(
            inURL: lowerURL,
            urlSignals: SandboxTokens.browserAntiBotHostAndPathSignals,
            inContent: combinedSurface,
            contentSignals: SandboxTokens.browserAntiBotContentSignals
        ) {
            return BrowserHumanHandoffState(
                reason: .antiBotChallenge,
                origin: origin,
                url: url.absoluteString,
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
                reason: .paymentRequired,
                origin: origin,
                url: url.absoluteString,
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
                url: url.absoluteString,
                detectedSignal: signal
            )
        }

        return nil
    }

    /// Возвращает упорядоченный список обнаруженных эвристических маркеров `Indirect Prompt Injection` (`AC-4`).
    public static func detectPromptInjectionSignals(in segments: [String]) -> [String] {
        let combined = segments.joined(separator: "\n").lowercased()
        guard !combined.isEmpty else { return [] }
        return SandboxTokens.browserPromptInjectionMarkers.filter { marker in
            combined.contains(marker)
        }
    }

    // MARK: - Приватные вспомогательные проверки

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
