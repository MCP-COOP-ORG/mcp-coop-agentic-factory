// ABOUTME: EngineRuntime/MCP/MCPSessionPool.swift
// ROLE: Актор пула клиентских сессий MCP с изоляцией по корню рабочей области, таймаутами рукопожатия и вызовов инструментов.
// BOUNDARIES: Строгий internal import MCP; наружу экспонируется только доменный контракт MCPSessionPooling без зависимостей от SwiftUI.
// CONTEXT: Координирует подключения Stdio/Streamable HTTP, защиту от rug-pull и LRU-прунинг совместно с расширениями MCPSessionPool+* и RuntimeMCPManagementService.

package import Domain
package import EngineSandbox
package import Foundation
internal import MCP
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
    static let httpSchemeLower = "http"
    static let httpsSchemeLower = "https"
    static let insecureTransportErrorPrefix = "Streamable HTTP MCP requires HTTPS and a validated public host: "
    static let untrustedLoopbackErrorPrefix =
        "Loopback Streamable HTTP MCP requires global scope or trusted workspace: "
    static let blockedDomainErrorPrefix = "Streamable HTTP MCP domain denied by egress policy: "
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
    static let maxCachedRoots = 16
    static let maxCachedOtherWorkspaces = 2
    static let rugPullDetectedPrefix = "MCP tool schema changed unexpectedly (possible rug-pull): "
    static let rugPullAuditSummary = "MCP tool schema mutation blocked"
    static let expectedHashMetadataKey = "expected_hash"
    static let observedHashMetadataKey = "observed_hash"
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
    var activeRootAccessOrder: [String] = []
    var activeRoots: [URL] {
        activeRootsByPath.keys.sorted().compactMap { activeRootsByPath[$0] }
    }

    var sessions: [MCPSessionPoolKey: (client: Client, transport: any Transport)] = [:]
    var sessionAccessSequenceByKey: [MCPSessionPoolKey: UInt64] = [:]
    var nextSessionAccessSequence: UInt64 = 0
    var snapshotsByKey: [MCPSessionPoolKey: MCPServerSessionSnapshot] = [:]
    var connectedDescriptorsByKey: [MCPSessionPoolKey: HarnessEntityDescriptor] = [:]
    var pinnedToolSchemaHashesByKey: [MCPSessionPoolKey: String] = [:]
    var inFlightConnections: [MCPSessionPoolKey: Task<MCPServerSessionSnapshot, Never>] = [:]
    var connectionEpochsByKey: [MCPSessionPoolKey: UInt64] = [:]
    var latestWorkspaceRootPath: String = ""
    var escalationHandler: (@Sendable (MCPUserEscalationRequest) async -> Bool)?
    var egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?
    var sessionScopedProxyEndpointProvider: (@Sendable (UUID?) async -> SandboxEgressProxyEndpoint?)?
    var domainAuthorizer: (@Sendable (_ domain: String, _ port: UInt16, _ sessionID: UUID?) async -> Bool)?
    let auditLogger: any SecurityAuditLogging?

    package init(
        keychain: any MCPKeychainStoring,
        handshakeTimeoutMilliseconds: Int = SandboxTokens.mcpHandshakeTimeoutMilliseconds,
        toolCallTimeoutMilliseconds: Int = SandboxTokens.mcpToolCallTimeoutMilliseconds,
        escalationHandler: (@Sendable (MCPUserEscalationRequest) async -> Bool)? = nil,
        egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)? = nil,
        sessionScopedProxyEndpointProvider: (@Sendable (UUID?) async -> SandboxEgressProxyEndpoint?)? = nil,
        domainAuthorizer: (@Sendable (_ domain: String, _ port: UInt16, _ sessionID: UUID?) async -> Bool)? = nil,
        auditLogger: any SecurityAuditLogging? = nil
    ) {
        self.keychain = keychain
        self.handshakeTimeoutMilliseconds = handshakeTimeoutMilliseconds
        self.toolCallTimeoutMilliseconds = toolCallTimeoutMilliseconds
        self.escalationHandler = escalationHandler
        self.egressProxyEndpointProvider = egressProxyEndpointProvider
        self.sessionScopedProxyEndpointProvider = sessionScopedProxyEndpointProvider
        self.domainAuthorizer = domainAuthorizer
        self.auditLogger = auditLogger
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
            pinnedToolSchemaHashesByKey.removeValue(forKey: key)
        }
        for server in servers {
            _ = await connectOrCheckServer(server: server, workspaceAuthority: workspaceAuthority)
        }
        await pruneStaleRootsAndIdleProjectSessions(keepingRootPath: rootPath)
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

        if let inFlight = inFlightConnections[key] {
            return await inFlight.value
        }

        let connectEpoch = connectionEpochsByKey[key, default: 0]
        let connectTask = Task<MCPServerSessionSnapshot, Never> {
            await performConnectForKey(
                server: server,
                transportKind: transportKind,
                envKeys: envKeys,
                workspaceAuthority: workspaceAuthority,
                poolKey: key,
                expectedEpoch: connectEpoch
            )
        }
        inFlightConnections[key] = connectTask
        let snapshot = await connectTask.value
        if connectionEpochsByKey[key, default: 0] == connectEpoch {
            inFlightConnections.removeValue(forKey: key)
        }
        return snapshot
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

    package func disconnectWorkspace(rootPath: String) async {
        let canonical = URL(fileURLWithPath: rootPath, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let matchingKeys = Set(sessions.keys.filter { $0.workspaceRootPath == canonical })
            .union(snapshotsByKey.keys.filter { $0.workspaceRootPath == canonical })
        for key in matchingKeys {
            await disconnectSession(for: key)
            snapshotsByKey.removeValue(forKey: key)
            pinnedToolSchemaHashesByKey.removeValue(forKey: key)
        }
        if latestWorkspaceRootPath == canonical {
            latestWorkspaceRootPath = ""
        }
    }

    package func disconnectAll() async {
        for key in Array(inFlightConnections.keys) {
            connectionEpochsByKey[key, default: 0] &+= 1
        }
        inFlightConnections.removeAll()
        for key in Array(sessions.keys) {
            await disconnectSession(for: key)
        }
        snapshotsByKey.removeAll()
        connectedDescriptorsByKey.removeAll()
        pinnedToolSchemaHashesByKey.removeAll()
        sessionAccessSequenceByKey.removeAll()
    }

    package func callTool(
        serverID: String,
        toolName: String,
        argumentsJSON: String,
        workspaceRootPath: String? = nil
    ) async throws -> AgentToolExecutionOutput {
        guard let active = resolveActiveSession(
            for: serverID,
            workspaceRootPath: workspaceRootPath
        ) else {
            throw MCPSessionPoolError.serverNotConnected(serverID: serverID)
        }
        let client = active.client
        let transport = active.transport
        let poolKey = active.key
        let args = Self.decodeToolArguments(argumentsJSON)
        let timeoutMs = toolCallTimeoutMilliseconds
        let timeoutMessage = "\(MCPSessionPoolTokens.toolCallTimeoutErrorPrefix)\(timeoutMs)\(MCPSessionPoolTokens.millisecondsSuffix)"
        let (contents, isError) = try await Self.withBoundedTimeout(
            milliseconds: timeoutMs,
            timeoutMessage: timeoutMessage,
            onTimeout: { [weak self] in
                await client.disconnect()
                await transport.disconnect()
                await self?.evictTimedOutSession(for: poolKey, timeoutMessage: timeoutMessage)
            }
        ) {
            try await client.callTool(name: toolName, arguments: args)
        }

        return AgentToolExecutionOutput(
            content: Self.formatToolContents(contents),
            isError: isError ?? false
        )
    }

    private static func decodeToolArguments(_ argumentsJSON: String) -> [String: Value]? {
        guard let data = argumentsJSON.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode([String: Value].self, from: data)
    }

    private static func formatToolContents(_ contents: [Tool.Content]) -> String {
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
        return textBlocks.joined(separator: AgentToolTokens.newlineString)
    }

    package func readResource(
        serverID: String,
        uri: String,
        workspaceRootPath: String? = nil
    ) async throws -> MCPResourceReadPayload {
        guard let active = resolveActiveSession(
            for: serverID,
            workspaceRootPath: workspaceRootPath
        ) else {
            throw MCPSessionPoolError.serverNotConnected(serverID: serverID)
        }
        let client = active.client
        let transport = active.transport
        let poolKey = active.key
        let timeoutMs = toolCallTimeoutMilliseconds
        let timeoutMessage = "\(MCPSessionPoolTokens.toolCallTimeoutErrorPrefix)\(timeoutMs)\(MCPSessionPoolTokens.millisecondsSuffix)"
        let contents = try await Self.withBoundedTimeout(
            milliseconds: timeoutMs,
            timeoutMessage: timeoutMessage,
            onTimeout: { [weak self] in
                await client.disconnect()
                await transport.disconnect()
                await self?.evictTimedOutSession(for: poolKey, timeoutMessage: timeoutMessage)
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
            activeRootAccessOrder.removeAll { $0 == canonical.path }
            activeRootAccessOrder.append(canonical.path)
            if activeRootsByPath[canonical.path] == nil {
                activeRootsByPath[canonical.path] = canonical
                didAddNewRoot = true
            }
        }
        pruneStaleRoots(keepingRootPath: latestWorkspaceRootPath)
        guard didAddNewRoot else { return }
        for (_, entry) in sessions {
            try? await entry.client.notifyRootsChanged()
        }
    }

    private func evictTimedOutSession(for key: MCPSessionPoolKey, timeoutMessage: String) {
        connectedDescriptorsByKey.removeValue(forKey: key)
        sessions.removeValue(forKey: key)
        if let existing = snapshotsByKey[key] {
            snapshotsByKey[key] = MCPServerSessionSnapshot(
                serverID: existing.serverID,
                serverTitle: existing.serverTitle,
                scope: existing.scope,
                transport: existing.transport,
                requiredEnvKeys: existing.requiredEnvKeys,
                status: .error(message: timeoutMessage)
            )
        }
    }

    func disconnectSession(
        for key: MCPSessionPoolKey,
        preservingInFlightEpoch: Bool = false
    ) async {
        if !preservingInFlightEpoch {
            connectionEpochsByKey[key, default: 0] &+= 1
            inFlightConnections.removeValue(forKey: key)
        }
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

    private func resolveActiveSession(
        for serverID: String,
        workspaceRootPath: String?
    ) -> (key: MCPSessionPoolKey, client: Client, transport: any Transport)? {
        if let workspaceRootPath {
            let canonical = URL(fileURLWithPath: workspaceRootPath, isDirectory: true)
                .resolvingSymlinksInPath()
                .standardizedFileURL
                .path
            let exactKey = MCPSessionPoolKey(workspaceRootPath: canonical, serverID: serverID)
            if let exact = sessions[exactKey] {
                touchSessionAccess(exactKey)
                return (exactKey, exact.client, exact.transport)
            }
        }
        let globalKey = MCPSessionPoolKey(workspaceRootPath: "", serverID: serverID)
        guard let global = sessions[globalKey] else { return nil }
        touchSessionAccess(globalKey)
        return (globalKey, global.client, global.transport)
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

    static func normalizedRootPath(for workspaceAuthority: WorkspaceAuthority?) -> String {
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
        touchSessionAccess(key)
        return existingSnapshot
    }
}
