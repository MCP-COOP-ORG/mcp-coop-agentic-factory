// ABOUTME: EngineSandbox/NetworkGuard/ZeroSecretGatewayService.swift
// ROLE: Акторный локальный HTTP reverse-proxy на 127.0.0.1:<port> с подстановкой Keychain-секретов, post-DNS анти-SSRF и аудитом эксфильтрации.
// BOUNDARIES: Запрещена генерация MITM Root CA, передача реальных секретов в ENV песочницы и прыжки на @MainActor.
// CONTEXT: Модуль EngineSandbox (NetworkGuard) пакета AgenticFactoryKit.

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
    private let urlSession: URLSession
    private let auditLogger: any SecurityAuditLogging?

    private var listener: NWListener?
    private var endpoint: ZeroSecretGatewayEndpoint?
    private var activeSessionID: UUID?
    private var placeholderByServiceID: [String: String] = [:]
    var activeTasks: [UUID: Task<Void, Never>] = [:]

    package init(
        bindings: [ZeroSecretServiceBinding] = [],
        secretProvider: @escaping ZeroSecretKeychainProvider,
        urlSession: URLSession = .shared,
        auditLogger: any SecurityAuditLogging? = SecurityAuditLedgerStore.shared
    ) {
        self.bindingsByID = Dictionary(uniqueKeysWithValues: bindings.map { ($0.serviceID, $0) })
        self.secretProvider = secretProvider
        self.urlSession = urlSession
        self.auditLogger = auditLogger
    }

    package func updateBindings(_ bindings: [ZeroSecretServiceBinding]) {
        bindingsByID = Dictionary(uniqueKeysWithValues: bindings.map { ($0.serviceID, $0) })
        for binding in bindings where placeholderByServiceID[binding.serviceID] == nil {
            placeholderByServiceID[binding.serviceID] = Self.generatePlaceholderToken()
        }
        if let current = endpoint {
            endpoint = ZeroSecretGatewayEndpoint(
                host: current.host,
                port: current.port,
                placeholderTokensByServiceID: placeholderByServiceID
            )
        }
    }

    package func currentEndpoint() -> ZeroSecretGatewayEndpoint? {
        endpoint
    }

    package func currentBindings() -> [ZeroSecretServiceBinding] {
        bindingsByID.values.sorted { $0.serviceID < $1.serviceID }
    }

    package func start(sessionID: UUID? = nil) async throws -> ZeroSecretGatewayEndpoint {
        if let existing = endpoint, listener != nil {
            return existing
        }
        activeSessionID = sessionID
        for serviceID in bindingsByID.keys where placeholderByServiceID[serviceID] == nil {
            placeholderByServiceID[serviceID] = Self.generatePlaceholderToken()
        }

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

        let assignedPort = try await awaitListenerReady(nwListener)
        listener = nwListener
        let startedEndpoint = ZeroSecretGatewayEndpoint(
            host: SandboxTokens.zeroSecretGatewayHost,
            port: assignedPort,
            placeholderTokensByServiceID: placeholderByServiceID
        )
        endpoint = startedEndpoint
        return startedEndpoint
    }

    package func stop() {
        listener?.cancel()
        listener = nil
        endpoint = nil
        placeholderByServiceID.removeAll()
        for task in activeTasks.values {
            task.cancel()
        }
        activeTasks.removeAll()
    }

    /// Возвращает список реальных секретов активных биндингов для дополнительного скраббинга в `OutputDLPScrubber`.
    package func activeSessionSecrets() async -> [String] {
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
        guard let route = parseVaultRoute(path) else {
            await recordExfiltrationAttempt(
                summary: "Invalid Zero-Secret gateway route '\(path)' blocked.",
                target: path
            )
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusNotFound,
                body: Data("Unknown vault route".utf8)
            )
        }
        guard let binding = bindingsByID[route.serviceID],
              let expectedPlaceholder = placeholderByServiceID[route.serviceID] else {
            await recordExfiltrationAttempt(
                summary: "Unknown Zero-Secret service '\(route.serviceID)' requested.",
                target: route.serviceID
            )
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusForbidden,
                body: Data("Service not registered".utf8)
            )
        }

        guard matchesPlaceholder(expectedPlaceholder, in: normalizedHeaders) else {
            await recordExfiltrationAttempt(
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
            body: body
        )
    }

    // MARK: - Валидация SSRF и пересылка HTTPS-запроса

    private func forwardValidatedRequest(
        method: String,
        subpath: String,
        binding: ZeroSecretServiceBinding,
        normalizedHeaders: [String: String],
        body: Data?
    ) async -> ZeroSecretHTTPResponse {
        guard binding.isValidHTTPS,
              let baseURL = URL(string: binding.targetBaseURL),
              let targetHost = baseURL.host,
              !targetHost.isEmpty,
              LocalPermissionTokens.normalizeDomain(targetHost) == binding.allowedHost else {
            await recordExfiltrationAttempt(
                summary: "Zero-Secret target host mismatch or non-HTTPS URL for '\(binding.serviceID)'.",
                target: binding.targetBaseURL
            )
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusForbidden,
                body: Data("Target URL policy violation".utf8)
            )
        }

        let targetPort = UInt16(baseURL.port ?? Int(SandboxTokens.zeroSecretDefaultHTTPSPort))
        do {
            _ = try PrivateIPRangeGuard.resolveAndValidateHost(targetHost, port: targetPort)
        } catch {
            await recordAudit(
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
            binding: binding,
            secret: secret,
            normalizedHeaders: normalizedHeaders,
            body: body
        )
        return await performUpstreamRequest(input)
    }

    private struct ForwardRequestInput {
        let method: String
        let baseURL: URL
        let subpath: String
        let binding: ZeroSecretServiceBinding
        let secret: String
        let normalizedHeaders: [String: String]
        let body: Data?
    }

    private func performUpstreamRequest(_ input: ForwardRequestInput) async -> ZeroSecretHTTPResponse {
        let targetURL: URL
        switch await resolveValidatedTargetURL(input) {
        case let .success(resolved):
            targetURL = resolved
        case let .failure(errorResponse):
            return errorResponse.response
        }

        var request = URLRequest(url: targetURL, timeoutInterval: SandboxTokens.zeroSecretRequestTimeoutSeconds)
        request.httpMethod = input.method
        request.httpBody = input.body

        let placeholderHeaderKey = SandboxTokens.zeroSecretPlaceholderHeaderName.lowercased()
        for (key, value) in input.normalizedHeaders where key != Wire.hostHeader && key != placeholderHeaderKey {
            if key == Wire.authorizationHeader, value.contains(SandboxTokens.zeroSecretPlaceholderPrefix) {
                continue
            }
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.setValue(
            "\(input.binding.injectionHeaderValuePrefix)\(input.secret)",
            forHTTPHeaderField: input.binding.injectionHeaderName
        )

        do {
            let (data, response) = try await urlSession.data(for: request)
            let httpResponse = response as? HTTPURLResponse
            let statusCode = httpResponse?.statusCode ?? SandboxTokens.zeroSecretHTTPStatusOK
            var responseHeaders: [String: String] = [:]
            if let contentType = httpResponse?.value(forHTTPHeaderField: Wire.contentTypeHeader) {
                responseHeaders[Wire.contentTypeHeader] = contentType
            }
            return ZeroSecretHTTPResponse(statusCode: statusCode, headers: responseHeaders, body: data)
        } catch {
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusBadGateway,
                body: Data("Upstream request failed".utf8)
            )
        }
    }

    private func resolveValidatedTargetURL(
        _ input: ForwardRequestInput
    ) async -> Result<URL, ZeroSecretHTTPResponseError> {
        if input.subpath.hasPrefix(Wire.protocolRelativePrefix) || input.subpath.contains(Wire.schemeDelimiter) {
            await recordExfiltrationAttempt(
                summary: "Blocked host override attempt via subpath '\(input.subpath)' for '\(input.binding.serviceID)'.",
                target: input.subpath
            )
            return .failure(
                ZeroSecretHTTPResponseError(
                    response: ZeroSecretHTTPResponse(
                        statusCode: SandboxTokens.zeroSecretHTTPStatusForbidden,
                        body: Data("Target host override blocked".utf8)
                    )
                )
            )
        }
        let cleanSubpath = input.subpath.hasPrefix("/") ? String(input.subpath.dropFirst()) : input.subpath
        guard let targetURL = cleanSubpath.isEmpty
            ? input.baseURL
            : URL(string: cleanSubpath, relativeTo: input.baseURL)?.absoluteURL else {
            return .failure(
                ZeroSecretHTTPResponseError(
                    response: ZeroSecretHTTPResponse(
                        statusCode: SandboxTokens.zeroSecretHTTPStatusBadRequest,
                        body: Data("Invalid target path".utf8)
                    )
                )
            )
        }
        guard targetURL.scheme?.lowercased() == Wire.httpsScheme,
              let resolvedHost = targetURL.host,
              LocalPermissionTokens.normalizeDomain(resolvedHost) == input.binding.allowedHost else {
            await recordExfiltrationAttempt(
                summary: "Blocked target host mismatch '\(targetURL.absoluteString)' for '\(input.binding.serviceID)'.",
                target: targetURL.absoluteString
            )
            return .failure(
                ZeroSecretHTTPResponseError(
                    response: ZeroSecretHTTPResponse(
                        statusCode: SandboxTokens.zeroSecretHTTPStatusForbidden,
                        body: Data("Target host override blocked".utf8)
                    )
                )
            )
        }
        return .success(targetURL)
    }

    private struct ZeroSecretHTTPResponseError: Error {
        let response: ZeroSecretHTTPResponse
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

    private func matchesPlaceholder(_ expected: String, in normalizedHeaders: [String: String]) -> Bool {
        if normalizedHeaders[SandboxTokens.zeroSecretPlaceholderHeaderName.lowercased()] == expected {
            return true
        }
        if let auth = normalizedHeaders[Wire.authorizationHeader] {
            if auth == expected || auth == "\(Wire.bearerPrefix)\(expected)" {
                return true
            }
        }
        return false
    }

    private func recordExfiltrationAttempt(summary: String, target: String) async {
        await recordAudit(kind: .secretExfiltrationAttempt, summary: summary, target: target)
    }

    private func recordAudit(kind: SecurityAuditEventKind, summary: String, target: String) async {
        guard let auditLogger else { return }
        await auditLogger.record(
            SecurityAuditEvent(
                sessionID: activeSessionID,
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
