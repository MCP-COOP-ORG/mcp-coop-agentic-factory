//
//  MCPSessionPool.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/MCP
//  Пул живых сессий MCP-клиентов (MCPSessionPooling) на базе official modelcontextprotocol/swift-sdk 0.12.1 (AC-1, AC-7, AC-8, AC-12 / Sendable / Zero Magic)
//

import Foundation
import Logging
import MCP

// MARK: - Пул живых клиентских сессий MCP (MCPSessionPool)

/// Управляет пулом активных сессий `MCP.Client` (Stdio под Seatbelt и Streamable HTTP с OAuth 2.1) (`AC-1`).
public actor MCPSessionPool: MCPSessionPooling {
    private enum Tokens {
        static let clientName = "AgenticFactory"
        static let clientVersion = "1.0.0"
        static let fallbackResourceFileName = "resource.bin"
        static let notMCPServerError = "Not an MCP server entity"
        static let missingSecretsPrefix = "Missing secrets in Keychain: "
        static let commaSeparator = ", "
        static let authorityRequiredError = "WorkspaceAuthority required for local Stdio server"
        static let invalidServerURLPrefix = "Invalid server URL: "
        static let notConnectedPrefix = "MCP server '"
        static let notConnectedSuffix = "' is not connected"
        static let emptyResourcePrefix = "Empty resource response for '"
        static let emptyResourceSuffix = "'"
        static let newlineSeparator = "\n"
        static let emptyJSONObject = "{}"
    }

    private let keychain: any MCPKeychainStoring
    private var activeRoots: [URL] = []
    private var sessions: [String: (client: Client, transport: any Transport)] = [:]
    private var snapshots: [String: MCPServerSessionSnapshot] = [:]
    private var escalationHandler: (@Sendable (MCPUserEscalationRequest) async -> Bool)?

    public init(
        keychain: any MCPKeychainStoring,
        escalationHandler: (@Sendable (MCPUserEscalationRequest) async -> Bool)? = nil
    ) {
        self.keychain = keychain
        self.escalationHandler = escalationHandler
    }

    public func setEscalationHandler(_ handler: (@Sendable (MCPUserEscalationRequest) async -> Bool)?) {
        self.escalationHandler = handler
    }

    public func currentSnapshots() async -> [String: MCPServerSessionSnapshot] {
        snapshots
    }

    public func currentRoots() -> [URL] {
        activeRoots
    }

    // MARK: - Синхронизация каталога и управление подключениями

    public func synchronizeCatalog(
        servers: [HarnessEntityDescriptor],
        workspaceAuthority: WorkspaceAuthority?
    ) async -> [String: MCPServerSessionSnapshot] {
        let activeIDs = Set(servers.map(\.id))
        for serverID in sessions.keys where !activeIDs.contains(serverID) {
            await disconnectServer(serverID: serverID)
        }
        for server in servers {
            _ = await connectOrCheckServer(server: server, workspaceAuthority: workspaceAuthority)
        }
        return snapshots
    }

    public func connectOrCheckServer(
        server: HarnessEntityDescriptor,
        workspaceAuthority: WorkspaceAuthority?
    ) async -> MCPServerSessionSnapshot {
        guard case let .mcpServer(transportKind, envKeys) = server.payload else {
            let snap = MCPServerSessionSnapshot(serverID: server.id, serverTitle: server.title, scope: server.scope, transport: .stdio(command: "", args: []), status: .error(message: "Not an MCP server entity"))
            snapshots[server.id] = snap
            return snap
        }

        let missingKeys = envKeys.filter { (try? keychain.loadServerSecret(serverID: server.id, keyName: $0))?.isEmpty ?? true }
        if !missingKeys.isEmpty {
            let snap = MCPServerSessionSnapshot(
                serverID: server.id, serverTitle: server.title, scope: server.scope, transport: transportKind, requiredEnvKeys: envKeys,
                status: .authRequired(reason: "Missing secrets in Keychain: \(missingKeys.joined(separator: ", "))")
            )
            snapshots[server.id] = snap
            return snap
        }

        await disconnectServer(serverID: server.id)

        let transport: any Transport
        switch transportKind {
        case let .stdio(command, args):
            guard let authority = workspaceAuthority else {
                let snap = MCPServerSessionSnapshot(serverID: server.id, serverTitle: server.title, scope: server.scope, transport: transportKind, requiredEnvKeys: envKeys, status: .error(message: "WorkspaceAuthority required for local Stdio server"))
                snapshots[server.id] = snap
                return snap
            }
            let secrets = keychain.loadConfiguredSecrets(for: server.id, keyNames: envKeys)
            transport = MCPSandboxStdioTransport(executablePath: command, arguments: args, workingDirectoryURL: authority.rootDirectoryURL, authority: authority, allowedRoots: activeRoots, scopedServerSecrets: secrets)

        case let .streamableHTTP(urlStr):
            guard let url = URL(string: urlStr) else {
                let snap = MCPServerSessionSnapshot(serverID: server.id, serverTitle: server.title, scope: server.scope, transport: transportKind, requiredEnvKeys: envKeys, status: .error(message: "Invalid server URL: \(urlStr)"))
                snapshots[server.id] = snap
                return snap
            }
            transport = MCPHTTPTransportFactory.makeTransport(endpoint: url, serverID: server.id, keychain: keychain, requiredEnvKeys: envKeys)
        }

        let client = Client(
            name: Tokens.clientName, version: Tokens.clientVersion,
            capabilities: .init(elicitation: .init(form: .init(), url: .init()), roots: .init(listChanged: true))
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
            try await client.connect(transport: transport)
            let (tools, _) = try await client.listTools()
            let (resources, _) = (try? await client.listResources()) ?? ([], nil)

            let discoveredTools = tools.map { tool in
                let hints = MCPToolAnnotationHints(
                    readOnlyHint: tool.annotations.readOnlyHint ?? false,
                    destructiveHint: tool.annotations.destructiveHint ?? false,
                    idempotentHint: tool.annotations.idempotentHint ?? false,
                    openWorldHint: tool.annotations.openWorldHint ?? true
                )
                let schemaJSON = (try? String(data: JSONEncoder().encode(tool.inputSchema), encoding: .utf8)) ?? Tokens.emptyJSONObject
                return MCPDiscoveredToolDescriptor(serverID: server.id, serverTitle: server.title, toolName: tool.name, description: tool.description ?? "", inputSchemaJSON: schemaJSON, annotations: hints)
            }
            let discoveredResources = resources.map { res in
                MCPDiscoveredResourceDescriptor(serverID: server.id, serverTitle: server.title, uri: res.uri, name: res.name, description: res.description, mimeType: res.mimeType)
            }
            let recentStderr = await (transport as? MCPSandboxStdioTransport)?.recentStderrLines() ?? []
            let snapshot = MCPServerSessionSnapshot(
                serverID: server.id, serverTitle: server.title, scope: server.scope, transport: transportKind, requiredEnvKeys: envKeys,
                status: .connected(toolsCount: discoveredTools.count, resourcesCount: discoveredResources.count, promptsCount: 0),
                discoveredTools: discoveredTools, discoveredResources: discoveredResources, recentStderrLines: recentStderr
            )
            sessions[server.id] = (client, transport)
            snapshots[server.id] = snapshot
            return snapshot
        } catch {
            let recentStderr = await (transport as? MCPSandboxStdioTransport)?.recentStderrLines() ?? []
            await transport.disconnect()
            let snapshot = MCPServerSessionSnapshot(serverID: server.id, serverTitle: server.title, scope: server.scope, transport: transportKind, requiredEnvKeys: envKeys, status: .error(message: error.localizedDescription), recentStderrLines: recentStderr)
            snapshots[server.id] = snapshot
            return snapshot
        }
    }

    public func connectServer(
        server: HarnessEntityDescriptor,
        workspaceAuthority: WorkspaceAuthority? = nil
    ) async -> MCPServerSessionSnapshot {
        await connectOrCheckServer(server: server, workspaceAuthority: workspaceAuthority)
    }

    public func disconnectServer(serverID: String) async {
        if let entry = sessions.removeValue(forKey: serverID) {
            await entry.client.disconnect()
        }
        if let existing = snapshots[serverID] {
            snapshots[serverID] = MCPServerSessionSnapshot(
                serverID: existing.serverID, serverTitle: existing.serverTitle, scope: existing.scope,
                transport: existing.transport, requiredEnvKeys: existing.requiredEnvKeys, status: .disconnected
            )
        }
    }

    public func disconnectAll() async {
        for serverID in Array(sessions.keys) {
            await disconnectServer(serverID: serverID)
        }
        snapshots.removeAll()
    }

    // MARK: - Вызов инструментов и чтение ресурсов (AC-8, AC-12)

    public func callTool(
        serverID: String, toolName: String, argumentsJSON: String, workspaceAuthority: WorkspaceAuthority?
    ) async throws -> AgentToolExecutionOutput {
        guard let (client, _) = sessions[serverID] else {
            throw MCPError.internalError("MCP server '\(serverID)' is not connected")
        }
        let args: [String: Value]? = {
            guard let data = argumentsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([String: Value].self, from: data) else { return nil }
            return decoded
        }()

        let (contents, isError) = try await client.callTool(name: toolName, arguments: args)
        var textBlocks: [String] = []
        for content in contents {
            switch content {
            case let .text(text, _, _):
                textBlocks.append(text)
            case let .image(data, mimeType, _, _):
                textBlocks.append("[Image: \(mimeType), \(data.count) base64 chars]")
            case let .audio(_, mimeType, _, _):
                textBlocks.append("[Audio: \(mimeType)]")
            case let .resource(resource, _, _):
                textBlocks.append(resource.text ?? resource.blob ?? "[Resource: \(resource.uri)]")
            case let .resourceLink(uri, name, _, _, _, _):
                textBlocks.append("[ResourceLink: \(name) (\(uri))]")
            }
        }
        return AgentToolExecutionOutput(content: textBlocks.joined(separator: "\n"), isError: isError ?? false)
    }

    public func readResource(
        serverID: String, uri: String, workspaceAuthority: WorkspaceAuthority?
    ) async throws -> MCPResourceReadPayload {
        guard let (client, _) = sessions[serverID] else { throw MCPError.internalError("MCP server '\(serverID)' is not connected") }
        let contents = try await client.readResource(uri: uri)
        guard let content = contents.first else { throw MCPError.internalError("Empty resource response for '\(uri)'") }

        let data = content.text.map { Data($0.utf8) } ?? (content.blob.flatMap { Data(base64Encoded: $0) } ?? Data())
        let lastComponent = URL(string: uri)?.lastPathComponent
        let suggestedName = (lastComponent?.isEmpty == false) ? lastComponent! : "resource.bin"
        return MCPResourceReadPayload(serverID: serverID, uri: uri, suggestedFileName: suggestedName, mimeType: content.mimeType, data: data)
    }

    public func updateActiveRoots(_ roots: [URL]) async {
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
}
