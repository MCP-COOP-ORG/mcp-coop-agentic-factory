// ABOUTME: DesignSystem/Localization/AppStrings+ModelsAndMCP.swift
// ROLE: Локализация каталога моделей, ролей когнитивного конвейера, пресетов харнесса, протокола MCP и параметров песочниц.
// BOUNDARIES: Запрещены сырые строковые литералы в UI и зависимости от рантайма; только обёртки над AppStrings.tr.
// CONTEXT: Централизует локализацию статусов подключения MCP, типов транспортов и когнитивных ролей для всех UI-экранов.

package import Domain
import Foundation

/// Псевдонимы доменных типов для единообразного именования в слоях представления и композиции.
package typealias AgentCognitiveNodeKind = AgentModelModuleKind
package typealias MCPServerConnectionStatus = MCPServerRuntimeStatus
package typealias MCPTransportKind = HarnessMCPTransportKind

package extension AppStrings {
    private enum ModelsMCPTokens {
        static let nodeThinkingTitleKey = "workspace.models.module.thinking"
        static let nodeDecisionTitleKey = "workspace.models.module.decision"
        static let nodeExecutionTitleKey = "workspace.models.module.execution"
        static let nodeThinkingDescKey = "models.module.thinking.description"
        static let nodeDecisionDescKey = "models.module.decision.description"
        static let nodeExecutionDescKey = "models.module.execution.description"
        static let engLoopTitleKey = "settings.models.engineeringMode.loop"
        static let engGraphTitleKey = "settings.models.engineeringMode.graph"
        static let engLoopDescKey = "models.engineeringMode.loop.description"
        static let engGraphDescKey = "models.engineeringMode.graph.description"
        static let rateUnlimitedTitleKey = "settings.models.rateLimitMode.unlimited"
        static let rateLimitedTitleKey = "settings.models.rateLimitMode.rateLimited"
        static let rateUnlimitedDescKey = "models.rateLimitMode.unlimited.description"
        static let rateLimitedDescKey = "models.rateLimitMode.rateLimited.description"
        static let mcpDisconnectedKey = "workspace.mcp.status.disconnected"
        static let mcpConnectingKey = "workspace.mcp.status.connecting"
        static let mcpConnectedKey = "workspace.mcp.status.connected"
        static let mcpAuthRequiredKey = "workspace.mcp.status.authRequired"
        static let mcpErrorKey = "workspace.mcp.status.error"
        static let mcpConnectedDetailKey = "mcp.status.connectedDetailFormat"
        static let mcpAuthRequiredDetailKey = "mcp.status.authRequiredDetailFormat"
        static let mcpErrorDetailKey = "mcp.status.errorDetailFormat"
        static let transportStdioTitleKey = "mcp.transport.stdio.title"
        static let transportHTTPTitleKey = "mcp.transport.streamableHTTP.title"
        static let transportStdioBadgeKey = "mcp.transport.stdio.badge"
        static let transportHTTPBadgeKey = "mcp.transport.streamableHTTP.badge"
        static let transportStdioDescKey = "mcp.transport.stdio.descriptionFormat"
        static let transportHTTPDescKey = "mcp.transport.streamableHTTP.descriptionFormat"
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
                manager: manager
            )
        case .decision:
            tr(
                ModelsMCPTokens.nodeDecisionTitleKey,
                manager: manager
            )
        case .execution:
            tr(
                ModelsMCPTokens.nodeExecutionTitleKey,
                manager: manager
            )
        }
    }

    static func cognitiveNodeDescription(_ kind: AgentCognitiveNodeKind, manager: LanguageManager? = nil) -> String {
        switch kind {
        case .thinking:
            tr(ModelsMCPTokens.nodeThinkingDescKey, manager: manager)
        case .decision:
            tr(ModelsMCPTokens.nodeDecisionDescKey, manager: manager)
        case .execution:
            tr(
                ModelsMCPTokens.nodeExecutionDescKey,
                manager: manager
            )
        }
    }

    // MARK: - AgentEngineeringMode & AgentAPIRateLimitMode

    static func engineeringModeTitle(_ mode: AgentEngineeringMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .loop:
            tr(ModelsMCPTokens.engLoopTitleKey, manager: manager)
        case .graph:
            tr(ModelsMCPTokens.engGraphTitleKey, manager: manager)
        }
    }

    static func engineeringModeDescription(_ mode: AgentEngineeringMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .loop:
            tr(ModelsMCPTokens.engLoopDescKey, manager: manager)
        case .graph:
            tr(ModelsMCPTokens.engGraphDescKey, manager: manager)
        }
    }

    static func rateLimitModeTitle(_ mode: AgentAPIRateLimitMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .unlimited:
            tr(
                ModelsMCPTokens.rateUnlimitedTitleKey,
                manager: manager
            )
        case .rateLimited:
            tr(ModelsMCPTokens.rateLimitedTitleKey, manager: manager)
        }
    }

    static func rateLimitModeDescription(_ mode: AgentAPIRateLimitMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .unlimited:
            tr(
                ModelsMCPTokens.rateUnlimitedDescKey,
                manager: manager
            )
        case .rateLimited:
            tr(ModelsMCPTokens.rateLimitedDescKey, manager: manager)
        }
    }

    // MARK: - MCPServerConnectionStatus & MCPTransportKind

    static func mcpStatusBadge(_ status: MCPServerConnectionStatus, manager: LanguageManager? = nil) -> String {
        switch status {
        case .disconnected:
            tr(ModelsMCPTokens.mcpDisconnectedKey, manager: manager)
        case .connecting:
            tr(ModelsMCPTokens.mcpConnectingKey, manager: manager)
        case .connected:
            tr(ModelsMCPTokens.mcpConnectedKey, manager: manager)
        case .authRequired:
            tr(ModelsMCPTokens.mcpAuthRequiredKey, manager: manager)
        case .error:
            tr(ModelsMCPTokens.mcpErrorKey, manager: manager)
        }
    }

    static func mcpStatusDetail(_ status: MCPServerConnectionStatus, manager: LanguageManager? = nil) -> String {
        switch status {
        case .disconnected, .connecting:
            mcpStatusBadge(status, manager: manager)
        case let .connected(toolsCount, resourcesCount, promptsCount):
            trFormat(
                ModelsMCPTokens.mcpConnectedDetailKey,
                manager: manager,
                toolsCount,
                resourcesCount,
                promptsCount
            )
        case let .authRequired(reason):
            trFormat(
                ModelsMCPTokens.mcpAuthRequiredDetailKey,
                manager: manager,
                reason
            )
        case let .error(message):
            trFormat(
                ModelsMCPTokens.mcpErrorDetailKey,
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
                manager: manager
            )
        case .streamableHTTP:
            tr(
                ModelsMCPTokens.transportHTTPTitleKey,
                manager: manager
            )
        }
    }

    static func mcpTransportBadge(_ transport: MCPTransportKind, manager: LanguageManager? = nil) -> String {
        switch transport {
        case .stdio:
            tr(
                ModelsMCPTokens.transportStdioBadgeKey,
                manager: manager
            )
        case .streamableHTTP:
            tr(
                ModelsMCPTokens.transportHTTPBadgeKey,
                manager: manager
            )
        }
    }

    static func mcpTransportDescription(_ transport: MCPTransportKind, manager: LanguageManager? = nil) -> String {
        switch transport {
        case let .stdio(command, _):
            trFormat(
                ModelsMCPTokens.transportStdioDescKey,
                manager: manager,
                command
            )
        case let .streamableHTTP(url):
            trFormat(
                ModelsMCPTokens.transportHTTPDescKey,
                manager: manager,
                url
            )
        }
    }
}
