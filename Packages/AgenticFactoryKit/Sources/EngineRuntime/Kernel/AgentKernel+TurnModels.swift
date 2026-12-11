// ABOUTME: EngineRuntime/Kernel/AgentKernel+TurnModels.swift
// ROLE: Публичные и внутренние модели конфигурации, колбэков и результата онлайн-хода AgentKernel.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, @Observable и AppStrings; все колбэки строго @Sendable (...) async -> Void.
// CONTEXT: Вынесенные структуры данных хода для соблюдения лимита размера файла AgentKernel+TurnExecution.swift.

package import Domain
package import Foundation
import SystemHarness

/// Потокобезопасный набор асинхронных колбэков исполнения хода `AgentKernel` без привязки к `@MainActor`.
package struct AgentKernelTurnCallbacks: Sendable {
    package let onActiveModuleChanged: @Sendable (AgentActorTag, AgentModelModuleKind) async -> Void
    package let onChunkEmitted: @Sendable (AgentActorTag, String) async -> Void
    package let onPartialStepReset: @Sendable (AgentActorTag) async -> Void
    package let onStepStarted: @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void
    package let onStepCompleted: @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void
    package let onTelemetryUpdated: @Sendable (AgentTelemetryTurnSummary?) async -> Void

    package init(
        onActiveModuleChanged: @escaping @Sendable (AgentActorTag, AgentModelModuleKind) async -> Void = { _, _ in },
        onChunkEmitted: @escaping @Sendable (AgentActorTag, String) async -> Void = { _, _ in },
        onPartialStepReset: @escaping @Sendable (AgentActorTag) async -> Void = { _ in },
        onStepStarted: @escaping @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void = { _, _ in },
        onStepCompleted: @escaping @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void = { _, _ in },
        onTelemetryUpdated: @escaping @Sendable (AgentTelemetryTurnSummary?) async -> Void = { _ in }
    ) {
        self.onActiveModuleChanged = onActiveModuleChanged
        self.onChunkEmitted = onChunkEmitted
        self.onPartialStepReset = onPartialStepReset
        self.onStepStarted = onStepStarted
        self.onStepCompleted = onStepCompleted
        self.onTelemetryUpdated = onTelemetryUpdated
    }

    package static let noop = Self()
}

/// Входной пакет конфигурации онлайн-хода `ReAct` (`.loop`) или `CognitiveGraph` (`.graph`).
package struct AgentKernelOnlineTurnRequest: Sendable {
    package var sessionID: UUID
    package var turnID: UUID?
    package var actorTag: AgentActorTag
    package var engineeringMode: AgentEngineeringMode
    package var thinkingChain: [LLMModelDescriptor]
    package var executionChain: [LLMModelDescriptor]
    package var decisionChain: [LLMModelDescriptor]
    package var fallbackPromptText: String
    package var contextSupplement: String
    package var currentTurnAttachments: [AgentArtifactItem]
    package var activeHookTileIDs: [String]
    package var customHooks: [AgentHookDescriptor]
    package var parsedInvocation: ParsedSlashCommandInvocation?
    package var activeStickyMode: SessionStickySlashMode?
    package var manifest: AgentManifestDescriptor
    package var disabledHarnessIDs: Set<String>
    package var harnessCatalog: HarnessCatalogSnapshot
    package var mcpSnapshots: [MCPServerSessionSnapshot]
    package var contextGraph: ContextGraphSnapshot
    package var contextGraphMode: AgentContextGraphMode
    package var localPermissionMode: AgentLocalPermissionMode
    package var rateLimitMode: AgentAPIRateLimitMode
    package var projectID: UUID?
    package var projectName: String
    package var existingChangedFiles: [AgentChangedFileItem]
    package var steeringScope: ContextSteeringScope?

    package init(
        sessionID: UUID,
        turnID: UUID? = nil,
        actorTag: AgentActorTag = .defaultRoot,
        engineeringMode: AgentEngineeringMode = .loop,
        thinkingChain: [LLMModelDescriptor],
        executionChain: [LLMModelDescriptor] = [],
        decisionChain: [LLMModelDescriptor] = [],
        fallbackPromptText: String,
        contextSupplement: String = "",
        currentTurnAttachments: [AgentArtifactItem] = [],
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = [],
        parsedInvocation: ParsedSlashCommandInvocation? = nil,
        activeStickyMode: SessionStickySlashMode? = nil,
        manifest: AgentManifestDescriptor,
        disabledHarnessIDs: Set<String> = [],
        harnessCatalog: HarnessCatalogSnapshot = .empty,
        mcpSnapshots: [MCPServerSessionSnapshot] = [],
        contextGraph: ContextGraphSnapshot = .empty,
        contextGraphMode: AgentContextGraphMode = .enabled,
        localPermissionMode: AgentLocalPermissionMode = .defaultValue,
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        projectID: UUID? = nil,
        projectName: String = SubagentRuntimeBridgeTokens.defaultScratchProjectLabel,
        existingChangedFiles: [AgentChangedFileItem] = [],
        steeringScope: ContextSteeringScope? = nil
    ) {
        self.sessionID = sessionID
        self.turnID = turnID
        self.actorTag = actorTag
        self.engineeringMode = engineeringMode
        self.thinkingChain = thinkingChain
        self.executionChain = executionChain
        self.decisionChain = decisionChain
        self.fallbackPromptText = fallbackPromptText
        self.contextSupplement = contextSupplement
        self.currentTurnAttachments = currentTurnAttachments
        self.activeHookTileIDs = activeHookTileIDs
        self.customHooks = customHooks
        self.parsedInvocation = parsedInvocation
        self.activeStickyMode = activeStickyMode
        self.manifest = manifest
        self.disabledHarnessIDs = disabledHarnessIDs
        self.harnessCatalog = harnessCatalog
        self.mcpSnapshots = mcpSnapshots
        self.contextGraph = contextGraph
        self.contextGraphMode = contextGraphMode
        self.localPermissionMode = localPermissionMode
        self.rateLimitMode = rateLimitMode
        self.projectID = projectID
        self.projectName = projectName
        self.existingChangedFiles = existingChangedFiles
        self.steeringScope = steeringScope
    }
}

/// Детерминированный результат выполнения онлайн-хода `AgentKernel`.
package struct AgentKernelOnlineTurnResult: Sendable, Equatable {
    package let outcome: AgentReActLoopOutcome
    package let wasCancelled: Bool
    package let extractedOutput: SlashCommandExtractedOutput?

    package init(
        outcome: AgentReActLoopOutcome,
        wasCancelled: Bool,
        extractedOutput: SlashCommandExtractedOutput? = nil
    ) {
        self.outcome = outcome
        self.wasCancelled = wasCancelled
        self.extractedOutput = extractedOutput
    }
}
