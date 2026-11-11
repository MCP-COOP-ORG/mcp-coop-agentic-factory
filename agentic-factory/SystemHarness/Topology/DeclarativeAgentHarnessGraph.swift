//
//  DeclarativeAgentHarnessGraph.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/Topology
//  Универсальный декларативный граф топологии системного харнеса, конструируемый напрямую из SystemHarnessAgentRoleSpec без хардкода ролей (SDD AC-1, AC-7, AC-8, AC-10 / OCP / DIP / DRY / Sendable)
//

import Foundation

/// Декларативный граф топологии системного харнеса, собираемый непосредственно из `SystemHarnessAgentRoleSpec` (`AC-1`, `AC-10`).
/// Исключает инъекцию полного `<context_graph_index>` при `spec.includesContextGraphIndex == false` и выставляет `routePolicy.maxReActIterations = spec.maxReActIterations`.
nonisolated public struct DeclarativeAgentHarnessGraph: SystemHarnessBlueprintProtocol, Sendable, Equatable {
    public let id: String
    public let roleSpec: SystemHarnessAgentRoleSpec
    public let promptNodes: [SystemHarnessPromptNode]
    public let allowedToolKinds: [AgentToolKind]
    public let enabledCommandKinds: [AgentHarnessCommandKind]
    public let routePolicy: SystemHarnessCognitiveRoutePolicy

    public init(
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

    /// Возвращает канонический идентификатор графа для роли (`defaultOrchestratorGraphID` для `[MA]` или `system.harness.graph.role.<slug>` для `[SA-N]`).
    public static func defaultGraphID(for spec: SystemHarnessAgentRoleSpec) -> String {
        switch spec.actorTag {
        case .mainAgent:
            return SystemHarnessTokens.defaultOrchestratorGraphID
        case .subAgent:
            return "\(SystemHarnessTokens.declarativeGraphIDPrefix)\(spec.roleSlug)"
        }
    }

    /// Формирует цепочку узлов промпта: при `spec.includesContextGraphIndex == false` исключает `.projectContextGraphIndex` (`AC-10`).
    public static func makePromptNodes(for spec: SystemHarnessAgentRoleSpec) -> [SystemHarnessPromptNode] {
        if spec.includesContextGraphIndex {
            return SystemHarnessPromptNode.defaultStandardNodes
        }
        return SystemHarnessPromptNode.defaultStandardNodes.filter { $0 != .projectContextGraphIndex }
    }

    /// Формирует политику цикла `ReAct`: для `[MA]` сохраняет `[THK] -> [EXC]`, а для резидентных саб-агентов активирует единый быстрый слот `.execution` (`AC-7`).
    public static func makeRoutePolicy(for spec: SystemHarnessAgentRoleSpec) -> SystemHarnessCognitiveRoutePolicy {
        let initialModule: AgentModelModuleKind = spec.actorTag.isSubAgent ? .execution : .thinking
        return SystemHarnessCognitiveRoutePolicy(
            initialStepModule: initialModule,
            toolContinuationModule: .execution,
            fallbackToInitialModule: true,
            maxReActIterations: spec.maxReActIterations
        )
    }
}
