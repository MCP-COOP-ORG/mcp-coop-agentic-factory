// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentRuntimeBridgeModels.swift
// ROLE: Потокобезопасные nonisolated модели конфигурации и асинхронных колбэков исполнения субагентов, включая onActiveModuleChanged.
// BOUNDARIES: Запрещены @MainActor, @Observable, SwiftUI, AppStrings и сильные циклы удержания.
// CONTEXT: Связывает неизолированный конвейер субагентов с трансляцией живых событий стриминга и когнитивных слотов.

package import Domain
package import Foundation

/// Токены по умолчанию для фонового снимка сессии саб-агента.
package enum SubagentRuntimeBridgeTokens: Sendable {
    package static let defaultScratchProjectLabel = "Scratch"
    package static let minimumTurnIndex = 1
}

/// Потокобезопасный снимок конфигурации саб-агента перед запуском автономного `Loop`-цикла.
package struct SubagentRuntimeSessionSnapshot: Sendable {
    package let manifest: AgentManifestDescriptor
    package let disabledHarnessIDs: Set<String>
    package let boundMCPServerNames: [String]
    package let harnessCatalog: HarnessCatalogSnapshot
    package let mcpSnapshots: [MCPServerSessionSnapshot]
    package let executionChain: [LLMModelDescriptor]
    package let decisionChain: [LLMModelDescriptor]
    package let rateLimitMode: AgentAPIRateLimitMode
    package let projectID: UUID?
    package let projectName: String
    package let nextTurnIndex: Int

    package init(
        manifest: AgentManifestDescriptor,
        disabledHarnessIDs: Set<String> = [],
        boundMCPServerNames: [String] = [],
        harnessCatalog: HarnessCatalogSnapshot = .empty,
        mcpSnapshots: [MCPServerSessionSnapshot] = [],
        executionChain: [LLMModelDescriptor],
        decisionChain: [LLMModelDescriptor] = [],
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        projectID: UUID? = nil,
        projectName: String = SubagentRuntimeBridgeTokens.defaultScratchProjectLabel,
        nextTurnIndex: Int = SubagentRuntimeBridgeTokens.minimumTurnIndex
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
        self.nextTurnIndex = max(SubagentRuntimeBridgeTokens.minimumTurnIndex, nextTurnIndex)
    }
}

/// Чистый `nonisolated` мост асинхронных событий жизненного цикла и стриминга саб-агента без привязки к `@MainActor`.
package struct SubagentRuntimeUIBridge: Sendable {
    package let readSessionSnapshot: @Sendable (AgentActorTag) async -> SubagentRuntimeSessionSnapshot
    package let onSubagentStateUpdated: @Sendable () async -> Void
    package let onActiveModuleChanged: @Sendable (AgentActorTag, AgentModelModuleKind) async -> Void
    package let onStreamingStarted: @Sendable (AgentActorTag) async -> Void
    package let onStreamingChunk: @Sendable (AgentActorTag, String) async -> Void
    package let onStreamingPartialReset: @Sendable (AgentActorTag) async -> Void
    package let onStepStarted: @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void
    package let onStepCompleted: @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void
    package let onStreamingFinished: @Sendable (AgentActorTag, String?, UUID, String) async -> Void
    package let onTelemetryUpdated: @Sendable (AgentTelemetryTurnSummary?) async -> Void
    package let onSubagentFilesMutated: @Sendable () async -> Void

    package init(
        readSessionSnapshot: @escaping @Sendable (AgentActorTag) async -> SubagentRuntimeSessionSnapshot,
        onSubagentStateUpdated: @escaping @Sendable () async -> Void = {},
        onActiveModuleChanged: @escaping @Sendable (AgentActorTag, AgentModelModuleKind) async -> Void = { _, _ in },
        onStreamingStarted: @escaping @Sendable (AgentActorTag) async -> Void = { _ in },
        onStreamingChunk: @escaping @Sendable (AgentActorTag, String) async -> Void = { _, _ in },
        onStreamingPartialReset: @escaping @Sendable (AgentActorTag) async -> Void = { _ in },
        onStepStarted: @escaping @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void = { _, _ in },
        onStepCompleted: @escaping @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void = { _, _ in },
        onStreamingFinished: @escaping @Sendable (AgentActorTag, String?, UUID, String) async -> Void = { _, _, _, _ in
        },
        onTelemetryUpdated: @escaping @Sendable (AgentTelemetryTurnSummary?) async -> Void = { _ in },
        onSubagentFilesMutated: @escaping @Sendable () async -> Void = {}
    ) {
        self.readSessionSnapshot = readSessionSnapshot
        self.onSubagentStateUpdated = onSubagentStateUpdated
        self.onActiveModuleChanged = onActiveModuleChanged
        self.onStreamingStarted = onStreamingStarted
        self.onStreamingChunk = onStreamingChunk
        self.onStreamingPartialReset = onStreamingPartialReset
        self.onStepStarted = onStepStarted
        self.onStepCompleted = onStepCompleted
        self.onStreamingFinished = onStreamingFinished
        self.onTelemetryUpdated = onTelemetryUpdated
        self.onSubagentFilesMutated = onSubagentFilesMutated
    }

    /// Создаёт headless-мост с детерминированным провайдером снимка сессии и пустыми обработчиками событий.
    // periphery:ignore
    package static func headless(
        snapshotProvider: @escaping @Sendable (AgentActorTag) async -> SubagentRuntimeSessionSnapshot
    ) -> Self {
        Self(readSessionSnapshot: snapshotProvider)
    }
}
