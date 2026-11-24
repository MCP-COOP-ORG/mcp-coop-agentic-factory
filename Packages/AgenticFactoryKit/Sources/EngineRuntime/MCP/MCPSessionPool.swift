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

enum MCPSessionPoolTokens: Sendable {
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

/// Ключ изоляции MCP-сессии по корню рабочей области и идентификатору сервера.
struct MCPSessionPoolKey: Hashable, Sendable {
    let workspaceRootPath: String
    let serverID: String
}

/// Управляет пулом живых сессий `MCP.Client` с жёсткими таймаутами рукопожатия и вызовов инструментов.
package actor MCPSessionPool: MCPSessionPooling {
    let keychain: any MCPKeychainStoring
    let schemaAdapter = MCPToolSchemaAdapter()
    let handshakeTimeoutMilliseconds: Int
    private let toolCallTimeoutMilliseconds: Int
    var activeRootsByPath: [String: URL] = [:]
    var activeRoots: [URL] {
        activeRootsByPath.keys.sorted().compactMap { activeRootsByPath[$0] }
    }

    var sessions: [MCPSessionPoolKey: (client: Client, transport: any Transport)] = [:]
    var snapshotsByKey: [MCPSessionPoolKey: MCPServerSessionSnapshot] = [:]
    var connectedDescriptorsByKey: [MCPSessionPoolKey: HarnessEntityDescriptor] = [:]
    var latestWorkspaceRootPath: String = ""
    private var escalationHandler: (@Sendable (MCPUserEscalationRequest) async -> Bool)?
    var egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?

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

    // swiftlint:disable:next async_without_await
    package func currentSnapshots() async -> [String: MCPServerSessionSnapshot] {
        snapshots(forWorkspaceRootPath: latestWorkspaceRootPath, includeOtherWorkspacesFallback: true)
    }

    package func currentRoots() -> [URL] {
        activeRoots
    }

    package func synchronizeCatalog(
        servers: [HarnessEntityDescriptor],
        workspaceAuthority: WorkspaceAuthority?
    ) async -> [String: MCPServerSessionSnapshot] {
        let rootPath = Self.normalizedRootPath(for: workspaceAuthority)
        latestWorkspaceRootPath = rootPath
        let activeIDs = Set(servers.map(\.id))
        let staleKeys = sessions.keys.filter { $0.workspaceRootPath == rootPath && !activeIDs.contains($0.serverID) }
        for key in staleKeys {
            await disconnectSession(for: key)
        }
        for server in servers {
            _ = await connectOrCheckServer(server: server, workspaceAuthority: workspaceAuthority)
        }
        return snapshots(forWorkspaceRootPath: rootPath, includeOtherWorkspacesFallback: false)
    }

    package func connectOrCheckServer(
        server: HarnessEntityDescriptor,
        workspaceAuthority: WorkspaceAuthority?
    ) async -> MCPServerSessionSnapshot {
        let rootPath = Self.normalizedRootPath(for: workspaceAuthority)
        latestWorkspaceRootPath = rootPath
        let key = MCPSessionPoolKey(workspaceRootPath: rootPath, serverID: server.id)

        guard case let .mcpServer(transportKind, envKeys) = server.payload else {
            return recordInvalidMCPServerSnapshot(server: server, poolKey: key)
        }

        if let cached = cachedConnectedSnapshotIfUnchanged(for: key, server: server) {
            return cached
        }

        if let missingSecretSnapshot = checkMissingSecretsSnapshot(
            server: server,
            transportKind: transportKind,
            envKeys: envKeys,
            poolKey: key
        ) {
            return missingSecretSnapshot
        }

        await disconnectSession(for: key)

        let transport: any Transport
        switch await resolveServerTransport(
            server: server,
            transportKind: transportKind,
            envKeys: envKeys,
            workspaceAuthority: workspaceAuthority,
            poolKey: key
        ) {
        case let .success(resolvedTransport):
            transport = resolvedTransport
        case let .failure(errorSnapshot):
            return errorSnapshot
        }

        let client = await makeConfiguredClient(serverID: server.id, serverTitle: server.title)
        return await performHandshakeAndRecordSnapshot(
            server: server,
            transportKind: transportKind,
            envKeys: envKeys,
            client: client,
            transport: transport,
            poolKey: key
        )
    }

    package func disconnectServer(serverID: String) async {
        let preferredKey = MCPSessionPoolKey(workspaceRootPath: latestWorkspaceRootPath, serverID: serverID)
        if sessions[preferredKey] != nil || snapshotsByKey[preferredKey] != nil {
            await disconnectSession(for: preferredKey)
            return
        }
        let matchingKeys = Set(sessions.keys.filter { $0.serverID == serverID })
            .union(snapshotsByKey.keys.filter { $0.serverID == serverID })
        for key in matchingKeys {
            await disconnectSession(for: key)
        }
    }

    package func disconnectAll() async {
        for key in Array(sessions.keys) {
            await disconnectSession(for: key)
        }
        snapshotsByKey.removeAll()
        connectedDescriptorsByKey.removeAll()
    }

    package func callTool(
        serverID: String,
        toolName: String,
        argumentsJSON: String
    ) async throws -> AgentToolExecutionOutput {
        guard let (client, transport) = resolveActiveSession(for: serverID) else {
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
        uri: String
    ) async throws -> MCPResourceReadPayload {
        guard let (client, transport) = resolveActiveSession(for: serverID) else {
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
            uri: uri,
            suggestedFileName: suggestedName,
            mimeType: content.mimeType,
            data: data
        )
    }

    package func updateActiveRoots(_ roots: [URL]) async {
        var didAddNewRoot = false
        for root in roots {
            let canonical = root.resolvingSymlinksInPath().standardizedFileURL
            if activeRootsByPath[canonical.path] == nil {
                activeRootsByPath[canonical.path] = canonical
                didAddNewRoot = true
            }
        }
        guard didAddNewRoot else { return }
        for (_, entry) in sessions {
            try? await entry.client.notifyRootsChanged()
        }
    }

    private func disconnectSession(for key: MCPSessionPoolKey) async {
        connectedDescriptorsByKey.removeValue(forKey: key)
        if let entry = sessions.removeValue(forKey: key) {
            await entry.client.disconnect()
            await entry.transport.disconnect()
        }
        if let existing = snapshotsByKey[key] {
            snapshotsByKey[key] = MCPServerSessionSnapshot(
                serverID: existing.serverID,
                serverTitle: existing.serverTitle,
                scope: existing.scope,
                transport: existing.transport,
                requiredEnvKeys: existing.requiredEnvKeys,
                status: .disconnected
            )
        }
    }

    private func resolveActiveSession(for serverID: String) -> (client: Client, transport: any Transport)? {
        let preferredKey = MCPSessionPoolKey(workspaceRootPath: latestWorkspaceRootPath, serverID: serverID)
        if let preferred = sessions[preferredKey] {
            return preferred
        }
        return sessions.first(where: { $0.key.serverID == serverID })?.value
    }

    private func snapshots(
        forWorkspaceRootPath rootPath: String,
        includeOtherWorkspacesFallback: Bool
    ) -> [String: MCPServerSessionSnapshot] {
        var result: [String: MCPServerSessionSnapshot] = [:]
        if includeOtherWorkspacesFallback {
            for (key, snap) in snapshotsByKey where key.workspaceRootPath != rootPath {
                result[key.serverID] = snap
            }
        }
        for (key, snap) in snapshotsByKey where key.workspaceRootPath == rootPath {
            result[key.serverID] = snap
        }
        return result
    }

    private static func normalizedRootPath(for workspaceAuthority: WorkspaceAuthority?) -> String {
        workspaceAuthority?.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path ?? ""
    }

    private func recordInvalidMCPServerSnapshot(
        server: HarnessEntityDescriptor,
        poolKey: MCPSessionPoolKey
    ) -> MCPServerSessionSnapshot {
        let snap = MCPServerSessionSnapshot(
            serverID: server.id,
            serverTitle: server.title,
            scope: server.scope,
            transport: .stdio(command: "", args: []),
            status: .error(message: MCPSessionPoolTokens.notMCPServerError)
        )
        snapshotsByKey[poolKey] = snap
        return snap
    }

    private func cachedConnectedSnapshotIfUnchanged(
        for key: MCPSessionPoolKey,
        server: HarnessEntityDescriptor
    ) -> MCPServerSessionSnapshot? {
        guard sessions[key] != nil,
              connectedDescriptorsByKey[key] == server,
              let existingSnapshot = snapshotsByKey[key],
              case .connected = existingSnapshot.status else {
            return nil
        }
        return existingSnapshot
    }

    private func checkMissingSecretsSnapshot(
        server: HarnessEntityDescriptor,
        transportKind: HarnessMCPTransportKind,
        envKeys: [String],
        poolKey: MCPSessionPoolKey
    ) -> MCPServerSessionSnapshot? {
        let missingKeys = envKeys.filter {
            (try? keychain.loadServerSecret(serverID: server.id, keyName: $0))?.isEmpty ?? true
        }
        guard !missingKeys.isEmpty else { return nil }
        let reason = "\(MCPSessionPoolTokens.missingSecretsPrefix)\(missingKeys.joined(separator: HarnessTokens.commaSeparator))"
        let snap = MCPServerSessionSnapshot(
            serverID: server.id,
            serverTitle: server.title,
            scope: server.scope,
            transport: transportKind,
            requiredEnvKeys: envKeys,
            status: .authRequired(reason: reason)
        )
        snapshotsByKey[poolKey] = snap
        return snap
    }

    func handleElicitationRequest(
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
