// ABOUTME: SystemHarness/Compiler/DeclarativeAgentHarnessGraph.swift
// ROLE: Универсальный декларативный граф топологии системного харнеса для роли агента.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, вызовы I/O и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-system-harness.md

import Foundation
package import Domain

/// Декларативный граф топологии системного харнеса, собираемый из `SystemHarnessAgentRoleSpec`.
package struct DeclarativeAgentHarnessGraph: SystemHarnessBlueprintProtocol, Sendable, Equatable {
    package let id: String
    package let roleSpec: SystemHarnessAgentRoleSpec
    package let promptNodes: [SystemHarnessPromptNode]
    package let allowedToolKinds: [AgentToolKind]
    package let enabledCommandKinds: [AgentHarnessCommandKind]
    package let routePolicy: SystemHarnessCognitiveRoutePolicy

    package init(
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
    package static func defaultGraphID(for spec: SystemHarnessAgentRoleSpec) -> String {
        switch spec.actorTag {
        case .mainAgent:
            return SystemHarnessTokens.defaultOrchestratorGraphID
        case .subAgent:
            return "\(SystemHarnessTokens.declarativeGraphIDPrefix)\(spec.roleSlug)"
        }
    }

    /// Формирует цепочку узлов промпта с учётом флага `includesContextGraphIndex`.
    package static func makePromptNodes(for spec: SystemHarnessAgentRoleSpec) -> [SystemHarnessPromptNode] {
        if spec.includesContextGraphIndex {
            return SystemHarnessPromptNode.defaultStandardNodes
        }
        return SystemHarnessPromptNode.defaultStandardNodes.filter { $0 != .projectContextGraphIndex }
    }

    /// Формирует политику цикла ReAct для роли агента.
    package static func makeRoutePolicy(for spec: SystemHarnessAgentRoleSpec) -> SystemHarnessCognitiveRoutePolicy {
        let initialModule: AgentModelModuleKind = spec.actorTag.isSubAgent ? .execution : .thinking
        return SystemHarnessCognitiveRoutePolicy(
            initialStepModule: initialModule,
            toolContinuationModule: .execution,
            fallbackToInitialModule: true,
            maxReActIterations: spec.maxReActIterations
        )
    }
}
