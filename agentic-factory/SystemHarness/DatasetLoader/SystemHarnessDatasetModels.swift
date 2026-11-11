//
//  SystemHarnessDatasetModels.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/DatasetLoader
//  Чистые DTO-модели встроенного каталога системного харнеса, декларативного отряда агентов (agentSquad) и неизменяемый снимок датасета (SDD AC-1, AC-4, AC-8, AC-10 / Clean Architecture / Sendable / Equatable)
//

import Foundation

// MARK: - DTO участника декларативного отряда агентов в system-harness-catalog.json (AC-1)

/// DTO-структура описания одной роли резидентного отряда агентов (`[MA]` или `[SA-N]`) в массиве `"agentSquad"` файла `system-harness-catalog.json` (`AC-1`).
nonisolated public struct SystemHarnessSquadMemberDTO: Codable, Sendable, Equatable {
    public let id: String?
    public let actorCode: String
    public let roleSlug: String
    public let displayName: String
    public let indentationLevel: Int
    public let description: String
    public let promptTemplateName: String
    public let allowedTools: [String]
    public let enabledCommands: [String]?
    public let mcpAccessPolicy: String
    public let filesystemWriteAllowed: Bool
    public let includesContextGraphIndex: Bool
    public let maxContextGraphDepth: Int
    public let maxReActIterations: Int

    public init(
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

// MARK: - DTO встроенного JSON-каталога системного харнеса (AC-1, AC-3)

/// DTO-структура для декодирования файла `system-harness-catalog.json`.
nonisolated public struct SystemHarnessCatalogDTO: Codable, Sendable, Equatable {
    public struct RolesDTO: Codable, Sendable, Equatable {
        public let orchestratorDescription: String
        public let subagentDescription: String

        public init(orchestratorDescription: String, subagentDescription: String) {
            self.orchestratorDescription = orchestratorDescription
            self.subagentDescription = subagentDescription
        }
    }

    public struct NoticesDTO: Codable, Sendable, Equatable {
        public let maxReActIterationsReached: String

        public init(maxReActIterationsReached: String) {
            self.maxReActIterationsReached = maxReActIterationsReached
        }
    }

    /// DTO-структура паспорта встроенной Slash-команды в `system-harness-catalog.json` (`AC-1`).
    public struct SlashCommandEntryDTO: Codable, Sendable, Equatable {
        public let kind: String
        public let title: String
        public let symbolName: String
        public let summary: String
        public let argumentHint: String?
        public let executionStyle: String
        public let lifecycleMode: String
        public let blocksMutatingTools: Bool
        public let iterationMultiplier: Int
        public let templateFileName: String

        public init(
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

    public let roles: RolesDTO
    public let agentSquad: [SystemHarnessSquadMemberDTO]
    public let notices: NoticesDTO
    public let commands: [String: String]
    public let tools: [AgentToolDefinition]
    public let slashCommands: [SlashCommandEntryDTO]

    private enum CodingKeys: String, CodingKey {
        case roles
        case agentSquad
        case notices
        case commands
        case tools
        case slashCommands
    }

    public init(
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

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.roles = try container.decode(RolesDTO.self, forKey: .roles)
        self.agentSquad = try container.decodeIfPresent([SystemHarnessSquadMemberDTO].self, forKey: .agentSquad) ?? []
        self.notices = try container.decode(NoticesDTO.self, forKey: .notices)
        self.commands = try container.decode([String: String].self, forKey: .commands)
        self.tools = try container.decode([AgentToolDefinition].self, forKey: .tools)
        self.slashCommands = try container.decodeIfPresent([SlashCommandEntryDTO].self, forKey: .slashCommands) ?? []
    }

    public func encode(to encoder: Encoder) throws {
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

// MARK: - Неизменяемый снимок загруженного датасета системного харнеса (AC-1, AC-4)

/// Полный снимок встроенного датасета системного харнеса с декларативным отрядом ролей, разрешёнными шаблонами и схемами инструментов (`AC-1`, `AC-4`).
nonisolated public struct SystemHarnessDatasetSnapshot: Sendable, Equatable {
    public let orchestratorSystemPrompt: String
    public let loopWorkflowPrompt: String
    public let graphWorkflowPrompt: String
    public let subagentPromptTemplate: String
    public let orchestratorDescription: String
    public let subagentDescription: String
    public let squadSpecs: [SystemHarnessAgentRoleSpec]
    public let rolePromptsByTemplateName: [String: String]
    public let toolUseGuidelines: String
    public let graphThinkingToolUseGuidelines: String
    public let skillsIntroInstruction: String
    public let maxReActIterationsReachedNotice: String
    public let toolDefinitionsByKind: [AgentToolKind: AgentToolDefinition]
    public let commandSummariesByKind: [AgentHarnessCommandKind: String]
    public let decisionSystemPrompt: String
    public let executionSystemPrompt: String
    public let cognitiveToolDefinitionsByKind: [AgentCognitiveToolKind: AgentToolDefinition]
    public let builtInSlashCommands: [SlashCommandDescriptor]
    public let slashCommandTemplatesByKind: [BuiltInSlashCommandKind: String]

    public init(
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
        self.graphThinkingToolUseGuidelines = graphThinkingToolUseGuidelines.isEmpty ? toolUseGuidelines : graphThinkingToolUseGuidelines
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
}
