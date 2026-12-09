// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Harness.swift
// ROLE: Канонические идентификаторы доступности для 5-зонного пульта Harness Control Deck и редактора пресетов MCP.
// BOUNDARIES: Формирует идентификаторы строго через AppAccessibilityIDs.scopedID без ручной конкатенации строк.
// CONTEXT: Обеспечивает стабильные UI-якоря для тестирования и доступности всех зон, плиток, поповеров и двойного + Add MCP.

import Foundation

package extension AppAccessibilityIDs {
    /// Accessibility-идентификаторы для 5-зонного пульта `Harness Control Deck`.
    enum HarnessDeck {
        private enum Tokens {
            static let scope = "harness"
            static let deckRoot = "deck.root"
            static let agentsZone = "zone.agents"
            static let rulesZone = "zone.rules"
            static let skillsZone = "zone.skills"
            static let hooksZone = "zone.hooks"
            static let mcpZone = "zone.mcp"

            static let agentCard = "agent.card"
            static let agentPin = "agent.pin"
            static let agentSaveDefault = "agent.saveDefault"
            static let agentResetDefault = "agent.resetDefault"

            static let entityTile = "entity.tile"
            static let entityToggle = "entity.toggle"
            static let entityHoverTooltip = "entity.hoverTooltip"
            static let entityPopover = "entity.popover"
            static let entityOpenFile = "entity.openFile"
            static let entityMention = "entity.mention"

            static let mcpAddLeading = "mcp.add.leading"
            static let mcpAddTrailing = "mcp.add.trailing"
            static let mcpSync = "mcp.sync"
            static let mcpCard = "mcp.card"
            static let mcpPin = "mcp.pin"
            static let mcpToggle = "mcp.toggle"
            static let mcpPopover = "mcp.popover"
            static let mcpHealthCheck = "mcp.healthCheck"
            static let mcpOAuth = "mcp.oauth"
            static let mcpEdit = "mcp.edit"
            static let mcpDelete = "mcp.delete"
            static let mcpPresetChip = "mcp.preset"
            static let mcpAddSecretRow = "mcp.addSecretRow"
            static let sessionPresetPicker = "sessionPreset.picker"
        }

        package static let deckRoot = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.deckRoot)
        package static let agentsZone = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.agentsZone)
        package static let rulesZone = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.rulesZone)
        package static let skillsZone = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.skillsZone)
        package static let hooksZone = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.hooksZone)
        package static let mcpZone = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpZone)

        package static let entityHoverTooltip = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.entityHoverTooltip)
        package static let entityPopover = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.entityPopover)
        package static let entityOpenFile = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.entityOpenFile)
        package static let entityMention = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.entityMention)

        package static let mcpAddLeading = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpAddLeading)
        package static let mcpAddTrailing = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpAddTrailing)
        package static let mcpSync = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpSync)
        package static let mcpPopover = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpPopover)
        package static let mcpHealthCheck = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpHealthCheck)
        package static let mcpOAuth = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpOAuth)
        package static let mcpEdit = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpEdit)
        package static let mcpDelete = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpDelete)
        package static let mcpAddSecretRow = AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpAddSecretRow)
        package static let harnessSessionPresetPicker = AppAccessibilityIDs.scopedID(
            Tokens.scope,
            Tokens.sessionPresetPicker
        )

        package static func agentCard(_ agentCode: String) -> String {
            AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.agentCard, item: agentCode)
        }

        package static func agentPin(_ agentCode: String) -> String {
            AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.agentPin, item: agentCode)
        }

        package static func agentSaveDefault(_ agentCode: String) -> String {
            AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.agentSaveDefault, item: agentCode)
        }

        package static func agentResetDefault(_ agentCode: String) -> String {
            AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.agentResetDefault, item: agentCode)
        }

        package static func entityTile(_ entityID: String) -> String {
            AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.entityTile, item: entityID)
        }

        package static func entityToggle(_ entityID: String) -> String {
            AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.entityToggle, item: entityID)
        }

        package static func mcpCard(_ serverID: String) -> String {
            AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpCard, item: serverID)
        }

        package static func mcpPin(_ serverID: String) -> String {
            AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpPin, item: serverID)
        }

        package static func mcpToggle(_ serverID: String) -> String {
            AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpToggle, item: serverID)
        }

        package static func mcpPresetChip(_ presetID: String) -> String {
            AppAccessibilityIDs.scopedID(Tokens.scope, Tokens.mcpPresetChip, item: presetID)
        }
    }
}
