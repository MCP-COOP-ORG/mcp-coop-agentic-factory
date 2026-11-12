//
//  SubagentRuntimeBridgeModels.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Subagents
//  Потокобезопасные модели моста между акторным/фоновым сервисом оркестрации саб-агентов и @MainActor координатором сцены без сильных циклов ссылок (SDD AC-3, AC-7, AC-9, AC-10 / SRP / DIP / Sendable / Zero Retain Cycles)
//

import Foundation

/// Потокобезопасный снимок конфигурации саб-агента, снимаемый с `@MainActor`-координатора перед запуском цикла `Loop` (`Sendable`).
nonisolated public struct SubagentRuntimeSessionSnapshot: Sendable {
    public let manifest: AgentManifestDescriptor
    public let disabledHarnessIDs: Set<String>
    public let boundMCPServerNames: [String]
    public let harnessCatalog: HarnessCatalogSnapshot
    public let mcpSnapshots: [MCPServerSessionSnapshot]
    public let executionChain: [LLMModelDescriptor]
    public let decisionChain: [LLMModelDescriptor]
    public let rateLimitMode: AgentAPIRateLimitMode
    public let projectID: UUID?
    public let projectName: String
    public let nextTurnIndex: Int

    public init(
        manifest: AgentManifestDescriptor,
        disabledHarnessIDs: Set<String>,
        boundMCPServerNames: [String],
        harnessCatalog: HarnessCatalogSnapshot,
        mcpSnapshots: [MCPServerSessionSnapshot],
        executionChain: [LLMModelDescriptor],
        decisionChain: [LLMModelDescriptor] = [],
        rateLimitMode: AgentAPIRateLimitMode,
        projectID: UUID?,
        projectName: String,
        nextTurnIndex: Int
    ) {
        self.manifest = manifest
        self.disabledHarnessIDs = disabledHarnessIDs
        self.boundMCPServerNames = boundMCPServerNames
        self.harnessCatalog = harnessCatalog
        self.mcpSnapshots = mcpSnapshots
        self.executionChain = executionChain
        self.decisionChain = decisionChain
        self.rateLimitMode = rateLimitMode
        self.projectID = projectID
        self.projectName = projectName
        self.nextTurnIndex = max(1, nextTurnIndex)
    }
}

/// Слабосвязанный мост обратных вызовов к `@MainActor`-координатору без циклов сильных ссылок (`Zero Retain Cycles`).
nonisolated public struct SubagentRuntimeUIBridge: Sendable {
    public let readSessionSnapshot: @MainActor @Sendable (AgentActorTag) -> SubagentRuntimeSessionSnapshot
    public let onSubagentStateUpdated: @MainActor @Sendable () -> Void
    public let onStreamingStarted: @MainActor @Sendable (AgentActorTag) -> Void
    public let onStreamingChunk: @MainActor @Sendable (AgentActorTag, String) -> Void
    public let onStreamingPartialReset: @MainActor @Sendable (AgentActorTag) -> Void
    public let onStepStarted: @MainActor @Sendable (AgentActorTag, ConversationAgentStepItem) -> Void
    public let onStepCompleted: @MainActor @Sendable (AgentActorTag, ConversationAgentStepItem) -> Void
    public let onStreamingFinished: @MainActor @Sendable (AgentActorTag, String?, UUID, String) -> Void
    public let onTelemetryUpdated: @MainActor @Sendable (AgentTelemetryTurnSummary?) async -> Void
    public let onSubagentFilesMutated: @MainActor @Sendable () async -> Void

    public init(
        readSessionSnapshot: @escaping @MainActor @Sendable (AgentActorTag) -> SubagentRuntimeSessionSnapshot,
        onSubagentStateUpdated: @escaping @MainActor @Sendable () -> Void,
        onStreamingStarted: @escaping @MainActor @Sendable (AgentActorTag) -> Void,
        onStreamingChunk: @escaping @MainActor @Sendable (AgentActorTag, String) -> Void,
        onStreamingPartialReset: @escaping @MainActor @Sendable (AgentActorTag) -> Void,
        onStepStarted: @escaping @MainActor @Sendable (AgentActorTag, ConversationAgentStepItem) -> Void,
        onStepCompleted: @escaping @MainActor @Sendable (AgentActorTag, ConversationAgentStepItem) -> Void,
        onStreamingFinished: @escaping @MainActor @Sendable (AgentActorTag, String?, UUID, String) -> Void,
        onTelemetryUpdated: @escaping @MainActor @Sendable (AgentTelemetryTurnSummary?) async -> Void,
        onSubagentFilesMutated: @escaping @MainActor @Sendable () async -> Void
    ) {
        self.readSessionSnapshot = readSessionSnapshot
        self.onSubagentStateUpdated = onSubagentStateUpdated
        self.onStreamingStarted = onStreamingStarted
        self.onStreamingChunk = onStreamingChunk
        self.onStreamingPartialReset = onStreamingPartialReset
        self.onStepStarted = onStepStarted
        self.onStepCompleted = onStepCompleted
        self.onStreamingFinished = onStreamingFinished
        self.onTelemetryUpdated = onTelemetryUpdated
        self.onSubagentFilesMutated = onSubagentFilesMutated
    }
}
