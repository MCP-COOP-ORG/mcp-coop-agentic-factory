// ABOUTME: Domain/Contracts/SystemHarnessContracts.swift
// ROLE: Чистые контракты графа инструкций топологии харнеса и провайдера системного харнеса.
// BOUNDARIES: Запрещены загрузка файлов датасета с диска, доступ к Bundle и обращение к AppStrings.
// CONTEXT: Протоколы графа когнитивных маршрутов, каталога 15 ролей и пресета сессии SystemHarness.

import Foundation

// MARK: - Узлы графа сборки системного промпта

/// Канонический тип узла в декларативном графе сборки системного промпта агента.
package enum SystemHarnessPromptNode: Sendable, Equatable, Hashable {
    /// Базовая системная идентичность и архитектурная роль агента.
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
    var promptNodes: [SystemHarnessPromptNode] { get }
    var allowedToolKinds: [AgentToolKind] { get }
    var enabledCommandKinds: [AgentHarnessCommandKind] { get }
    var routePolicy: SystemHarnessCognitiveRoutePolicy { get }
}

// MARK: - Контракт провайдера системного харнеса

/// Абстракция единого провайдера встроенного системного харнеса приложения.
package protocol SystemHarnessProviding: Sendable {
    func blueprint(for actorTag: AgentInstanceID) -> any SystemHarnessBlueprintProtocol
    func defaultRoleDescription(for actorTag: AgentInstanceID) -> String
    func defaultSystemPrompt(for actorTag: AgentInstanceID) -> String
    func toolDefinition(for kind: AgentToolKind) -> AgentToolDefinition
    func commandSummary(for kind: AgentHarnessCommandKind) -> String
    var skillsCatalogIntroInstruction: String { get }
    var toolUseGuidelinesText: String { get }
    var maxReActIterationsReachedNotice: String { get }
    func cognitiveNodeSystemPrompt(for module: AgentModelModuleKind, actorTag: AgentInstanceID) -> String
    func workflowInstructions(for mode: AgentEngineeringMode, module: AgentModelModuleKind,
                              actorTag: AgentInstanceID) -> String
    func toolUseGuidelines(for mode: AgentEngineeringMode, module: AgentModelModuleKind) -> String
    func cognitiveToolDefinition(for kind: AgentCognitiveToolKind) -> AgentToolDefinition
    var builtInSlashCommands: [SlashCommandDescriptor] { get }
    func slashCommandTemplate(for kind: BuiltInSlashCommandKind) -> String
    var defaultSessionPreset: SystemHarnessSessionPreset { get }
    var declaredRoleSlugs: [String] { get }
    var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] { get }
    var declaredSquadAgents: [AgentInstanceID] { get }
    func roleSpec(forRoleSlug roleSlug: String) -> SystemHarnessAgentRoleSpec
    func roleSpec(for actorTag: AgentInstanceID) -> SystemHarnessAgentRoleSpec
    func resolveRoleBlueprint(by identifier: String) -> SystemHarnessAgentRoleSpec?
    func searchRoleBlueprints(
        query: String,
        department: AgentDepartmentKind?,
        limit: Int
    ) -> [RoleBlueprintSearchResult]
    func workflowDefinition(for workflowID: AgentWorkflowID) -> AgentWorkflowDefinition?
    func resolvedWorkflow(for actorTag: AgentInstanceID) -> AgentWorkflowDefinition?
}

package extension SystemHarnessProviding {
    func cognitiveNodeSystemPrompt(for module: AgentModelModuleKind, actorTag: AgentInstanceID) -> String {
        defaultSystemPrompt(for: actorTag)
    }

    func workflowInstructions(for mode: AgentEngineeringMode, module: AgentModelModuleKind,
                              actorTag: AgentInstanceID) -> String {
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

    var defaultSessionPreset: SystemHarnessSessionPreset {
        SystemHarnessSessionPreset(
            id: SystemHarnessSessionPreset.defaultPresetID,
            displayName: SystemHarnessSessionPreset.defaultPresetDisplayName,
            rootRoleSlug: AgentInstanceID.defaultRootRoleSlug,
            availableRoleSlugs: declaredRoleSlugs,
            maxDelegationDepth: AgentToolTokens.defaultMaxDelegationDepth
        )
    }

    var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] {
        let rootTag = AgentInstanceID.defaultRoot
        let graph = blueprint(for: rootTag)
        return [
            SystemHarnessAgentRoleSpec.defaultFallbackSpec(
                forRoleSlug: rootTag.roleSlug,
                summary: defaultRoleDescription(for: rootTag),
                allowedToolKinds: graph.allowedToolKinds,
                enabledCommandKinds: graph.enabledCommandKinds,
                maxReActIterations: graph.routePolicy.maxReActIterations
            )
        ]
    }

    var declaredRoleSlugs: [String] {
        declaredSquadSpecs.map(\.roleSlug)
    }

    var declaredSquadAgents: [AgentInstanceID] {
        declaredRoleSlugs.map { AgentInstanceID(roleSlug: $0, ordinal: AgentInstanceID.defaultOrdinal) }
    }

    func roleSpec(forRoleSlug roleSlug: String) -> SystemHarnessAgentRoleSpec {
        if let declared = declaredSquadSpecs.first(where: {
            $0.roleSlug.caseInsensitiveCompare(roleSlug) == .orderedSame
        }) {
            return declared
        }
        let instanceID = AgentInstanceID(roleSlug: roleSlug)
        let graph = blueprint(for: instanceID)
        return SystemHarnessAgentRoleSpec.defaultFallbackSpec(
            forRoleSlug: instanceID.roleSlug,
            summary: defaultRoleDescription(for: instanceID),
            allowedToolKinds: graph.allowedToolKinds,
            enabledCommandKinds: graph.enabledCommandKinds,
            maxReActIterations: graph.routePolicy.maxReActIterations
        )
    }

    func roleSpec(for actorTag: AgentInstanceID) -> SystemHarnessAgentRoleSpec {
        roleSpec(forRoleSlug: actorTag.roleSlug)
    }

    func resolveRoleBlueprint(by identifier: String) -> SystemHarnessAgentRoleSpec? {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        let targetSlug = AgentInstanceID(rawValue: trimmed)?.roleSlug ?? trimmed
        return declaredSquadSpecs.first { spec in
            spec.roleSlug.caseInsensitiveCompare(targetSlug) == .orderedSame
                || spec.displayName.caseInsensitiveCompare(trimmed) == .orderedSame
                || spec.id.caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    func searchRoleBlueprints(
        query: String,
        department: AgentDepartmentKind? = nil,
        limit: Int = AgentToolTokens.defaultRoleSearchLimit
    ) -> [RoleBlueprintSearchResult] {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let clampedLimit = max(1, limit)
        let filtered = declaredSquadSpecs.filter { spec in
            if let department, spec.department != department {
                return false
            }
            guard !normalizedQuery.isEmpty else {
                return true
            }
            return spec.roleSlug.lowercased().contains(normalizedQuery)
                || spec.displayName.lowercased().contains(normalizedQuery)
                || spec.summary.lowercased().contains(normalizedQuery)
                || spec.department.rawValue.lowercased().contains(normalizedQuery)
        }
        return Array(filtered.prefix(clampedLimit)).map { $0.makeSearchResult() }
    }

    func workflowDefinition(for workflowID: AgentWorkflowID) -> AgentWorkflowDefinition? {
        nil
    }

    func resolvedWorkflow(for actorTag: AgentInstanceID) -> AgentWorkflowDefinition? {
        guard let workflowID = roleSpec(for: actorTag).workflowID else {
            return nil
        }
        return workflowDefinition(for: workflowID)
    }
}
