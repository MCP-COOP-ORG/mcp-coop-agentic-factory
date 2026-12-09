// ABOUTME: Domain/Entities/AgentManifestDomainModels.swift
// ROLE: Декларативный манифест агента AAIF (A2A), команды харнеса и конфигурация каталога агентов.
// BOUNDARIES: Запрещены файловый I/O (~/.mcp-coop/config) и хардкод дефолтных промптов.
// CONTEXT: Декларативный контракт манифеста агента и его базовых привязок харнесса в доменном слое.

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
    case searchRoleBlueprints = "search_role_blueprints"
    case completeHandoff = "complete_handoff"
    case advancePhase = "advance_phase"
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

    /// Показывает, относится ли команда харнеса к изолированному браузерному контуру Browser.
    package var isBrowserCommand: Bool {
        switch self {
        case .browserNavigate, .browserSnapshot, .browserAct, .browserScreenshot:
            true
        case .readFile, .writeFile, .editFile, .searchCodebase, .runCommand,
             .delegateSubagent, .searchRoleBlueprints, .completeHandoff, .advancePhase,
             .spawnSubagent, .bindSkill, .bindMCP,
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
    package static let defaultVersionPrefix = "v"
    package static let defaultHeaderDescriptionSeparator = " — "
    package static let defaultCommandsTooltipHeader = "Commands:"

    package let id: String
    package let actorTag: AgentInstanceID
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
        case _systemPrompt = "systemPrompt"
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
        actorTag: AgentInstanceID,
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

        if actorTag.isDefaultRoot {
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

/// Конфигурация каталога ролей и манифестов агентов фабрики.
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
    package func manifest(for actorTag: AgentInstanceID) -> AgentManifestDescriptor? {
        agents.first(where: { $0.actorTag == actorTag })
            ?? agents.first(where: { $0.actorTag.roleSlug == actorTag.roleSlug })
    }

    /// Добавляет или обновляет манифест агента в каталоге.
    package mutating func upsertAgent(_ manifest: AgentManifestDescriptor) {
        if let index = agents.firstIndex(where: { $0.actorTag == manifest.actorTag }) {
            agents[index] = manifest
        } else {
            agents.append(manifest)
        }
    }

    /// Досеивает недостающие роли из `SystemHarnessProviding`, удаляет устаревшие и обновляет некастомизированные
    /// манифесты.
    package mutating func synchronizeSystemHarnessDefaults(
        using harnessProvider: any SystemHarnessProviding
    ) {
        let declaredSlugs = Set(harnessProvider.declaredRoleSlugs)
        agents.removeAll { !declaredSlugs.contains($0.actorTag.roleSlug) }

        for roleSlug in harnessProvider.declaredRoleSlugs {
            let instanceID = AgentInstanceID(roleSlug: roleSlug, ordinal: AgentInstanceID.defaultOrdinal)
            if !agents.contains(where: { $0.actorTag.roleSlug == roleSlug }) {
                agents.append(AgentManifestDescriptor.defaultManifest(for: instanceID, using: harnessProvider))
            }
        }

        for index in agents.indices where !agents[index].isCustomSystemPrompt {
            let tag = agents[index].actorTag
            let spec = harnessProvider.roleSpec(forRoleSlug: tag.roleSlug)
            agents[index].applySystemHarnessDefaults(
                name: spec.displayName,
                description: harnessProvider.defaultRoleDescription(for: tag),
                systemPrompt: harnessProvider.defaultSystemPrompt(for: tag),
                capabilities: spec.capabilityFlags,
                harnessCommands: spec.makeCommandDescriptors(using: harnessProvider)
            )
        }
    }

    /// Декларативная конфигурация всех ролей из `SystemHarnessProviding`.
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
        for actorTag: AgentInstanceID,
        using harnessProvider: any SystemHarnessProviding,
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) -> AgentManifestDescriptor {
        let spec = harnessProvider.roleSpec(forRoleSlug: actorTag.roleSlug)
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
