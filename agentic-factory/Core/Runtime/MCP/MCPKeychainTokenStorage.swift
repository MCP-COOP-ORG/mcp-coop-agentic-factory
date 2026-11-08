//
//  MCPKeychainTokenStorage.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/MCP
//  Хранилище токенов OAuth 2.1 (MCP.TokenStorage) в системном macOS Keychain и фабрика HTTPClientTransport (AC-4, AC-10 / Sendable / Zero Magic)
//

import Foundation
import Logging
import MCP

// MARK: - Хранилище OAuth-токенов в Keychain (MCPKeychainTokenStorage)

/// Реализация `MCP.TokenStorage` поверх `MCPKeychainStoring` для сохранения сессионных токенов доступа OAuth 2.1 (`AC-4`).
nonisolated public final class MCPKeychainTokenStorage: TokenStorage, Sendable {
    private let serverID: String
    private let keychain: any MCPKeychainStoring
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(serverID: String, keychain: any MCPKeychainStoring) {
        self.serverID = serverID
        self.keychain = keychain
    }

    public func save(_ token: OAuthAccessToken) {
        guard let data = try? encoder.encode(token),
              let json = String(data: data, encoding: .utf8) else { return }
        try? keychain.saveServerSecret(json, serverID: serverID, keyName: SandboxTokens.oauthAccessTokenSecretKey)
    }

    public func load() -> OAuthAccessToken? {
        guard let json = try? keychain.loadServerSecret(serverID: serverID, keyName: SandboxTokens.oauthAccessTokenSecretKey),
              let data = json.data(using: .utf8) else { return nil }
        return try? decoder.decode(OAuthAccessToken.self, from: data)
    }

    public func clear() {
        try? keychain.deleteServerSecret(serverID: serverID, keyName: SandboxTokens.oauthAccessTokenSecretKey)
    }
}

// MARK: - Фабрика транспортов Streamable HTTP (MCPHTTPTransportFactory)

/// Фабрика для создания `MCP.HTTPClientTransport` со статическим Bearer-токеном или нативным `OAuthAuthorizer` (`AC-4`, `AC-10`).
nonisolated public enum MCPHTTPTransportFactory: Sendable {
    public static func makeTransport(
        endpoint: URL,
        serverID: String,
        keychain: any MCPKeychainStoring,
        requiredEnvKeys: [String] = [],
        oauthConfig: MCPOAuthConfiguration? = nil,
        staticBearerKeyName: String? = nil,
        logger: Logger? = nil
    ) -> HTTPClientTransport {
        // 1. Полноценный OAuth 2.1 + PKCE при наличии конфигурации авторизации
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
            let authorizer = OAuthAuthorizer(configuration: configuration, tokenStorage: storage)
            return HTTPClientTransport(endpoint: endpoint, authorizer: authorizer, logger: logger)
        }

        // 2. Статический Bearer-токен из Keychain по явному ключу или первому обязательному envKey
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
                },
                logger: logger
            )
        }

        // 3. Открытый эндпоинт без заголовков авторизации
        return HTTPClientTransport(endpoint: endpoint, logger: logger)
    }
}
