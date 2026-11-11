//
//  SandboxEgressProxyService.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Network
//  Локальный loopback HTTP/CONNECT прокси на Network.framework с криптостойкой Proxy-Authorization аутентификацией, политикой доменов и защитой от SSRF/DNS-Rebinding (AC-5, AC-6, AC-7 / Actor Isolation / Sendable)
//

import CryptoKit
import Dispatch
import Foundation
import Network
import Synchronization

/// Дескриптор активного сессионного loopback-прокси для инжекции в `SeatbeltProfileBuilder` и `CleanEnvironmentBuilder` (`AC-5`, `AC-7`).
nonisolated public struct SandboxEgressProxyEndpoint: Sendable, Equatable, Codable {
    public static let defaultLoopbackHost = SandboxTokens.loopbackIPv4Address
    public static let defaultAuthUsername = SandboxTokens.proxyAuthDefaultUsername

    public let host: String
    public let port: UInt16
    public let authUsername: String
    public let authToken: String

    public init(
        host: String = Self.defaultLoopbackHost,
        port: UInt16,
        authUsername: String = Self.defaultAuthUsername,
        authToken: String
    ) {
        self.host = host
        self.port = port
        self.authUsername = authUsername
        self.authToken = authToken
    }

    public var proxyURLString: String {
        "http://\(authUsername):\(authToken)@\(host):\(port)"
    }
}

/// Ошибки жизненного цикла `SandboxEgressProxyService` (`AC-5`).
nonisolated public enum SandboxEgressProxyError: Error, LocalizedError, Sendable, Equatable {
    case listenerSetupFailed(reason: String)
    case missingAssignedPort

    public var errorDescription: String? {
        switch self {
        case let .listenerSetupFailed(reason):
            return "Failed to start loopback egress proxy listener: \(reason)"
        case .missingAssignedPort:
            return "Loopback egress proxy listener became ready without an assigned TCP port."
        }
    }
}

/// Тип асинхронного делегата авторизации исходящего сетевого домена (`(normalizedDomain, port) -> isAllowed` — `AC-7`).
public typealias SandboxDomainAuthorizationHandler = @Sendable (String, UInt16) async -> Bool

/// Протокол управления локальным исходящим прокси сессии (`AC-5`, `AC-7`).
nonisolated public protocol SandboxEgressProxying: Sendable {
    func start() async throws -> SandboxEgressProxyEndpoint
    func stop() async
    func currentEndpoint() async -> SandboxEgressProxyEndpoint?
    func setDomainAuthorizationHandler(_ handler: SandboxDomainAuthorizationHandler?) async
    func allowDomainForSession(_ domain: String) async
    func clearAllowedSessionDomains() async
    func allowedSessionDomains() async -> Set<String>
    func updateAllowedLoopbackPorts(_ ports: Set<UInt16>) async
}

/// Актор локального прокси на `127.0.0.1:<ephemeralPort>`, проверяющий `Proxy-Authorization`, белый список доменов и `PrivateIPRangeGuard` (`AC-5`, `AC-6`, `AC-7`).
public actor SandboxEgressProxyService: SandboxEgressProxying {
    private enum Wire {
        static let queueLabel = "com.mcp-coop.agentic-factory.egress-proxy"
        static let headerTerminator = Data([0x0D, 0x0A, 0x0D, 0x0A])
        static let crlf = "\r\n"
        static let maxHeaderBytes = 65_536
        static let relayChunkBytes = 65_536
        static let connectMethod = "CONNECT"
        static let defaultHTTPPort: UInt16 = 80
        static let defaultHTTPSPort: UInt16 = 443
        static let proxyAuthHeaderLower = "proxy-authorization"
        static let proxyConnectionHeaderLower = "proxy-connection"
        static let hostHeaderLower = "host"
        static let basicPrefixLower = "basic "
        static let wildcardDomainPrefix = "*."
        static let response200Established = Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8)
        static let response400BadRequest = Data("HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n".utf8)
        static let response403Forbidden = Data("HTTP/1.1 403 Forbidden\r\nConnection: close\r\nContent-Length: 0\r\n\r\n".utf8)
        static let response407AuthRequired = Data(
            "HTTP/1.1 407 Proxy Authentication Required\r\nProxy-Authenticate: Basic realm=\"MCP Coop Sandbox Proxy\"\r\nConnection: close\r\nContent-Length: 0\r\n\r\n".utf8
        )
        static let response502BadGateway = Data("HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\nContent-Length: 0\r\n\r\n".utf8)
    }

    private struct ParsedProxyRequest: Sendable {
        let isConnectTunnel: Bool
        let targetHost: String
        let targetPort: UInt16
        let proxyAuthHeader: String?
        let forwardedHTTPHeaderData: Data?
        let initialBodyRemainder: Data
    }

    private let networkQueue = DispatchQueue(label: Wire.queueLabel, qos: .userInitiated)
    private var listener: NWListener?
    private var endpoint: SandboxEgressProxyEndpoint?
    private var sessionAllowedDomains: Set<String>
    private var allowedLoopbackPorts: Set<UInt16>
    private var domainAuthorizationHandler: SandboxDomainAuthorizationHandler?
    private var pendingDomainChecks: [String: Task<Bool, Never>] = [:]
    private var activeTasks: [UUID: Task<Void, Never>] = [:]

    public init(
        initialAllowedDomains: Set<String> = [],
        allowedLoopbackPorts: Set<UInt16> = [],
        domainAuthorizationHandler: SandboxDomainAuthorizationHandler? = nil
    ) {
        self.sessionAllowedDomains = Set(initialAllowedDomains.map(Self.normalizeDomain).filter { !$0.isEmpty })
        self.allowedLoopbackPorts = allowedLoopbackPorts
        self.domainAuthorizationHandler = domainAuthorizationHandler
    }

    public func setDomainAuthorizationHandler(_ handler: SandboxDomainAuthorizationHandler?) {
        self.domainAuthorizationHandler = handler
    }

    public func allowDomainForSession(_ domain: String) {
        let normalized = Self.normalizeDomain(domain)
        if !normalized.isEmpty { sessionAllowedDomains.insert(normalized) }
    }

    public func clearAllowedSessionDomains() {
        sessionAllowedDomains.removeAll()
    }

    public func allowedSessionDomains() -> Set<String> { sessionAllowedDomains }
    public func updateAllowedLoopbackPorts(_ ports: Set<UInt16>) { allowedLoopbackPorts = ports }
    public func currentEndpoint() -> SandboxEgressProxyEndpoint? { endpoint }

    public func start() async throws -> SandboxEgressProxyEndpoint {
        if let existing = endpoint, listener != nil { return existing }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(SandboxEgressProxyEndpoint.defaultLoopbackHost),
            port: .any
        )
        let nwListener: NWListener
        do { nwListener = try NWListener(using: parameters) }
        catch { throw SandboxEgressProxyError.listenerSetupFailed(reason: error.localizedDescription) }

        let token = Self.generateCryptographicAuthToken()
        nwListener.newConnectionHandler = { [weak self] connection in
            guard let self else { connection.cancel(); return }
            Task { await self.acceptConnection(connection) }
        }

        let boundPort = try await Self.waitUntilListenerReady(nwListener, on: networkQueue)
        let resolved = SandboxEgressProxyEndpoint(port: boundPort, authToken: token)
        self.listener = nwListener
        self.endpoint = resolved
        return resolved
    }

    public func stop() {
        listener?.newConnectionHandler = nil
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil
        endpoint = nil
        for (_, task) in pendingDomainChecks { task.cancel() }
        pendingDomainChecks.removeAll()
        for (_, task) in activeTasks { task.cancel() }
        activeTasks.removeAll()
    }

    /// Нормализует доменное имя (lowercase, снятие квадратных скобок и завершающей точки `.` — `AC-7`).
    nonisolated public static func normalizeDomain(_ rawHost: String) -> String {
        var value = rawHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.hasPrefix("[") && value.hasSuffix("]") && value.count >= 2 {
            value = String(value.dropFirst().dropLast())
        }
        while value.hasSuffix(".") { value.removeLast() }
        return value
    }

    // MARK: - Авторизация домена, резолвинг IP и двунаправленный прокси-памп

    private func acceptConnection(_ client: NWConnection) {
        guard let activeEndpoint = endpoint else { client.cancel(); return }
        let taskID = UUID(), queue = networkQueue
        activeTasks[taskID] = Task { [weak self] in
            defer { Task { await self?.removeActiveTask(id: taskID) } }
            await Self.serveClientConnection(client, endpoint: activeEndpoint, queue: queue, service: self)
        }
    }

    private func removeActiveTask(id: UUID) { activeTasks.removeValue(forKey: id) }

    private func authorizeAndResolveTarget(rawHost: String, port: UInt16) async -> String? {
        let normalizedDomain = Self.normalizeDomain(rawHost)
        guard !normalizedDomain.isEmpty, port > 0, await evaluateDomainPolicy(normalizedDomain, port: port) else {
            return nil
        }
        let loopbackPorts = allowedLoopbackPorts
        return try? await Self.resolveHostConcurrently(normalizedDomain, port: port, allowedLoopbackPorts: loopbackPorts)
    }

    private func evaluateDomainPolicy(_ normalizedDomain: String, port: UInt16) async -> Bool {
        if Self.matchesAllowedDomains(normalizedDomain, in: sessionAllowedDomains) { return true }
        if let inFlight = pendingDomainChecks[normalizedDomain] { return await inFlight.value }
        guard let handler = domainAuthorizationHandler else { return false }
        let checkTask = Task<Bool, Never> { await handler(normalizedDomain, port) }
        pendingDomainChecks[normalizedDomain] = checkTask
        let approved = await checkTask.value
        pendingDomainChecks.removeValue(forKey: normalizedDomain)
        return approved
    }

    @concurrent
    nonisolated private static func resolveHostConcurrently(_ host: String, port: UInt16, allowedLoopbackPorts: Set<UInt16>) async throws -> String {
        try PrivateIPRangeGuard.resolveAndValidateHost(host, port: port, allowedLoopbackPorts: allowedLoopbackPorts)
    }

    nonisolated private static func serveClientConnection(
        _ client: NWConnection,
        endpoint: SandboxEgressProxyEndpoint,
        queue: DispatchQueue,
        service: SandboxEgressProxyService?
    ) async {
        defer { client.cancel() }
        do {
            try await startConnection(client, on: queue)
            guard let (headerBytes, remainder) = try await readUntilHeaderEnd(from: client),
                  let parsed = parseProxyRequest(headerBytes: headerBytes, bodyRemainder: remainder) else {
                try? await sendAll(Wire.response400BadRequest, on: client); return
            }
            guard verifyProxyAuthorization(headerValue: parsed.proxyAuthHeader, endpoint: endpoint) else {
                try? await sendAll(Wire.response407AuthRequired, on: client); return
            }
            guard let service,
                  let resolvedIP = await service.authorizeAndResolveTarget(rawHost: parsed.targetHost, port: parsed.targetPort),
                  let nwPort = NWEndpoint.Port(rawValue: parsed.targetPort) else {
                try? await sendAll(Wire.response403Forbidden, on: client); return
            }

            let upstream = NWConnection(host: NWEndpoint.Host(resolvedIP), port: nwPort, using: .tcp)
            defer { upstream.cancel() }
            do { try await startConnection(upstream, on: queue) }
            catch { try? await sendAll(Wire.response502BadGateway, on: client); return }

            if parsed.isConnectTunnel {
                try await sendAll(Wire.response200Established, on: client)
                if !parsed.initialBodyRemainder.isEmpty { try await sendAll(parsed.initialBodyRemainder, on: upstream) }
            } else if let forwardedHeaders = parsed.forwardedHTTPHeaderData {
                try await sendAll(forwardedHeaders, on: upstream)
                if !parsed.initialBodyRemainder.isEmpty { try await sendAll(parsed.initialBodyRemainder, on: upstream) }
            }

            await withTaskGroup(of: Void.self) { group in
                group.addTask { await pumpBytes(from: client, to: upstream) }
                group.addTask { await pumpBytes(from: upstream, to: client) }
                await group.next()
                upstream.cancel(); client.cancel()
            }
        } catch { client.cancel() }
    }

    // MARK: - Парсинг HTTP/CONNECT заголовков и I/O примитивы Network.framework

    nonisolated private static func parseProxyRequest(headerBytes: Data, bodyRemainder: Data) -> ParsedProxyRequest? {
        guard let rawText = String(data: headerBytes, encoding: .utf8) else { return nil }
        let lines = rawText.components(separatedBy: Wire.crlf)
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard parts.count == 3 else { return nil }
        let method = String(parts[0]), rawTarget = String(parts[1]), httpVersion = String(parts[2])

        var proxyAuth: String?, hostHeader: String?, cleanHeaders: [String] = []
        for line in lines.dropFirst() where !line.isEmpty {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let val = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if key == Wire.proxyAuthHeaderLower { proxyAuth = val; continue }
            if key == Wire.proxyConnectionHeaderLower { continue }
            if key == Wire.hostHeaderLower { hostHeader = val }
            cleanHeaders.append(line)
        }

        if method.uppercased() == Wire.connectMethod {
            guard let (host, port) = splitHostPort(rawTarget, defaultPort: Wire.defaultHTTPSPort) else { return nil }
            return ParsedProxyRequest(isConnectTunnel: true, targetHost: host, targetPort: port, proxyAuthHeader: proxyAuth, forwardedHTTPHeaderData: nil, initialBodyRemainder: bodyRemainder)
        }
        guard let (host, port, originPath) = extractHTTPTarget(rawTarget: rawTarget, fallbackHostHeader: hostHeader) else { return nil }
        let rebuilt = Data((["\(method) \(originPath) \(httpVersion)"] + cleanHeaders + ["", ""]).joined(separator: Wire.crlf).utf8)
        return ParsedProxyRequest(isConnectTunnel: false, targetHost: host, targetPort: port, proxyAuthHeader: proxyAuth, forwardedHTTPHeaderData: rebuilt, initialBodyRemainder: bodyRemainder)
    }

    nonisolated private static func extractHTTPTarget(rawTarget: String, fallbackHostHeader: String?) -> (String, UInt16, String)? {
        if let comps = URLComponents(string: rawTarget), comps.scheme?.lowercased() == "http", let host = comps.host, !host.isEmpty {
            let port = comps.port.flatMap(UInt16.init(exactly:)) ?? Wire.defaultHTTPPort
            let path = comps.percentEncodedPath.isEmpty ? "/" : comps.percentEncodedPath
            return (host, port, comps.percentEncodedQuery.map { "\(path)?\($0)" } ?? path)
        }
        if rawTarget.hasPrefix("/"), let fallbackHostHeader, let (host, port) = splitHostPort(fallbackHostHeader, defaultPort: Wire.defaultHTTPPort) {
            return (host, port, rawTarget)
        }
        return nil
    }

    nonisolated private static func splitHostPort(_ authority: String, defaultPort: UInt16) -> (String, UInt16)? {
        let trimmed = authority.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("["), let close = trimmed.firstIndex(of: "]") {
            let host = String(trimmed[trimmed.index(after: trimmed.startIndex)..<close])
            let rest = trimmed[trimmed.index(after: close)...]
            if rest.isEmpty { return (host, defaultPort) }
            guard rest.first == ":", let port = UInt16(rest.dropFirst()), port > 0 else { return nil }
            return (host, port)
        }
        if let colon = trimmed.lastIndex(of: ":"), !trimmed[..<colon].contains(":"),
           let port = UInt16(trimmed[trimmed.index(after: colon)...]), port > 0 {
            return (String(trimmed[..<colon]), port)
        }
        return (trimmed, defaultPort)
    }

    nonisolated private static func verifyProxyAuthorization(headerValue: String?, endpoint: SandboxEgressProxyEndpoint) -> Bool {
        guard let headerValue, headerValue.lowercased().hasPrefix(Wire.basicPrefixLower) else { return false }
        let encoded = String(headerValue.dropFirst(Wire.basicPrefixLower.count)).trimmingCharacters(in: .whitespaces)
        guard let decoded = Data(base64Encoded: encoded) else { return false }
        let expected = Array("\(endpoint.authUsername):\(endpoint.authToken)".utf8), actual = Array(decoded)
        guard expected.count == actual.count else { return false }
        return zip(expected, actual).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    nonisolated private static func matchesAllowedDomains(_ domain: String, in allowedSet: Set<String>) -> Bool {
        if allowedSet.contains(domain) { return true }
        return allowedSet.contains { pattern in
            guard pattern.hasPrefix(Wire.wildcardDomainPrefix) else { return false }
            let suffix = String(pattern.dropFirst(1))
            return domain.hasSuffix(suffix) && domain.count > suffix.count
        }
    }

    nonisolated private static func generateCryptographicAuthToken() -> String {
        let keyData = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        return String(SandboxTokens.sha256Hex(for: keyData).prefix(32))
    }

    nonisolated private static func waitUntilListenerReady(_ listener: NWListener, on queue: DispatchQueue) async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            let box = Mutex<CheckedContinuation<UInt16, any Error>?>(continuation)
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if let cont = box.withLock({ defer { $0 = nil }; return $0 }) {
                        if let rawPort = listener.port?.rawValue, rawPort > 0 { cont.resume(returning: rawPort) }
                        else { cont.resume(throwing: SandboxEgressProxyError.missingAssignedPort) }
                    }
                case let .failed(err):
                    box.withLock { defer { $0 = nil }; return $0 }?.resume(throwing: SandboxEgressProxyError.listenerSetupFailed(reason: err.localizedDescription))
                case .cancelled:
                    box.withLock { defer { $0 = nil }; return $0 }?.resume(throwing: CancellationError())
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }

    nonisolated private static func startConnection(_ connection: NWConnection, on queue: DispatchQueue) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let box = Mutex<CheckedContinuation<Void, any Error>?>(continuation)
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: box.withLock { defer { $0 = nil }; return $0 }?.resume()
                case let .failed(err): box.withLock { defer { $0 = nil }; return $0 }?.resume(throwing: err)
                case .cancelled: box.withLock { defer { $0 = nil }; return $0 }?.resume(throwing: CancellationError())
                default: break
                }
            }
            connection.start(queue: queue)
        }
    }

    nonisolated private static func readUntilHeaderEnd(from connection: NWConnection) async throws -> (Data, Data)? {
        var acc = Data()
        while acc.count < Wire.maxHeaderBytes {
            let (chunk, isComplete) = try await receiveOnce(from: connection)
            if let chunk, !chunk.isEmpty {
                acc.append(chunk)
                if let r = acc.range(of: Wire.headerTerminator) {
                    return (acc.subdata(in: 0..<r.lowerBound), acc.subdata(in: r.upperBound..<acc.count))
                }
            }
            if isComplete { return nil }
        }
        return nil
    }

    nonisolated private static func pumpBytes(from source: NWConnection, to destination: NWConnection) async {
        while !Task.isCancelled {
            do {
                let (chunk, isComplete) = try await receiveOnce(from: source)
                if let chunk, !chunk.isEmpty { try await sendAll(chunk, on: destination) }
                if isComplete { try? await sendFinalEOF(on: destination); break }
            } catch { break }
        }
    }

    nonisolated private static func receiveOnce(from connection: NWConnection) async throws -> (Data?, Bool) {
        try await withCheckedThrowingContinuation { cont in
            connection.receive(minimumIncompleteLength: 1, maximumLength: Wire.relayChunkBytes) { data, _, done, err in
                if let err { cont.resume(throwing: err) } else { cont.resume(returning: (data, done)) }
            }
        }
    }

    nonisolated private static func sendAll(_ data: Data, on connection: NWConnection) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, any Error>) in
            connection.send(content: data, completion: .contentProcessed { err in
                if let err { cont.resume(throwing: err) } else { cont.resume() }
            })
        }
    }

    nonisolated private static func sendFinalEOF(on connection: NWConnection) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, any Error>) in
            connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { err in
                if let err { cont.resume(throwing: err) } else { cont.resume() }
            })
        }
    }
}
