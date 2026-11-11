//
//  DefaultSystemHarnessProvider.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/Topology
//  Дефолтный провайдер системного харнеса, связывающий бандл-датасет и декларативный отряд ролей (DeclarativeAgentHarnessGraph) без хардкода имён ролей (SDD AC-1, AC-4, AC-5, AC-8, AC-10 / DIP / OCP / Sendable)
//

import Foundation

/// Главная реализация провайдера встроенного системного харнеса фабрики (`AC-1 .. AC-11`).
/// Связывает загруженный неизменяемый датасет `SystemHarnessDatasetSnapshot` с декларативными спецификациями ролей и графами `DeclarativeAgentHarnessGraph`.
nonisolated public struct DefaultSystemHarnessProvider: SystemHarnessProviding, Sendable {
    /// Единый статический синглтон системного харнеса рантайма по умолчанию.
    public static let shared = DefaultSystemHarnessProvider()

    public let snapshot: SystemHarnessDatasetSnapshot
    private let orchestratorGraphOverride: (any SystemHarnessBlueprintProtocol)?
    private let subagentGraphOverride: (any SystemHarnessBlueprintProtocol)?
    private let customGraphsByActor: [AgentActorTag: any SystemHarnessBlueprintProtocol]

    /// Инициализирует провайдер с поддержкой DI для тестирования и кастомизации графов (`OCP`, `DIP`).
    /// По умолчанию (`nil` overrides) конструирует `DeclarativeAgentHarnessGraph` напрямую из `roleSpec(for:)`.
    public init(
        snapshot: SystemHarnessDatasetSnapshot = BundledSystemHarnessDatasetLoader.loadDefaultSnapshot(),
        orchestratorBlueprint: (any SystemHarnessBlueprintProtocol)? = nil,
        subagentBlueprint: (any SystemHarnessBlueprintProtocol)? = nil,
        customBlueprintsByActor: [AgentActorTag: any SystemHarnessBlueprintProtocol] = [:]
    ) {
        self.snapshot = snapshot
        self.orchestratorGraphOverride = orchestratorBlueprint
        self.subagentGraphOverride = subagentBlueprint
        self.customGraphsByActor = customBlueprintsByActor
    }

    // MARK: - Декларативный ростер отряда (AC-1, AC-2, AC-4, AC-8, AC-10)

    public var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] {
        snapshot.squadSpecs
    }

    public var declaredSquadAgents: [AgentActorTag] {
        snapshot.squadSpecs.map(\.actorTag)
    }

    public func roleSpec(for actorTag: AgentActorTag) -> SystemHarnessAgentRoleSpec {
        if let declared = snapshot.squadSpecs.first(where: { $0.actorTag == actorTag }) {
            return declared
        }
        let fallbackDescription = (actorTag == .mainAgent)
            ? snapshot.orchestratorDescription
            : snapshot.subagentDescription
        return SystemHarnessAgentRoleSpec.defaultFallbackSpec(
            for: actorTag,
            description: fallbackDescription
        )
    }

    // MARK: - SystemHarnessProviding

    public func blueprint(for actorTag: AgentActorTag) -> any SystemHarnessBlueprintProtocol {
        if let custom = customGraphsByActor[actorTag] {
            return custom
        }
        switch actorTag {
        case .mainAgent:
            if let orchestratorGraphOverride {
                return orchestratorGraphOverride
            }
        case .subAgent:
            if let subagentGraphOverride {
                return subagentGraphOverride
            }
        }
        return DeclarativeAgentHarnessGraph(roleSpec: roleSpec(for: actorTag))
    }

    public func defaultRoleDescription(for actorTag: AgentActorTag) -> String {
        let spec = roleSpec(for: actorTag)
        if let clean = spec.description.trimmedNonEmpty {
            return clean
        }
        switch actorTag {
        case .mainAgent:
            return snapshot.orchestratorDescription
        case .subAgent:
            return snapshot.subagentDescription
        }
    }

    public func defaultSystemPrompt(for actorTag: AgentActorTag) -> String {
        let spec = roleSpec(for: actorTag)
        if let rolePrompt = snapshot.rolePromptsByTemplateName[spec.promptTemplateName]?.trimmedNonEmpty {
            return SystemHarnessTemplateRenderer.render(
                rolePrompt,
                additionalVariables: [
                    SystemHarnessTokens.agentBadgePlaceholder: actorTag.bracketedBadge,
                    SystemHarnessTokens.agentRoleTitlePlaceholder: spec.displayName,
                    SystemHarnessTokens.subagentDescriptionPlaceholder: defaultRoleDescription(for: actorTag),
                    SystemHarnessTokens.maxReActIterationsPlaceholder: String(spec.maxReActIterations)
                ]
            )
        }
        switch actorTag {
        case .mainAgent:
            return snapshot.orchestratorSystemPrompt
        case .subAgent:
            return SystemHarnessTemplateRenderer.render(
                snapshot.subagentPromptTemplate,
                additionalVariables: [
                    SystemHarnessTokens.agentBadgePlaceholder: actorTag.bracketedBadge,
                    SystemHarnessTokens.agentRoleTitlePlaceholder: spec.displayName,
                    SystemHarnessTokens.subagentDescriptionPlaceholder: defaultRoleDescription(for: actorTag),
                    SystemHarnessTokens.maxReActIterationsPlaceholder: String(spec.maxReActIterations)
                ]
            )
        }
    }

    public func toolDefinition(for kind: AgentToolKind) -> AgentToolDefinition {
        snapshot.toolDefinitionsByKind[kind] ?? AgentToolDefinition(
            name: kind.rawValue,
            description: SystemHarnessTokens.emptyString,
            properties: []
        )
    }

    public func commandSummary(for kind: AgentHarnessCommandKind) -> String {
        snapshot.commandSummariesByKind[kind] ?? SystemHarnessTokens.emptyString
    }

    public func allowedToolDefinitions(for actorTag: AgentActorTag) -> [AgentToolDefinition] {
        blueprint(for: actorTag).allowedToolKinds.map { toolDefinition(for: $0) }
    }

    public var skillsCatalogIntroInstruction: String {
        snapshot.skillsIntroInstruction
    }

    public var toolUseGuidelinesText: String {
        snapshot.toolUseGuidelines
    }

    public var maxReActIterationsReachedNotice: String {
        snapshot.maxReActIterationsReachedNotice
    }

    public func cognitiveNodeSystemPrompt(for module: AgentModelModuleKind, actorTag: AgentActorTag) -> String {
        if actorTag.isSubAgent {
            return defaultSystemPrompt(for: actorTag)
        }
        switch module {
        case .thinking:
            return defaultSystemPrompt(for: actorTag)
        case .decision:
            return snapshot.decisionSystemPrompt
        case .execution:
            return snapshot.executionSystemPrompt
        }
    }

    public func workflowInstructions(
        for mode: AgentEngineeringMode,
        module: AgentModelModuleKind,
        actorTag: AgentActorTag
    ) -> String {
        guard module == .thinking, actorTag == .mainAgent else {
            return SystemHarnessTokens.emptyString
        }
        switch mode {
        case .loop:
            return snapshot.loopWorkflowPrompt
        case .graph:
            return snapshot.graphWorkflowPrompt
        }
    }

    public func toolUseGuidelines(
        for mode: AgentEngineeringMode,
        module: AgentModelModuleKind
    ) -> String {
        switch (mode, module) {
        case (.graph, .thinking):
            return snapshot.graphThinkingToolUseGuidelines
        case (.loop, _), (.graph, .execution):
            return snapshot.toolUseGuidelines
        case (.graph, .decision):
            return SystemHarnessTokens.emptyString
        }
    }

    public func cognitiveToolDefinition(for kind: AgentCognitiveToolKind) -> AgentToolDefinition {
        snapshot.cognitiveToolDefinitionsByKind[kind] ?? AgentToolDefinition(
            name: kind.rawValue,
            description: SystemHarnessTokens.emptyString,
            properties: []
        )
    }

    public var builtInSlashCommands: [SlashCommandDescriptor] {
        snapshot.builtInSlashCommands
    }

    public func slashCommandTemplate(for kind: BuiltInSlashCommandKind) -> String {
        snapshot.slashCommandTemplatesByKind[kind] ?? SystemHarnessTokens.emptyString
    }
}
