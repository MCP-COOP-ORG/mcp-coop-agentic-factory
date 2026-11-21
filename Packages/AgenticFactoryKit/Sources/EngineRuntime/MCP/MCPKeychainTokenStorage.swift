// ABOUTME: EngineRuntime/MCP/MCPKeychainTokenStorage.swift
// ROLE: Хранилище сессионных токенов OAuth 2.1 в MCPKeychainStoring и внутренняя фабрика HTTPClientTransport.
// BOUNDARIES: Строгий internal import MCP; ни один тип SDK MCP не должен утекать в package-сигнатуры.
// CONTEXT: Модуль EngineRuntime (MCP) пакета AgenticFactoryKit.

package import Domain
internal import MCP
import EngineSandbox
import Foundation

// periphery:ignore
package enum MCPKeychainTokenTokens: Sendable {
    package static let defaultTokenType = "Bearer"
    package static let accessTokenCodingKey = "access_token"
    package static let tokenTypeCodingKey = "token_type"
    package static let expiresInCodingKey = "expires_in"
    package static let scopeCodingKey = "scope"
    package static let refreshTokenCodingKey = "refresh_token"
}

/// Доменное представление сохранённого OAuth 2.1 токена (RFC 6749 JSON) без утечки типов SDK `MCP`.
// periphery:ignore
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

    // periphery:ignore
    package func saveTokenRecord(_ record: StoredOAuthTokenRecord) {
        guard let data = try? encoder.encode(record),
              let json = String(data: data, encoding: .utf8) else { return }
        try? keychain.saveServerSecret(
            json,
            serverID: serverID,
            keyName: SandboxTokens.oauthAccessTokenSecretKey
        )
    }

    // periphery:ignore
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

    // periphery:ignore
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

/// Внутренняя фабрика `MCP.HTTPClientTransport` с поддержкой OAuth 2.1 + PKCE и статических Bearer-ключей.
enum MCPHTTPTransportFactory: Sendable {
    static func makeTransport(
        endpoint: URL,
        serverID: String,
        keychain: any MCPKeychainStoring,
        requiredEnvKeys: [String] = [],
        oauthConfig: MCPOAuthConfiguration? = nil,
        staticBearerKeyName: String? = nil
    ) -> HTTPClientTransport {
        if let oauthConfig {
            let storage = MCPKeychainTokenStorage(serverID: serverID, keychain: keychain)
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
            return HTTPClientTransport(endpoint: endpoint, authorizer: authorizer)
        }

        let candidateKey = staticBearerKeyName ?? requiredEnvKeys.first
        if let candidateKey,
           let staticToken = try? keychain.loadServerSecret(serverID: serverID, keyName: candidateKey),
           !staticToken.isEmpty {
            return HTTPClientTransport(
                endpoint: endpoint,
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

        return HTTPClientTransport(endpoint: endpoint)
    }
}
