//
//  DefaultSubagentHarnessGraph.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/Topology
//  Декларативный граф топологии системного харнеса для выделенных саб-агентов [SA] (SDD AC-4, AC-5 / OCP / Sendable / Equatable)
//

import Foundation

/// Канонический граф топологии системного харнеса для исполнительских саб-агентов `[SA]` (`AC-4`, `AC-5`).
/// Включает 5 базовых кодинг-инструментов и команды локального исполнения, запрещая управляющие команды спавна и мутации харнеса.
nonisolated public struct DefaultSubagentHarnessGraph: SystemHarnessBlueprintProtocol, Sendable, Equatable {
    public let id: String
    public let promptNodes: [SystemHarnessPromptNode]
    public let allowedToolKinds: [AgentToolKind]
    public let enabledCommandKinds: [AgentHarnessCommandKind]
    public let routePolicy: SystemHarnessCognitiveRoutePolicy

    /// Инициализирует граф саб-агента с ограниченным набором команд для изолированного воркспейса (`AC-5`, `OCP`).
    public init(
        id: String = SystemHarnessTokens.defaultSubagentGraphID,
        promptNodes: [SystemHarnessPromptNode] = [
            .agentIdentityPrompt,
            .projectAndGlobalRules,
            .progressiveSkillsCatalog,
            .toolUseGuidelines(onlyWhenToolsActive: true)
        ],
        allowedToolKinds: [AgentToolKind] = AgentToolKind.allCases,
        enabledCommandKinds: [AgentHarnessCommandKind] = [
            .readFile,
            .writeFile,
            .editFile,
            .searchCodebase,
            .runCommand,
            .queryContext
        ],
        routePolicy: SystemHarnessCognitiveRoutePolicy = SystemHarnessCognitiveRoutePolicy(
            initialStepModule: .thinking,
            toolContinuationModule: .execution,
            fallbackToInitialModule: true,
            maxReActIterations: AgentToolTokens.maxReActIterations
        )
    ) {
        self.id = id
        self.promptNodes = promptNodes
        self.allowedToolKinds = allowedToolKinds
        self.enabledCommandKinds = enabledCommandKinds
        self.routePolicy = routePolicy
    }
}
