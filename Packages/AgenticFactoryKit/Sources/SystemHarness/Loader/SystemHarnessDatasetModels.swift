// ABOUTME: SystemHarness/Loader/SystemHarnessDatasetModels.swift
// ROLE: DTO-модели парсинга каталога системного харнеса и иммутабельный снимок SystemHarnessDatasetSnapshot.
// BOUNDARIES: nonisolated; запрещены платформенные UI-фреймворки, вызовы I/O и обращение к AppStrings.
// CONTEXT: Определяет транспортные структуры декодирования для BundledSystemHarnessDatasetLoader и DefaultSystemHarnessProvider.

package import Domain
import Foundation

// MARK: - DTO чертежа роли каталога SystemHarness

/// DTO-структура описания чертежа роли в массиве `agentSquad` файла `system-harness-catalog.json`.
struct SystemHarnessSquadMemberDTO: Codable, Sendable, Equatable {
    let id: String?
    let roleSlug: String
    let displayName: String
    let department: String
    let summary: String
    let promptTemplateName: String
    let allowedTools: [String]
    let enabledCommands: [String]?
    let mcpAccessPolicy: String
    let filesystemWriteAllowed: Bool
    let includesContextGraphIndex: Bool
    let maxContextGraphDepth: Int
    let maxReActIterations: Int
    let parentRoleSlug: String?
    let workflowID: String?
}

// MARK: - DTO встроенного JSON-каталога системного харнеса

/// DTO-структура для декодирования файла `system-harness-catalog.json` без legacy-фолбэков.
struct SystemHarnessCatalogDTO: Codable, Sendable, Equatable {
    struct RolesDTO: Codable, Sendable, Equatable {
        let coordinatorDescription: String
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

    let sessionPreset: SystemHarnessSessionPreset
    let roles: RolesDTO
    let agentSquad: [SystemHarnessSquadMemberDTO]
    let notices: NoticesDTO
    let commands: [String: String]
    let tools: [AgentToolDefinition]
    let slashCommands: [SlashCommandEntryDTO]
}

// MARK: - Неизменяемый снимок загруженного датасета системного харнеса

/// Полный снимок встроенного датасета системного харнеса с пресетом сессии, каталогом ролей и схемами инструментов.
package struct SystemHarnessDatasetSnapshot: Sendable, Equatable {
    package let sessionPreset: SystemHarnessSessionPreset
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
        sessionPreset: SystemHarnessSessionPreset = .defaultPreset,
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
        self.sessionPreset = sessionPreset
        self.orchestratorSystemPrompt = orchestratorSystemPrompt
        self.loopWorkflowPrompt = loopWorkflowPrompt
        self.graphWorkflowPrompt = graphWorkflowPrompt
        self.subagentPromptTemplate = subagentPromptTemplate
        self.orchestratorDescription = orchestratorDescription
        self.subagentDescription = subagentDescription

        if squadSpecs.isEmpty {
            self.squadSpecs = [
                SystemHarnessAgentRoleSpec.defaultFallbackSpec(
                    forRoleSlug: AgentInstanceID.defaultRootRoleSlug,
                    summary: orchestratorDescription
                )
            ]
        } else {
            self.squadSpecs = squadSpecs
        }

        var resolvedRolePrompts = rolePromptsByTemplateName
        if resolvedRolePrompts[SystemHarnessTokens.coordinatorPromptResourceName] == nil {
            resolvedRolePrompts[SystemHarnessTokens.coordinatorPromptResourceName] = orchestratorSystemPrompt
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
