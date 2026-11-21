// ABOUTME: EngineSandbox/NetworkGuard/SandboxEgressProxyService.swift
// ROLE: Сессионный loopback HTTP/CONNECT прокси на Network.framework с Proxy-Authorization, белым списком доменов и анти-SSRF защитой.
// BOUNDARIES: Запрещены дублирование SandboxEgressProxyEndpoint из Domain, импорт CryptoKit и прыжки на @MainActor.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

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

/// Протокол управления локальным исходящим прокси сессии.
package protocol SandboxEgressProxying: Sendable {
    func start() async throws -> SandboxEgressProxyEndpoint
    // periphery:ignore
    func stop() async
    func currentEndpoint() async -> SandboxEgressProxyEndpoint?
    // periphery:ignore
    func setDomainAuthorizationHandler(_ handler: SandboxDomainAuthorizationHandler?) async
    func allowDomainForSession(_ domain: String) async
    // periphery:ignore
    func clearAllowedSessionDomains() async
    // periphery:ignore
    func allowedSessionDomains() async -> Set<String>
    func updateAllowedLoopbackPorts(_ ports: Set<UInt16>) async
    func authorizeDomain(_ domain: String, port: UInt16) async -> Bool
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
    private var sessionAllowedDomains: Set<String>
    private var allowedLoopbackPorts: Set<UInt16>
    private var domainAuthorizationHandler: SandboxDomainAuthorizationHandler?
    private var pendingDomainChecks: [String: Task<Bool, Never>] = [:]
    private var activeTasks: [UUID: Task<Void, Never>] = [:]

    package init(
        initialAllowedDomains: Set<String> = [],
        allowedLoopbackPorts: Set<UInt16> = [],
        domainAuthorizationHandler: SandboxDomainAuthorizationHandler? = nil
    ) {
        self.sessionAllowedDomains = Set(initialAllowedDomains.map(Self.normalizeDomain).filter { !$0.isEmpty })
        self.allowedLoopbackPorts = allowedLoopbackPorts
        self.domainAuthorizationHandler = domainAuthorizationHandler
    }

    package func setDomainAuthorizationHandler(_ handler: SandboxDomainAuthorizationHandler?) {
        self.domainAuthorizationHandler = handler
    }

    package func allowDomainForSession(_ domain: String) {
        let normalized = Self.normalizeDomain(domain)
        if !normalized.isEmpty {
            _ = sessionAllowedDomains.insert(normalized)
        }
    }

    // periphery:ignore
    package func clearAllowedSessionDomains() {
        sessionAllowedDomains.removeAll()
    }

    // periphery:ignore
    package func allowedSessionDomains() -> Set<String> {
        sessionAllowedDomains
    }

    package func updateAllowedLoopbackPorts(_ ports: Set<UInt16>) {
        allowedLoopbackPorts = ports
    }

    package func authorizeDomain(_ domain: String, port: UInt16) async -> Bool {
        let normalized = Self.normalizeDomain(domain)
        guard !normalized.isEmpty, port > 0 else { return false }
        return await evaluateDomainPolicy(normalized, port: port)
    }

    package func currentEndpoint() -> SandboxEgressProxyEndpoint? {
        endpoint
    }

    package func start() async throws -> SandboxEgressProxyEndpoint {
        if let existing = endpoint, listener != nil {
            return existing
        }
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

        let boundPort = try await Self.waitUntilListenerReady(nwListener, on: networkQueue)
        let resolved = SandboxEgressProxyEndpoint(port: boundPort, authToken: token)
        self.listener = nwListener
        self.endpoint = resolved
        return resolved
    }

    // periphery:ignore
    package func stop() {
        listener?.newConnectionHandler = nil
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil
        endpoint = nil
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
        guard let activeEndpoint = endpoint else {
            client.cancel()
            return
        }
        let taskID = UUID()
        let queue = networkQueue
        activeTasks[taskID] = Task { [weak self] in
            await Self.serveClientConnection(client, endpoint: activeEndpoint, queue: queue, service: self)
            await self?.removeActiveTask(id: taskID)
        }
    }

    private func removeActiveTask(id: UUID) {
        _ = activeTasks.removeValue(forKey: id)
    }

    private func authorizeAndResolveTarget(rawHost: String, port: UInt16) async -> String? {
        let normalizedDomain = Self.normalizeDomain(rawHost)
        guard !normalizedDomain.isEmpty, port > 0, await evaluateDomainPolicy(normalizedDomain, port: port) else {
            return nil
        }
        let loopbackPorts = allowedLoopbackPorts
        return try? await Self.resolveHostConcurrently(
            normalizedDomain,
            port: port,
            allowedLoopbackPorts: loopbackPorts
        )
    }

    private func evaluateDomainPolicy(_ normalizedDomain: String, port: UInt16) async -> Bool {
        if Self.matchesAllowedDomains(normalizedDomain, in: sessionAllowedDomains) {
            return true
        }
        if let inFlight = pendingDomainChecks[normalizedDomain] {
            return await inFlight.value
        }
        guard let handler = domainAuthorizationHandler else {
            return false
        }
        let checkTask = Task<Bool, Never> { await handler(normalizedDomain, port) }
        pendingDomainChecks[normalizedDomain] = checkTask
        let approved = await checkTask.value
        _ = pendingDomainChecks.removeValue(forKey: normalizedDomain)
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
        endpoint: SandboxEgressProxyEndpoint,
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
            guard verifyProxyAuthorization(headerValue: parsed.proxyAuthHeader, endpoint: endpoint) else {
                try? await sendAll(Wire.response407AuthRequired, on: client)
                return
            }
            guard let service,
                  let resolvedIP = await service.authorizeAndResolveTarget(
                      rawHost: parsed.targetHost,
                      port: parsed.targetPort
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
