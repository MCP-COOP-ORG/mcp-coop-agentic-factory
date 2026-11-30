// ABOUTME: EngineRuntime/MCP/MCPKeychainTokenStorage.swift
// ROLE: Хранилище OAuth 2.1 токенов поверх MCPKeychainStoring, LoopbackOnlyGuardURLProtocol и фабрика HTTPClientTransport.
// BOUNDARIES: Строгий internal import MCP; запрещены утечка типов SDK MCP в package-сигнатуры и прямая зависимость от SwiftUI.
// CONTEXT: Обеспечивает хранение токенов и безопасный loopback/egress-маршрутизируемый Streamable HTTP транспорт для MCPSessionPool.

package import Domain
internal import MCP
import EngineSandbox
import Foundation
import Network

package enum MCPKeychainTokenTokens: Sendable {
    package static let defaultTokenType = "Bearer"
    static let httpSchemeLower = "http"
    static let httpsSchemeLower = "https"
    static let loopbackRedirectBlockedReason =
        "Redirect or outbound request to non-loopback target blocked on loopback MCP transport."
}

/// Доменное представление сохранённого OAuth 2.1 токена (RFC 6749 JSON) без утечки типов SDK `MCP`.
package struct StoredOAuthTokenRecord: Codable, Sendable, Equatable, Hashable {
    package let accessToken: String
    package let tokenType: String
    package let expiresIn: Int?
    package let scope: String?
    package let refreshToken: String?

    private enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case scope
        case refreshToken = "refresh_token"
    }

    package init(
        accessToken: String,
        tokenType: String = MCPKeychainTokenTokens.defaultTokenType,
        expiresIn: Int? = nil,
        scope: String? = nil,
        refreshToken: String? = nil
    ) {
        self.accessToken = accessToken
        self.tokenType = tokenType
        self.expiresIn = expiresIn
        self.scope = scope
        self.refreshToken = refreshToken
    }
}

/// Адаптер хранения OAuth 2.1 токенов доступа в `MCPKeychainStoring` с полной изоляцией SDK `MCP`.
package final class MCPKeychainTokenStorage: Sendable {
    package let serverID: String
    private let keychain: any MCPKeychainStoring
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    package init(serverID: String, keychain: any MCPKeychainStoring) {
        self.serverID = serverID
        self.keychain = keychain
    }

    package func saveTokenRecord(_ record: StoredOAuthTokenRecord) {
        guard let data = try? encoder.encode(record),
              let json = String(data: data, encoding: .utf8) else { return }
        try? keychain.saveServerSecret(
            json,
            serverID: serverID,
            keyName: SandboxTokens.oauthAccessTokenSecretKey
        )
    }

    package func loadTokenRecord() -> StoredOAuthTokenRecord? {
        guard let json = try? keychain.loadServerSecret(
                  serverID: serverID,
                  keyName: SandboxTokens.oauthAccessTokenSecretKey
              ),
              let data = json.data(using: .utf8) else {
            return nil
        }
        return try? decoder.decode(StoredOAuthTokenRecord.self, from: data)
    }

    package var hasStoredToken: Bool {
        loadTokenRecord() != nil
    }

    package func clear() {
        try? keychain.deleteServerSecret(
            serverID: serverID,
            keyName: SandboxTokens.oauthAccessTokenSecretKey
        )
    }

    func saveSDKToken(_ token: OAuthAccessToken) {
        guard let data = try? encoder.encode(token),
              let json = String(data: data, encoding: .utf8) else { return }
        try? keychain.saveServerSecret(
            json,
            serverID: serverID,
            keyName: SandboxTokens.oauthAccessTokenSecretKey
        )
    }

    func loadSDKToken() -> OAuthAccessToken? {
        guard let json = try? keychain.loadServerSecret(
                  serverID: serverID,
                  keyName: SandboxTokens.oauthAccessTokenSecretKey
              ),
              let data = json.data(using: .utf8) else {
            return nil
        }
        return try? decoder.decode(OAuthAccessToken.self, from: data)
    }
}

/// Приватный мост соответствия протоколу `MCP.TokenStorage`, не раскрывающий конформанс на уровне `package`.
private final class SDKTokenStorageBridge: TokenStorage, Sendable {
    private let storage: MCPKeychainTokenStorage

    init(storage: MCPKeychainTokenStorage) {
        self.storage = storage
    }

    func save(_ token: OAuthAccessToken) {
        storage.saveSDKToken(token)
    }

    func load() -> OAuthAccessToken? {
        storage.loadSDKToken()
    }

    func clear() {
        storage.clear()
    }
}

/// Маршрутизация сетевого соединения для Streamable HTTP MCP-транспорта.
enum MCPSessionProxyRouting: Sendable {
    case directLoopback
    case egressProxy(SandboxEgressProxyEndpoint?)
}

/// Блокирующий `URLProtocol` для прямого loopback MCP-транспорта: пропускает только локальный loopback
/// и прерывает любые 3xx-редиректы на не-loopback или не-HTTP(S) адреса.
final class LoopbackOnlyGuardURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool {
        !isAllowedLoopbackRequest(request)
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        client?.urlProtocol(
            self,
            didFailWithError: NSError(
                domain: NSURLErrorDomain,
                code: NSURLErrorAppTransportSecurityRequiresSecureConnection,
                userInfo: [NSLocalizedDescriptionKey: MCPKeychainTokenTokens.loopbackRedirectBlockedReason]
            )
        )
    }

    override func stopLoading() {}

    static func isAllowedLoopbackRequest(_ request: URLRequest) -> Bool {
        guard let url = request.url,
              let scheme = url.scheme?.lowercased(),
              scheme == MCPKeychainTokenTokens.httpSchemeLower || scheme == MCPKeychainTokenTokens.httpsSchemeLower,
              let host = url.host,
              !host.isEmpty else {
            return false
        }
        let port: UInt16
        if let rawPort = url.port {
            guard let validatedPort = UInt16(exactly: rawPort), validatedPort > 0 else {
                return false
            }
            port = validatedPort
        } else {
            port = scheme == MCPKeychainTokenTokens.httpsSchemeLower
                ? SandboxTokens.zeroSecretDefaultHTTPSPort
                : SandboxTokens.browserDefaultHTTPPort
        }
        return (try? PrivateIPRangeGuard.resolveAndValidateLoopbackOnly(host, port: port)) != nil
    }
}

/// Внутренняя фабрика `MCP.HTTPClientTransport` с поддержкой OAuth 2.1 + PKCE, статических Bearer-ключей и прокси.
enum MCPHTTPTransportFactory: Sendable {
    struct TransportConfigInput {
        let endpoint: URL
        let serverID: String
        let keychain: any MCPKeychainStoring
        let requiredEnvKeys: [String]
        let oauthConfig: MCPOAuthConfiguration?
        let staticBearerKeyName: String?
        let sessionConfiguration: URLSessionConfiguration
    }

    static func makeEphemeralSessionConfiguration(
        proxyRouting: MCPSessionProxyRouting = .egressProxy(nil)
    ) -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        switch proxyRouting {
        case .directLoopback:
            config.proxyConfigurations = []
            config.protocolClasses = [LoopbackOnlyGuardURLProtocol.self] + (config.protocolClasses ?? [])
        case let .egressProxy(proxy):
            if let proxy,
               let nwPort = NWEndpoint.Port(rawValue: proxy.port) {
                let connectEndpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(proxy.host), port: nwPort)
                var proxyConfiguration = ProxyConfiguration(httpCONNECTProxy: connectEndpoint)
                proxyConfiguration.allowFailover = false
                proxyConfiguration.applyCredential(username: proxy.authUsername, password: proxy.authToken)
                config.proxyConfigurations = [proxyConfiguration]
            }
        }
        return config
    }

    static func makeTransport(
        endpoint: URL,
        serverID: String,
        keychain: any MCPKeychainStoring,
        requiredEnvKeys: [String] = [],
        proxyRouting: MCPSessionProxyRouting = .egressProxy(nil)
    ) -> HTTPClientTransport {
        makeTransport(
            TransportConfigInput(
                endpoint: endpoint,
                serverID: serverID,
                keychain: keychain,
                requiredEnvKeys: requiredEnvKeys,
                oauthConfig: nil,
                staticBearerKeyName: nil,
                sessionConfiguration: makeEphemeralSessionConfiguration(proxyRouting: proxyRouting)
            )
        )
    }

    static func makeTransport(_ input: TransportConfigInput) -> HTTPClientTransport {
        if let oauthConfig = input.oauthConfig {
            let storage = MCPKeychainTokenStorage(serverID: input.serverID, keychain: input.keychain)
            let authEndpoint = URL(string: oauthConfig.authorizationEndpoint)
            let tokenEndpoint = URL(string: oauthConfig.tokenEndpoint)
            let redirectURI = URL(string: "\(oauthConfig.callbackScheme)\(MCPDomainTokens.oauthCallbackPath)")

            let configuration = OAuthConfiguration(
                grantType: .authorizationCode,
                authentication: .none(clientID: oauthConfig.clientID),
                endpointOverrides: .init(
                    authorizationServerURL: authEndpoint,
                    tokenEndpoint: tokenEndpoint
                ),
                authorizationRedirectURI: redirectURI
            )
            let authorizer = OAuthAuthorizer(
                configuration: configuration,
                tokenStorage: SDKTokenStorageBridge(storage: storage)
            )
            return HTTPClientTransport(
                endpoint: input.endpoint,
                configuration: input.sessionConfiguration,
                authorizer: authorizer
            )
        }

        let candidateKey = input.staticBearerKeyName ?? input.requiredEnvKeys.first
        if let candidateKey,
           let staticToken = try? input.keychain.loadServerSecret(serverID: input.serverID, keyName: candidateKey),
           !staticToken.isEmpty {
            return HTTPClientTransport(
                endpoint: input.endpoint,
                configuration: input.sessionConfiguration,
                requestModifier: { request in
                    var modified = request
                    modified.setValue(
                        "\(MCPDomainTokens.httpBearerPrefix)\(staticToken)",
                        forHTTPHeaderField: MCPDomainTokens.httpAuthorizationHeader
                    )
                    return modified
                }
            )
        }

        return HTTPClientTransport(endpoint: input.endpoint, configuration: input.sessionConfiguration)
    }
}
