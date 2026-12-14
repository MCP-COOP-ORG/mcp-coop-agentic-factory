// ABOUTME: Domain/Entities/MCPConnectorDomainModels.swift
// ROLE: Доменные сущности MCP-коннекторов, инструментов, ресурсов, OAuth и слепков сессии.
// BOUNDARIES: Запрещены сетевой стек JSON-RPC, процессы stdio и работа с Keychain.
// CONTEXT: Сущности внешних MCP-серверов, предоставляемых ими инструментов, ресурсов и параметров авторизации.

package import Foundation

// MARK: - Токены домена MCP

/// Непереводимые синтаксические токены домена MCP.
package enum MCPDomainTokens: Sendable {
    package static let toolNamePrefix = "mcp__"
    package static let toolNameSeparator = "__"
    package static let lazyBridgeToolName = "call_mcp_tool"
    package static let lazyBridgeServerIDParam = "server_id"
    package static let lazyBridgeToolNameParam = "tool_name"
    package static let lazyBridgeArgumentsJSONParam = "arguments_json"
    package static let searchToolsName = "search_mcp_tools"
    package static let searchQueryParam = "query"
    package static let readOnlyBadge = "[Read-Only]"
    package static let destructiveBadge = "[Destructive]"
    package static let oauthCallbackPath = "://oauth/callback"
    package static let httpAuthorizationHeader = "Authorization"
    package static let httpBearerPrefix = "Bearer "
    package static let summaryColonSeparator = ":"
    package static let statusConnectedBadge = "Connected"
    package static let statusConnectingBadge = "Connecting"
    package static let statusAuthRequiredBadge = "Auth Required"
    package static let statusErrorBadge = "Error"
    package static let statusDisconnectedBadge = "Idle"
    package static let availableMCPToolsXMLTag = "available_mcp_tools"

    /// Нормализует имя сервера в безопасный идентификатор для неймспейса инструмента.
    package static func sanitizeServerSlug(_ rawTitle: String) -> String {
        let lower = rawTitle.lowercased()
        var chars: [Character] = []
        var lastWasUnderscore = false
        for ch in lower {
            if ch.isLetter || ch.isNumber {
                chars.append(ch)
                lastWasUnderscore = false
            } else if !lastWasUnderscore, !chars.isEmpty {
                chars.append("_")
                lastWasUnderscore = true
            }
        }
        if chars.last == "_" {
            chars.removeLast()
        }
        return chars.isEmpty ? "server" : String(chars)
    }

    /// Формирует полное имя инструмента с неймспейсом сервера (`mcp__<server_slug>__<tool>`).
    package static func makeNamespacedToolName(serverSlug: String, toolName: String) -> String {
        "\(toolNamePrefix)\(sanitizeServerSlug(serverSlug))\(toolNameSeparator)\(toolName)"
    }
}

// MARK: - Статус подключения MCP-сервера

/// Живое состояние рантайм-соединения с MCP-сервером или коннектором.
package enum MCPServerRuntimeStatus: Codable, Sendable, Equatable, Hashable {
    case disconnected
    case connecting
    case connected(toolsCount: Int, resourcesCount: Int, promptsCount: Int)
    case authRequired(reason: String)
    case error(message: String)

    package var isConnected: Bool {
        if case .connected = self {
            return true
        }
        return false
    }

    package var isFailed: Bool {
        if case .error = self {
            return true
        }
        return false
    }

    package var errorMessage: String? {
        if case let .error(message) = self {
            return message
        }
        return nil
    }

    package var requiresAuthentication: Bool {
        if case .authRequired = self {
            return true
        }
        return false
    }

    package var shortBadgeText: String {
        switch self {
        case .disconnected:
            MCPDomainTokens.statusDisconnectedBadge
        case .connecting:
            MCPDomainTokens.statusConnectingBadge
        case .connected:
            MCPDomainTokens.statusConnectedBadge
        case .authRequired:
            MCPDomainTokens.statusAuthRequiredBadge
        case .error:
            MCPDomainTokens.statusErrorBadge
        }
    }
}

// MARK: - Дескрипторы обнаруженных инструментов и ресурсов

/// Метаданные и JSON-схема инструмента, полученного через `tools/list` от MCP-сервера.
package struct MCPDiscoveredToolDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let serverID: String
    package let serverTitle: String
    package let toolName: String
    package let namespacedToolName: String
    package let description: String
    package let inputSchemaJSON: String
    package let annotations: MCPToolAnnotationHints

    package var id: String {
        namespacedToolName
    }

    package init(
        serverID: String,
        serverTitle: String,
        toolName: String,
        description: String,
        inputSchemaJSON: String = "{}",
        annotations: MCPToolAnnotationHints = .defaultUntrusted
    ) {
        self.serverID = serverID
        self.serverTitle = serverTitle
        self.toolName = toolName
        let slugSource = serverID.components(separatedBy: MCPDomainTokens.summaryColonSeparator).last ?? serverID
        self.namespacedToolName = MCPDomainTokens.makeNamespacedToolName(
            serverSlug: slugSource,
            toolName: toolName
        )
        self.description = description
        self.inputSchemaJSON = inputSchemaJSON
        self.annotations = annotations
    }
}

/// Метаданные ресурса, полученного через `resources/list` от MCP-сервера.
package struct MCPDiscoveredResourceDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let serverID: String
    package let serverTitle: String
    package let uri: String
    package let name: String
    package let description: String?
    package let mimeType: String?

    package var id: String {
        "\(serverID):\(uri)"
    }

    package init(
        serverID: String,
        serverTitle: String,
        uri: String,
        name: String,
        description: String? = nil,
        mimeType: String? = nil
    ) {
        self.serverID = serverID
        self.serverTitle = serverTitle
        self.uri = uri
        self.name = name
        self.description = description
        self.mimeType = mimeType
    }
}

// MARK: - Пресеты коннекторов и OAuth

/// Конфигурация OAuth 2.1 + PKCE для облачного MCP-коннектора.
package struct MCPOAuthConfiguration: Codable, Sendable, Equatable, Hashable {
    package let authorizationEndpoint: String
    package let tokenEndpoint: String
    package let clientID: String
    package let scopes: [String]
    package let callbackScheme: String
}

/// Описание преднастроенного коннектора в витрине настроек.
package struct MCPConnectorPresetDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: String
    package let title: String
    package let summary: String
    package let symbolName: String
    package let defaultTransport: HarnessMCPTransportKind
    package let requiredEnvKeys: [String]
    package let oauthConfig: MCPOAuthConfiguration?
    package let defaultReadOnlyTools: [String]

    package init(
        id: String,
        title: String,
        summary: String,
        symbolName: String,
        defaultTransport: HarnessMCPTransportKind,
        requiredEnvKeys: [String] = [],
        oauthConfig: MCPOAuthConfiguration? = nil,
        defaultReadOnlyTools: [String] = []
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.symbolName = symbolName
        self.defaultTransport = defaultTransport
        self.requiredEnvKeys = requiredEnvKeys
        self.oauthConfig = oauthConfig
        self.defaultReadOnlyTools = defaultReadOnlyTools
    }
}

// MARK: - Запросы контролируемой эскалации

/// Причина остановки/запроса подтверждения у пользователя при работе с MCP-сервером.
package enum MCPUserEscalationKind: Codable, Sendable, Equatable, Hashable {
    case authenticationRequired(missingSecretKeys: [String], supportsOAuth: Bool)
    case urlElicitation(url: String, purpose: String)
    case destructiveToolConfirmation(toolName: String, argumentsSummary: String)
    case shellCommandConfirmation(commandLine: String, reasons: [String])
    case networkDomainConfirmation(domain: String, port: UInt16)
}

/// Запрос эскалации от MCP-рантайма к UI рабочей области.
package struct MCPUserEscalationRequest: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: UUID
    package let sessionID: UUID?
    package let serverID: String
    package let serverTitle: String
    package let kind: MCPUserEscalationKind
    package let createdAt: Date

    package init(
        id: UUID = UUID(),
        sessionID: UUID? = nil,
        serverID: String,
        serverTitle: String,
        kind: MCPUserEscalationKind,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.sessionID = sessionID
        self.serverID = serverID
        self.serverTitle = serverTitle
        self.kind = kind
        self.createdAt = createdAt
    }
}

// MARK: - Слепок сессии MCP-сервера и результат выполнения

/// Полный слепок состояния подключённого MCP-сервера: статус, инструменты, ресурсы и диагностика.
package struct MCPServerSessionSnapshot: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let serverID: String
    package let serverTitle: String
    package let scope: HarnessScope
    package let transport: HarnessMCPTransportKind
    package let requiredEnvKeys: [String]
    package let status: MCPServerRuntimeStatus
    package let discoveredTools: [MCPDiscoveredToolDescriptor]
    package let discoveredResources: [MCPDiscoveredResourceDescriptor]
    package let recentStderrLines: [String]
    package let overridesGlobalServer: Bool

    package var id: String {
        serverID
    }

    package init(
        serverID: String,
        serverTitle: String,
        scope: HarnessScope,
        transport: HarnessMCPTransportKind,
        requiredEnvKeys: [String] = [],
        status: MCPServerRuntimeStatus = .disconnected,
        discoveredTools: [MCPDiscoveredToolDescriptor] = [],
        discoveredResources: [MCPDiscoveredResourceDescriptor] = [],
        recentStderrLines: [String] = [],
        overridesGlobalServer: Bool = false
    ) {
        self.serverID = serverID
        self.serverTitle = serverTitle
        self.scope = scope
        self.transport = transport
        self.requiredEnvKeys = requiredEnvKeys
        self.status = status
        self.discoveredTools = discoveredTools
        self.discoveredResources = discoveredResources
        self.recentStderrLines = recentStderrLines
        self.overridesGlobalServer = overridesGlobalServer
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        serverID = try container.decode(String.self, forKey: .serverID)
        serverTitle = try container.decode(String.self, forKey: .serverTitle)
        scope = try container.decode(HarnessScope.self, forKey: .scope)
        transport = try container.decode(HarnessMCPTransportKind.self, forKey: .transport)
        requiredEnvKeys = try container.decodeIfPresent([String].self, forKey: .requiredEnvKeys) ?? []
        status = try container.decodeIfPresent(MCPServerRuntimeStatus.self, forKey: .status) ?? .disconnected
        discoveredTools = try container
            .decodeIfPresent([MCPDiscoveredToolDescriptor].self, forKey: .discoveredTools) ?? []
        discoveredResources = try container.decodeIfPresent(
            [MCPDiscoveredResourceDescriptor].self,
            forKey: .discoveredResources
        ) ?? []
        recentStderrLines = try container.decodeIfPresent([String].self, forKey: .recentStderrLines) ?? []
        overridesGlobalServer = try container.decodeIfPresent(Bool.self, forKey: .overridesGlobalServer) ?? false
    }

    /// Возвращает копию снимка с обновлённым флагом перекрытия одноимённого глобального сервера.
    package func withOverridesGlobalServer(_ value: Bool) -> MCPServerSessionSnapshot {
        MCPServerSessionSnapshot(
            serverID: serverID,
            serverTitle: serverTitle,
            scope: scope,
            transport: transport,
            requiredEnvKeys: requiredEnvKeys,
            status: status,
            discoveredTools: discoveredTools,
            discoveredResources: discoveredResources,
            recentStderrLines: recentStderrLines,
            overridesGlobalServer: value
        )
    }
}

/// Слепок настроек MCP-серверов конкретного проекта (локальные `.mcp.json` и унаследованные глобальные).
package struct ProjectMCPSettingsSnapshot: Sendable, Equatable {
    package let projectID: UUID
    package let localServers: [HarnessEntityDescriptor]
    package let globalServers: [HarnessEntityDescriptor]
    package let overriddenGlobalKeys: Set<String>
    package let snapshotsByServerID: [String: MCPServerSessionSnapshot]

    package init(
        projectID: UUID,
        localServers: [HarnessEntityDescriptor] = [],
        globalServers: [HarnessEntityDescriptor] = [],
        overriddenGlobalKeys: Set<String> = [],
        snapshotsByServerID: [String: MCPServerSessionSnapshot] = [:]
    ) {
        self.projectID = projectID
        self.localServers = localServers
        self.globalServers = globalServers
        self.overriddenGlobalKeys = overriddenGlobalKeys
        self.snapshotsByServerID = snapshotsByServerID
    }

    /// Возвращает копию слепка с обновлённым живым снимком указанного сервера, если он присутствует в карте.
    package func withUpdatedSnapshot(_ snapshot: MCPServerSessionSnapshot) -> ProjectMCPSettingsSnapshot {
        guard snapshotsByServerID[snapshot.serverID] != nil else {
            return self
        }
        var updatedSnapshots = snapshotsByServerID
        updatedSnapshots[snapshot.serverID] = snapshot
        return ProjectMCPSettingsSnapshot(
            projectID: projectID,
            localServers: localServers,
            globalServers: globalServers,
            overriddenGlobalKeys: overriddenGlobalKeys,
            snapshotsByServerID: updatedSnapshots
        )
    }
}

/// Детерминированный результат вызова инструмента MCP (`tools/call`).
package struct AgentToolExecutionOutput: Codable, Sendable, Equatable, Hashable {
    package let content: String
    package let isError: Bool

    package init(content: String, isError: Bool = false) {
        self.content = content
        self.isError = isError
    }
}
