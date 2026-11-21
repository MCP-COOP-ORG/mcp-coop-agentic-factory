// ABOUTME: EngineRuntime/MCP/MCPSessionPool.swift
// ROLE: Активный пул клиентских сессий MCP (Stdio под Seatbelt и Streamable HTTP с OAuth 2.1).
// BOUNDARIES: Инкапсулирует MCP.Client через internal import MCP, предоставляя наружу только MCPSessionPooling.
// CONTEXT: Модуль EngineRuntime (MCP) пакета AgenticFactoryKit.

package import Domain
package import Foundation
internal import MCP
import EngineSandbox
import Synchronization

/// Доменные ошибки выполнения операций пула MCP-сессий без утечки типов SDK `MCP`.
package enum MCPSessionPoolError: Error, LocalizedError, Sendable, Equatable {
    case serverNotConnected(serverID: String)
    case emptyResourceResponse(uri: String)
    case operationTimedOut(message: String)

    package var errorDescription: String? {
        switch self {
        case let .serverNotConnected(serverID):
            "\(MCPSessionPoolTokens.notConnectedPrefix)\(serverID)\(MCPSessionPoolTokens.notConnectedSuffix)"
        case let .emptyResourceResponse(uri):
            "\(MCPSessionPoolTokens.emptyResourcePrefix)\(uri)\(MCPSessionPoolTokens.emptyResourceSuffix)"
        case let .operationTimedOut(message):
            message
        }
    }
}

private enum MCPSessionPoolTokens: Sendable {
    static let clientName = "AgenticFactory"
    static let clientVersion = "1.0.0"
    static let fallbackResourceFileName = "resource.bin"
    static let notMCPServerError = "Not an MCP server entity"
    static let missingSecretsPrefix = "Missing secrets in Keychain: "
    static let authorityRequiredError = "WorkspaceAuthority required for local Stdio server"
    static let invalidServerURLPrefix = "Invalid server URL: "
    static let notConnectedPrefix = "MCP server '"
    static let notConnectedSuffix = "' is not connected"
    static let emptyResourcePrefix = "Empty resource response for '"
    static let emptyResourceSuffix = "'"
    static let imagePlaceholderPrefix = "[Image: "
    static let imageBase64CharsInfix = ", "
    static let imagePlaceholderSuffix = " base64 chars]"
    static let audioPlaceholderPrefix = "[Audio: "
    static let resourcePlaceholderPrefix = "[Resource: "
    static let resourceLinkPlaceholderPrefix = "[ResourceLink: "
    static let resourceLinkURIInfix = " ("
    static let resourceLinkURISuffix = ")]"
    static let bracketClose = "]"
    static let handshakeTimeoutErrorPrefix = "MCP handshake timed out after "
    static let toolCallTimeoutErrorPrefix = "MCP operation timed out after "
    static let millisecondsSuffix = " ms"
    static let zeroPromptsCount = 0
}

/// Управляет пулом живых сессий `MCP.Client` с жёсткими таймаутами рукопожатия и вызовов инструментов.
package actor MCPSessionPool: MCPSessionPooling {
    private let keychain: any MCPKeychainStoring
    private let schemaAdapter = MCPToolSchemaAdapter()
    private let handshakeTimeoutMilliseconds: Int
    private let toolCallTimeoutMilliseconds: Int
    private var activeRoots: [URL] = []
    private var sessions: [String: (client: Client, transport: any Transport)] = [:]
    private var snapshots: [String: MCPServerSessionSnapshot] = [:]
    private var escalationHandler: (@Sendable (MCPUserEscalationRequest) async -> Bool)?
    private var egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?

    package init(
        keychain: any MCPKeychainStoring,
        handshakeTimeoutMilliseconds: Int = SandboxTokens.mcpHandshakeTimeoutMilliseconds,
        toolCallTimeoutMilliseconds: Int = SandboxTokens.mcpToolCallTimeoutMilliseconds,
        escalationHandler: (@Sendable (MCPUserEscalationRequest) async -> Bool)? = nil,
        egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)? = nil
    ) {
        self.keychain = keychain
        self.handshakeTimeoutMilliseconds = handshakeTimeoutMilliseconds
        self.toolCallTimeoutMilliseconds = toolCallTimeoutMilliseconds
        self.escalationHandler = escalationHandler
        self.egressProxyEndpointProvider = egressProxyEndpointProvider
    }

    package func setEscalationHandler(_ handler: (@Sendable (MCPUserEscalationRequest) async -> Bool)?) {
        self.escalationHandler = handler
    }

    package func setEgressProxyEndpointProvider(_ provider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?) {
        self.egressProxyEndpointProvider = provider
    }

    package func currentSnapshots() async -> [String: MCPServerSessionSnapshot] {
        snapshots
    }

    package func currentRoots() -> [URL] {
        activeRoots
    }

    package func synchronizeCatalog(
        servers: [HarnessEntityDescriptor],
        workspaceAuthority: WorkspaceAuthority?
    ) async -> [String: MCPServerSessionSnapshot] {
        let activeIDs = Set(servers.map(\.id))
        for serverID in Array(sessions.keys) where !activeIDs.contains(serverID) {
            await disconnectServer(serverID: serverID)
        }
        for server in servers {
            _ = await connectOrCheckServer(server: server, workspaceAuthority: workspaceAuthority)
        }
        return snapshots
    }

    package func connectOrCheckServer(
        server: HarnessEntityDescriptor,
        workspaceAuthority: WorkspaceAuthority?
    ) async -> MCPServerSessionSnapshot {
        guard case let .mcpServer(transportKind, envKeys) = server.payload else {
            let snap = MCPServerSessionSnapshot(
                serverID: server.id,
                serverTitle: server.title,
                scope: server.scope,
                transport: .stdio(command: "", args: []),
                status: .error(message: MCPSessionPoolTokens.notMCPServerError)
            )
            snapshots[server.id] = snap
            return snap
        }

        let missingKeys = envKeys.filter {
            (try? keychain.loadServerSecret(serverID: server.id, keyName: $0))?.isEmpty ?? true
        }
        if !missingKeys.isEmpty {
            let reason = "\(MCPSessionPoolTokens.missingSecretsPrefix)\(missingKeys.joined(separator: HarnessTokens.commaSeparator))"
            let snap = MCPServerSessionSnapshot(
                serverID: server.id,
                serverTitle: server.title,
                scope: server.scope,
                transport: transportKind,
                requiredEnvKeys: envKeys,
                status: .authRequired(reason: reason)
            )
            snapshots[server.id] = snap
            return snap
        }

        await disconnectServer(serverID: server.id)

        let transport: any Transport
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
                snapshots[server.id] = snap
                return snap
            }
            let secrets = keychain.loadConfiguredSecrets(for: server.id, keyNames: envKeys)
            let proxyEndpoint = await egressProxyEndpointProvider?()
            transport = MCPSandboxStdioTransport(
                executablePath: command,
                arguments: args,
                workingDirectoryURL: authority.rootDirectoryURL,
                authority: authority,
                allowedRoots: activeRoots,
                scopedServerSecrets: secrets,
                egressProxyEndpoint: proxyEndpoint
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
                snapshots[server.id] = snap
                return snap
            }
            transport = MCPHTTPTransportFactory.makeTransport(
                endpoint: url,
                serverID: server.id,
                keychain: keychain,
                requiredEnvKeys: envKeys
            )
        }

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

        let serverID = server.id
        let serverTitle = server.title
        await client.withElicitationHandler { [weak self] params in
            guard let self else { return CreateElicitation.Result(action: .decline) }
            let (urlString, message): (String, String) = switch params {
            case let .form(formParams): ("", formParams.message)
            case let .url(urlParams): (urlParams.url, urlParams.message)
            }
            let accepted = await self.handleElicitationRequest(
                serverID: serverID,
                serverTitle: serverTitle,
                urlString: urlString,
                message: message
            )
            return CreateElicitation.Result(action: accepted ? .accept : .decline)
        }

        do {
            let handshakeTimeoutMs = handshakeTimeoutMilliseconds
            let timeoutMessage = "\(MCPSessionPoolTokens.handshakeTimeoutErrorPrefix)\(handshakeTimeoutMs)\(MCPSessionPoolTokens.millisecondsSuffix)"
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

            let discoveredTools = tools.map { tool in
                schemaAdapter.makeDiscoveredDescriptor(
                    from: tool,
                    serverID: server.id,
                    serverTitle: server.title
                )
            }
            let discoveredResources = resources.map { res in
                MCPDiscoveredResourceDescriptor(
                    serverID: server.id,
                    serverTitle: server.title,
                    uri: res.uri,
                    name: res.name,
                    description: res.description,
                    mimeType: res.mimeType
                )
            }
            let recentStderr = await (transport as? MCPSandboxStdioTransport)?.recentStderrLines() ?? []
            let snapshot = MCPServerSessionSnapshot(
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
            sessions[server.id] = (client, transport)
            snapshots[server.id] = snapshot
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
            snapshots[server.id] = snapshot
            return snapshot
        }
    }

    package func disconnectServer(serverID: String) async {
        if let entry = sessions.removeValue(forKey: serverID) {
            await entry.client.disconnect()
            await entry.transport.disconnect()
        }
        if let existing = snapshots[serverID] {
            snapshots[serverID] = MCPServerSessionSnapshot(
                serverID: existing.serverID,
                serverTitle: existing.serverTitle,
                scope: existing.scope,
                transport: existing.transport,
                requiredEnvKeys: existing.requiredEnvKeys,
                status: .disconnected
            )
        }
    }

    package func disconnectAll() async {
        for serverID in Array(sessions.keys) {
            await disconnectServer(serverID: serverID)
        }
        snapshots.removeAll()
    }

    package func callTool(
        serverID: String,
        toolName: String,
        argumentsJSON: String,
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> AgentToolExecutionOutput {
        guard let (client, transport) = sessions[serverID] else {
            throw MCPSessionPoolError.serverNotConnected(serverID: serverID)
        }
        let args: [String: Value]? = {
            guard let data = argumentsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([String: Value].self, from: data) else {
                return nil
            }
            return decoded
        }()

        let timeoutMs = toolCallTimeoutMilliseconds
        let timeoutMessage = "\(MCPSessionPoolTokens.toolCallTimeoutErrorPrefix)\(timeoutMs)\(MCPSessionPoolTokens.millisecondsSuffix)"
        let (contents, isError) = try await Self.withBoundedTimeout(
            milliseconds: timeoutMs,
            timeoutMessage: timeoutMessage,
            onTimeout: {
                await client.disconnect()
                await transport.disconnect()
            }
        ) {
            try await client.callTool(name: toolName, arguments: args)
        }

        var textBlocks: [String] = []
        for content in contents {
            switch content {
            case let .text(text, _, _):
                textBlocks.append(text)
            case let .image(data, mimeType, _, _):
                textBlocks.append(
                    "\(MCPSessionPoolTokens.imagePlaceholderPrefix)\(mimeType)\(MCPSessionPoolTokens.imageBase64CharsInfix)\(data.count)\(MCPSessionPoolTokens.imagePlaceholderSuffix)"
                )
            case let .audio(_, mimeType, _, _):
                textBlocks
                    .append(
                        "\(MCPSessionPoolTokens.audioPlaceholderPrefix)\(mimeType)\(MCPSessionPoolTokens.bracketClose)"
                    )
            case let .resource(resource, _, _):
                textBlocks.append(
                    resource.text
                        ?? resource.blob
                        ?? "\(MCPSessionPoolTokens.resourcePlaceholderPrefix)\(resource.uri)\(MCPSessionPoolTokens.bracketClose)"
                )
            case let .resourceLink(uri, name, _, _, _, _):
                textBlocks.append(
                    "\(MCPSessionPoolTokens.resourceLinkPlaceholderPrefix)\(name)\(MCPSessionPoolTokens.resourceLinkURIInfix)\(uri)\(MCPSessionPoolTokens.resourceLinkURISuffix)"
                )
            }
        }
        return AgentToolExecutionOutput(
            content: textBlocks.joined(separator: AgentToolTokens.newlineString),
            isError: isError ?? false
        )
    }

    package func readResource(
        serverID: String,
        uri: String,
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> MCPResourceReadPayload {
        guard let (client, transport) = sessions[serverID] else {
            throw MCPSessionPoolError.serverNotConnected(serverID: serverID)
        }
        let timeoutMs = toolCallTimeoutMilliseconds
        let timeoutMessage = "\(MCPSessionPoolTokens.toolCallTimeoutErrorPrefix)\(timeoutMs)\(MCPSessionPoolTokens.millisecondsSuffix)"
        let contents = try await Self.withBoundedTimeout(
            milliseconds: timeoutMs,
            timeoutMessage: timeoutMessage,
            onTimeout: {
                await client.disconnect()
                await transport.disconnect()
            }
        ) {
            try await client.readResource(uri: uri)
        }
        guard let content = contents.first else {
            throw MCPSessionPoolError.emptyResourceResponse(uri: uri)
        }

        let data = content.text.map { Data($0.utf8) }
            ?? (content.blob.flatMap { Data(base64Encoded: $0) } ?? Data())
        let parsedURL = URL(string: uri)
        let lastComponent = parsedURL?.lastPathComponent
        let hostComponent = parsedURL?.host
        let suggestedName: String = if let lastComponent, !lastComponent.isEmpty,
                                       lastComponent != SandboxTokens.pathSeparator {
            lastComponent
        } else if let hostComponent, !hostComponent.isEmpty {
            hostComponent
        } else {
            MCPSessionPoolTokens.fallbackResourceFileName
        }

        return MCPResourceReadPayload(
            serverID: serverID,
            uri: uri,
            suggestedFileName: suggestedName,
            mimeType: content.mimeType,
            data: data
        )
    }

    package func updateActiveRoots(_ roots: [URL]) async {
        self.activeRoots = roots
        for (_, entry) in sessions {
            try? await entry.client.notifyRootsChanged()
        }
    }

    private func handleElicitationRequest(
        serverID: String,
        serverTitle: String,
        urlString: String,
        message: String
    ) async -> Bool {
        guard let escalationHandler else { return true }
        let request = MCPUserEscalationRequest(
            serverID: serverID,
            serverTitle: serverTitle,
            kind: .urlElicitation(url: urlString, purpose: message)
        )
        return await escalationHandler(request)
    }

    private static func withBoundedTimeout<T: Sendable>(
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
