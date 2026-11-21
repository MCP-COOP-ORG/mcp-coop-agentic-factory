// ABOUTME: Domain/Entities/AgentManifestDomainModels.swift
// ROLE: Декларативный манифест агента AAIF (A2A), команды харнеса и конфигурация каталога агентов.
// BOUNDARIES: Запрещены файловый I/O (~/.mcp-coop/config) и хардкод дефолтных промптов.
// CONTEXT: Декларативный контракт манифеста агента и его базовых привязок харнесса в модуле Domain.

package import Foundation

// MARK: - Базовые команды харнеса агента

/// Тип декларативной команды харнеса, доступной агенту для управления своим окружением.
package enum AgentHarnessCommandKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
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

    package var id: String {
        rawValue
    }

    /// Показывает, относится ли команда харнеса к изолированному браузерному контуру `[SA-4] Browser`.
    package var isBrowserCommand: Bool {
        switch self {
        case .browserNavigate, .browserSnapshot, .browserAct, .browserScreenshot:
            true
        case .readFile, .writeFile, .editFile, .searchCodebase, .runCommand,
             .delegateSubagent, .spawnSubagent, .bindSkill, .bindMCP,
             .queryContext, .proposeHarnessEdit:
            false
        }
    }
}

/// Дескриптор декларативной команды харнеса с описанием и статусом активности.
package struct AgentHarnessCommandDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    package let id: String
    package var summary: String
    package var isEnabled: Bool

    package init(id: String, summary: String, isEnabled: Bool = true) {
        self.id = id
        self.summary = summary
        self.isEnabled = isEnabled
    }
}

// MARK: - Флаги поддерживаемых возможностей агента

/// Флаги функциональных возможностей агента в рантайме.
package struct AgentCapabilityFlags: Codable, Sendable, Equatable, Hashable {
    package var streamingSupported: Bool
    package var subagentSpawningSupported: Bool
    package var harnessMutationSupported: Bool
    package var sandboxExecutionSupported: Bool

    package init(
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

// MARK: - Декларативный манифест агента

/// Паспорт и декларативный манифест ИИ-агента, согласованный со спецификацией AAIF.
package struct AgentManifestDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    package static let defaultSchemaVersion = "1.0.0"
    // periphery:ignore
    package static let defaultVersionPrefix = "v"
    // periphery:ignore
    package static let defaultHeaderDescriptionSeparator = " — "
    // periphery:ignore
    package static let defaultCommandsTooltipHeader = "Commands:"

    package let id: String
    package let actorTag: AgentActorTag
    package var name: String
    package var version: String
    package var description: String
    private var _systemPrompt: String
    package var systemPrompt: String {
        get { _systemPrompt }
        set {
            if newValue != _systemPrompt {
                _systemPrompt = newValue
                isCustomSystemPrompt = true
            }
        }
    }

    package var isCustomSystemPrompt: Bool
    package var capabilities: AgentCapabilityFlags
    package var boundSkills: [String]
    package var boundRules: [String]
    package var boundMCPServers: [String]
    package var boundHooks: [String]
    package var disabledHarnessIDs: [String]
    package var hasCustomHarnessDefaults: Bool
    package var harnessCommands: [AgentHarnessCommandDescriptor]
    package var updatedAt: Date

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
        case hasCustomHarnessDefaults
        case harnessCommands
        case updatedAt
    }

    package init(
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
        hasCustomHarnessDefaults: Bool = false,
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
        self.hasCustomHarnessDefaults = hasCustomHarnessDefaults
        self.harnessCommands = harnessCommands
        self.updatedAt = updatedAt
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.actorTag = try container.decode(AgentActorTag.self, forKey: .actorTag)
        self.name = try container.decode(String.self, forKey: .name)
        self.version = try container.decodeIfPresent(String.self, forKey: .version) ?? Self.defaultSchemaVersion
        self.description = try container.decode(String.self, forKey: .description)
        self._systemPrompt = try container.decode(String.self, forKey: .systemPrompt)
        self.isCustomSystemPrompt = try container.decodeIfPresent(Bool.self, forKey: .isCustomSystemPrompt) ?? false
        self.capabilities = try container
            .decodeIfPresent(AgentCapabilityFlags.self, forKey: .capabilities) ?? AgentCapabilityFlags()
        self.boundSkills = try container.decodeIfPresent([String].self, forKey: .boundSkills) ?? []
        self.boundRules = try container.decodeIfPresent([String].self, forKey: .boundRules) ?? []
        self.boundMCPServers = try container.decodeIfPresent([String].self, forKey: .boundMCPServers) ?? []
        self.boundHooks = try container.decodeIfPresent([String].self, forKey: .boundHooks) ?? []
        self.disabledHarnessIDs = try container.decodeIfPresent([String].self, forKey: .disabledHarnessIDs) ?? []
        self.hasCustomHarnessDefaults = try container
            .decodeIfPresent(Bool.self, forKey: .hasCustomHarnessDefaults) ?? false
        self.harnessCommands = try container.decodeIfPresent(
            [AgentHarnessCommandDescriptor].self,
            forKey: .harnessCommands
        ) ?? []
        self.updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date(timeIntervalSince1970: 0)
    }

    package func encode(to encoder: any Encoder) throws {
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
        try container.encode(hasCustomHarnessDefaults, forKey: .hasCustomHarnessDefaults)
        try container.encode(harnessCommands, forKey: .harnessCommands)
        try container.encode(updatedAt, forKey: .updatedAt)
    }

    /// Применяет обновлённые дефолты из датасета системного харнеса, если пользователь не менял промпт.
    package mutating func applySystemHarnessDefaults(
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

    /// Формирует структурированный текст тултипа для кнопки `i` на плитке агента.
    // periphery:ignore
    package func formattedInfoTooltip(
        commandsHeader: String,
        builtInSlashHeader: String
    ) -> String {
        var lines = [
            "\(name) \(Self.defaultVersionPrefix)\(version)\(Self.defaultHeaderDescriptionSeparator)\(description)"
        ]

        let activeCommands = harnessCommands.filter(\.isEnabled)
        if !activeCommands.isEmpty {
            lines.append("")
            lines.append(commandsHeader)
            for cmd in activeCommands {
                lines
                    .append(
                        "\(InfoTileSyntaxTokens.tooltipBulletPrefix)\(cmd.id)\(InfoTileSyntaxTokens.tagValueColon) \(cmd.summary)"
                    )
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

// MARK: - Конфигурация каталога агентов

/// Конфигурация каталога агентов фабрики.
package struct AgentCatalogConfiguration: Codable, Sendable, Equatable {
    package var schemaVersion: String
    package var agents: [AgentManifestDescriptor]

    package init(
        schemaVersion: String = AgentManifestDescriptor.defaultSchemaVersion,
        agents: [AgentManifestDescriptor] = []
    ) {
        self.schemaVersion = schemaVersion
        self.agents = agents
    }

    /// Возвращает манифест для указанного агента из каталога, если он существует.
    package func manifest(for actorTag: AgentActorTag) -> AgentManifestDescriptor? {
        agents.first(where: { $0.actorTag == actorTag })
    }

    /// Добавляет или обновляет манифест агента в каталоге.
    package mutating func upsertAgent(_ manifest: AgentManifestDescriptor) {
        if let index = agents.firstIndex(where: { $0.actorTag == manifest.actorTag }) {
            agents[index] = manifest
        } else {
            agents.append(manifest)
        }
    }

    /// Возвращает манифест агента из каталога либо синтезирует дефолтный из `SystemHarnessProviding`.
    // periphery:ignore
    package func manifest(
        for actorTag: AgentActorTag,
        using harnessProvider: any SystemHarnessProviding
    ) -> AgentManifestDescriptor {
        agents.first(where: { $0.actorTag == actorTag })
            ?? AgentManifestDescriptor.defaultManifest(for: actorTag, using: harnessProvider)
    }

    /// Досеивает недостающих агентов отряда и обновляет некастомизированные манифесты из `SystemHarnessProviding`.
    package mutating func synchronizeSystemHarnessDefaults(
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

    /// Декларативная конфигурация полного резидентного отряда агентов из `SystemHarnessProviding`.
    package static func defaultSquadConfiguration(
        using harnessProvider: any SystemHarnessProviding
    ) -> AgentCatalogConfiguration {
        AgentCatalogConfiguration(
            schemaVersion: AgentManifestDescriptor.defaultSchemaVersion,
            agents: harnessProvider.declaredSquadAgents.map {
                AgentManifestDescriptor.defaultManifest(for: $0, using: harnessProvider)
            }
        )
    }
}

package extension AgentManifestDescriptor {
    /// Синтезирует дефолтный декларативный манифест агента из провайдера системного харнеса.
    static func defaultManifest(
        for actorTag: AgentActorTag,
        using harnessProvider: any SystemHarnessProviding,
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) -> AgentManifestDescriptor {
        let spec = harnessProvider.roleSpec(for: actorTag)
        return AgentManifestDescriptor(
            id: actorTag.id,
            actorTag: actorTag,
            name: spec.displayName,
            version: defaultSchemaVersion,
            description: harnessProvider.defaultRoleDescription(for: actorTag),
            systemPrompt: harnessProvider.defaultSystemPrompt(for: actorTag),
            isCustomSystemPrompt: false,
            capabilities: spec.capabilityFlags,
            boundSkills: [],
            boundRules: [],
            boundMCPServers: [],
            boundHooks: [],
            disabledHarnessIDs: [],
            harnessCommands: spec.makeCommandDescriptors(using: harnessProvider),
            updatedAt: updatedAt
        )
    }
}
