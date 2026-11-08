//
//  SystemHarnessDatasetModels.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/DatasetLoader
//  Чистые DTO-модели встроенного каталога системного харнеса и неизменяемый снимок датасета (SDD AC-1, AC-4 / Clean Architecture / Sendable / Equatable)
//

import Foundation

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

    public let roles: RolesDTO
    public let notices: NoticesDTO
    public let commands: [String: String]
    public let tools: [AgentToolDefinition]

    public init(
        roles: RolesDTO,
        notices: NoticesDTO,
        commands: [String: String],
        tools: [AgentToolDefinition]
    ) {
        self.roles = roles
        self.notices = notices
        self.commands = commands
        self.tools = tools
    }
}

// MARK: - Неизменяемый снимок загруженного датасета системного харнеса (AC-1, AC-4)

/// Полный снимок встроенного датасета системного харнеса с разрешёнными шаблонами и схемами инструментов (`AC-1`, `AC-4`).
nonisolated public struct SystemHarnessDatasetSnapshot: Sendable, Equatable {
    public let orchestratorSystemPrompt: String
    public let loopWorkflowPrompt: String
    public let graphWorkflowPrompt: String
    public let subagentPromptTemplate: String
    public let orchestratorDescription: String
    public let subagentDescription: String
    public let toolUseGuidelines: String
    public let graphThinkingToolUseGuidelines: String
    public let skillsIntroInstruction: String
    public let maxReActIterationsReachedNotice: String
    public let toolDefinitionsByKind: [AgentToolKind: AgentToolDefinition]
    public let commandSummariesByKind: [AgentHarnessCommandKind: String]
    public let decisionSystemPrompt: String
    public let executionSystemPrompt: String
    public let cognitiveToolDefinitionsByKind: [AgentCognitiveToolKind: AgentToolDefinition]

    public init(
        orchestratorSystemPrompt: String,
        loopWorkflowPrompt: String = SystemHarnessTokens.emptyString,
        graphWorkflowPrompt: String = SystemHarnessTokens.emptyString,
        subagentPromptTemplate: String,
        orchestratorDescription: String,
        subagentDescription: String,
        toolUseGuidelines: String,
        graphThinkingToolUseGuidelines: String = SystemHarnessTokens.emptyString,
        skillsIntroInstruction: String,
        maxReActIterationsReachedNotice: String,
        toolDefinitionsByKind: [AgentToolKind: AgentToolDefinition],
        commandSummariesByKind: [AgentHarnessCommandKind: String],
        decisionSystemPrompt: String = SystemHarnessTokens.emptyString,
        executionSystemPrompt: String = SystemHarnessTokens.emptyString,
        cognitiveToolDefinitionsByKind: [AgentCognitiveToolKind: AgentToolDefinition] = [:]
    ) {
        self.orchestratorSystemPrompt = orchestratorSystemPrompt
        self.loopWorkflowPrompt = loopWorkflowPrompt
        self.graphWorkflowPrompt = graphWorkflowPrompt
        self.subagentPromptTemplate = subagentPromptTemplate
        self.orchestratorDescription = orchestratorDescription
        self.subagentDescription = subagentDescription
        self.toolUseGuidelines = toolUseGuidelines
        self.graphThinkingToolUseGuidelines = graphThinkingToolUseGuidelines.isEmpty ? toolUseGuidelines : graphThinkingToolUseGuidelines
        self.skillsIntroInstruction = skillsIntroInstruction
        self.maxReActIterationsReachedNotice = maxReActIterationsReachedNotice
        self.toolDefinitionsByKind = toolDefinitionsByKind
        self.commandSummariesByKind = commandSummariesByKind
        self.decisionSystemPrompt = decisionSystemPrompt
        self.executionSystemPrompt = executionSystemPrompt
        self.cognitiveToolDefinitionsByKind = cognitiveToolDefinitionsByKind
    }
}
