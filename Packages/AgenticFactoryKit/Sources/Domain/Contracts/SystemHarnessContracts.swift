// ABOUTME: Domain/Contracts/SystemHarnessContracts.swift
// ROLE: Чистые контракты графа инструкций топологии харнеса и провайдера системного харнеса.
// BOUNDARIES: Запрещены загрузка файлов датасета с диска, доступ к Bundle и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

// MARK: - Узлы графа сборки системного промпта

/// Канонический тип узла в декларативном графе сборки системного промпта агента.
package enum SystemHarnessPromptNode: Sendable, Equatable, Hashable {
    /// Базовая системная идентичность и архитектурная роль агента (`[MA]` или `[SA]`).
    case agentIdentityPrompt
    /// Активные глобальные и локальные правила `<project_and_global_rules>`.
    case projectAndGlobalRules
    /// XML-каталог активных навыков `<available_skills>` для Progressive Disclosure.
    case progressiveSkillsCatalog
    /// Компактная XML-карта графа контекста `<context_graph_index>`.
    case projectContextGraphIndex
    /// Инструкции по использованию базовых кодинг-инструментов `<tool_use_guidelines>`.
    case toolUseGuidelines(onlyWhenToolsActive: Bool)

    /// Канонический конвейер узлов сборки системного промпта по умолчанию.
    package static let defaultStandardNodes: [SystemHarnessPromptNode] = [
        .agentIdentityPrompt,
        .projectAndGlobalRules,
        .progressiveSkillsCatalog,
        .projectContextGraphIndex,
        .toolUseGuidelines(onlyWhenToolsActive: true)
    ]
}

// MARK: - Политика маршрутизации когнитивных модулей в ReAct-цикле

/// Декларативная политика переходов между когнитивными модулями и лимитов цикла ReAct.
package struct SystemHarnessCognitiveRoutePolicy: Sendable, Equatable, Hashable {
    package static let initialStepIndex: Int = 1
    package static let defaultPolicy = SystemHarnessCognitiveRoutePolicy()

    package let initialStepModule: AgentModelModuleKind
    package let toolContinuationModule: AgentModelModuleKind
    package let fallbackToInitialModule: Bool
    package let maxReActIterations: Int

    package init(
        initialStepModule: AgentModelModuleKind = .thinking,
        toolContinuationModule: AgentModelModuleKind = .execution,
        fallbackToInitialModule: Bool = true,
        maxReActIterations: Int = AgentToolTokens.maxReActIterations
    ) {
        self.initialStepModule = initialStepModule
        self.toolContinuationModule = toolContinuationModule
        self.fallbackToInitialModule = fallbackToInitialModule
        self.maxReActIterations = max(Self.initialStepIndex, maxReActIterations)
    }
}

// MARK: - Контракт графа топологии системного харнеса

/// Протокол декларативного графа системного харнеса для роли агента.
package protocol SystemHarnessBlueprintProtocol: Sendable {
    var id: String { get }
    var promptNodes: [SystemHarnessPromptNode] { get }
    var allowedToolKinds: [AgentToolKind] { get }
    var enabledCommandKinds: [AgentHarnessCommandKind] { get }
    var routePolicy: SystemHarnessCognitiveRoutePolicy { get }
}

// MARK: - Контракт провайдера системного харнеса

/// Абстракция единого провайдера встроенного системного харнеса приложения.
package protocol SystemHarnessProviding: Sendable {
    func blueprint(for actorTag: AgentActorTag) -> any SystemHarnessBlueprintProtocol
    func defaultRoleDescription(for actorTag: AgentActorTag) -> String
    func defaultSystemPrompt(for actorTag: AgentActorTag) -> String
    func toolDefinition(for kind: AgentToolKind) -> AgentToolDefinition
    func commandSummary(for kind: AgentHarnessCommandKind) -> String
    func allowedToolDefinitions(for actorTag: AgentActorTag) -> [AgentToolDefinition]
    var skillsCatalogIntroInstruction: String { get }
    var toolUseGuidelinesText: String { get }
    var maxReActIterationsReachedNotice: String { get }
    func cognitiveNodeSystemPrompt(for module: AgentModelModuleKind, actorTag: AgentActorTag) -> String
    func workflowInstructions(for mode: AgentEngineeringMode, module: AgentModelModuleKind,
                              actorTag: AgentActorTag) -> String
    func toolUseGuidelines(for mode: AgentEngineeringMode, module: AgentModelModuleKind) -> String
    func cognitiveToolDefinition(for kind: AgentCognitiveToolKind) -> AgentToolDefinition
    var builtInSlashCommands: [SlashCommandDescriptor] { get }
    func slashCommandTemplate(for kind: BuiltInSlashCommandKind) -> String
    var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] { get }
    var declaredSquadAgents: [AgentActorTag] { get }
    func roleSpec(for actorTag: AgentActorTag) -> SystemHarnessAgentRoleSpec
    func resolveSubagent(by identifier: String) -> SystemHarnessAgentRoleSpec?
}

package extension SystemHarnessProviding {
    func cognitiveNodeSystemPrompt(for module: AgentModelModuleKind, actorTag: AgentActorTag) -> String {
        defaultSystemPrompt(for: actorTag)
    }

    func workflowInstructions(for mode: AgentEngineeringMode, module: AgentModelModuleKind,
                              actorTag: AgentActorTag) -> String {
        ""
    }

    func toolUseGuidelines(for mode: AgentEngineeringMode, module: AgentModelModuleKind) -> String {
        toolUseGuidelinesText
    }

    func cognitiveToolDefinition(for kind: AgentCognitiveToolKind) -> AgentToolDefinition {
        AgentToolDefinition(name: kind.rawValue, description: "", properties: [])
    }

    var builtInSlashCommands: [SlashCommandDescriptor] {
        []
    }

    func slashCommandTemplate(for kind: BuiltInSlashCommandKind) -> String {
        ""
    }

    var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] {
        AgentActorTag.sampleMultiAgentSquad.map { tag in
            let graph = blueprint(for: tag)
            return SystemHarnessAgentRoleSpec.defaultFallbackSpec(
                for: tag,
                description: defaultRoleDescription(for: tag),
                allowedToolKinds: graph.allowedToolKinds,
                enabledCommandKinds: graph.enabledCommandKinds,
                maxReActIterations: graph.routePolicy.maxReActIterations
            )
        }
    }

    var declaredSquadAgents: [AgentActorTag] {
        declaredSquadSpecs.map(\.actorTag)
    }

    func roleSpec(for actorTag: AgentActorTag) -> SystemHarnessAgentRoleSpec {
        if let declared = declaredSquadSpecs.first(where: { $0.actorTag == actorTag }) {
            return declared
        }
        let graph = blueprint(for: actorTag)
        return SystemHarnessAgentRoleSpec.defaultFallbackSpec(
            for: actorTag,
            description: defaultRoleDescription(for: actorTag),
            allowedToolKinds: graph.allowedToolKinds,
            enabledCommandKinds: graph.enabledCommandKinds,
            maxReActIterations: graph.routePolicy.maxReActIterations
        )
    }

    func resolveSubagent(by identifier: String) -> SystemHarnessAgentRoleSpec? {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        let parsedSubagentTag: AgentActorTag? = {
            guard let tag = AgentActorTag.parse(code: trimmed), tag.isSubAgent else {
                return nil
            }
            return tag
        }()

        return declaredSquadSpecs.first { spec in
            guard spec.actorTag.isSubAgent else {
                return false
            }
            if let parsedSubagentTag, spec.actorTag == parsedSubagentTag {
                return true
            }
            return spec.roleSlug.caseInsensitiveCompare(trimmed) == .orderedSame
                || spec.actorTag.code.caseInsensitiveCompare(trimmed) == .orderedSame
                || spec.actorTag.bracketedBadge.caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }
}
