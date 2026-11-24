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
