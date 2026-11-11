//
//  MCPConnectorDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime/MCP
//  Чистые доменные модели живого MCP-рантайма (modelcontextprotocol/swift-sdk) и экосистемы Connectors: статусы сессии, аннотации инструментов AAIF ToolAnnotations, обнаруженные инструменты/ресурсы, пресеты каталога и запросы эскалации (SDD AC-1..AC-12 / Clean Architecture / Sendable / Zero Magic)
//

import Foundation

// MARK: - Непереводимые синтаксические токены домена MCP (Zero Magic Strings)

nonisolated public enum MCPDomainTokens: Sendable {
    public static let toolNamePrefix = "mcp__"
    public static let toolNameSeparator = "__"
    public static let lazyBridgeToolName = "call_mcp_tool"
    public static let lazyBridgeServerIDParam = "server_id"
    public static let lazyBridgeToolNameParam = "tool_name"
    public static let lazyBridgeArgumentsJSONParam = "arguments_json"
    public static let searchToolsName = "search_mcp_tools"
    public static let searchQueryParam = "query"
    public static let readOnlyBadge = "[Read-Only]"
    public static let destructiveBadge = "[Destructive]"
    public static let defaultOAuthCallbackScheme = "mcp-coop"
    public static let oauthCallbackPath = "://oauth/callback"
    public static let httpAuthorizationHeader = "Authorization"
    public static let httpBearerPrefix = "Bearer "
    public static let summaryColonSeparator = ":"
    public static let statusConnectedBadge = "Connected"
    public static let statusConnectingBadge = "Connecting"
    public static let statusAuthRequiredBadge = "Auth Required"
    public static let statusErrorBadge = "Error"
    public static let statusDisconnectedBadge = "Idle"
    public static let toolsTagLabel = "Tools"
    public static let resourcesTagLabel = "Resources"
    public static let promptsTagLabel = "Prompts"
    public static let statusTagLabel = "Status"
    public static let availableMCPToolsXMLTag = "available_mcp_tools"

    /// Нормализует имя сервера в безопасный идентификатор для неймспейса инструмента (`mcp__<server_slug>__<tool>`).
    public static func sanitizeServerSlug(_ rawTitle: String) -> String {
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

    /// Формирует полное имя инструмента с неймспейсом сервера (`mcp__github__create_issue`).
    public static func makeNamespacedToolName(serverSlug: String, toolName: String) -> String {
        "\(toolNamePrefix)\(sanitizeServerSlug(serverSlug))\(toolNameSeparator)\(toolName)"
    }
}

// MARK: - Статус живого подключения MCP-сервера (AC-1, AC-10, AC-11)

/// Живое состояние рантайм-соединения с конкретным MCP-сервером или коннектором.
nonisolated public enum MCPServerRuntimeStatus: Codable, Sendable, Equatable, Hashable {
    case disconnected
    case connecting
    case connected(toolsCount: Int, resourcesCount: Int, promptsCount: Int)
    case authRequired(reason: String)
    case error(message: String)

    public var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    public var isFailed: Bool {
        if case .error = self { return true }
        return false
    }

    public var errorMessage: String? {
        if case let .error(message) = self { return message }
        return nil
    }

    public var requiresAuthentication: Bool {
        if case .authRequired = self { return true }
        return false
    }

    public var shortBadgeText: String {
        switch self {
        case .disconnected:
            return MCPDomainTokens.statusDisconnectedBadge
        case .connecting:
            return MCPDomainTokens.statusConnectingBadge
        case .connected:
            return MCPDomainTokens.statusConnectedBadge
        case .authRequired:
            return MCPDomainTokens.statusAuthRequiredBadge
        case .error:
            return MCPDomainTokens.statusErrorBadge
        }
    }
}

// MARK: - Аннотации безопасности инструмента по стандарту AAIF ToolAnnotations (AC-5, AC-9)

/// Семантические подсказки поведения MCP-инструмента (`ToolAnnotations` в спецификации MCP 2025–2026) для маршрутизации между `[THK]` и `[EXC]`.
nonisolated public struct MCPToolAnnotationHints: Codable, Sendable, Equatable, Hashable {
    public let readOnlyHint: Bool
    public let destructiveHint: Bool
    public let idempotentHint: Bool
    public let openWorldHint: Bool

    public static let defaultUntrusted = MCPToolAnnotationHints(
        readOnlyHint: false,
        destructiveHint: false,
        idempotentHint: false,
        openWorldHint: true
    )

    public static let readOnlySafe = MCPToolAnnotationHints(
        readOnlyHint: true,
        destructiveHint: false,
        idempotentHint: true,
        openWorldHint: false
    )

    public init(
        readOnlyHint: Bool = false,
        destructiveHint: Bool = false,
        idempotentHint: Bool = false,
        openWorldHint: Bool = true
    ) {
        self.readOnlyHint = readOnlyHint
        self.destructiveHint = destructiveHint
        self.idempotentHint = idempotentHint
        self.openWorldHint = openWorldHint
    }

    /// Разрешён ли прямой вызов инструмента в узле `[THK]` при активном модуле `[EXC]` (`AC-5`).
    public var isAllowedInThinkingWhenExecutionActive: Bool {
        readOnlyHint && !destructiveHint
    }
}

// MARK: - Дескрипторы обнаруженных инструментов и ресурсов MCP (AC-1, AC-6, AC-12)

/// Метаданные и JSON-схема инструмента, полученного через `tools/list` от MCP-сервера.
nonisolated public struct MCPDiscoveredToolDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let serverID: String
    public let serverTitle: String
    public let toolName: String
    public let namespacedToolName: String
    public let description: String
    public let inputSchemaJSON: String
    public let annotations: MCPToolAnnotationHints

    public var id: String { namespacedToolName }

    public init(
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

/// Метаданные ресурса, полученного через `resources/list` от MCP-сервера (`AC-12`).
nonisolated public struct MCPDiscoveredResourceDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let serverID: String
    public let serverTitle: String
    public let uri: String
    public let name: String
    public let description: String?
    public let mimeType: String?

    public var id: String { "\(serverID):\(uri)" }

    public init(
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

// MARK: - Пресеты каталога Connectors и OAuth 2.1 конфигурация (AC-4, AC-10)

/// Конфигурация OAuth 2.1 + PKCE для облачного MCP-коннектора.
nonisolated public struct MCPOAuthConfiguration: Codable, Sendable, Equatable, Hashable {
    public let authorizationEndpoint: String
    public let tokenEndpoint: String
    public let clientID: String
    public let scopes: [String]
    public let callbackScheme: String

    public init(
        authorizationEndpoint: String,
        tokenEndpoint: String,
        clientID: String,
        scopes: [String] = [],
        callbackScheme: String = MCPDomainTokens.defaultOAuthCallbackScheme
    ) {
        self.authorizationEndpoint = authorizationEndpoint
        self.tokenEndpoint = tokenEndpoint
        self.clientID = clientID
        self.scopes = scopes
        self.callbackScheme = callbackScheme
    }
}

/// Описание преднастроенного популярного коннектора в витрине `Settings -> Connectors` (`AC-10`).
nonisolated public struct MCPConnectorPresetDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let summary: String
    public let symbolName: String
    public let defaultTransport: HarnessMCPTransportKind
    public let requiredEnvKeys: [String]
    public let oauthConfig: MCPOAuthConfiguration?
    public let defaultReadOnlyTools: [String]

    public init(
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

// MARK: - Запросы контролируемой эскалации к пользователю (AC-9)

/// Причина остановки/запроса подтверждения у пользователя при работе с MCP-сервером, терминальной песочницей или доменным прокси (`AC-9`, `con-runtime-local-permissions AC-4, AC-7`).
nonisolated public enum MCPUserEscalationKind: Codable, Sendable, Equatable, Hashable {
    case authenticationRequired(missingSecretKeys: [String], supportsOAuth: Bool)
    case urlElicitation(url: String, purpose: String)
    case destructiveToolConfirmation(toolName: String, argumentsSummary: String)
    case shellCommandConfirmation(commandLine: String, reasons: [String])
    case networkDomainConfirmation(domain: String, port: UInt16)
}

/// Запрос эскалации от MCP-рантайма к UI рабочей области (`WorkspaceMCPEscalationBannerView`).
nonisolated public struct MCPUserEscalationRequest: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let serverID: String
    public let serverTitle: String
    public let kind: MCPUserEscalationKind
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        serverID: String,
        serverTitle: String,
        kind: MCPUserEscalationKind,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.serverID = serverID
        self.serverTitle = serverTitle
        self.kind = kind
        self.createdAt = createdAt
    }
}
