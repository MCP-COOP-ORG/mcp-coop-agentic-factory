// ABOUTME: SystemHarness/Compiler/DeclarativeAgentHarnessGraph.swift
// ROLE: Универсальный декларативный граф топологии системного харнеса для роли агента.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, вызовы I/O и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-system-harness.md

package import Domain
import Foundation

/// Декларативный граф топологии системного харнеса, собираемый из `SystemHarnessAgentRoleSpec`.
struct DeclarativeAgentHarnessGraph: SystemHarnessBlueprintProtocol, Sendable, Equatable {
    let id: String
    // periphery:ignore
    let roleSpec: SystemHarnessAgentRoleSpec
    let promptNodes: [SystemHarnessPromptNode]
    let allowedToolKinds: [AgentToolKind]
    let enabledCommandKinds: [AgentHarnessCommandKind]
    let routePolicy: SystemHarnessCognitiveRoutePolicy

    init(
        roleSpec: SystemHarnessAgentRoleSpec,
        id: String? = nil,
        promptNodes: [SystemHarnessPromptNode]? = nil,
        routePolicy: SystemHarnessCognitiveRoutePolicy? = nil
    ) {
        self.roleSpec = roleSpec
        self.id = id ?? Self.defaultGraphID(for: roleSpec)
        self.promptNodes = promptNodes ?? Self.makePromptNodes(for: roleSpec)
        self.allowedToolKinds = roleSpec.allowedToolKinds
        self.enabledCommandKinds = roleSpec.enabledCommandKinds
        self.routePolicy = routePolicy ?? Self.makeRoutePolicy(for: roleSpec)
    }

    /// Возвращает канонический идентификатор графа для роли.
    static func defaultGraphID(for spec: SystemHarnessAgentRoleSpec) -> String {
        switch spec.actorTag {
        case .mainAgent:
            SystemHarnessTokens.defaultOrchestratorGraphID
        case .subAgent:
            "\(SystemHarnessTokens.declarativeGraphIDPrefix)\(spec.roleSlug)"
        }
    }

    /// Формирует цепочку узлов промпта с учётом флага `includesContextGraphIndex`.
    static func makePromptNodes(for spec: SystemHarnessAgentRoleSpec) -> [SystemHarnessPromptNode] {
        if spec.includesContextGraphIndex {
            return SystemHarnessPromptNode.defaultStandardNodes
        }
        return SystemHarnessPromptNode.defaultStandardNodes.filter { $0 != .projectContextGraphIndex }
    }

    /// Формирует политику цикла ReAct для роли агента.
    static func makeRoutePolicy(for spec: SystemHarnessAgentRoleSpec) -> SystemHarnessCognitiveRoutePolicy {
        let initialModule: AgentModelModuleKind = spec.actorTag.isSubAgent ? .execution : .thinking
        return SystemHarnessCognitiveRoutePolicy(
            initialStepModule: initialModule,
            toolContinuationModule: .execution,
            fallbackToInitialModule: true,
            maxReActIterations: spec.maxReActIterations
        )
    }
}
