// ABOUTME: SystemHarness/Compiler/DeclarativeAgentHarnessGraph.swift
// ROLE: Универсальный декларативный граф топологии системного харнеса для роли агента.
// BOUNDARIES: nonisolated; запрещены платформенные UI-фреймворки, файловый I/O и обращение к AppStrings.
// CONTEXT: Реализует доменный протокол SystemHarnessBlueprintProtocol, связывая узлы промпта для SystemHarnessPromptCompiler.

package import Domain
import Foundation

/// Декларативный граф топологии системного харнеса, собираемый из `SystemHarnessAgentRoleSpec`.
struct DeclarativeAgentHarnessGraph: SystemHarnessBlueprintProtocol, Sendable, Equatable {
    let promptNodes: [SystemHarnessPromptNode]
    let allowedToolKinds: [AgentToolKind]
    let enabledCommandKinds: [AgentHarnessCommandKind]
    let routePolicy: SystemHarnessCognitiveRoutePolicy

    init(
        roleSpec: SystemHarnessAgentRoleSpec,
        promptNodes: [SystemHarnessPromptNode]? = nil,
        routePolicy: SystemHarnessCognitiveRoutePolicy? = nil
    ) {
        self.promptNodes = promptNodes ?? Self.makePromptNodes(for: roleSpec)
        self.allowedToolKinds = roleSpec.allowedToolKinds
        self.enabledCommandKinds = roleSpec.enabledCommandKinds
        self.routePolicy = routePolicy ?? Self.makeRoutePolicy(for: roleSpec)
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
        let isRootRole = spec.roleSlug == AgentInstanceID.defaultRootRoleSlug
        let initialModule: AgentModelModuleKind = isRootRole ? .thinking : .execution
        return SystemHarnessCognitiveRoutePolicy(
            initialStepModule: initialModule,
            toolContinuationModule: .execution,
            fallbackToInitialModule: true,
            maxReActIterations: spec.maxReActIterations
        )
    }
}
