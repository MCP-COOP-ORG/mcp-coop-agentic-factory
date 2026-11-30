// ABOUTME: EngineSandbox/NetworkGuard/ZeroSecretGatewayService.swift
// ROLE: Акторный локальный HTTP reverse-proxy на 127.0.0.1:<port> с подстановкой Keychain-секретов, post-DNS анти-SSRF и аудитом эксфильтрации.
// BOUNDARIES: nonisolated; запрещены генерация MITM Root CA, передача реальных секретов в ENV песочницы и прыжки на @MainActor.
// CONTEXT: Инжектирует секреты в исходящие запросы на границе хоста через PrivateIPRangeGuard и фиксирует попытки утечки в SecurityAuditLedgerStore.

package import Domain
package import Foundation
import Dispatch
import Network
import Security
import Synchronization

/// Провайдер извлечения реального секрета из хостового Keychain по `keychainAccount`.
package typealias ZeroSecretKeychainProvider = @Sendable (_ keychainAccount: String) async -> String?

/// Активные координаты запущенного Zero-Secret Gateway и сгенерированные сессионные placeholder-токены.
package struct ZeroSecretGatewayEndpoint: Sendable, Equatable, Hashable {
    package let host: String
    package let port: UInt16
    package let placeholderTokensByServiceID: [String: String]

    package init(
        host: String = SandboxTokens.zeroSecretGatewayHost,
        port: UInt16,
        placeholderTokensByServiceID: [String: String]
    ) {
        self.host = host
        self.port = port
        self.placeholderTokensByServiceID = placeholderTokensByServiceID
    }

    /// Базовый локальный URL шлюза для конкретного `serviceID`.
    package func vaultBaseURL(for serviceID: String) -> String {
        "http://\(host):\(port)\(SandboxTokens.zeroSecretGatewayVaultPrefix)\(serviceID)"
    }

    /// Формирует переменные окружения (`placeholderEnvVar` + `envVarOverrides`) без реальных секретов.
    package func sandboxEnvironmentVariables(for bindings: [ZeroSecretServiceBinding]) -> [String: String] {
        var env: [String: String] = [:]
        for binding in bindings {
            guard let placeholder = placeholderTokensByServiceID[binding.serviceID] else { continue }
            env[binding.placeholderEnvVar] = placeholder
            let vaultURL = vaultBaseURL(for: binding.serviceID)
            for (overrideKey, template) in binding.envVarOverrides {
                if template.isEmpty {
                    env[overrideKey] = vaultURL
                } else {
                    env[overrideKey] = template.replacingOccurrences(
                        of: SandboxTokens.zeroSecretGatewayURLTemplate,
                        with: vaultURL
                    )
                }
            }
        }
        return env
    }
}

/// Структурированный HTTP-ответ локального шлюза Zero-Secret.
package struct ZeroSecretHTTPResponse: Sendable, Equatable {
    package let statusCode: Int
    package let headers: [String: String]
    package let body: Data

    package init(statusCode: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }
}

/// Актор локального reverse-proxy шлюза на `127.0.0.1:<ephemeralPort>` без MITM CA.
package actor ZeroSecretGatewayService {
    enum Wire {
        static let headerBodySeparator = "\r\n\r\n"
        static let lineSeparator = "\r\n"
        static let contentLengthHeader = "Content-Length"
        static let contentTypeHeader = "Content-Type"
        static let connectionCloseHeader = "Connection: close"
        static let bearerPrefix = "Bearer "
        static let authorizationHeader = "authorization"
        static let hostHeader = "host"
        static let httpsScheme = "https"
        static let schemeDelimiter = "://"
        static let protocolRelativePrefix = "//"
    }

    let networkQueue = DispatchQueue(label: SandboxTokens.zeroSecretQueueLabel, qos: .userInitiated)
    private var bindingsByID: [String: ZeroSecretServiceBinding]
    private let secretProvider: ZeroSecretKeychainProvider
    let urlSession: URLSession
    let usesCustomURLSession: Bool
    private let auditLogger: any SecurityAuditLogging?

    private var listener: NWListener?
    private var endpoint: ZeroSecretGatewayEndpoint?
    private var inFlightStartTask: Task<ZeroSecretGatewayEndpoint, any Error>?
    private var startGeneration: UInt64 = 0
    private var placeholdersBySessionID: [UUID: [String: String]] = [:]
    private var sessionIDByPlaceholderToken: [String: UUID] = [:]
    var activeTasks: [UUID: Task<Void, Never>] = [:]

    package init(
        bindings: [ZeroSecretServiceBinding] = [],
        secretProvider: @escaping ZeroSecretKeychainProvider,
        urlSession: URLSession? = nil,
        auditLogger: any SecurityAuditLogging? = SecurityAuditLedgerStore.shared
    ) {
        self.bindingsByID = Dictionary(uniqueKeysWithValues: bindings.map { ($0.serviceID, $0) })
        self.secretProvider = secretProvider
        self.usesCustomURLSession = urlSession != nil
        self.urlSession = urlSession ?? Self.makeNonRedirectingURLSession()
        self.auditLogger = auditLogger
    }

    package static func makeNonRedirectingURLSession(
        configuration: URLSessionConfiguration = .ephemeral
    ) -> URLSession {
        configuration.waitsForConnectivity = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration, delegate: RedirectBlockingDelegate(), delegateQueue: nil)
    }

    package func updateBindings(_ bindings: [ZeroSecretServiceBinding]) {
        bindingsByID = Dictionary(uniqueKeysWithValues: bindings.map { ($0.serviceID, $0) })
        for sessionID in Array(placeholdersBySessionID.keys) {
            for binding in bindings where placeholdersBySessionID[sessionID]?[binding.serviceID] == nil {
                let token = Self.generatePlaceholderToken()
                placeholdersBySessionID[sessionID, default: [:]][binding.serviceID] = token
                sessionIDByPlaceholderToken[token] = sessionID
            }
        }
    }

    package func currentEndpoint(for sessionID: UUID? = nil) -> ZeroSecretGatewayEndpoint? {
        guard let current = endpoint else { return nil }
        guard let sessionID, let sessionPlaceholders = placeholdersBySessionID[sessionID] else {
            return current
        }
        return ZeroSecretGatewayEndpoint(
            host: current.host,
            port: current.port,
            placeholderTokensByServiceID: sessionPlaceholders
        )
    }

    package func currentBindings() -> [ZeroSecretServiceBinding] {
        bindingsByID.values.sorted { $0.serviceID < $1.serviceID }
    }

    package func start(sessionID: UUID? = nil) async throws -> ZeroSecretGatewayEndpoint {
        let sessionPlaceholders = ensurePlaceholders(for: sessionID)
        if let existing = endpoint, listener != nil {
            return ZeroSecretGatewayEndpoint(
                host: existing.host,
                port: existing.port,
                placeholderTokensByServiceID: sessionPlaceholders
            )
        }
        if let existingTask = inFlightStartTask {
            let baseEndpoint = try await existingTask.value
            return ZeroSecretGatewayEndpoint(
                host: baseEndpoint.host,
                port: baseEndpoint.port,
                placeholderTokensByServiceID: ensurePlaceholders(for: sessionID)
            )
        }

        let baseEndpoint = try await startNewListenerSingleFlight()
        return ZeroSecretGatewayEndpoint(
            host: baseEndpoint.host,
            port: baseEndpoint.port,
            placeholderTokensByServiceID: ensurePlaceholders(for: sessionID)
        )
    }

    private func startNewListenerSingleFlight() async throws -> ZeroSecretGatewayEndpoint {
        startGeneration &+= 1
        let capturedGeneration = startGeneration
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(SandboxTokens.zeroSecretGatewayHost),
            port: .any
        )
        let nwListener = try NWListener(using: parameters)
        nwListener.newConnectionHandler = { [weak self] connection in
            guard let self else {
                connection.cancel()
                return
            }
            Task { await self.acceptConnection(connection) }
        }

        let startTask = Task<ZeroSecretGatewayEndpoint, any Error> {
            let assignedPort = try await awaitListenerReady(nwListener)
            return ZeroSecretGatewayEndpoint(
                host: SandboxTokens.zeroSecretGatewayHost,
                port: assignedPort,
                placeholderTokensByServiceID: [:]
            )
        }
        inFlightStartTask = startTask

        do {
            let baseEndpoint = try await startTask.value
            guard startGeneration == capturedGeneration else {
                nwListener.newConnectionHandler = nil
                nwListener.stateUpdateHandler = nil
                nwListener.cancel()
                throw CancellationError()
            }
            listener = nwListener
            endpoint = baseEndpoint
            inFlightStartTask = nil
            return baseEndpoint
        } catch {
            nwListener.newConnectionHandler = nil
            nwListener.stateUpdateHandler = nil
            nwListener.cancel()
            if startGeneration == capturedGeneration {
                inFlightStartTask = nil
            }
            throw error
        }
    }

    package func stop() {
        startGeneration &+= 1
        inFlightStartTask?.cancel()
        inFlightStartTask = nil
        listener?.newConnectionHandler = nil
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil
        endpoint = nil
        placeholdersBySessionID.removeAll()
        sessionIDByPlaceholderToken.removeAll()
        for task in activeTasks.values {
            task.cancel()
        }
        activeTasks.removeAll()
    }

    /// Освобождает per-session placeholder-токены при удалении или завершении сессии.
    package func evictSession(_ sessionID: UUID) {
        if let removed = placeholdersBySessionID.removeValue(forKey: sessionID) {
            for token in removed.values {
                sessionIDByPlaceholderToken.removeValue(forKey: token)
            }
        }
    }

    /// Возвращает список реальных секретов активных биндингов (с привязкой к `sessionID`, если указан) для
    /// скраббинга в `OutputDLPScrubber`.
    package func activeSessionSecrets(for sessionID: UUID? = nil) async -> [String] {
        if let sessionID, placeholdersBySessionID[sessionID] == nil {
            return []
        }
        var secrets: [String] = []
        for binding in bindingsByID.values where binding.isKeychainConfigured {
            if let value = await secretProvider(binding.keychainAccount), !value.isEmpty {
                secrets.append(value)
            }
        }
        return secrets
    }

    /// Обрабатывает локальный HTTP-запрос `/vault/<serviceID>/<path>`, проверяет placeholder и анти-SSRF, подставляет
    /// секрет.
    package func handleHTTPRequest(
        method: String,
        path: String,
        headers: [String: String],
        body: Data? = nil
    ) async -> ZeroSecretHTTPResponse {
        let normalizedHeaders = Dictionary(
            uniqueKeysWithValues: headers.map { ($0.key.lowercased(), $0.value) }
        )
        let requestSessionID = resolveSessionID(in: normalizedHeaders)
        guard let route = parseVaultRoute(path) else {
            await recordExfiltrationAttempt(
                sessionID: requestSessionID,
                summary: "Invalid Zero-Secret gateway route '\(path)' blocked.",
                target: path
            )
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusNotFound,
                body: Data("Unknown vault route".utf8)
            )
        }
        guard let binding = bindingsByID[route.serviceID] else {
            await recordExfiltrationAttempt(
                sessionID: requestSessionID,
                summary: "Unknown Zero-Secret service '\(route.serviceID)' requested.",
                target: route.serviceID
            )
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusForbidden,
                body: Data("Service not registered".utf8)
            )
        }

        let matchedSessionID = matchPlaceholder(for: route.serviceID, in: normalizedHeaders)
        guard let matchedSessionID else {
            await recordExfiltrationAttempt(
                sessionID: requestSessionID,
                summary: "Invalid or missing session placeholder token for '\(route.serviceID)'.",
                target: route.serviceID
            )
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusForbidden,
                body: Data("Invalid vault placeholder token".utf8)
            )
        }

        return await forwardValidatedRequest(
            method: method,
            subpath: route.subpath,
            binding: binding,
            normalizedHeaders: normalizedHeaders,
            body: body,
            sessionID: matchedSessionID.sessionID
        )
    }

    // MARK: - Валидация SSRF и пересылка HTTPS-запроса

    private func forwardValidatedRequest(
        method: String,
        subpath: String,
        binding: ZeroSecretServiceBinding,
        normalizedHeaders: [String: String],
        body: Data?,
        sessionID: UUID?
    ) async -> ZeroSecretHTTPResponse {
        guard binding.isValidHTTPS,
              let baseURL = URL(string: binding.targetBaseURL),
              let targetHost = baseURL.host,
              !targetHost.isEmpty,
              LocalPermissionTokens.normalizeDomain(targetHost) == binding.allowedHost else {
            await recordExfiltrationAttempt(
                sessionID: sessionID,
                summary: "Zero-Secret target host mismatch or non-HTTPS URL for '\(binding.serviceID)'.",
                target: binding.targetBaseURL
            )
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusForbidden,
                body: Data("Target URL policy violation".utf8)
            )
        }

        let targetPort = UInt16(baseURL.port ?? Int(SandboxTokens.zeroSecretDefaultHTTPSPort))
        let resolvedIP: String
        do {
            resolvedIP = try await Self.resolveHostConcurrently(targetHost, port: targetPort)
        } catch {
            await recordAudit(
                sessionID: sessionID,
                kind: .ssrfBlocked,
                summary: "Zero-Secret SSRF guard blocked '\(targetHost)': \(error.localizedDescription)",
                target: targetHost
            )
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusForbidden,
                body: Data("SSRF guard blocked target host".utf8)
            )
        }

        guard let secret = await secretProvider(binding.keychainAccount), !secret.isEmpty else {
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusBadGateway,
                body: Data("Keychain secret unavailable".utf8)
            )
        }

        let input = ForwardRequestInput(
            method: method,
            baseURL: baseURL,
            subpath: subpath,
            targetHost: targetHost,
            targetPort: targetPort,
            resolvedIP: resolvedIP,
            binding: binding,
            secret: secret,
            normalizedHeaders: normalizedHeaders,
            body: body,
            sessionID: sessionID
        )
        return await performUpstreamRequest(input)
    }

    @concurrent
    private nonisolated static func resolveHostConcurrently(_ host: String, port: UInt16) async throws -> String {
        try PrivateIPRangeGuard.resolveAndValidateHost(host, port: port)
    }

    // MARK: - Вспомогательные парсеры и аудит

    private func parseVaultRoute(_ path: String) -> (serviceID: String, subpath: String)? {
        guard path.hasPrefix(SandboxTokens.zeroSecretGatewayVaultPrefix) else { return nil }
        let remainder = String(path.dropFirst(SandboxTokens.zeroSecretGatewayVaultPrefix.count))
        let parts = remainder.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first, !first.isEmpty else { return nil }
        let subpath = parts.count > 1 ? "/\(parts[1])" : ""
        return (String(first), subpath)
    }

    private struct PlaceholderMatch {
        let sessionID: UUID?
    }

    private func ensurePlaceholders(for sessionID: UUID?) -> [String: String] {
        guard let sessionID else { return [:] }
        var sessionMap = placeholdersBySessionID[sessionID] ?? [:]
        for serviceID in bindingsByID.keys where sessionMap[serviceID] == nil {
            let token = Self.generatePlaceholderToken()
            sessionMap[serviceID] = token
            sessionIDByPlaceholderToken[token] = sessionID
        }
        placeholdersBySessionID[sessionID] = sessionMap
        return sessionMap
    }

    private func extractedToken(in normalizedHeaders: [String: String]) -> String? {
        if let headerToken = normalizedHeaders[SandboxTokens.zeroSecretPlaceholderHeaderName.lowercased()],
           !headerToken.isEmpty {
            return headerToken
        }
        if let auth = normalizedHeaders[Wire.authorizationHeader] {
            if auth.hasPrefix(Wire.bearerPrefix) {
                return String(auth.dropFirst(Wire.bearerPrefix.count))
            }
            return auth
        }
        return nil
    }

    private func resolveSessionID(in normalizedHeaders: [String: String]) -> UUID? {
        guard let token = extractedToken(in: normalizedHeaders) else { return nil }
        return sessionIDByPlaceholderToken[token]
    }

    private func matchPlaceholder(for serviceID: String, in normalizedHeaders: [String: String]) -> PlaceholderMatch? {
        guard let candidate = extractedToken(in: normalizedHeaders),
              let sessionID = sessionIDByPlaceholderToken[candidate],
              placeholdersBySessionID[sessionID]?[serviceID] == candidate else {
            return nil
        }
        return PlaceholderMatch(sessionID: sessionID)
    }

    func recordExfiltrationAttempt(sessionID: UUID?, summary: String, target: String) async {
        await recordAudit(sessionID: sessionID, kind: .secretExfiltrationAttempt, summary: summary, target: target)
    }

    private func recordAudit(
        sessionID: UUID?,
        kind: SecurityAuditEventKind,
        summary: String,
        target: String
    ) async {
        guard let auditLogger else { return }
        await auditLogger.record(
            SecurityAuditEvent(
                sessionID: sessionID,
                kind: kind,
                summary: summary,
                target: target,
                tier: nil
            )
        )
    }

    private static func generatePlaceholderToken() -> String {
        var bytes = [UInt8](repeating: 0, count: SandboxTokens.zeroSecretTokenByteCount)
        let status = bytes.withUnsafeMutableBytes { ptr in
            guard let baseAddress = ptr.baseAddress else { return errSecAllocate }
            return unsafe SecRandomCopyBytes(kSecRandomDefault, SandboxTokens.zeroSecretTokenByteCount, baseAddress)
        }
        if status == errSecSuccess {
            let hex = bytes.map { byte in
                let part = String(byte, radix: SandboxTokens.zeroSecretHexRadix)
                return part.count == 1 ? "0\(part)" : part
            }.joined()
            return "\(SandboxTokens.zeroSecretPlaceholderPrefix)\(hex)"
        }
        return "\(SandboxTokens.zeroSecretPlaceholderPrefix)\(UUID().uuidString.lowercased())"
    }
}
