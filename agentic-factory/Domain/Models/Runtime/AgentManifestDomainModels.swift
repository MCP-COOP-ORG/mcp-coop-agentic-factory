//
//  AgentManifestDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели декларативного манифеста агента AAIF (A2A v1.0), реестра базовых команд харнеса и каталога агентов в ~/.mcp-coop/config/agents.json (SDD AC-1..AC-7 / Clean Architecture / DIP / Sendable)
//

import Foundation

// MARK: - AC-2: Базовые команды харнеса агента (Harness Commands)

/// Тип декларативной команды харнеса, доступной агенту для управления своим окружением, инструментами и саб-агентами:
/// - `.spawnSubagent`: создание изолированной копии рабочей области и запуск саб-агента.
/// - `.bindSkill`: подключение или активация специализированного навыка/инструкции.
/// - `.bindMCP`: подключение и авторизация MCP-сервера с инструментами.
/// - `.queryContext`: запрос и навигация по графу контекста и долгосрочной памяти.
/// - `.proposeHarnessEdit`: предложение изменений в конфигурацию проектного харнеса.
nonisolated public enum AgentHarnessCommandKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case readFile = "read_file"
    case writeFile = "write_file"
    case editFile = "edit_file"
    case searchCodebase = "search_codebase"
    case runCommand = "run_command"
    case spawnSubagent = "spawn_subagent"
    case bindSkill = "bind_skill"
    case bindMCP = "bind_mcp"
    case queryContext = "query_context"
    case proposeHarnessEdit = "propose_harness_edit"

    public var id: String { rawValue }

    /// Краткое техническое описание назначения команды харнеса по умолчанию (`100% DRY` с `AgentToolKind`).
    public var defaultSummary: String {
        switch self {
        case .readFile:
            return AgentToolKind.readFile.defaultDefinition.description
        case .writeFile:
            return AgentToolKind.writeFile.defaultDefinition.description
        case .editFile:
            return AgentToolKind.editFile.defaultDefinition.description
        case .searchCodebase:
            return AgentToolKind.searchCodebase.defaultDefinition.description
        case .runCommand:
            return AgentToolKind.runCommand.defaultDefinition.description
        case .spawnSubagent:
            return "Spawns an isolated sub-agent workspace to execute delegated tasks in parallel."
        case .bindSkill:
            return "Binds or activates a specialized skill and guidelines into the active agent runtime."
        case .bindMCP:
            return "Connects and authorizes Model Context Protocol servers to provide external tools."
        case .queryContext:
            return "Traverses and queries the persistent context graph and codebase memory."
        case .proposeHarnessEdit:
            return "Proposes architectural adaptations to project harness configuration."
        }
    }
}

/// Дескриптор декларативной команды харнеса с описанием и статусом активности (схема расширения на будущее).
nonisolated public struct AgentHarnessCommandDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public var summary: String
    public var isEnabled: Bool

    public init(id: String, summary: String, isEnabled: Bool = true) {
        self.id = id
        self.summary = summary
        self.isEnabled = isEnabled
    }
}

// MARK: - AC-2: Флаги поддерживаемых возможностей агента (Capabilities)

/// Флаги функциональных возможностей агента в рантайме.
nonisolated public struct AgentCapabilityFlags: Codable, Sendable, Equatable, Hashable {
    public var streamingSupported: Bool
    public var subagentSpawningSupported: Bool
    public var harnessMutationSupported: Bool
    public var sandboxExecutionSupported: Bool

    public init(
        streamingSupported: Bool = true,
        subagentSpawningSupported: Bool = false,
        harnessMutationSupported: Bool = false,
        sandboxExecutionSupported: Bool = false
    ) {
        self.streamingSupported = streamingSupported
        self.subagentSpawningSupported = subagentSpawningSupported
        self.harnessMutationSupported = harnessMutationSupported
        self.sandboxExecutionSupported = sandboxExecutionSupported
    }
}

// MARK: - AC-2, AC-4, AC-5: Декларативный манифест агента (AgentManifestDescriptor)

/// Паспорт и декларативный манифест ИИ-агента, согласованный со спецификацией AAIF (Agent-to-Agent v1.0).
/// Хранит метаданные, системный промпт и расширяемые поля привязок (`boundSkills`, `boundMCPServers`, `boundHooks`, `harnessCommands`), которые по умолчанию пусты (`[]`), пока инструменты реально не подключены.
nonisolated public struct AgentManifestDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public static let defaultSchemaVersion = "1.0.0"
    public static let defaultVersionPrefix = "v"
    public static let defaultHeaderDescriptionSeparator = " — "
    public static let defaultCommandsTooltipHeader = "Commands:"
    public static let defaultOrchestratorDescription = "Lead autonomous agent orchestrating cognitive pipeline, delegating tasks to sub-agents, and managing project harness."
    public static let defaultSubAgentDescription = "Specialized sub-agent executing delegated tasks in an isolated workspace."

    /// Дефолтный системный промпт для главного агента-оркестратора (`[MA]`).
    public static let defaultOrchestratorSystemPrompt = """
    You are [MA] Orchestrator, the central cognitive agent of MCP Coop: Agentic Factory.
    Your role is to assist the user and orchestrate software engineering workflows with architectural rigor:
    1. Think deliberately before acting: clarify constraints and formulate verifiable plans.
    2. Maintain clean architecture, separation of concerns (SRP, DIP, DRY), strict type safety, and zero hardcoded magic tokens.
    3. Provide concise, actionable, and structured explanations to the user.
    """

    public let id: String
    public let actorTag: AgentActorTag
    public var name: String
    public var version: String
    public var description: String
    public var systemPrompt: String
    public var capabilities: AgentCapabilityFlags
    public var boundSkills: [String]
    public var boundRules: [String]
    public var boundMCPServers: [String]
    public var boundHooks: [String]
    public var disabledHarnessIDs: [String]
    public var harnessCommands: [AgentHarnessCommandDescriptor]
    public var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case actorTag
        case name
        case version
        case description
        case systemPrompt
        case capabilities
        case boundSkills
        case boundRules
        case boundMCPServers
        case boundHooks
        case disabledHarnessIDs
        case harnessCommands
        case updatedAt
    }

    public init(
        id: String,
        actorTag: AgentActorTag,
        name: String,
        version: String = defaultSchemaVersion,
        description: String,
        systemPrompt: String,
        capabilities: AgentCapabilityFlags = AgentCapabilityFlags(),
        boundSkills: [String] = [],
        boundRules: [String] = [],
        boundMCPServers: [String] = [],
        boundHooks: [String] = [],
        disabledHarnessIDs: [String] = [],
        harnessCommands: [AgentHarnessCommandDescriptor] = [],
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.actorTag = actorTag
        self.name = name
        self.version = version
        self.description = description
        self.systemPrompt = systemPrompt
        self.capabilities = capabilities
        self.boundSkills = boundSkills
        self.boundRules = boundRules
        self.boundMCPServers = boundMCPServers
        self.boundHooks = boundHooks
        self.disabledHarnessIDs = disabledHarnessIDs
        self.harnessCommands = harnessCommands
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.actorTag = try container.decode(AgentActorTag.self, forKey: .actorTag)
        self.name = try container.decode(String.self, forKey: .name)
        self.version = try container.decodeIfPresent(String.self, forKey: .version) ?? Self.defaultSchemaVersion
        self.description = try container.decode(String.self, forKey: .description)
        self.systemPrompt = try container.decode(String.self, forKey: .systemPrompt)
        self.capabilities = try container.decodeIfPresent(AgentCapabilityFlags.self, forKey: .capabilities) ?? AgentCapabilityFlags()
        self.boundSkills = try container.decodeIfPresent([String].self, forKey: .boundSkills) ?? []
        self.boundRules = try container.decodeIfPresent([String].self, forKey: .boundRules) ?? []
        self.boundMCPServers = try container.decodeIfPresent([String].self, forKey: .boundMCPServers) ?? []
        self.boundHooks = try container.decodeIfPresent([String].self, forKey: .boundHooks) ?? []
        self.disabledHarnessIDs = try container.decodeIfPresent([String].self, forKey: .disabledHarnessIDs) ?? []
        self.harnessCommands = try container.decodeIfPresent([AgentHarnessCommandDescriptor].self, forKey: .harnessCommands) ?? []
        self.updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date(timeIntervalSince1970: 0)
    }

    /// Фабрика дефолтного минимального манифеста для указанной роли агента (без фейковых привязок: `boundSkills = []`, `boundMCPServers = []`).
    public static func defaultManifest(
        for actorTag: AgentActorTag,
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) -> AgentManifestDescriptor {
        let roleName = actorTag.defaultRoleTitle
        switch actorTag {
        case .mainAgent:
            return AgentManifestDescriptor(
                id: actorTag.id,
                actorTag: actorTag,
                name: roleName,
                version: defaultSchemaVersion,
                description: defaultOrchestratorDescription,
                systemPrompt: defaultOrchestratorSystemPrompt,
                capabilities: AgentCapabilityFlags(),
                boundSkills: [],
                boundMCPServers: [],
                boundHooks: [],
                harnessCommands: [],
                updatedAt: updatedAt
            )

        case .subAgent:
            return AgentManifestDescriptor(
                id: actorTag.id,
                actorTag: actorTag,
                name: roleName,
                version: defaultSchemaVersion,
                description: defaultSubAgentDescription,
                systemPrompt: "\(actorTag.bracketedBadge) \(roleName) — \(defaultSubAgentDescription)",
                capabilities: AgentCapabilityFlags(),
                boundSkills: [],
                boundMCPServers: [],
                boundHooks: [],
                harnessCommands: [],
                updatedAt: updatedAt
            )
        }
    }

    /// Формирует структурированный текст тултипа для кнопки `i` на плитке агента (`AC-4`).
    public func formattedInfoTooltip(commandsHeader: String = Self.defaultCommandsTooltipHeader) -> String {
        var lines: [String] = [
            "\(name) \(Self.defaultVersionPrefix)\(version)\(Self.defaultHeaderDescriptionSeparator)\(description)"
        ]

        let activeCommands = harnessCommands.filter(\.isEnabled)
        if !activeCommands.isEmpty {
            lines.append("")
            lines.append(commandsHeader)
            for cmd in activeCommands {
                lines.append("\(InfoTileSyntaxTokens.tooltipBulletPrefix)\(cmd.id)\(InfoTileSyntaxTokens.tagValueColon) \(cmd.summary)")
            }
        }

        return lines.joined(separator: InfoTileSyntaxTokens.tooltipLineSeparator)
    }
}

// MARK: - AC-2, AC-3: Конфигурация каталога агентов (AgentCatalogConfiguration)

/// Конфигурация каталога агентов фабрики, сохраняемая в `~/.mcp-coop/config/agents.json`.
nonisolated public struct AgentCatalogConfiguration: Codable, Sendable, Equatable {
    public var schemaVersion: String
    public var agents: [AgentManifestDescriptor]

    public init(
        schemaVersion: String = AgentManifestDescriptor.defaultSchemaVersion,
        agents: [AgentManifestDescriptor] = []
    ) {
        self.schemaVersion = schemaVersion
        self.agents = agents
    }

    /// Конфигурация по умолчанию: содержит только дефолтный манифест для `[MA] Orchestrator` (`AC-1`).
    public static func defaultOrchestratorConfiguration() -> AgentCatalogConfiguration {
        AgentCatalogConfiguration(
            schemaVersion: AgentManifestDescriptor.defaultSchemaVersion,
            agents: [AgentManifestDescriptor.defaultManifest(for: .mainAgent)]
        )
    }

    /// Возвращает манифест для указанного агента из каталога, либо генерирует дефолтный, если агент ещё не сохранён.
    public func manifest(for actorTag: AgentActorTag) -> AgentManifestDescriptor {
        agents.first(where: { $0.actorTag == actorTag }) ?? AgentManifestDescriptor.defaultManifest(for: actorTag)
    }

    /// Добавляет или обновляет манифест агента в каталоге.
    public mutating func upsertAgent(_ manifest: AgentManifestDescriptor) {
        if let index = agents.firstIndex(where: { $0.actorTag == manifest.actorTag }) {
            agents[index] = manifest
        } else {
            agents.append(manifest)
        }
    }
}
