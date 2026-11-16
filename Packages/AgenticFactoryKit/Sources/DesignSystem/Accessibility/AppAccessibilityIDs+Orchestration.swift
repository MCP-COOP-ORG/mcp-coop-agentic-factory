// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Orchestration.swift
// ROLE: Canonical accessibility identifiers for FeatureOrchestration widgets.
// BOUNDARIES: Uses AppAccessibilityIDs.scopedID exclusively; no manual string concatenation outside scopedID.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Section 6, DesignSystem/Accessibility)

import Foundation

package extension AppAccessibilityIDs {
    /// Accessibility identifiers for cognitive pipeline, subagents, harness, MCP, context graph, and telemetry controls.
    enum Orchestration {
        private enum Tokens {
            static let scope = "orchestration"
            static let deckRoot = "deck.root"
            static let errorBanner = "error.banner"
            static let pipelineSlotTile = "pipeline.slot.tile"
            static let pipelineSlotPopover = "pipeline.slot.popover"
            static let pipelineModelOption = "pipeline.model.option"
            static let pipelineAddModelButton = "pipeline.model.addButton"
            static let subagentCard = "subagent.card"
            static let subagentSleepButton = "subagent.sleepButton"
            static let subagentStopButton = "subagent.stopButton"
            static let harnessRow = "harness.row"
            static let harnessToggle = "harness.toggle"
            static let mcpSyncButton = "mcp.syncButton"
            static let mcpAddButton = "mcp.addButton"
            static let mcpCard = "mcp.card"
            static let mcpDeleteButton = "mcp.deleteButton"
            static let contextRefreshButton = "context.refreshButton"
            static let contextNodeRow = "context.node.row"
            static let contextDetailCard = "context.detailCard"
            static let telemetrySummaryCard = "telemetry.summaryCard"
            static let telemetryAgentTile = "telemetry.agentTile"
        }

        package static let deckRoot = scopedID(Tokens.scope, Tokens.deckRoot)
        package static let errorBanner = scopedID(Tokens.scope, Tokens.errorBanner)
        package static let pipelineAddModelButton = scopedID(Tokens.scope, Tokens.pipelineAddModelButton)
        package static let subagentSleepButton = scopedID(Tokens.scope, Tokens.subagentSleepButton)
        package static let subagentStopButton = scopedID(Tokens.scope, Tokens.subagentStopButton)
        package static let mcpSyncButton = scopedID(Tokens.scope, Tokens.mcpSyncButton)
        package static let mcpAddButton = scopedID(Tokens.scope, Tokens.mcpAddButton)
        package static let contextRefreshButton = scopedID(Tokens.scope, Tokens.contextRefreshButton)
        package static let contextDetailCard = scopedID(Tokens.scope, Tokens.contextDetailCard)
        package static let telemetrySummaryCard = scopedID(Tokens.scope, Tokens.telemetrySummaryCard)

        package static func pipelineSlotTile(_ rawCode: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineSlotTile, item: rawCode)
        }

        package static func pipelineSlotPopover(_ rawCode: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineSlotPopover, item: rawCode)
        }

        package static func pipelineModelOption(_ modelID: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineModelOption, item: modelID)
        }

        package static func subagentCard(_ actorCode: String) -> String {
            scopedID(Tokens.scope, Tokens.subagentCard, item: actorCode)
        }

        package static func harnessRow(_ entityID: String) -> String {
            scopedID(Tokens.scope, Tokens.harnessRow, item: entityID)
        }

        package static func harnessToggle(_ entityID: String) -> String {
            scopedID(Tokens.scope, Tokens.harnessToggle, item: entityID)
        }

        package static func mcpCard(_ serverID: String) -> String {
            scopedID(Tokens.scope, Tokens.mcpCard, item: serverID)
        }

        package static func mcpDeleteButton(_ serverID: String) -> String {
            scopedID(Tokens.scope, Tokens.mcpDeleteButton, item: serverID)
        }

        package static func contextNodeRow(_ nodeID: String) -> String {
            scopedID(Tokens.scope, Tokens.contextNodeRow, item: nodeID)
        }

        package static func telemetryAgentTile(_ actorCode: String) -> String {
            scopedID(Tokens.scope, Tokens.telemetryAgentTile, item: actorCode)
        }
    }
}
