// ABOUTME: SystemHarness/Loader/SystemHarnessDatasetModels.swift
// ROLE: DTO-модели парсинга каталога системного харнеса и иммутабельный снимок SystemHarnessDatasetSnapshot.
// BOUNDARIES: nonisolated; запрещены платформенные UI-фреймворки, вызовы I/O и обращение к AppStrings.
// CONTEXT: Определяет транспортные структуры декодирования для BundledSystemHarnessDatasetLoader и DefaultSystemHarnessProvider.

package import Domain
import Foundation

// MARK: - DTO участника декларативного отряда агентов

/// DTO-структура описания роли отряда в массиве `agentSquad` файла `system-harness-catalog.json`.
struct SystemHarnessSquadMemberDTO: Codable, Sendable, Equatable {
    let id: String?
    let actorCode: String
    let roleSlug: String
    let displayName: String
    let indentationLevel: Int
    let description: String
    let promptTemplateName: String
    let allowedTools: [String]
    let enabledCommands: [String]?
    let mcpAccessPolicy: String
    let filesystemWriteAllowed: Bool
    let includesContextGraphIndex: Bool
    let maxContextGraphDepth: Int
    let maxReActIterations: Int
}

// MARK: - DTO встроенного JSON-каталога системного харнеса

/// DTO-структура для декодирования файла `system-harness-catalog.json`.
struct SystemHarnessCatalogDTO: Codable, Sendable, Equatable {
    struct RolesDTO: Codable, Sendable, Equatable {
        let orchestratorDescription: String
        let subagentDescription: String
    }

    struct NoticesDTO: Codable, Sendable, Equatable {
        let maxReActIterationsReached: String
    }

    /// DTO встроенной Slash-команды в манифесте каталога.
    struct SlashCommandEntryDTO: Codable, Sendable, Equatable {
        let kind: String
        let title: String
        let symbolName: String
        let summary: String
        let argumentHint: String?
        let executionStyle: String
        let lifecycleMode: String
        let blocksMutatingTools: Bool
        let iterationMultiplier: Int
        let templateFileName: String
    }

    let roles: RolesDTO
    let agentSquad: [SystemHarnessSquadMemberDTO]
    let notices: NoticesDTO
    let commands: [String: String]
    let tools: [AgentToolDefinition]
    let slashCommands: [SlashCommandEntryDTO]

    private enum CodingKeys: String, CodingKey {
        case roles
        case agentSquad
        case notices
        case commands
        case tools
        case slashCommands
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.roles = try container.decode(RolesDTO.self, forKey: .roles)
        self.agentSquad = try container.decodeIfPresent([SystemHarnessSquadMemberDTO].self, forKey: .agentSquad) ?? []
        self.notices = try container.decode(NoticesDTO.self, forKey: .notices)
        self.commands = try container.decode([String: String].self, forKey: .commands)
        self.tools = try container.decode([AgentToolDefinition].self, forKey: .tools)
        self.slashCommands = try container.decodeIfPresent([SlashCommandEntryDTO].self, forKey: .slashCommands) ?? []
    }

    func encode(to encoder: any Encoder) throws {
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
