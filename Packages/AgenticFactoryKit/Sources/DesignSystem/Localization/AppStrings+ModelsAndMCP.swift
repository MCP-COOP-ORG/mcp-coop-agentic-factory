// ABOUTME: DesignSystem/Localization/AppStrings+ModelsAndMCP.swift
// ROLE: Локализация когнитивных слотов [THK]/[DEC]/[EXC], режимов инженерии, лимитов API, статусов и транспортов MCP.
// BOUNDARIES: Запрещены зависимости от клиентов LLM/MCP и экранной вёрстки форм настроек.
// CONTEXT: Модуль DesignSystem (Localization) пакета AgenticFactoryKit.

package import Domain
import Foundation

/// Псевдонимы доменных типов для единообразного именования в слоях представления и композиции.
package typealias AgentCognitiveNodeKind = AgentModelModuleKind
package typealias MCPServerConnectionStatus = MCPServerRuntimeStatus
package typealias MCPTransportKind = HarnessMCPTransportKind

package extension AppStrings {
    private enum ModelsMCPTokens {
        static let nodeThinkingTitleKey = "workspace.models.module.thinking"
        static let nodeThinkingTitleDefault = "Thinking"
        static let nodeDecisionTitleKey = "workspace.models.module.decision"
        static let nodeDecisionTitleDefault = "Decision"
        static let nodeExecutionTitleKey = "workspace.models.module.execution"
        static let nodeExecutionTitleDefault = "Execution"

        static let nodeThinkingDescKey = "models.module.thinking.description"
        static let nodeThinkingDescDefault = "Deep architectural reasoning, planning, and multi-step orchestration [THK]."
        static let nodeDecisionDescKey = "models.module.decision.description"
        static let nodeDecisionDescDefault = "Fast deterministic classification, safety audit, and routing verdicts [DEC]."
        static let nodeExecutionDescKey = "models.module.execution.description"
        static let nodeExecutionDescDefault = "High-throughput code synthesis, file edits, and tool execution [EXC]."

        static let engLoopTitleKey = "settings.models.engineeringMode.loop"
        static let engLoopTitleDefault = "Loop Engineering"
        static let engGraphTitleKey = "settings.models.engineeringMode.graph"
        static let engGraphTitleDefault = "Graph Engineering"
        static let engLoopDescKey = "models.engineeringMode.loop.description"
        static let engLoopDescDefault = "Unified autonomous ReAct loop on a single cognitive branch."
        static let engGraphDescKey = "models.engineeringMode.graph.description"
        static let engGraphDescDefault = "Three-node cognitive state graph ([THK] ⇄ [DEC] → [EXC]) with isolated branch caches."

        static let rateUnlimitedTitleKey = "settings.models.rateLimitMode.unlimited"
        static let rateUnlimitedTitleDefault = "Unlimited"
        static let rateLimitedTitleKey = "settings.models.rateLimitMode.rateLimited"
        static let rateLimitedTitleDefault = "Rate-Limited"
        static let rateUnlimitedDescKey = "models.rateLimitMode.unlimited.description"
        static let rateUnlimitedDescDefault = "Dispatches requests immediately with maximum parallel throughput."
        static let rateLimitedDescKey = "models.rateLimitMode.rateLimited.description"
        static let rateLimitedDescDefault = "Applies sliding-window pacing, proactive chain rotation, and 429 cooldown retries."

        static let mcpDisconnectedKey = "workspace.mcp.status.disconnected"
        static let mcpDisconnectedDefault = "Idle"
        static let mcpConnectingKey = "workspace.mcp.status.connecting"
        static let mcpConnectingDefault = "Connecting…"
        static let mcpConnectedKey = "workspace.mcp.status.connected"
        static let mcpConnectedDefault = "Connected"
        static let mcpAuthRequiredKey = "workspace.mcp.status.authRequired"
        static let mcpAuthRequiredDefault = "Auth Required"
        static let mcpErrorKey = "workspace.mcp.status.error"
        static let mcpErrorDefault = "Error"

        static let mcpConnectedDetailKey = "mcp.status.connectedDetailFormat"
        static let mcpConnectedDetailDefault = "Connected (%d tools, %d resources, %d prompts)"
        static let mcpAuthRequiredDetailKey = "mcp.status.authRequiredDetailFormat"
        static let mcpAuthRequiredDetailDefault = "Authentication required: %@"
        static let mcpErrorDetailKey = "mcp.status.errorDetailFormat"
        static let mcpErrorDetailDefault = "Connection error: %@"

        static let transportStdioTitleKey = "mcp.transport.stdio.title"
        static let transportStdioTitleDefault = "Sandboxed Stdio Process"
        static let transportHTTPTitleKey = "mcp.transport.streamableHTTP.title"
        static let transportHTTPTitleDefault = "Streamable HTTP (SSE)"
        static let transportStdioBadgeKey = "mcp.transport.stdio.badge"
        static let transportStdioBadgeDefault = "STDIO"
        static let transportHTTPBadgeKey = "mcp.transport.streamableHTTP.badge"
        static let transportHTTPBadgeDefault = "HTTP"
        static let transportStdioDescKey = "mcp.transport.stdio.descriptionFormat"
        static let transportStdioDescDefault = "Command: %@"
        static let transportHTTPDescKey = "mcp.transport.streamableHTTP.descriptionFormat"
        static let transportHTTPDescDefault = "Endpoint: %@"
    }

    // MARK: - AgentCognitiveNodeKind ([THK] / [DEC] / [EXC])

    static func cognitiveNodeBadge(_ kind: AgentCognitiveNodeKind) -> String {
        kind.bracketedBadge
    }

    static func cognitiveNodeTitle(_ kind: AgentCognitiveNodeKind, manager: LanguageManager? = nil) -> String {
        switch kind {
        case .thinking:
            tr(
                ModelsMCPTokens.nodeThinkingTitleKey,
                default: ModelsMCPTokens.nodeThinkingTitleDefault,
                manager: manager
            )
        case .decision:
            tr(
                ModelsMCPTokens.nodeDecisionTitleKey,
                default: ModelsMCPTokens.nodeDecisionTitleDefault,
                manager: manager
            )
        case .execution:
            tr(
                ModelsMCPTokens.nodeExecutionTitleKey,
                default: ModelsMCPTokens.nodeExecutionTitleDefault,
                manager: manager
            )
        }
    }

    static func cognitiveNodeDescription(_ kind: AgentCognitiveNodeKind, manager: LanguageManager? = nil) -> String {
        switch kind {
        case .thinking:
            tr(ModelsMCPTokens.nodeThinkingDescKey, default: ModelsMCPTokens.nodeThinkingDescDefault, manager: manager)
        case .decision:
            tr(ModelsMCPTokens.nodeDecisionDescKey, default: ModelsMCPTokens.nodeDecisionDescDefault, manager: manager)
        case .execution:
            tr(
                ModelsMCPTokens.nodeExecutionDescKey,
                default: ModelsMCPTokens.nodeExecutionDescDefault,
                manager: manager
            )
        }
    }

    // MARK: - AgentEngineeringMode & AgentAPIRateLimitMode

    static func engineeringModeTitle(_ mode: AgentEngineeringMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .loop:
            tr(ModelsMCPTokens.engLoopTitleKey, default: ModelsMCPTokens.engLoopTitleDefault, manager: manager)
        case .graph:
            tr(ModelsMCPTokens.engGraphTitleKey, default: ModelsMCPTokens.engGraphTitleDefault, manager: manager)
        }
    }

    static func engineeringModeDescription(_ mode: AgentEngineeringMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .loop:
            tr(ModelsMCPTokens.engLoopDescKey, default: ModelsMCPTokens.engLoopDescDefault, manager: manager)
        case .graph:
            tr(ModelsMCPTokens.engGraphDescKey, default: ModelsMCPTokens.engGraphDescDefault, manager: manager)
        }
    }

    static func rateLimitModeTitle(_ mode: AgentAPIRateLimitMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .unlimited:
            tr(
                ModelsMCPTokens.rateUnlimitedTitleKey,
                default: ModelsMCPTokens.rateUnlimitedTitleDefault,
                manager: manager
            )
        case .rateLimited:
            tr(ModelsMCPTokens.rateLimitedTitleKey, default: ModelsMCPTokens.rateLimitedTitleDefault, manager: manager)
        }
    }

    static func rateLimitModeDescription(_ mode: AgentAPIRateLimitMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .unlimited:
            tr(
                ModelsMCPTokens.rateUnlimitedDescKey,
                default: ModelsMCPTokens.rateUnlimitedDescDefault,
                manager: manager
            )
        case .rateLimited:
            tr(ModelsMCPTokens.rateLimitedDescKey, default: ModelsMCPTokens.rateLimitedDescDefault, manager: manager)
        }
    }

    // MARK: - MCPServerConnectionStatus & MCPTransportKind

    static func mcpStatusBadge(_ status: MCPServerConnectionStatus, manager: LanguageManager? = nil) -> String {
        switch status {
        case .disconnected:
            tr(ModelsMCPTokens.mcpDisconnectedKey, default: ModelsMCPTokens.mcpDisconnectedDefault, manager: manager)
        case .connecting:
            tr(ModelsMCPTokens.mcpConnectingKey, default: ModelsMCPTokens.mcpConnectingDefault, manager: manager)
        case .connected:
            tr(ModelsMCPTokens.mcpConnectedKey, default: ModelsMCPTokens.mcpConnectedDefault, manager: manager)
        case .authRequired:
            tr(ModelsMCPTokens.mcpAuthRequiredKey, default: ModelsMCPTokens.mcpAuthRequiredDefault, manager: manager)
        case .error:
            tr(ModelsMCPTokens.mcpErrorKey, default: ModelsMCPTokens.mcpErrorDefault, manager: manager)
        }
    }

    static func mcpStatusDetail(_ status: MCPServerConnectionStatus, manager: LanguageManager? = nil) -> String {
        switch status {
        case .disconnected, .connecting:
            mcpStatusBadge(status, manager: manager)
        case let .connected(toolsCount, resourcesCount, promptsCount):
            trFormat(
                ModelsMCPTokens.mcpConnectedDetailKey,
                default: ModelsMCPTokens.mcpConnectedDetailDefault,
                manager: manager,
                toolsCount,
                resourcesCount,
                promptsCount
            )
        case let .authRequired(reason):
            trFormat(
                ModelsMCPTokens.mcpAuthRequiredDetailKey,
                default: ModelsMCPTokens.mcpAuthRequiredDetailDefault,
                manager: manager,
                reason
            )
        case let .error(message):
            trFormat(
                ModelsMCPTokens.mcpErrorDetailKey,
                default: ModelsMCPTokens.mcpErrorDetailDefault,
                manager: manager,
                message
            )
        }
    }

    static func mcpTransportTitle(_ transport: MCPTransportKind, manager: LanguageManager? = nil) -> String {
        switch transport {
        case .stdio:
            tr(
                ModelsMCPTokens.transportStdioTitleKey,
                default: ModelsMCPTokens.transportStdioTitleDefault,
                manager: manager
            )
        case .streamableHTTP:
            tr(
                ModelsMCPTokens.transportHTTPTitleKey,
                default: ModelsMCPTokens.transportHTTPTitleDefault,
                manager: manager
            )
        }
    }

    static func mcpTransportBadge(_ transport: MCPTransportKind, manager: LanguageManager? = nil) -> String {
        switch transport {
        case .stdio:
            tr(
                ModelsMCPTokens.transportStdioBadgeKey,
                default: ModelsMCPTokens.transportStdioBadgeDefault,
                manager: manager
            )
        case .streamableHTTP:
            tr(
                ModelsMCPTokens.transportHTTPBadgeKey,
                default: ModelsMCPTokens.transportHTTPBadgeDefault,
                manager: manager
            )
        }
    }

    static func mcpTransportDescription(_ transport: MCPTransportKind, manager: LanguageManager? = nil) -> String {
        switch transport {
        case let .stdio(command, _):
            trFormat(
                ModelsMCPTokens.transportStdioDescKey,
                default: ModelsMCPTokens.transportStdioDescDefault,
                manager: manager,
                command
            )
        case let .streamableHTTP(url):
            trFormat(
                ModelsMCPTokens.transportHTTPDescKey,
                default: ModelsMCPTokens.transportHTTPDescDefault,
                manager: manager,
                url
            )
        }
    }
}
