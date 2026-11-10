//
//  DefaultSystemHarnessProvider.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/Topology
//  Дефолтный провайдер системного харнеса, объединяющий бандл-датасет и графы топологии (SDD AC-1, AC-4, AC-5 / DIP / Sendable)
//

import Foundation

/// Главная реализация провайдера встроенного системного харнеса фабрики (`AC-1 .. AC-7`).
/// Связывает загруженный неизменяемый датасет `SystemHarnessDatasetSnapshot` с декларативными графами ролей.
nonisolated public struct DefaultSystemHarnessProvider: SystemHarnessProviding, Sendable {
    /// Единый статический синглтон системного харнеса рантайма по умолчанию.
    public static let shared = DefaultSystemHarnessProvider()

    public let snapshot: SystemHarnessDatasetSnapshot
    private let orchestratorGraph: any SystemHarnessBlueprintProtocol
    private let subagentGraph: any SystemHarnessBlueprintProtocol
    private let customGraphsByActor: [AgentActorTag: any SystemHarnessBlueprintProtocol]

    /// Инициализирует провайдер с поддержкой DI для тестирования и кастомизации графов (`OCP`, `DIP`).
    public init(
        snapshot: SystemHarnessDatasetSnapshot = BundledSystemHarnessDatasetLoader.loadDefaultSnapshot(),
        orchestratorBlueprint: any SystemHarnessBlueprintProtocol = DefaultOrchestratorHarnessGraph(),
        subagentBlueprint: any SystemHarnessBlueprintProtocol = DefaultSubagentHarnessGraph(),
        customBlueprintsByActor: [AgentActorTag: any SystemHarnessBlueprintProtocol] = [:]
    ) {
        self.snapshot = snapshot
        self.orchestratorGraph = orchestratorBlueprint
        self.subagentGraph = subagentBlueprint
        self.customGraphsByActor = customBlueprintsByActor
    }

    // MARK: - SystemHarnessProviding

    public func blueprint(for actorTag: AgentActorTag) -> any SystemHarnessBlueprintProtocol {
        if let custom = customGraphsByActor[actorTag] {
            return custom
        }
        switch actorTag {
        case .mainAgent:
            return orchestratorGraph
        case .subAgent:
            return subagentGraph
        }
    }

    public func defaultRoleDescription(for actorTag: AgentActorTag) -> String {
        switch actorTag {
        case .mainAgent:
            return snapshot.orchestratorDescription
        case .subAgent:
            return snapshot.subagentDescription
        }
    }

    public func defaultSystemPrompt(for actorTag: AgentActorTag) -> String {
        switch actorTag {
        case .mainAgent:
            return snapshot.orchestratorSystemPrompt
        case .subAgent:
            return SystemHarnessTemplateRenderer.render(
                snapshot.subagentPromptTemplate,
                additionalVariables: [
                    SystemHarnessTokens.agentBadgePlaceholder: actorTag.bracketedBadge,
                    SystemHarnessTokens.agentRoleTitlePlaceholder: actorTag.defaultRoleTitle,
                    SystemHarnessTokens.subagentDescriptionPlaceholder: snapshot.subagentDescription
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
