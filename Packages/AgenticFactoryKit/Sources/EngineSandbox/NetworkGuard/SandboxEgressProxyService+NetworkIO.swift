// ABOUTME: EngineSandbox/NetworkGuard/SandboxEgressProxyService+NetworkIO.swift
// ROLE: Парсинг HTTP/CONNECT заголовков, проверка Proxy-Authorization, генерация токена и примитивы Network.framework для SandboxEgressProxyService.
// BOUNDARIES: nonisolated, SE-0458; запрещены хранение состояния актора, импорт CryptoKit и прыжки на @MainActor.
// CONTEXT: Обеспечивает низкоуровневый разбор прокси-запросов и TCP-туннелирование поверх NWConnection для SandboxEgressProxyService.

import CommonFoundation
import Darwin
import Dispatch
import Domain
import Foundation
import Network

extension SandboxEgressProxyService {
    private enum RequestParseTokens {
        static let requestLineMaxSplits = 2
        static let requestLinePartsCount = 3
        static let connectionHeaderLower = "connection"
        static let connectionCloseHeader = "Connection: close"
        static let hostHeaderPrefix = "Host: "
        static let connectTimeoutSeconds = 15
    }

    private struct ParsedHeaders {
        let proxyAuth: String?
        let hostHeader: String?
        let cleanHeaders: [String]
    }

    // MARK: - Парсинг HTTP/CONNECT заголовков и I/O примитивы Network.framework

    nonisolated static func parseProxyRequest(headerBytes: Data, bodyRemainder: Data) -> ParsedProxyRequest? {
        guard let rawText = String(data: headerBytes, encoding: .utf8) else { return nil }
        let lines = rawText.components(separatedBy: Wire.crlf)
        guard let requestLine = lines.first,
              !SandboxHTTPWireSanitizer.containsDisallowedLineBytes(requestLine) else {
            return nil
        }
        let parts = requestLine.split(
            separator: SandboxTokens.spaceCharacter,
            maxSplits: RequestParseTokens.requestLineMaxSplits,
            omittingEmptySubsequences: false
        )
        guard parts.count == RequestParseTokens.requestLinePartsCount else { return nil }
        let method = String(parts[0])
        let rawTarget = String(parts[1])
        let httpVersion = String(parts[2])
        guard SandboxHTTPWireSanitizer.isValidHTTPMethodToken(method),
              SandboxHTTPWireSanitizer.isValidRequestTarget(rawTarget),
              SandboxHTTPWireSanitizer.isValidHTTPVersion(httpVersion),
              let parsedHeaders = parseHTTPHeaders(from: lines.dropFirst()) else {
            return nil
        }

        if method.uppercased() == Wire.connectMethod {
            guard let (host, port) = splitHostPort(rawTarget, defaultPort: Wire.defaultHTTPSPort) else { return nil }
            return ParsedProxyRequest(
                isConnectTunnel: true,
                targetHost: host,
                targetPort: port,
                proxyAuthHeader: parsedHeaders.proxyAuth,
                forwardedHTTPHeaderData: nil,
                initialBodyRemainder: bodyRemainder
            )
        }
        guard let (host, port, originPath) = extractHTTPTarget(
                  rawTarget: rawTarget,
                  fallbackHostHeader: parsedHeaders.hostHeader
              ),
              SandboxHTTPWireSanitizer.isValidRequestTarget(originPath) else {
            return nil
        }
        let rebuilt = rebuildPlainHTTPHeaders(
            method: method,
            originPath: originPath,
            httpVersion: httpVersion,
            host: host,
            port: port,
            cleanHeaders: parsedHeaders.cleanHeaders
        )
        return ParsedProxyRequest(
            isConnectTunnel: false,
            targetHost: host,
            targetPort: port,
            proxyAuthHeader: parsedHeaders.proxyAuth,
            forwardedHTTPHeaderData: rebuilt,
            initialBodyRemainder: bodyRemainder
        )
    }

    private nonisolated static func rebuildPlainHTTPHeaders(
        method: String,
        originPath: String,
        httpVersion: String,
        host: String,
        port: UInt16,
        cleanHeaders: [String]
    ) -> Data {
        let formattedHost = host.contains(":") ? "[\(host)]" : host
        let canonicalHostHeader = port == Wire.defaultHTTPPort
            ? "\(RequestParseTokens.hostHeaderPrefix)\(formattedHost)"
            : "\(RequestParseTokens.hostHeaderPrefix)\(formattedHost):\(port)"
        let outboundHeaders = [canonicalHostHeader] + cleanHeaders + [RequestParseTokens.connectionCloseHeader]
        return Data((["\(method) \(originPath) \(httpVersion)"] + outboundHeaders + ["", ""])
            .joined(separator: Wire.crlf).utf8)
    }

    private nonisolated static func parseHTTPHeaders(from lines: ArraySlice<String>) -> ParsedHeaders? {
        var proxyAuth: String?
        var hostHeader: String?
        var cleanHeaders: [String] = []
        for line in lines where !line.isEmpty {
            guard !SandboxHTTPWireSanitizer.containsDisallowedLineBytes(line),
                  let colon = line.firstIndex(of: ":") else {
                return nil
            }
            let rawKey = line[..<colon].trimmingCharacters(in: .whitespaces)
            let key = rawKey.lowercased()
            let val = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard SandboxHTTPWireSanitizer.isCleanHeaderLine(name: rawKey, value: val) else {
                return nil
            }
            if key == Wire.proxyAuthHeaderLower {
                proxyAuth = val
                continue
            }
            if key == Wire.proxyConnectionHeaderLower || key == RequestParseTokens.connectionHeaderLower {
                continue
            }
            if key == Wire.hostHeaderLower {
                if hostHeader == nil {
                    hostHeader = val
                }
                continue
            }
            cleanHeaders.append("\(rawKey): \(val)")
        }
        return ParsedHeaders(proxyAuth: proxyAuth, hostHeader: hostHeader, cleanHeaders: cleanHeaders)
    }

    private nonisolated static func extractHTTPTarget(
        rawTarget: String,
        fallbackHostHeader: String?
    ) -> (String, UInt16, String)? {
        if let comps = URLComponents(string: rawTarget),
           comps.scheme?.lowercased() == Wire.httpSchemeLower,
           let host = comps.host,
           !host.isEmpty {
            let port = comps.port.flatMap(UInt16.init(exactly:)) ?? Wire.defaultHTTPPort
            let path = comps.percentEncodedPath.isEmpty ? SandboxTokens.pathSeparator : comps.percentEncodedPath
            return (host, port, comps.percentEncodedQuery.map { "\(path)?\($0)" } ?? path)
        }
        if rawTarget.hasPrefix(SandboxTokens.pathSeparator),
           let fallbackHostHeader,
           let (host, port) = splitHostPort(fallbackHostHeader, defaultPort: Wire.defaultHTTPPort) {
            return (host, port, rawTarget)
        }
        return nil
    }

    private nonisolated static func splitHostPort(_ authority: String, defaultPort: UInt16) -> (String, UInt16)? {
        let trimmed = authority.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("["), let close = trimmed.firstIndex(of: "]") {
            let host = String(trimmed[trimmed.index(after: trimmed.startIndex) ..< close])
            let rest = trimmed[trimmed.index(after: close)...]
            if rest.isEmpty {
                return (host, defaultPort)
            }
            guard rest.first == ":", let port = UInt16(rest.dropFirst()), port > 0 else { return nil }
            return (host, port)
        }
        if let colon = trimmed.lastIndex(of: ":"),
           !trimmed[..<colon].contains(":"),
           let port = UInt16(trimmed[trimmed.index(after: colon)...]),
           port > 0 {
            return (String(trimmed[..<colon]), port)
        }
        return (trimmed, defaultPort)
    }

    nonisolated static func extractProxyBasicCredentials(
        headerValue: String?
    ) -> (username: String, token: String)? {
        guard let headerValue, headerValue.lowercased().hasPrefix(Wire.basicPrefixLower) else { return nil }
        let encoded = String(headerValue.dropFirst(Wire.basicPrefixLower.count)).trimmingCharacters(in: .whitespaces)
        guard let decoded = Data(base64Encoded: encoded),
              let raw = String(data: decoded, encoding: .utf8),
              let separatorIndex = raw.firstIndex(of: ":") else { return nil }
        let username = String(raw[..<separatorIndex])
        let token = String(raw[raw.index(after: separatorIndex)...])
        return (username, token)
    }

    nonisolated static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let expected = Array(lhs.utf8)
        let actual = Array(rhs.utf8)
        guard expected.count == actual.count else { return false }
        return zip(expected, actual).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    nonisolated static func matchesAllowedDomains(_ domain: String, in allowedSet: Set<String>) -> Bool {
        if allowedSet.contains(domain) {
            return true
        }
        return allowedSet.contains { pattern in
            LocalPermissionTokens.matchesDomainPattern(pattern, candidateDomain: domain)
        }
    }

    nonisolated static func generateCryptographicAuthToken() -> String {
        var entropy = [UInt8](repeating: 0, count: Wire.authTokenEntropyBytes)
        // Буфер entropy фиксированного размера заполняется синхронно в пределах вызова arc4random_buf.
        unsafe Darwin.arc4random_buf(&entropy, entropy.count)
        return String(SHA256Digest.hex(for: entropy).prefix(Wire.authTokenHexLength))
    }

    nonisolated static func waitUntilListenerReady(
        _ listener: NWListener,
        on queue: DispatchQueue
    ) async throws -> UInt16 {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let box = MutexBox<CheckedContinuation<UInt16, any Error>?>(continuation)
                listener.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        guard let cont = box.swap(nil) else { return }
                        listener.stateUpdateHandler = nil
                        if let rawPort = listener.port?.rawValue, rawPort > 0 {
                            cont.resume(returning: rawPort)
                        } else {
                            cont.resume(throwing: SandboxEgressProxyError.missingAssignedPort)
                        }
                    case let .failed(err):
                        guard let cont = box.swap(nil) else { return }
                        listener.stateUpdateHandler = nil
                        cont
                            .resume(throwing: SandboxEgressProxyError
                                .listenerSetupFailed(reason: err.localizedDescription))
                    case .cancelled:
                        guard let cont = box.swap(nil) else { return }
                        listener.stateUpdateHandler = nil
                        cont.resume(throwing: CancellationError())
                    default:
                        break
                    }
                }
                if Task.isCancelled {
                    if let cont = box.swap(nil) {
                        listener.stateUpdateHandler = nil
                        listener.cancel()
                        cont.resume(throwing: CancellationError())
                    }
                    return
                }
                listener.start(queue: queue)
            }
        } onCancel: {
            listener.cancel()
        }
    }

    nonisolated static func startConnection(
        _ connection: NWConnection,
        on queue: DispatchQueue
    ) async throws {
        try await withConnectionTimeout(seconds: RequestParseTokens.connectTimeoutSeconds, connection: connection) {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let box = MutexBox<CheckedContinuation<Void, any Error>?>(continuation)
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        connection.stateUpdateHandler = nil
                        box.swap(nil)?.resume()
                    case let .failed(err):
                        connection.stateUpdateHandler = nil
                        box.swap(nil)?.resume(throwing: err)
                    case .cancelled:
                        connection.stateUpdateHandler = nil
                        box.swap(nil)?.resume(throwing: CancellationError())
                    default:
                        break
                    }
                }
                if Task.isCancelled {
                    connection.stateUpdateHandler = nil
                    connection.cancel()
                    box.swap(nil)?.resume(throwing: CancellationError())
                    return
                }
                connection.start(queue: queue)
            }
        }
    }

    private nonisolated static func withConnectionTimeout<T: Sendable>(
        seconds: Int,
        connection: NWConnection,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withTaskCancellationHandler {
            try await withThrowingTaskGroup(of: T.self) { group in
                group.addTask {
                    try await operation()
                }
                group.addTask {
                    try await Task.sleep(for: .seconds(seconds))
                    connection.cancel()
                    throw CancellationError()
                }
                guard let result = try await group.next() else {
                    throw CancellationError()
                }
                group.cancelAll()
                return result
            }
        } onCancel: {
            connection.cancel()
        }
    }

    nonisolated static func readUntilHeaderEnd(from connection: NWConnection) async throws -> (Data, Data)? {
        var acc = Data()
        while acc.count < Wire.maxHeaderBytes {
            let (chunk, isComplete) = try await receiveOnce(from: connection)
            if let chunk, !chunk.isEmpty {
                acc.append(chunk)
                if let range = acc.range(of: Wire.headerTerminator) {
                    return (acc.subdata(in: 0 ..< range.lowerBound), acc.subdata(in: range.upperBound ..< acc.count))
                }
            }
            if isComplete {
                return nil
            }
        }
        return nil
    }

    nonisolated static func pumpBytes(from source: NWConnection, to destination: NWConnection) async {
        while !Task.isCancelled {
            do {
                let (chunk, isComplete) = try await receiveOnce(from: source)
                if let chunk, !chunk.isEmpty {
                    try await sendAll(chunk, on: destination)
                }
                if isComplete {
                    try? await sendFinalEOF(on: destination)
                    break
                }
            } catch {
                break
            }
        }
    }

    private nonisolated static func receiveOnce(from connection: NWConnection) async throws -> (Data?, Bool) {
        try await withConnectionTimeout(
            seconds: SandboxTokens.proxyConnectionIdleTimeoutSeconds,
            connection: connection
        ) {
            try await withCheckedThrowingContinuation { cont in
                connection
                    .receive(minimumIncompleteLength: 1, maximumLength: Wire.relayChunkBytes) { data, _, done, err in
                        if let err {
                            cont.resume(throwing: err)
                        } else {
                            cont.resume(returning: (data, done))
                        }
                    }
            }
        }
    }

    nonisolated static func sendAll(_ data: Data, on connection: NWConnection) async throws {
        try await withConnectionTimeout(
            seconds: SandboxTokens.proxyConnectionIdleTimeoutSeconds,
            connection: connection
        ) {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, any Error>) in
                connection.send(content: data, completion: .contentProcessed { err in
                    if let err {
                        cont.resume(throwing: err)
                    } else {
                        cont.resume()
                    }
                })
            }
        }
    }

    private nonisolated static func sendFinalEOF(on connection: NWConnection) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, any Error>) in
            connection.send(
                content: nil,
                contentContext: .finalMessage,
                isComplete: true,
                completion: .contentProcessed { err in
                    if let err {
                        cont.resume(throwing: err)
                    } else {
                        cont.resume()
                    }
                }
            )
        }
    }
}
