// ABOUTME: SystemHarness/Compiler/DefaultSystemHarnessProvider.swift
// ROLE: Дефолтный провайдер системного харнеса, связывающий загруженный датасет с графами топологии ролей.
// BOUNDARIES: nonisolated; запрещены платформенные UI-фреймворки, прямой сетевой I/O и обращение к AppStrings.
// CONTEXT: Реализует SystemHarnessProviding поверх SystemHarnessDatasetSnapshot для EngineRuntime и AppComposition.

package import Domain
import Foundation

/// Главная реализация провайдера встроенного системного харнеса фабрики.
package struct DefaultSystemHarnessProvider: SystemHarnessProviding, Sendable {
    /// Единый статический синглтон системного харнеса рантайма по умолчанию.
    package static let shared = DefaultSystemHarnessProvider()

    package let snapshot: SystemHarnessDatasetSnapshot
    private let customGraphsByActor: [AgentInstanceID: any SystemHarnessBlueprintProtocol]

    package init(
        snapshot: SystemHarnessDatasetSnapshot? = nil,
        customBlueprintsByActor: [AgentInstanceID: any SystemHarnessBlueprintProtocol] = [:]
    ) {
        if let snapshot {
            self.snapshot = snapshot
        } else {
            self.snapshot = (try? BundledSystemHarnessDatasetLoader.loadDefaultSnapshot()) ?? .emptyFallback
        }
        self.customGraphsByActor = customBlueprintsByActor
    }

    // MARK: - Пресет сессии и каталог чертежей ролей

    package var defaultSessionPreset: SystemHarnessSessionPreset {
        snapshot.sessionPreset
    }

    package var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] {
        snapshot.squadSpecs
    }

    package var declaredRoleSlugs: [String] {
        snapshot.squadSpecs.map(\.roleSlug)
    }

    package var declaredSquadAgents: [AgentInstanceID] {
        declaredRoleSlugs.map { AgentInstanceID(roleSlug: $0, ordinal: AgentInstanceID.defaultOrdinal) }
    }

    package func roleSpec(forRoleSlug roleSlug: String) -> SystemHarnessAgentRoleSpec {
        if let resolved = SystemHarnessRoleGraphResolver.resolveRoleSpec(
            forRoleSlug: roleSlug,
            in: snapshot.squadSpecs
        ) {
            return resolved
        }
        let isOrchestrator = roleSlug.caseInsensitiveCompare(AgentInstanceID.defaultRootRoleSlug) == .orderedSame
        let fallbackSummary = isOrchestrator
            ? snapshot.orchestratorDescription
            : snapshot.subagentDescription
        return SystemHarnessAgentRoleSpec.defaultFallbackSpec(
            forRoleSlug: roleSlug,
            summary: fallbackSummary
        )
    }

    package func workflowDefinition(for workflowID: AgentWorkflowID) -> AgentWorkflowDefinition? {
        SystemHarnessWorkflowCatalog.definition(for: workflowID)
    }

    package func resolvedWorkflow(for actorTag: AgentInstanceID) -> AgentWorkflowDefinition? {
        SystemHarnessRoleGraphResolver.resolveWorkflow(
            forRoleSlug: actorTag.roleSlug,
            in: snapshot.squadSpecs
        )
    }

    package func roleSpec(for actorTag: AgentInstanceID) -> SystemHarnessAgentRoleSpec {
        roleSpec(forRoleSlug: actorTag.roleSlug)
    }

    // MARK: - SystemHarnessProviding

    package func blueprint(for actorTag: AgentInstanceID) -> any SystemHarnessBlueprintProtocol {
        if let custom = customGraphsByActor[actorTag] {
            return custom
        }
        return DeclarativeAgentHarnessGraph(roleSpec: roleSpec(for: actorTag))
    }

    package func defaultRoleDescription(for actorTag: AgentInstanceID) -> String {
        let spec = roleSpec(for: actorTag)
        if let clean = spec.summary.trimmedNonEmpty {
            return clean
        }
        return actorTag.isDefaultRoot
            ? snapshot.orchestratorDescription
            : snapshot.subagentDescription
    }

    package func defaultSystemPrompt(for actorTag: AgentInstanceID) -> String {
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
        if actorTag.isDefaultRoot {
            return snapshot.orchestratorSystemPrompt
        }
        return SystemHarnessTemplateRenderer.render(
            snapshot.subagentPromptTemplate,
            additionalVariables: roleVariables
        )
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

    package var skillsCatalogIntroInstruction: String {
        snapshot.skillsIntroInstruction
    }

    package var toolUseGuidelinesText: String {
        snapshot.toolUseGuidelines
    }

    package var maxReActIterationsReachedNotice: String {
        snapshot.maxReActIterationsReachedNotice
    }

    package func cognitiveNodeSystemPrompt(for module: AgentModelModuleKind, actorTag: AgentInstanceID) -> String {
        if !actorTag.isDefaultRoot {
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
        actorTag: AgentInstanceID
    ) -> String {
        guard module == .thinking, actorTag.isDefaultRoot else {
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
