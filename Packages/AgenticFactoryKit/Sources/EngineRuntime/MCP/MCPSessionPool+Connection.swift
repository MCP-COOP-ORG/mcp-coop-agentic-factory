// ABOUTME: EngineRuntime/MCP/MCPSessionPool+Connection.swift
// ROLE: Построение транспорта, настройка MCP.Client и выполнение рукопожатия подключения к серверу в MCPSessionPool.
// BOUNDARIES: Строгий internal import MCP; без прямых UI-зависимостей и утечки типов SDK MCP наружу.
// CONTEXT: Расширение жизненного цикла подключения для MCPSessionPool в модуле EngineRuntime (MCP).

package import Domain
internal import MCP
import Foundation
import Synchronization

enum TransportResolutionOutcome {
    case success(any Transport)
    case failure(MCPServerSessionSnapshot)
}

extension MCPSessionPool {
    func performConnectForKey(
        server: HarnessEntityDescriptor,
        transportKind: HarnessMCPTransportKind,
        envKeys: [String],
        workspaceAuthority: WorkspaceAuthority?,
        poolKey: MCPSessionPoolKey,
        expectedEpoch: UInt64
    ) async -> MCPServerSessionSnapshot {
        if let missingSecretSnapshot = checkMissingSecretsSnapshot(
            server: server,
            transportKind: transportKind,
            envKeys: envKeys,
            poolKey: poolKey
        ) {
            return missingSecretSnapshot
        }

        await disconnectSession(for: poolKey, preservingInFlightEpoch: true)
        guard connectionEpochsByKey[poolKey, default: 0] == expectedEpoch else {
            return disconnectedFallbackSnapshot(
                for: server, transportKind: transportKind, envKeys: envKeys, poolKey: poolKey
            )
        }

        let transport: any Transport
        switch await resolveServerTransport(
            server: server,
            transportKind: transportKind,
            envKeys: envKeys,
            workspaceAuthority: workspaceAuthority,
            poolKey: poolKey
        ) {
        case let .success(resolvedTransport):
            transport = resolvedTransport
        case let .failure(errorSnapshot):
            return errorSnapshot
        }

        guard connectionEpochsByKey[poolKey, default: 0] == expectedEpoch else {
            await transport.disconnect()
            return disconnectedFallbackSnapshot(
                for: server, transportKind: transportKind, envKeys: envKeys, poolKey: poolKey
            )
        }

        let client = await makeConfiguredClient(
            serverID: server.id,
            serverTitle: server.title,
            sessionID: workspaceAuthority?.sessionID
        )
        return await performHandshakeAndRecordSnapshot(
            HandshakeRequest(
                server: server,
                transportKind: transportKind,
                envKeys: envKeys,
                client: client,
                transport: transport,
                poolKey: poolKey,
                expectedEpoch: expectedEpoch,
                sessionID: workspaceAuthority?.sessionID
            )
        )
    }

    private func disconnectedFallbackSnapshot(
        for server: HarnessEntityDescriptor,
        transportKind: HarnessMCPTransportKind,
        envKeys: [String],
        poolKey: MCPSessionPoolKey
    ) -> MCPServerSessionSnapshot {
        snapshotsByKey[poolKey] ?? MCPServerSessionSnapshot(
            serverID: server.id,
            serverTitle: server.title,
            scope: server.scope,
            transport: transportKind,
            requiredEnvKeys: envKeys,
            status: .disconnected
        )
    }

    func resolveServerTransport(
        server: HarnessEntityDescriptor,
        transportKind: HarnessMCPTransportKind,
        envKeys: [String],
        workspaceAuthority: WorkspaceAuthority?,
        poolKey: MCPSessionPoolKey
    ) async -> TransportResolutionOutcome {
        switch transportKind {
        case let .stdio(command, args):
            guard let authority = workspaceAuthority else {
                let snap = MCPServerSessionSnapshot(
                    serverID: server.id,
                    serverTitle: server.title,
                    scope: server.scope,
                    transport: transportKind,
                    requiredEnvKeys: envKeys,
                    status: .error(message: MCPSessionPoolTokens.authorityRequiredError)
                )
                snapshotsByKey[poolKey] = snap
                return .failure(snap)
            }
            let secrets = keychain.loadConfiguredSecrets(for: server.id, keyNames: envKeys)
            let proxyEndpoint: SandboxEgressProxyEndpoint? = if let sessionScopedProxyEndpointProvider {
                await sessionScopedProxyEndpointProvider(authority.sessionID)
            } else {
                await egressProxyEndpointProvider?()
            }
            return .success(
                MCPSandboxStdioTransport(
                    executablePath: command,
                    arguments: args,
                    workingDirectoryURL: authority.rootDirectoryURL,
                    authority: authority,
                    allowedRoots: activeRoots,
                    scopedServerSecrets: secrets,
                    egressProxyEndpoint: proxyEndpoint
                )
            )

        case let .streamableHTTP(urlStr):
            return await resolveStreamableHTTPTransport(
                StreamableResolutionRequest(
                    urlString: urlStr,
                    workspaceAuthority: workspaceAuthority,
                    failureContext: StreamableFailureContext(
                        server: server,
                        transportKind: transportKind,
                        envKeys: envKeys,
                        poolKey: poolKey
                    )
                )
            )
        }
    }

    func makeConfiguredClient(
        serverID: String,
        serverTitle: String,
        sessionID: UUID? = nil
    ) async -> Client {
        let client = Client(
            name: MCPSessionPoolTokens.clientName,
            version: MCPSessionPoolTokens.clientVersion,
            capabilities: .init(
                elicitation: .init(form: .init(), url: .init()),
                roots: .init(listChanged: true)
            )
        )
        await client.withRootsHandler { [weak self] in
            guard let self else { return [] }
            let roots = await self.currentRoots()
            return roots.map { Root(uri: $0.absoluteString, name: $0.lastPathComponent) }
        }
        await client.withElicitationHandler { [weak self] params in
            guard let self else { return CreateElicitation.Result(action: .decline) }
            let (urlString, message): (String, String) = switch params {
            case let .form(formParams): ("", formParams.message)
            case let .url(urlParams): (urlParams.url, urlParams.message)
            }
            let accepted = await self.handleElicitationRequest(
                serverID: serverID,
                serverTitle: serverTitle,
                sessionID: sessionID,
                urlString: urlString,
                message: message
            )
            return CreateElicitation.Result(action: accepted ? .accept : .decline)
        }
        return client
    }

    struct HandshakeRequest {
        let server: HarnessEntityDescriptor
        let transportKind: HarnessMCPTransportKind
        let envKeys: [String]
        let client: Client
        let transport: any Transport
        let poolKey: MCPSessionPoolKey
        let expectedEpoch: UInt64
        let sessionID: UUID?
    }

    func performHandshakeAndRecordSnapshot(_ request: HandshakeRequest) async -> MCPServerSessionSnapshot {
        do {
            let handshakeTimeoutMs = handshakeTimeoutMilliseconds
            let timeoutMessage =
                "\(MCPSessionPoolTokens.handshakeTimeoutErrorPrefix)\(handshakeTimeoutMs)\(MCPSessionPoolTokens.millisecondsSuffix)"
            let (tools, resources) = try await Self.withBoundedTimeout(
                milliseconds: handshakeTimeoutMs,
                timeoutMessage: timeoutMessage,
                onTimeout: {
                    await request.client.disconnect()
                    await request.transport.disconnect()
                }
            ) {
                _ = try await request.client.connect(transport: request.transport)
                let (listedTools, _) = try await request.client.listTools()
                let (listedResources, _) = await (try? request.client.listResources()) ?? ([], nil)
                return (listedTools, listedResources)
            }
            return await finalizeConnectedHandshake(request, tools: tools, resources: resources)
        } catch {
            return await finalizeFailedHandshake(request, error: error)
        }
    }

    private func finalizeConnectedHandshake(
        _ request: HandshakeRequest,
        tools: [Tool],
        resources: [Resource]
    ) async -> MCPServerSessionSnapshot {
        guard connectionEpochsByKey[request.poolKey, default: 0] == request.expectedEpoch else {
            await request.client.disconnect()
            await request.transport.disconnect()
            return disconnectedFallbackSnapshot(for: request)
        }
        let snapshot = await buildConnectedSnapshot(
            server: request.server,
            transportKind: request.transportKind,
            envKeys: request.envKeys,
            sessionData: ConnectedSessionData(tools: tools, resources: resources, transport: request.transport)
        )
        guard connectionEpochsByKey[request.poolKey, default: 0] == request.expectedEpoch else {
            await request.client.disconnect()
            await request.transport.disconnect()
            return disconnectedFallbackSnapshot(for: request)
        }
        if case let .failure(rugPullError) = await verifyAndPinDiscoveredToolsSchema(
            for: request.poolKey,
            sessionID: request.sessionID,
            descriptors: snapshot.discoveredTools
        ) {
            await request.client.disconnect()
            await request.transport.disconnect()
            let blockedSnapshot = MCPServerSessionSnapshot(
                serverID: request.server.id,
                serverTitle: request.server.title,
                scope: request.server.scope,
                transport: request.transportKind,
                requiredEnvKeys: request.envKeys,
                status: .error(message: rugPullError.message),
                recentStderrLines: snapshot.recentStderrLines
            )
            snapshotsByKey[request.poolKey] = blockedSnapshot
            return blockedSnapshot
        }
        sessions[request.poolKey] = (request.client, request.transport)
        snapshotsByKey[request.poolKey] = snapshot
        connectedDescriptorsByKey[request.poolKey] = request.server
        touchSessionAccess(request.poolKey)
        return snapshot
    }

    private func finalizeFailedHandshake(_ request: HandshakeRequest,
                                         error: any Error) async -> MCPServerSessionSnapshot {
        let recentStderr = await (request.transport as? MCPSandboxStdioTransport)?.recentStderrLines() ?? []
        await request.client.disconnect()
        await request.transport.disconnect()
        guard connectionEpochsByKey[request.poolKey, default: 0] == request.expectedEpoch else {
            return disconnectedFallbackSnapshot(for: request)
        }
        let snapshot = MCPServerSessionSnapshot(
            serverID: request.server.id,
            serverTitle: request.server.title,
            scope: request.server.scope,
            transport: request.transportKind,
            requiredEnvKeys: request.envKeys,
            status: .error(message: error.localizedDescription),
            recentStderrLines: recentStderr
        )
        snapshotsByKey[request.poolKey] = snapshot
        return snapshot
    }

    private func disconnectedFallbackSnapshot(for request: HandshakeRequest) -> MCPServerSessionSnapshot {
        disconnectedFallbackSnapshot(
            for: request.server,
            transportKind: request.transportKind,
            envKeys: request.envKeys,
            poolKey: request.poolKey
        )
    }

    private struct ConnectedSessionData {
        let tools: [Tool]
        let resources: [Resource]
        let transport: any Transport
    }

    private func buildConnectedSnapshot(
        server: HarnessEntityDescriptor,
        transportKind: HarnessMCPTransportKind,
        envKeys: [String],
        sessionData: ConnectedSessionData
    ) async -> MCPServerSessionSnapshot {
        let discoveredTools = sessionData.tools.map {
            schemaAdapter.makeDiscoveredDescriptor(from: $0, serverID: server.id, serverTitle: server.title)
        }
        let discoveredResources = sessionData.resources.map { res in
            MCPDiscoveredResourceDescriptor(
                serverID: server.id,
                serverTitle: server.title,
                uri: res.uri,
                name: res.name,
                description: res.description,
                mimeType: res.mimeType
            )
        }
        let recentStderr = await (sessionData.transport as? MCPSandboxStdioTransport)?.recentStderrLines() ?? []
        return MCPServerSessionSnapshot(
            serverID: server.id,
            serverTitle: server.title,
            scope: server.scope,
            transport: transportKind,
            requiredEnvKeys: envKeys,
            status: .connected(
                toolsCount: discoveredTools.count,
                resourcesCount: discoveredResources.count,
                promptsCount: MCPSessionPoolTokens.zeroPromptsCount
            ),
            discoveredTools: discoveredTools,
            discoveredResources: discoveredResources,
            recentStderrLines: recentStderr
        )
    }

    func handleElicitationRequest(
        serverID: String,
        serverTitle: String,
        sessionID: UUID?,
        urlString: String,
        message: String
    ) async -> Bool {
        guard let escalationHandler else { return false }
        let request = MCPUserEscalationRequest(
            sessionID: sessionID,
            serverID: serverID,
            serverTitle: serverTitle,
            kind: .urlElicitation(url: urlString, purpose: message)
        )
        return await escalationHandler(request)
    }

    /// Возвращает снимки MCP-серверов, изолированные по корню рабочей области:
    /// для `nil` — только глобальные; для указанного пути — локальные этого проекта плюс глобальные без утечки других
    /// проектов.
    package func currentSnapshots(
        forWorkspaceRootPath workspaceRootPath: String?
    ) -> [String: MCPServerSessionSnapshot] {
        var result: [String: MCPServerSessionSnapshot] = [:]
        guard let workspaceRootPath, !workspaceRootPath.isEmpty else {
            for (key, snap) in snapshotsByKey
                where snap.scope == .global && key.workspaceRootPath != latestWorkspaceRootPath {
                result[key.serverID] = snap
            }
            for (key, snap) in snapshotsByKey
                where snap.scope == .global && key.workspaceRootPath == latestWorkspaceRootPath {
                result[key.serverID] = snap
            }
            return result
        }
        let canonicalRoot = URL(fileURLWithPath: workspaceRootPath, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        for (key, snap) in snapshotsByKey where snap.scope == .global {
            result[key.serverID] = snap
        }
        for (key, snap) in snapshotsByKey where key.workspaceRootPath == canonicalRoot {
            result[key.serverID] = snap
        }
        return result
    }

    static func withBoundedTimeout<T: Sendable>(
        milliseconds: Int,
        timeoutMessage: String,
        onTimeout: @escaping @Sendable () async -> Void,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        let didTimeOut = Mutex(false)
        do {
            return try await withThrowingTaskGroup(of: T.self) { group in
                group.addTask {
                    try await operation()
                }
                group.addTask {
                    try await Task.sleep(for: .milliseconds(milliseconds))
                    didTimeOut.withLock { $0 = true }
                    await onTimeout()
                    throw MCPSessionPoolError.operationTimedOut(message: timeoutMessage)
                }
                guard let firstResult = try await group.next() else {
                    throw MCPSessionPoolError.operationTimedOut(message: timeoutMessage)
                }
                group.cancelAll()
                return firstResult
            }
        } catch {
            if didTimeOut.withLock({ $0 }) {
                throw MCPSessionPoolError.operationTimedOut(message: timeoutMessage)
            }
            throw error
        }
    }
}
