// ABOUTME: SystemHarness/Compiler/DefaultSystemHarnessProvider.swift
// ROLE: Дефолтный провайдер системного харнеса, связывающий датасет с графами топологии.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, вызовы I/O и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-system-harness.md

package import Domain
import Foundation

/// Главная реализация провайдера встроенного системного харнеса фабрики.
package struct DefaultSystemHarnessProvider: SystemHarnessProviding, Sendable {
    /// Единый статический синглтон системного харнеса рантайма по умолчанию.
    package static let shared = DefaultSystemHarnessProvider()

    package let snapshot: SystemHarnessDatasetSnapshot
    private let customGraphsByActor: [AgentActorTag: any SystemHarnessBlueprintProtocol]

    package init(
        snapshot: SystemHarnessDatasetSnapshot? = nil,
        customBlueprintsByActor: [AgentActorTag: any SystemHarnessBlueprintProtocol] = [:]
    ) {
        if let snapshot {
            self.snapshot = snapshot
        } else {
            self.snapshot = (try? BundledSystemHarnessDatasetLoader.loadDefaultSnapshot()) ?? .emptyFallback
        }
        self.customGraphsByActor = customBlueprintsByActor
    }

    // MARK: - Декларативный ростер отряда

    package var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] {
        snapshot.squadSpecs
    }

    package var declaredSquadAgents: [AgentActorTag] {
        snapshot.squadSpecs.map(\.actorTag)
    }

    package func roleSpec(for actorTag: AgentActorTag) -> SystemHarnessAgentRoleSpec {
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

    package func blueprint(for actorTag: AgentActorTag) -> any SystemHarnessBlueprintProtocol {
        if let custom = customGraphsByActor[actorTag] {
            return custom
        }
        return DeclarativeAgentHarnessGraph(roleSpec: roleSpec(for: actorTag))
    }

    package func defaultRoleDescription(for actorTag: AgentActorTag) -> String {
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

    package func defaultSystemPrompt(for actorTag: AgentActorTag) -> String {
        let spec = roleSpec(for: actorTag)
        let roleVariables = SystemHarnessTokens.roleTemplateVariables(
            actorTag: actorTag,
            roleTitle: spec.displayName,
            description: defaultRoleDescription(for: actorTag),
            maxReActIterations: spec.maxReActIterations
        )
        if let rolePrompt = snapshot.rolePromptsByTemplateName[spec.promptTemplateName]?.trimmedNonEmpty {
            return SystemHarnessTemplateRenderer.render(
                rolePrompt,
                additionalVariables: roleVariables
            )
        }
        switch actorTag {
        case .mainAgent:
            return snapshot.orchestratorSystemPrompt
        case .subAgent:
            return SystemHarnessTemplateRenderer.render(
                snapshot.subagentPromptTemplate,
                additionalVariables: roleVariables
            )
        }
    }

    package func toolDefinition(for kind: AgentToolKind) -> AgentToolDefinition {
        snapshot.toolDefinitionsByKind[kind] ?? AgentToolDefinition(
            name: kind.rawValue,
            description: SystemHarnessTokens.emptyString,
            properties: []
        )
    }

    package func commandSummary(for kind: AgentHarnessCommandKind) -> String {
        snapshot.commandSummariesByKind[kind] ?? SystemHarnessTokens.emptyString
    }

    // periphery:ignore
    package func allowedToolDefinitions(for actorTag: AgentActorTag) -> [AgentToolDefinition] {
        blueprint(for: actorTag).allowedToolKinds.map { toolDefinition(for: $0) }
    }

    package var skillsCatalogIntroInstruction: String {
        snapshot.skillsIntroInstruction
    }

    package var toolUseGuidelinesText: String {
        snapshot.toolUseGuidelines
    }

    package var maxReActIterationsReachedNotice: String {
        snapshot.maxReActIterationsReachedNotice
    }

    package func cognitiveNodeSystemPrompt(for module: AgentModelModuleKind, actorTag: AgentActorTag) -> String {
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

    package func workflowInstructions(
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

    package func toolUseGuidelines(
        for mode: AgentEngineeringMode,
        module: AgentModelModuleKind
    ) -> String {
        switch (mode, module) {
        case (.graph, .thinking):
            snapshot.graphThinkingToolUseGuidelines
        case (.loop, _), (.graph, .execution):
            snapshot.toolUseGuidelines
        case (.graph, .decision):
            SystemHarnessTokens.emptyString
        }
    }

    package func cognitiveToolDefinition(for kind: AgentCognitiveToolKind) -> AgentToolDefinition {
        snapshot.cognitiveToolDefinitionsByKind[kind] ?? AgentToolDefinition(
            name: kind.rawValue,
            description: SystemHarnessTokens.emptyString,
            properties: []
        )
    }

    package var builtInSlashCommands: [SlashCommandDescriptor] {
        snapshot.builtInSlashCommands
    }

    package func slashCommandTemplate(for kind: BuiltInSlashCommandKind) -> String {
        snapshot.slashCommandTemplatesByKind[kind] ?? SystemHarnessTokens.emptyString
    }
}
