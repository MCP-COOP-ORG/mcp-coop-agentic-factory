// ABOUTME: EngineSandbox/NetworkGuard/ZeroSecretGatewayService+NetworkIO.swift
// ROLE: Сетевой ввод-вывод NWListener/NWConnection и HTTP/1.1-кодек для ZeroSecretGatewayService.
// BOUNDARIES: Запрещена бизнес-логика валидации Keychain/SSRF (находится в ZeroSecretGatewayService).
// CONTEXT: Модуль EngineSandbox (NetworkGuard) пакета AgenticFactoryKit.

package import Domain
import Dispatch
import Foundation
import Network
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
        try await withCheckedThrowingContinuation { continuation in
            let resumed = LockedFlag()
            nwListener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    guard resumed.claim() else { return }
                    if let port = nwListener.port?.rawValue, port > 0 {
                        continuation.resume(returning: port)
                    } else {
                        continuation.resume(throwing: SandboxEgressProxyError.missingAssignedPort)
                    }
                case let .failed(error):
                    guard resumed.claim() else { return }
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            nwListener.start(queue: networkQueue)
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
        defer { connection.cancel() }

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
        await withCheckedContinuation { continuation in
            connection.receive(
                minimumIncompleteLength: 1,
                maximumLength: SandboxTokens.zeroSecretMaxHeaderBytes
            ) { data, _, _, _ in
                continuation.resume(returning: data)
            }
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

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            connection.send(content: payload, completion: .contentProcessed { _ in
                continuation.resume()
            })
        }
    }

    static func parseRawHTTPRequest(_ data: Data) -> ParsedHTTPRequest? {
        guard let rawText = String(data: data, encoding: .utf8),
              let separatorRange = rawText.range(of: Wire.headerBodySeparator) else {
            return nil
        }
        let headerSection = String(rawText[..<separatorRange.lowerBound])
        let bodyText = String(rawText[separatorRange.upperBound...])
        let lines = headerSection.components(separatedBy: Wire.lineSeparator)
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colonIndex = line.firstIndex(of: ":") else { continue }
            let key = line[..<colonIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            let value = line[line.index(after: colonIndex)...].trimmingCharacters(in: .whitespacesAndNewlines)
            headers[key] = value
        }
        return ParsedHTTPRequest(
            method: String(parts[0]),
            path: String(parts[1]),
            headers: headers,
            body: Data(bodyText.utf8)
        )
    }

    struct ForwardRequestInput {
        let method: String
        let baseURL: URL
        let subpath: String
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
                sessionID: input.sessionID,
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
                sessionID: input.sessionID,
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
