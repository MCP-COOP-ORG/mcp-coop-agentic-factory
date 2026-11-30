// ABOUTME: EngineSandbox/NetworkGuard/ZeroSecretGatewayService+NetworkIO.swift
// ROLE: Сетевой ввод-вывод NWListener/NWConnection и транспортная обработка HTTP/1.1-запросов для ZeroSecretGatewayService.
// BOUNDARIES: nonisolated; запрещена бизнес-логика валидации Keychain/SSRF (изолирована в ZeroSecretGatewayService) и UI-зависимости.
// CONTEXT: Принимает локальные loopback-соединения и проксирует HTTP-запросы с подставленными заголовками для ZeroSecretGatewayService.

package import Domain
import Dispatch
import Foundation
import Network
import Security
import Synchronization

package extension ZeroSecretGatewayService {
    /// Курируемый каталог стандартных Zero-Secret маршрутов с проверкой наличия секрета в Keychain.
    static func defaultServiceBindings(
        keychainCheck: (_ keychainAccount: String) -> Bool = { _ in false }
    ) -> [ZeroSecretServiceBinding] {
        [
            ZeroSecretServiceBinding(
                serviceID: "github",
                displayName: "GitHub API",
                targetBaseURL: "https://api.github.com",
                allowedHost: "api.github.com",
                envVarOverrides: ["GITHUB_API_URL": SandboxTokens.zeroSecretGatewayURLTemplate],
                placeholderEnvVar: "GITHUB_TOKEN",
                keychainAccount: "coop.zero_secret.github",
                isKeychainConfigured: keychainCheck("coop.zero_secret.github")
            ),
            ZeroSecretServiceBinding(
                serviceID: "npm",
                displayName: "npm Registry",
                targetBaseURL: "https://registry.npmjs.org",
                allowedHost: "registry.npmjs.org",
                envVarOverrides: ["NPM_CONFIG_REGISTRY": SandboxTokens.zeroSecretGatewayURLTemplate],
                placeholderEnvVar: "NPM_TOKEN",
                keychainAccount: "coop.zero_secret.npm",
                isKeychainConfigured: keychainCheck("coop.zero_secret.npm")
            ),
            ZeroSecretServiceBinding(
                serviceID: "openai",
                displayName: "OpenAI API",
                targetBaseURL: "https://api.openai.com/v1",
                allowedHost: "api.openai.com",
                envVarOverrides: ["OPENAI_BASE_URL": SandboxTokens.zeroSecretGatewayURLTemplate],
                placeholderEnvVar: "OPENAI_API_KEY",
                keychainAccount: "coop.zero_secret.openai",
                isKeychainConfigured: keychainCheck("coop.zero_secret.openai")
            ),
            ZeroSecretServiceBinding(
                serviceID: "anthropic",
                displayName: "Anthropic API",
                targetBaseURL: "https://api.anthropic.com",
                allowedHost: "api.anthropic.com",
                injectionHeaderName: "x-api-key",
                injectionHeaderValuePrefix: "",
                envVarOverrides: ["ANTHROPIC_BASE_URL": SandboxTokens.zeroSecretGatewayURLTemplate],
                placeholderEnvVar: "ANTHROPIC_API_KEY",
                keychainAccount: "coop.zero_secret.anthropic",
                isKeychainConfigured: keychainCheck("coop.zero_secret.anthropic")
            )
        ]
    }
}

extension ZeroSecretGatewayService {
    struct ParsedHTTPRequest: Sendable {
        let method: String
        let path: String
        let headers: [String: String]
        let body: Data
    }

    func awaitListenerReady(_ nwListener: NWListener) async throws -> UInt16 {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let resumed = LockedFlag()
                nwListener.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        guard resumed.claim() else { return }
                        nwListener.stateUpdateHandler = nil
                        if let port = nwListener.port?.rawValue, port > 0 {
                            continuation.resume(returning: port)
                        } else {
                            continuation.resume(throwing: SandboxEgressProxyError.missingAssignedPort)
                        }
                    case let .failed(error):
                        guard resumed.claim() else { return }
                        nwListener.stateUpdateHandler = nil
                        continuation.resume(throwing: error)
                    case .cancelled:
                        guard resumed.claim() else { return }
                        nwListener.stateUpdateHandler = nil
                        continuation.resume(throwing: CancellationError())
                    default:
                        break
                    }
                }
                if Task.isCancelled {
                    if resumed.claim() {
                        nwListener.stateUpdateHandler = nil
                        nwListener.cancel()
                        continuation.resume(throwing: CancellationError())
                    }
                    return
                }
                nwListener.start(queue: networkQueue)
            }
        } onCancel: {
            nwListener.cancel()
        }
    }

    func acceptConnection(_ connection: NWConnection) {
        let taskID = UUID()
        let task = Task { [weak self] in
            guard let self else { return }
            await self.serveConnection(connection)
            await self.removeTask(id: taskID)
        }
        activeTasks[taskID] = task
    }

    func removeTask(id: UUID) {
        activeTasks.removeValue(forKey: id)
    }

    func serveConnection(_ connection: NWConnection) async {
        connection.start(queue: networkQueue)
        defer {
            connection.stateUpdateHandler = nil
            connection.cancel()
        }

        guard let rawData = await receiveHTTPRequestData(on: connection),
              let parsed = Self.parseRawHTTPRequest(rawData) else {
            let badRequest = ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusBadRequest,
                body: Data("Malformed HTTP request".utf8)
            )
            await sendHTTPResponse(badRequest, on: connection)
            return
        }

        let response = await handleHTTPRequest(
            method: parsed.method,
            path: parsed.path,
            headers: parsed.headers,
            body: parsed.body
        )
        await sendHTTPResponse(response, on: connection)
    }

    private func receiveHTTPRequestData(on connection: NWConnection) async -> Data? {
        await withTaskCancellationHandler {
            await withThrowingTaskGroup(of: Data?.self) { group in
                group.addTask {
                    await withCheckedContinuation { continuation in
                        connection.receive(
                            minimumIncompleteLength: 1,
                            maximumLength: SandboxTokens.zeroSecretMaxHeaderBytes
                        ) { data, _, _, _ in
                            continuation.resume(returning: data)
                        }
                    }
                }
                group.addTask {
                    try await Task.sleep(for: .seconds(SandboxTokens.zeroSecretRequestTimeoutSeconds))
                    connection.cancel()
                    return nil
                }
                let result: Data? = if let first = try? await group.next() {
                    first
                } else {
                    nil
                }
                group.cancelAll()
                return result
            }
        } onCancel: {
            connection.cancel()
        }
    }

    private func sendHTTPResponse(_ response: ZeroSecretHTTPResponse, on connection: NWConnection) async {
        var headerLines = ["HTTP/1.1 \(response.statusCode) OK"]
        for (key, value) in response.headers {
            headerLines.append("\(key): \(value)")
        }
        headerLines.append("\(Wire.contentLengthHeader): \(response.body.count)")
        headerLines.append(Wire.connectionCloseHeader)
        var payload = Data("\(headerLines.joined(separator: Wire.lineSeparator))\(Wire.headerBodySeparator)".utf8)
        payload.append(response.body)

        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                connection.send(content: payload, completion: .contentProcessed { _ in
                    continuation.resume()
                })
            }
        } onCancel: {
            connection.cancel()
        }
    }

    struct ForwardRequestInput {
        let method: String
        let baseURL: URL
        let subpath: String
        let targetHost: String
        let targetPort: UInt16
        let resolvedIP: String
        let binding: ZeroSecretServiceBinding
        let secret: String
        let normalizedHeaders: [String: String]
        let body: Data?
        let sessionID: UUID?
    }

    private struct ZeroSecretHTTPResponseError: Error {
        let response: ZeroSecretHTTPResponse
    }

    func performUpstreamRequest(_ input: ForwardRequestInput) async -> ZeroSecretHTTPResponse {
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
            if usesCustomURLSession {
                let (data, response) = try await urlSession.data(for: request)
                return buildResponse(from: data, urlResponse: response)
            }
            return try await performPinnedTLSRequest(
                request: request,
                targetURL: targetURL,
                targetHost: input.targetHost,
                targetPort: input.targetPort,
                resolvedIP: input.resolvedIP
            )
        } catch {
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusBadGateway,
                body: Data("Upstream request failed".utf8)
            )
        }
    }

    private func buildResponse(from data: Data, urlResponse: URLResponse) -> ZeroSecretHTTPResponse {
        let httpResponse = urlResponse as? HTTPURLResponse
        let statusCode = httpResponse?.statusCode ?? SandboxTokens.zeroSecretHTTPStatusOK
        var responseHeaders: [String: String] = [:]
        if let contentType = httpResponse?.value(forHTTPHeaderField: Wire.contentTypeHeader) {
            responseHeaders[Wire.contentTypeHeader] = contentType
        }
        return ZeroSecretHTTPResponse(statusCode: statusCode, headers: responseHeaders, body: data)
    }

    private func resolveValidatedTargetURL(
        _ input: ForwardRequestInput
    ) async -> Result<URL, ZeroSecretHTTPResponseError> {
        if input.subpath.hasPrefix(Wire.protocolRelativePrefix) || input.subpath.contains(Wire.schemeDelimiter) {
            await recordExfiltrationAttempt(
                sessionID: input.sessionID,
                summary: "Blocked host override attempt via subpath '\(input.subpath)' for '\(input.binding.serviceID)'.",
                target: input.subpath
            )
            return failureResult(
                status: SandboxTokens.zeroSecretHTTPStatusForbidden,
                message: "Target host override blocked"
            )
        }
        let cleanSubpath = input.subpath.hasPrefix("/") ? String(input.subpath.dropFirst()) : input.subpath
        guard let targetURL = cleanSubpath.isEmpty
            ? input.baseURL
            : URL(string: cleanSubpath, relativeTo: input.baseURL)?.absoluteURL else {
            return failureResult(status: SandboxTokens.zeroSecretHTTPStatusBadRequest, message: "Invalid target path")
        }
        guard targetURL.scheme?.lowercased() == Wire.httpsScheme,
              let resolvedHost = targetURL.host,
              LocalPermissionTokens.normalizeDomain(resolvedHost) == input.binding.allowedHost else {
            await recordExfiltrationAttempt(
                sessionID: input.sessionID,
                summary: "Blocked target host mismatch '\(targetURL.absoluteString)' for '\(input.binding.serviceID)'.",
                target: targetURL.absoluteString
            )
            return failureResult(
                status: SandboxTokens.zeroSecretHTTPStatusForbidden,
                message: "Target host override blocked"
            )
        }
        return .success(targetURL)
    }

    private func failureResult(status: Int, message: String) -> Result<URL, ZeroSecretHTTPResponseError> {
        .failure(ZeroSecretHTTPResponseError(response: ZeroSecretHTTPResponse(
            statusCode: status,
            body: Data(message.utf8)
        )))
    }

    private func performPinnedTLSRequest(
        request: URLRequest,
        targetURL: URL,
        targetHost: String,
        targetPort: UInt16,
        resolvedIP: String
    ) async throws -> ZeroSecretHTTPResponse {
        guard let nwPort = NWEndpoint.Port(rawValue: targetPort) else {
            throw URLError(.cannotConnectToHost)
        }
        let tlsOptions = NWProtocolTLS.Options()
        targetHost.withCString { cHost in
            unsafe sec_protocol_options_set_tls_server_name(tlsOptions.securityProtocolOptions, cHost)
        }
        let parameters = NWParameters(tls: tlsOptions, tcp: NWProtocolTCP.Options())
        let connection = NWConnection(host: NWEndpoint.Host(resolvedIP), port: nwPort, using: parameters)
        defer { connection.cancel() }

        try await SandboxEgressProxyService.startConnection(connection, on: networkQueue)
        let payload = try Self.serializeUpstreamHTTPRequest(
            request: request,
            targetURL: targetURL,
            targetHost: targetHost,
            targetPort: targetPort
        )
        try await SandboxEgressProxyService.sendAll(payload, on: connection)
        let rawResponse = try await Self.receiveFullHTTPResponse(from: connection)
        return Self.parseUpstreamHTTPResponse(rawResponse)
    }

    private static func receiveFullHTTPResponse(from connection: NWConnection) async throws -> Data {
        var buffer = Data()
        let maxBytes = SandboxTokens.zeroSecretMaxUpstreamResponseBytes
        while buffer.count < maxBytes {
            let (chunk, isComplete) = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (cont: CheckedContinuation<(Data?, Bool), any Error>) in
                    connection.receive(
                        minimumIncompleteLength: 1,
                        maximumLength: SandboxTokens.EgressProxy.relayChunkBytes
                    ) { data, _, done, error in
                        if let error {
                            cont.resume(throwing: error)
                        } else {
                            cont.resume(returning: (data, done))
                        }
                    }
                }
            } onCancel: {
                connection.cancel()
            }
            if let chunk, !chunk.isEmpty {
                let allowed = min(chunk.count, maxBytes - buffer.count)
                buffer.append(chunk.prefix(allowed))
            }
            if isComplete {
                break
            }
        }
        return buffer
    }
}

private final class LockedFlag: Sendable {
    private let flag = Mutex(false)

    func claim() -> Bool {
        flag.withLock { isClaimed in
            guard !isClaimed else { return false }
            isClaimed = true
            return true
        }
    }
}
