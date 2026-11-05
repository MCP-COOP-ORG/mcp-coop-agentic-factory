//
//  DefaultOrchestratorHarnessGraph.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/Topology
//  Декларативный граф топологии системного харнеса для главного агента-оркестратора [MA] (SDD AC-4, AC-5 / OCP / Sendable / Equatable)
//

import Foundation

/// Канонический граф топологии системного харнеса для ведущего когнитивного агента `[MA] Orchestrator` (`AC-4`, `AC-5`).
/// Определяет полный цикл сборки инструкций, 5 базовых кодинг-инструментов, 10 команд харнеса и маршрут `[THK] -> [EXC]`.
nonisolated public struct DefaultOrchestratorHarnessGraph: SystemHarnessBlueprintProtocol, Sendable, Equatable {
    public let id: String
    public let promptNodes: [SystemHarnessPromptNode]
    public let allowedToolKinds: [AgentToolKind]
    public let enabledCommandKinds: [AgentHarnessCommandKind]
    public let routePolicy: SystemHarnessCognitiveRoutePolicy

    /// Инициализирует граф агента-оркестратора с возможностью декларативной кастомизации (`OCP`, `100% DRY`).
    public init(
        id: String = SystemHarnessTokens.defaultOrchestratorGraphID,
        promptNodes: [SystemHarnessPromptNode] = SystemHarnessPromptNode.defaultStandardNodes,
        allowedToolKinds: [AgentToolKind] = AgentToolKind.allCases,
        enabledCommandKinds: [AgentHarnessCommandKind] = AgentHarnessCommandKind.allCases,
        routePolicy: SystemHarnessCognitiveRoutePolicy = .defaultPolicy
    ) {
        self.id = id
        self.promptNodes = promptNodes
        self.allowedToolKinds = allowedToolKinds
        self.enabledCommandKinds = enabledCommandKinds
        self.routePolicy = routePolicy
    }
}
