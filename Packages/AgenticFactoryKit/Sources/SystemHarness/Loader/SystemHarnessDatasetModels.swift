// ABOUTME: SystemHarness/Loader/SystemHarnessDatasetModels.swift
// ROLE: DTO-модели парсинга каталога системного харнеса и иммутабельный снимок загруженного датасета.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, вызовы I/O и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-system-harness.md

package import Domain
import Foundation

// MARK: - DTO участника декларативного отряда агентов

/// DTO-структура описания роли отряда в массиве `agentSquad` файла `system-harness-catalog.json`.
package struct SystemHarnessSquadMemberDTO: Codable, Sendable, Equatable {
    package let id: String?
    package let actorCode: String
    package let roleSlug: String
    package let displayName: String
    package let indentationLevel: Int
    package let description: String
    package let promptTemplateName: String
    package let allowedTools: [String]
    package let enabledCommands: [String]?
    package let mcpAccessPolicy: String
    package let filesystemWriteAllowed: Bool
    package let includesContextGraphIndex: Bool
    package let maxContextGraphDepth: Int
    package let maxReActIterations: Int

    package init(
        id: String? = nil,
        actorCode: String,
        roleSlug: String,
        displayName: String,
        indentationLevel: Int,
        description: String,
        promptTemplateName: String,
        allowedTools: [String],
        enabledCommands: [String]? = nil,
        mcpAccessPolicy: String,
        filesystemWriteAllowed: Bool,
        includesContextGraphIndex: Bool,
        maxContextGraphDepth: Int,
        maxReActIterations: Int
    ) {
        self.id = id
        self.actorCode = actorCode
        self.roleSlug = roleSlug
        self.displayName = displayName
        self.indentationLevel = indentationLevel
        self.description = description
        self.promptTemplateName = promptTemplateName
        self.allowedTools = allowedTools
        self.enabledCommands = enabledCommands
        self.mcpAccessPolicy = mcpAccessPolicy
        self.filesystemWriteAllowed = filesystemWriteAllowed
        self.includesContextGraphIndex = includesContextGraphIndex
        self.maxContextGraphDepth = maxContextGraphDepth
        self.maxReActIterations = maxReActIterations
    }
}

// MARK: - DTO встроенного JSON-каталога системного харнеса

/// DTO-структура для декодирования файла `system-harness-catalog.json`.
package struct SystemHarnessCatalogDTO: Codable, Sendable, Equatable {
    package struct RolesDTO: Codable, Sendable, Equatable {
        package let orchestratorDescription: String
        package let subagentDescription: String

        package init(orchestratorDescription: String, subagentDescription: String) {
            self.orchestratorDescription = orchestratorDescription
            self.subagentDescription = subagentDescription
        }
    }

    package struct NoticesDTO: Codable, Sendable, Equatable {
        package let maxReActIterationsReached: String

        package init(maxReActIterationsReached: String) {
            self.maxReActIterationsReached = maxReActIterationsReached
        }
    }

    /// DTO встроенной Slash-команды в манифесте каталога.
    package struct SlashCommandEntryDTO: Codable, Sendable, Equatable {
        package let kind: String
        package let title: String
        package let symbolName: String
        package let summary: String
        package let argumentHint: String?
        package let executionStyle: String
        package let lifecycleMode: String
        package let blocksMutatingTools: Bool
        package let iterationMultiplier: Int
        package let templateFileName: String

        package init(
            kind: String,
            title: String,
            symbolName: String,
            summary: String,
            argumentHint: String? = nil,
            executionStyle: String,
            lifecycleMode: String,
            blocksMutatingTools: Bool,
            iterationMultiplier: Int,
            templateFileName: String
        ) {
            self.kind = kind
            self.title = title
            self.symbolName = symbolName
            self.summary = summary
            self.argumentHint = argumentHint
            self.executionStyle = executionStyle
            self.lifecycleMode = lifecycleMode
            self.blocksMutatingTools = blocksMutatingTools
            self.iterationMultiplier = iterationMultiplier
            self.templateFileName = templateFileName
        }
    }

    package let roles: RolesDTO
    package let agentSquad: [SystemHarnessSquadMemberDTO]
    package let notices: NoticesDTO
    package let commands: [String: String]
    package let tools: [AgentToolDefinition]
    package let slashCommands: [SlashCommandEntryDTO]

    private enum CodingKeys: String, CodingKey {
        case roles
        case agentSquad
        case notices
        case commands
        case tools
        case slashCommands
    }

    package init(
        roles: RolesDTO,
        agentSquad: [SystemHarnessSquadMemberDTO] = [],
        notices: NoticesDTO,
        commands: [String: String],
        tools: [AgentToolDefinition],
        slashCommands: [SlashCommandEntryDTO] = []
    ) {
        self.roles = roles
        self.agentSquad = agentSquad
        self.notices = notices
        self.commands = commands
        self.tools = tools
        self.slashCommands = slashCommands
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.roles = try container.decode(RolesDTO.self, forKey: .roles)
        self.agentSquad = try container.decodeIfPresent([SystemHarnessSquadMemberDTO].self, forKey: .agentSquad) ?? []
        self.notices = try container.decode(NoticesDTO.self, forKey: .notices)
        self.commands = try container.decode([String: String].self, forKey: .commands)
        self.tools = try container.decode([AgentToolDefinition].self, forKey: .tools)
        self.slashCommands = try container.decodeIfPresent([SlashCommandEntryDTO].self, forKey: .slashCommands) ?? []
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(roles, forKey: .roles)
        if !agentSquad.isEmpty {
            try container.encode(agentSquad, forKey: .agentSquad)
        }
        try container.encode(notices, forKey: .notices)
        try container.encode(commands, forKey: .commands)
        try container.encode(tools, forKey: .tools)
        if !slashCommands.isEmpty {
            try container.encode(slashCommands, forKey: .slashCommands)
        }
    }
}

// MARK: - Неизменяемый снимок загруженного датасета системного харнеса

/// Полный снимок встроенного датасета системного харнеса с декларативным отрядом ролей и схемами инструментов.
package struct SystemHarnessDatasetSnapshot: Sendable, Equatable {
    package let orchestratorSystemPrompt: String
    package let loopWorkflowPrompt: String
    package let graphWorkflowPrompt: String
    package let subagentPromptTemplate: String
    package let orchestratorDescription: String
    package let subagentDescription: String
    package let squadSpecs: [SystemHarnessAgentRoleSpec]
    package let rolePromptsByTemplateName: [String: String]
    package let toolUseGuidelines: String
    package let graphThinkingToolUseGuidelines: String
    package let skillsIntroInstruction: String
    package let maxReActIterationsReachedNotice: String
    package let toolDefinitionsByKind: [AgentToolKind: AgentToolDefinition]
    package let commandSummariesByKind: [AgentHarnessCommandKind: String]
    package let decisionSystemPrompt: String
    package let executionSystemPrompt: String
    package let cognitiveToolDefinitionsByKind: [AgentCognitiveToolKind: AgentToolDefinition]
    package let builtInSlashCommands: [SlashCommandDescriptor]
    package let slashCommandTemplatesByKind: [BuiltInSlashCommandKind: String]

    package init(
        orchestratorSystemPrompt: String,
        loopWorkflowPrompt: String = SystemHarnessTokens.emptyString,
        graphWorkflowPrompt: String = SystemHarnessTokens.emptyString,
        subagentPromptTemplate: String,
        orchestratorDescription: String,
        subagentDescription: String,
        squadSpecs: [SystemHarnessAgentRoleSpec] = [],
        rolePromptsByTemplateName: [String: String] = [:],
        toolUseGuidelines: String,
        graphThinkingToolUseGuidelines: String = SystemHarnessTokens.emptyString,
        skillsIntroInstruction: String,
        maxReActIterationsReachedNotice: String,
        toolDefinitionsByKind: [AgentToolKind: AgentToolDefinition],
        commandSummariesByKind: [AgentHarnessCommandKind: String],
        decisionSystemPrompt: String = SystemHarnessTokens.emptyString,
        executionSystemPrompt: String = SystemHarnessTokens.emptyString,
        cognitiveToolDefinitionsByKind: [AgentCognitiveToolKind: AgentToolDefinition] = [:],
        builtInSlashCommands: [SlashCommandDescriptor] = [],
        slashCommandTemplatesByKind: [BuiltInSlashCommandKind: String] = [:]
    ) {
        self.orchestratorSystemPrompt = orchestratorSystemPrompt
        self.loopWorkflowPrompt = loopWorkflowPrompt
        self.graphWorkflowPrompt = graphWorkflowPrompt
        self.subagentPromptTemplate = subagentPromptTemplate
        self.orchestratorDescription = orchestratorDescription
        self.subagentDescription = subagentDescription

        if squadSpecs.isEmpty {
            self.squadSpecs = AgentActorTag.sampleMultiAgentSquad.map { tag in
                let desc = (tag == .mainAgent) ? orchestratorDescription : subagentDescription
                return SystemHarnessAgentRoleSpec.defaultFallbackSpec(for: tag, description: desc)
            }
        } else {
            self.squadSpecs = squadSpecs
        }

        var resolvedRolePrompts = rolePromptsByTemplateName
        if resolvedRolePrompts[SystemHarnessTokens.orchestratorPromptResourceName] == nil {
            resolvedRolePrompts[SystemHarnessTokens.orchestratorPromptResourceName] = orchestratorSystemPrompt
        }
        self.rolePromptsByTemplateName = resolvedRolePrompts

        self.toolUseGuidelines = toolUseGuidelines
        self.graphThinkingToolUseGuidelines = graphThinkingToolUseGuidelines
            .isEmpty ? toolUseGuidelines : graphThinkingToolUseGuidelines
        self.skillsIntroInstruction = skillsIntroInstruction
        self.maxReActIterationsReachedNotice = maxReActIterationsReachedNotice
        self.toolDefinitionsByKind = toolDefinitionsByKind
        self.commandSummariesByKind = commandSummariesByKind
        self.decisionSystemPrompt = decisionSystemPrompt
        self.executionSystemPrompt = executionSystemPrompt
        self.cognitiveToolDefinitionsByKind = cognitiveToolDefinitionsByKind
        self.builtInSlashCommands = builtInSlashCommands
        self.slashCommandTemplatesByKind = slashCommandTemplatesByKind
    }

    /// Безопасный пустой снимок для fallback-инициализации при недоступности ресурсов бандла.
    package static let emptyFallback = SystemHarnessDatasetSnapshot(
        orchestratorSystemPrompt: SystemHarnessTokens.emptyString,
        subagentPromptTemplate: SystemHarnessTokens.emptyString,
        orchestratorDescription: SystemHarnessTokens.emptyString,
        subagentDescription: SystemHarnessTokens.emptyString,
        toolUseGuidelines: SystemHarnessTokens.emptyString,
        skillsIntroInstruction: SystemHarnessTokens.emptyString,
        maxReActIterationsReachedNotice: SystemHarnessTokens.emptyString,
        toolDefinitionsByKind: [:],
        commandSummariesByKind: [:]
    )
}
