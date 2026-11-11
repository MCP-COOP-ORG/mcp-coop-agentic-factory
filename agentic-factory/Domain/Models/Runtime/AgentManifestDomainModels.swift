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
    case delegateSubagent = "delegate_subagent"
    case spawnSubagent = "spawn_subagent"
    case bindSkill = "bind_skill"
    case bindMCP = "bind_mcp"
    case queryContext = "query_context"
    case proposeHarnessEdit = "propose_harness_edit"
    case browserNavigate = "browser_navigate"
    case browserSnapshot = "browser_snapshot"
    case browserAct = "browser_act"
    case browserScreenshot = "browser_screenshot"

    public var id: String { rawValue }

    /// Показывает, относится ли команда харнеса к изолированному браузерному контуру `[SA-4] Browser` (`con-runtime-hardened-browser AC-1`).
    public var isBrowserCommand: Bool {
        switch self {
        case .browserNavigate, .browserSnapshot, .browserAct, .browserScreenshot:
            return true
        case .readFile, .writeFile, .editFile, .searchCodebase, .runCommand,
             .delegateSubagent, .spawnSubagent, .bindSkill, .bindMCP,
             .queryContext, .proposeHarnessEdit:
            return false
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
    public static let defaultBuiltInSlashTooltipHeader = "Built-in Slash Commands [SYS]:"

    public let id: String
    public let actorTag: AgentActorTag
    public var name: String
    public var version: String
    public var description: String
    private var _systemPrompt: String
    public var systemPrompt: String {
        get { _systemPrompt }
        set {
            if newValue != _systemPrompt {
                _systemPrompt = newValue
                isCustomSystemPrompt = true
            }
        }
    }
    public var isCustomSystemPrompt: Bool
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
        case isCustomSystemPrompt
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
        isCustomSystemPrompt: Bool = false,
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
        self._systemPrompt = systemPrompt
        self.isCustomSystemPrompt = isCustomSystemPrompt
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
        self._systemPrompt = try container.decode(String.self, forKey: .systemPrompt)
        self.isCustomSystemPrompt = try container.decodeIfPresent(Bool.self, forKey: .isCustomSystemPrompt) ?? false
        self.capabilities = try container.decodeIfPresent(AgentCapabilityFlags.self, forKey: .capabilities) ?? AgentCapabilityFlags()
        self.boundSkills = try container.decodeIfPresent([String].self, forKey: .boundSkills) ?? []
        self.boundRules = try container.decodeIfPresent([String].self, forKey: .boundRules) ?? []
        self.boundMCPServers = try container.decodeIfPresent([String].self, forKey: .boundMCPServers) ?? []
        self.boundHooks = try container.decodeIfPresent([String].self, forKey: .boundHooks) ?? []
        self.disabledHarnessIDs = try container.decodeIfPresent([String].self, forKey: .disabledHarnessIDs) ?? []
        self.harnessCommands = try container.decodeIfPresent([AgentHarnessCommandDescriptor].self, forKey: .harnessCommands) ?? []
        self.updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date(timeIntervalSince1970: 0)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(actorTag, forKey: .actorTag)
        try container.encode(name, forKey: .name)
        try container.encode(version, forKey: .version)
        try container.encode(description, forKey: .description)
        try container.encode(_systemPrompt, forKey: .systemPrompt)
        try container.encode(isCustomSystemPrompt, forKey: .isCustomSystemPrompt)
        try container.encode(capabilities, forKey: .capabilities)
        try container.encode(boundSkills, forKey: .boundSkills)
        try container.encode(boundRules, forKey: .boundRules)
        try container.encode(boundMCPServers, forKey: .boundMCPServers)
        try container.encode(boundHooks, forKey: .boundHooks)
        try container.encode(disabledHarnessIDs, forKey: .disabledHarnessIDs)
        try container.encode(harnessCommands, forKey: .harnessCommands)
        try container.encode(updatedAt, forKey: .updatedAt)
    }

    /// Применяет обновлённые дефолты из датасета системного харнеса, только если пользователь не переопределял промпт (`AC-1`, `AC-6`).
    public mutating func applySystemHarnessDefaults(
        name: String? = nil,
        description: String,
        systemPrompt: String,
        capabilities: AgentCapabilityFlags? = nil,
        harnessCommands: [AgentHarnessCommandDescriptor]? = nil
    ) {
        guard !isCustomSystemPrompt else { return }
        if let name, !name.isEmpty {
            self.name = name
        }
        self.description = description
        self._systemPrompt = systemPrompt
        if let capabilities {
            self.capabilities = capabilities
        }
        if let harnessCommands {
            self.harnessCommands = harnessCommands
        }
    }

    /// Формирует структурированный текст тултипа для кнопки `i` на плитке агента без зависимости `Domain` от `Core/Localization` (`AC-4`, `Clean Architecture`).
    public func formattedInfoTooltip(
        commandsHeader: String,
        builtInSlashHeader: String
    ) -> String {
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

        if actorTag == .mainAgent {
            lines.append("")
            lines.append(builtInSlashHeader)
            let slashCommandsList = BuiltInSlashCommandKind.allCases
                .map(\.displayCommandText)
                .joined(separator: HarnessTokens.commaSeparator)
            lines.append("\(InfoTileSyntaxTokens.tooltipBulletPrefix)\(slashCommandsList)")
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

    /// Декларативная конфигурация только главного агента `[MA]` через абстракцию `SystemHarnessProviding` (`DIP`).
    public static func defaultOrchestratorConfiguration(
        using harnessProvider: any SystemHarnessProviding
    ) -> AgentCatalogConfiguration {
        AgentCatalogConfiguration(
            schemaVersion: AgentManifestDescriptor.defaultSchemaVersion,
            agents: [AgentManifestDescriptor.defaultManifest(for: .mainAgent, using: harnessProvider)]
        )
    }

    /// Декларативная конфигурация полного резидентного отряда агентов из `SystemHarnessProviding` (`[MA]` + все объявленные `[SA-N]` — `AC-1`, `AC-2`, `DIP`).
    public static func defaultSquadConfiguration(
        using harnessProvider: any SystemHarnessProviding
    ) -> AgentCatalogConfiguration {
        AgentCatalogConfiguration(
            schemaVersion: AgentManifestDescriptor.defaultSchemaVersion,
            agents: harnessProvider.declaredSquadAgents.map {
                AgentManifestDescriptor.defaultManifest(for: $0, using: harnessProvider)
            }
        )
    }

    /// Возвращает манифест для указанного агента из каталога, либо генерирует дефолтный из `SystemHarnessProviding` (`DIP`).
    public func manifest(
        for actorTag: AgentActorTag,
        using harnessProvider: any SystemHarnessProviding
    ) -> AgentManifestDescriptor {
        agents.first(where: { $0.actorTag == actorTag })
            ?? AgentManifestDescriptor.defaultManifest(for: actorTag, using: harnessProvider)
    }

    /// Добавляет или обновляет манифест агента в каталоге.
    public mutating func upsertAgent(_ manifest: AgentManifestDescriptor) {
        if let index = agents.firstIndex(where: { $0.actorTag == manifest.actorTag }) {
            agents[index] = manifest
        } else {
            agents.append(manifest)
        }
    }

    /// Досеивает недостающих агентов отряда из `declaredSquadSpecs` и синхронизирует некастомизированные манифесты с датасетом системного харнеса (`AC-1`, `AC-6`, `100% DRY`).
    public mutating func synchronizeSystemHarnessDefaults(
        using harnessProvider: any SystemHarnessProviding
    ) {
        for spec in harnessProvider.declaredSquadSpecs where !agents.contains(where: { $0.actorTag == spec.actorTag }) {
            agents.append(AgentManifestDescriptor.defaultManifest(for: spec.actorTag, using: harnessProvider))
        }

        for index in agents.indices where !agents[index].isCustomSystemPrompt {
            let tag = agents[index].actorTag
            let spec = harnessProvider.roleSpec(for: tag)
            agents[index].applySystemHarnessDefaults(
                name: spec.displayName,
                description: harnessProvider.defaultRoleDescription(for: tag),
                systemPrompt: harnessProvider.defaultSystemPrompt(for: tag),
                capabilities: spec.capabilityFlags,
                harnessCommands: spec.makeCommandDescriptors(using: harnessProvider)
            )
        }
    }
}
