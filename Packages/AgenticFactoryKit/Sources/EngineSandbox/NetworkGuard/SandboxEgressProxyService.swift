// ABOUTME: EngineSandbox/NetworkGuard/SandboxEgressProxyService.swift
// ROLE: Сессионный loopback HTTP/CONNECT прокси на Network.framework с Proxy-Authorization, белым списком доменов и анти-SSRF защитой.
// BOUNDARIES: nonisolated; запрещены дублирование SandboxEgressProxyEndpoint из Domain, импорт CryptoKit и прыжки на @MainActor.
// CONTEXT: Реализует SandboxEgressProxying, координируя фильтрацию исходящего трафика песочницы через EgressPolicyCoordinator и PrivateIPRangeGuard.

package import Domain
package import Foundation
import Darwin
import Dispatch
import Network

/// Ошибки жизненного цикла `SandboxEgressProxyService`.
enum SandboxEgressProxyError: Error, LocalizedError, Sendable, Equatable {
    case listenerSetupFailed(reason: String)
    case missingAssignedPort

    var errorDescription: String? {
        switch self {
        case let .listenerSetupFailed(reason):
            "Failed to start loopback egress proxy listener: \(reason)"
        case .missingAssignedPort:
            "Loopback egress proxy listener became ready without an assigned TCP port."
        }
    }
}

/// Асинхронный делегат авторизации исходящего сетевого домена `(normalizedDomain, port) -> isAllowed`.
package typealias SandboxDomainAuthorizationHandler = @Sendable (String, UInt16) async -> Bool

/// Асинхронный делегат авторизации исходящего сетевого домена с привязкой к `sessionID`.
package typealias SandboxSessionDomainAuthorizationHandler = @Sendable (String, UInt16, UUID?) async -> Bool

/// Протокол управления локальным исходящим прокси сессии.
package protocol SandboxEgressProxying: Sendable {
    func start(for sessionID: UUID?) async throws -> SandboxEgressProxyEndpoint
    func stop() async
    func currentEndpoint(for sessionID: UUID?) async -> SandboxEgressProxyEndpoint?
    func allowDomainForSession(_ domain: String, sessionID: UUID?) async
    func updateAllowedLoopbackPorts(_ ports: Set<UInt16>) async
    func updateAllowedLoopbackPorts(_ ports: Set<UInt16>, sessionID: UUID?) async
    func authorizeDomain(_ domain: String, port: UInt16, sessionID: UUID?) async -> Bool
}

package extension SandboxEgressProxying {
    func updateAllowedLoopbackPorts(_ ports: Set<UInt16>, sessionID _: UUID?) async {
        await updateAllowedLoopbackPorts(ports)
    }
}

/// Актор локального прокси на `127.0.0.1:<ephemeralPort>`, проверяющий `Proxy-Authorization`, политику доменов и
/// `PrivateIPRangeGuard`.
package actor SandboxEgressProxyService: SandboxEgressProxying {
    typealias Wire = SandboxTokens.EgressProxy

    struct ParsedProxyRequest: Sendable {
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
    private var inFlightStartTask: Task<SandboxEgressProxyEndpoint, any Error>?
    private var startGeneration: UInt64 = 0
    private var sessionAllowedDomains: Set<String>
    private var sessionAllowedDomainsBySessionID: [UUID: Set<String>] = [:]
    private var authTokenBySessionID: [UUID: String] = [:]
    private var sessionIDByAuthToken: [String: UUID] = [:]
    private var globalAllowedLoopbackPorts: Set<UInt16>
    private var allowedLoopbackPortsBySessionID: [UUID: Set<UInt16>] = [:]
    private var domainAuthorizationHandler: SandboxDomainAuthorizationHandler?
    private var sessionDomainAuthorizationHandler: SandboxSessionDomainAuthorizationHandler?
    private let auditLogger: any SecurityAuditLogging?
    private var pendingDomainChecks: [String: Task<Bool, Never>] = [:]
    private var activeTasks: [UUID: Task<Void, Never>] = [:]

    package init(
        initialAllowedDomains: Set<String> = [],
        allowedLoopbackPorts: Set<UInt16> = [],
        domainAuthorizationHandler: SandboxDomainAuthorizationHandler? = nil,
        auditLogger: any SecurityAuditLogging? = SecurityAuditLedgerStore.shared
    ) {
        self.sessionAllowedDomains = Set(initialAllowedDomains.map(Self.normalizeDomain).filter { !$0.isEmpty })
        self.globalAllowedLoopbackPorts = allowedLoopbackPorts
        self.domainAuthorizationHandler = domainAuthorizationHandler
        self.auditLogger = auditLogger
    }

    package func setSessionDomainAuthorizationHandler(_ handler: SandboxSessionDomainAuthorizationHandler?) {
        self.sessionDomainAuthorizationHandler = handler
    }

    // swiftlint:disable:next async_without_await
    package func allowDomainForSession(_ domain: String, sessionID: UUID? = nil) async {
        let normalized = Self.normalizeDomain(domain)
        guard !normalized.isEmpty else { return }
        if let sessionID {
            _ = sessionAllowedDomainsBySessionID[sessionID, default: []].insert(normalized)
        } else {
            _ = sessionAllowedDomains.insert(normalized)
        }
    }

    // swiftlint:disable:next async_without_await
    package func clearSessionAllowedDomains(for sessionID: UUID) async {
        sessionAllowedDomainsBySessionID.removeValue(forKey: sessionID)
        allowedLoopbackPortsBySessionID.removeValue(forKey: sessionID)
        if let token = authTokenBySessionID.removeValue(forKey: sessionID) {
            sessionIDByAuthToken.removeValue(forKey: token)
        }
    }

    package func allowedSessionDomains(for sessionID: UUID? = nil) -> Set<String> {
        if let sessionID {
            return sessionAllowedDomainsBySessionID[sessionID] ?? []
        }
        return sessionAllowedDomains.union(
            sessionAllowedDomainsBySessionID.values.reduce(into: Set<String>()) { $0.formUnion($1) }
        )
    }

    package func updateAllowedLoopbackPorts(_ ports: Set<UInt16>) {
        globalAllowedLoopbackPorts = ports
    }

    package func updateAllowedLoopbackPorts(_ ports: Set<UInt16>, sessionID: UUID?) {
        guard let sessionID else {
            globalAllowedLoopbackPorts = ports
            return
        }
        if ports.isEmpty {
            allowedLoopbackPortsBySessionID.removeValue(forKey: sessionID)
        } else {
            allowedLoopbackPortsBySessionID[sessionID] = ports
        }
    }

    package func authorizeDomain(_ domain: String, port: UInt16, sessionID: UUID? = nil) async -> Bool {
        let normalized = Self.normalizeDomain(domain)
        guard !normalized.isEmpty, port > 0 else { return false }
        return await evaluateDomainPolicy(normalized, port: port, sessionID: sessionID)
    }

    package func currentEndpoint(for sessionID: UUID? = nil) -> SandboxEgressProxyEndpoint? {
        guard let base = endpoint else { return nil }
        guard let sessionID else { return base }
        return scopedEndpoint(from: base, sessionID: sessionID)
    }

    package func start(for sessionID: UUID? = nil) async throws -> SandboxEgressProxyEndpoint {
        let base = try await ensureBaseListenerStarted()
        guard let sessionID else { return base }
        return scopedEndpoint(from: base, sessionID: sessionID)
    }

    private func scopedEndpoint(
        from base: SandboxEgressProxyEndpoint,
        sessionID: UUID
    ) -> SandboxEgressProxyEndpoint {
        let token = authTokenBySessionID[sessionID] ?? {
            let generated = Self.generateCryptographicAuthToken()
            authTokenBySessionID[sessionID] = generated
            sessionIDByAuthToken[generated] = sessionID
            return generated
        }()
        return SandboxEgressProxyEndpoint(
            host: base.host,
            port: base.port,
            authUsername: base.authUsername,
            authToken: token
        )
    }

    private func ensureBaseListenerStarted() async throws -> SandboxEgressProxyEndpoint {
        if let existing = endpoint, listener != nil {
            return existing
        }
        if let existingTask = inFlightStartTask {
            return try await existingTask.value
        }

        startGeneration &+= 1
        let capturedGeneration = startGeneration
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(SandboxEgressProxyEndpoint.defaultLoopbackHost),
            port: .any
        )
        let nwListener: NWListener
        do {
            nwListener = try NWListener(using: parameters)
        } catch {
            throw SandboxEgressProxyError.listenerSetupFailed(reason: error.localizedDescription)
        }

        let token = Self.generateCryptographicAuthToken()
        nwListener.newConnectionHandler = { [weak self] connection in
            guard let self else {
                connection.cancel()
                return
            }
            Task { await self.acceptConnection(connection) }
        }

        let startTask = Task<SandboxEgressProxyEndpoint, any Error> { [networkQueue] in
            let boundPort = try await Self.waitUntilListenerReady(nwListener, on: networkQueue)
            return SandboxEgressProxyEndpoint(port: boundPort, authToken: token)
        }
        inFlightStartTask = startTask

        do {
            let resolved = try await startTask.value
            guard startGeneration == capturedGeneration else {
                nwListener.newConnectionHandler = nil
                nwListener.stateUpdateHandler = nil
                nwListener.cancel()
                throw CancellationError()
            }
            listener = nwListener
            endpoint = resolved
            inFlightStartTask = nil
            return resolved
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
        authTokenBySessionID.removeAll()
        sessionIDByAuthToken.removeAll()
        allowedLoopbackPortsBySessionID.removeAll()
        for (_, task) in pendingDomainChecks {
            task.cancel()
        }
        pendingDomainChecks.removeAll()
        for (_, task) in activeTasks {
            task.cancel()
        }
        activeTasks.removeAll()
    }

    /// Нормализует доменное имя через единый доменный канонизатор `LocalPermissionTokens`.
    package nonisolated static func normalizeDomain(_ rawHost: String) -> String {
        LocalPermissionTokens.normalizeDomain(rawHost)
    }

    // MARK: - Авторизация домена, резолвинг IP и двунаправленный прокси-памп

    private func acceptConnection(_ client: NWConnection) {
        guard endpoint != nil else {
            client.cancel()
            return
        }
        let taskID = UUID()
        let queue = networkQueue
        activeTasks[taskID] = Task { [weak self] in
            await Self.serveClientConnection(client, queue: queue, service: self)
            await self?.removeActiveTask(id: taskID)
        }
    }

    private func removeActiveTask(id: UUID) {
        _ = activeTasks.removeValue(forKey: id)
    }

    private enum ProxyAuthResolution: Sendable {
        case unauthorized
        case authorized(sessionID: UUID?)
    }

    private func authenticateProxyHeader(_ headerValue: String?) -> ProxyAuthResolution {
        guard let activeEndpoint = endpoint,
              let credentials = Self.extractProxyBasicCredentials(headerValue: headerValue),
              Self.constantTimeEquals(credentials.username, activeEndpoint.authUsername) else {
            return .unauthorized
        }
        for (token, sessionID) in sessionIDByAuthToken where Self.constantTimeEquals(credentials.token, token) {
            return .authorized(sessionID: sessionID)
        }
        if Self.constantTimeEquals(credentials.token, activeEndpoint.authToken) {
            return .authorized(sessionID: nil)
        }
        return .unauthorized
    }

    private func authorizeAndResolveTarget(
        rawHost: String,
        port: UInt16,
        sessionID: UUID?
    ) async -> String? {
        let normalizedDomain = Self.normalizeDomain(rawHost)
        guard !normalizedDomain.isEmpty,
              port > 0,
              await evaluateDomainPolicy(normalizedDomain, port: port, sessionID: sessionID) else {
            await recordEgressAudit(
                sessionID: sessionID,
                kind: .egressDomainBlocked,
                summary: "Outbound egress to '\(normalizedDomain.isEmpty ? rawHost : normalizedDomain):\(port)' denied by policy.",
                target: normalizedDomain.isEmpty ? rawHost : normalizedDomain
            )
            return nil
        }
        let loopbackPorts: Set<UInt16> = if let sessionID {
            globalAllowedLoopbackPorts.union(allowedLoopbackPortsBySessionID[sessionID] ?? [])
        } else {
            globalAllowedLoopbackPorts
        }
        do {
            return try await Self.resolveHostConcurrently(
                normalizedDomain,
                port: port,
                allowedLoopbackPorts: loopbackPorts
            )
        } catch {
            await recordEgressAudit(
                sessionID: sessionID,
                kind: .ssrfBlocked,
                summary: "Egress proxy SSRF guard blocked '\(normalizedDomain):\(port)': \(error.localizedDescription)",
                target: normalizedDomain
            )
            return nil
        }
    }

    private func recordEgressAudit(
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

    private func evaluateDomainPolicy(
        _ normalizedDomain: String,
        port: UInt16,
        sessionID: UUID? = nil
    ) async -> Bool {
        let scopedDomains = sessionID.map { sessionAllowedDomainsBySessionID[$0] ?? [] } ?? sessionAllowedDomains
        if Self.matchesAllowedDomains(normalizedDomain, in: scopedDomains) {
            return true
        }
        let checkKey = "\(sessionID?.uuidString ?? "global")|\(normalizedDomain)"
        if let inFlight = pendingDomainChecks[checkKey] {
            return await inFlight.value
        }
        let checkTask: Task<Bool, Never>
        if let sessionHandler = sessionDomainAuthorizationHandler {
            checkTask = Task<Bool, Never> { await sessionHandler(normalizedDomain, port, sessionID) }
        } else if let handler = domainAuthorizationHandler {
            checkTask = Task<Bool, Never> { await handler(normalizedDomain, port) }
        } else {
            return false
        }
        pendingDomainChecks[checkKey] = checkTask
        let approved = await checkTask.value
        _ = pendingDomainChecks.removeValue(forKey: checkKey)
        return approved
    }

    @concurrent
    private nonisolated static func resolveHostConcurrently(
        _ host: String,
        port: UInt16,
        allowedLoopbackPorts: Set<UInt16>
    ) async throws -> String {
        try PrivateIPRangeGuard.resolveAndValidateHost(host, port: port, allowedLoopbackPorts: allowedLoopbackPorts)
    }

    private nonisolated static func serveClientConnection(
        _ client: NWConnection,
        queue: DispatchQueue,
        service: SandboxEgressProxyService?
    ) async {
        defer { client.cancel() }
        do {
            try await startConnection(client, on: queue)
            guard let (headerBytes, remainder) = try await readUntilHeaderEnd(from: client),
                  let parsed = parseProxyRequest(headerBytes: headerBytes, bodyRemainder: remainder) else {
                try? await sendAll(Wire.response400BadRequest, on: client)
                return
            }
            guard let service else {
                try? await sendAll(Wire.response403Forbidden, on: client)
                return
            }
            let authResult = await service.authenticateProxyHeader(parsed.proxyAuthHeader)
            guard case let .authorized(sessionID) = authResult else {
                try? await sendAll(Wire.response407AuthRequired, on: client)
                return
            }
            guard let resolvedIP = await service.authorizeAndResolveTarget(
                      rawHost: parsed.targetHost,
                      port: parsed.targetPort,
                      sessionID: sessionID
                  ),
                  let nwPort = NWEndpoint.Port(rawValue: parsed.targetPort) else {
                try? await sendAll(Wire.response403Forbidden, on: client)
                return
            }

            let upstream = NWConnection(host: NWEndpoint.Host(resolvedIP), port: nwPort, using: .tcp)
            defer { upstream.cancel() }
            do {
                try await startConnection(upstream, on: queue)
            } catch {
                try? await sendAll(Wire.response502BadGateway, on: client)
                return
            }

            if parsed.isConnectTunnel {
                try await sendAll(Wire.response200Established, on: client)
                if !parsed.initialBodyRemainder.isEmpty {
                    try await sendAll(parsed.initialBodyRemainder, on: upstream)
                }
            } else if let forwardedHeaders = parsed.forwardedHTTPHeaderData {
                try await sendAll(forwardedHeaders, on: upstream)
                if !parsed.initialBodyRemainder.isEmpty {
                    try await sendAll(parsed.initialBodyRemainder, on: upstream)
                }
            }

            await withTaskGroup(of: Void.self) { group in
                group.addTask { await pumpBytes(from: client, to: upstream) }
                group.addTask { await pumpBytes(from: upstream, to: client) }
                await group.next()
                upstream.cancel()
                client.cancel()
            }
        } catch {
            client.cancel()
        }
    }
}
