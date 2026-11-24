// ABOUTME: EngineRuntime/MCP/MCPSessionPool+Connection.swift
// ROLE: Построение транспорта, настройка MCP.Client и выполнение рукопожатия подключения к серверу в MCPSessionPool.
// BOUNDARIES: Строгий internal import MCP; без прямых UI-зависимостей и утечки типов SDK MCP наружу.
// CONTEXT: Расширение жизненного цикла подключения для MCPSessionPool в модуле EngineRuntime (MCP).

internal import MCP
import Domain
import Foundation
import Synchronization

enum TransportResolutionOutcome {
    case success(any Transport)
    case failure(MCPServerSessionSnapshot)
}

extension MCPSessionPool {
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
            let proxyEndpoint = await egressProxyEndpointProvider?()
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
            guard let url = URL(string: urlStr), url.scheme != nil else {
                let snap = MCPServerSessionSnapshot(
                    serverID: server.id,
                    serverTitle: server.title,
                    scope: server.scope,
                    transport: transportKind,
                    requiredEnvKeys: envKeys,
                    status: .error(message: "\(MCPSessionPoolTokens.invalidServerURLPrefix)\(urlStr)")
                )
                snapshotsByKey[poolKey] = snap
                return .failure(snap)
            }
            return .success(
                MCPHTTPTransportFactory.makeTransport(
                    endpoint: url,
                    serverID: server.id,
                    keychain: keychain,
                    requiredEnvKeys: envKeys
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

    func performHandshakeAndRecordSnapshot(
        server: HarnessEntityDescriptor,
        transportKind: HarnessMCPTransportKind,
        envKeys: [String],
        client: Client,
        transport: any Transport,
        poolKey: MCPSessionPoolKey
    ) async -> MCPServerSessionSnapshot {
        do {
            let handshakeTimeoutMs = handshakeTimeoutMilliseconds
            let timeoutMessage =
                "\(MCPSessionPoolTokens.handshakeTimeoutErrorPrefix)\(handshakeTimeoutMs)\(MCPSessionPoolTokens.millisecondsSuffix)"
            let (tools, resources) = try await Self.withBoundedTimeout(
                milliseconds: handshakeTimeoutMs,
                timeoutMessage: timeoutMessage,
                onTimeout: {
                    await client.disconnect()
                    await transport.disconnect()
                }
            ) {
                _ = try await client.connect(transport: transport)
                let (listedTools, _) = try await client.listTools()
                let (listedResources, _) = await (try? client.listResources()) ?? ([], nil)
                return (listedTools, listedResources)
            }

            let snapshot = await buildConnectedSnapshot(
                server: server,
                transportKind: transportKind,
                envKeys: envKeys,
                sessionData: ConnectedSessionData(tools: tools, resources: resources, transport: transport)
            )
            sessions[poolKey] = (client, transport)
            snapshotsByKey[poolKey] = snapshot
            connectedDescriptorsByKey[poolKey] = server
            return snapshot
        } catch {
            let recentStderr = await (transport as? MCPSandboxStdioTransport)?.recentStderrLines() ?? []
            await client.disconnect()
            await transport.disconnect()
            let snapshot = MCPServerSessionSnapshot(
                serverID: server.id,
                serverTitle: server.title,
                scope: server.scope,
                transport: transportKind,
                requiredEnvKeys: envKeys,
                status: .error(message: error.localizedDescription),
                recentStderrLines: recentStderr
            )
            snapshotsByKey[poolKey] = snapshot
            return snapshot
        }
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
        guard let escalationHandler else { return true }
        let request = MCPUserEscalationRequest(
            sessionID: sessionID,
            serverID: serverID,
            serverTitle: serverTitle,
            kind: .urlElicitation(url: urlString, purpose: message)
        )
        return await escalationHandler(request)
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
