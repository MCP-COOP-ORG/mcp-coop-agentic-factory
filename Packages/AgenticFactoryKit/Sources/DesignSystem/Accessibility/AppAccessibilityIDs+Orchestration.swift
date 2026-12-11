// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Orchestration.swift
// ROLE: Канонические идентификаторы доступности для виджетов оркестрации (Pipeline, субагенты, харнесс, MCP, граф контекста и телеметрия).
// BOUNDARIES: Формирует идентификаторы строго через AppAccessibilityIDs.scopedID без ручной конкатенации строк.
// CONTEXT: Обеспечивает стабильные UI-якоря для тестирования и доступности всех контролов FeatureOrchestration.

package import Foundation

package extension AppAccessibilityIDs {
    /// Accessibility identifiers for cognitive pipeline, subagents, harness, MCP, context graph, and telemetry
    /// controls.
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
            static let contextGraphCanvas = "context.graph.canvas"
            static let contextGraphTooltip = "context.graph.tooltip"
            static let contextGraphNodePopover = "context.graph.nodePopover"
            static let contextGraphBottomBar = "context.graph.bottomBar"
            static let contextGraphFooterBar = "context.graph.footerBar"
            static let contextGraphIssuesToggle = "context.graph.issuesToggle"
            static let contextGraphDepthOption = "context.graph.depthOption"
            static let contextGraphLensPicker = "context.graph.lensPicker"
            static let contextGraphFilterButton = "context.graph.filterButton"
            static let contextGraphFilterPopover = "context.graph.filterPopover"
            static let contextGraphZoomOutButton = "context.graph.zoomOut"
            static let contextGraphFitButton = "context.graph.fit"
            static let contextGraphZoomInButton = "context.graph.zoomIn"
            static let contextGraphOpenObsidianButton = "context.graph.openObsidian"
            static let contextGraphLocalFocusButton = "context.graph.localFocus"
            static let contextGraphMentionButton = "context.graph.mention"
            static let contextGraphSteeringSection = "context.graph.steeringSection"
            static let contextGraphSteeringModeButton = "context.graph.steeringModeButton"
            static let telemetrySummaryCard = "telemetry.summaryCard"
            static let telemetryAgentTile = "telemetry.agentTile"
            static let telemetryChartZone = "telemetry.zone.chart"
            static let telemetryTurnResetButton = "telemetry.chart.resetTurnButton"
            static let telemetryGroupingPicker = "telemetry.chart.groupingPicker"
            static let telemetrySummaryBar = "telemetry.chart.summaryBar"
            static let telemetryHoverTooltip = "telemetry.chart.hoverTooltip"
            static let telemetryModelRingsRibbon = "telemetry.zone.modelRings"
            static let telemetryModelFilterResetButton = "telemetry.modelRing.resetFilterButton"
            static let telemetryModelRingCard = "telemetry.modelRing.card"
            static let telemetryModelRingPinButton = "telemetry.modelRing.pinButton"
            static let telemetryModelRingDetailsButton = "telemetry.modelRing.detailsButton"
            static let telemetryModelQuotaPopover = "telemetry.modelRing.quotaPopover"
            static let telemetryModelResetDailyQuotaButton = "telemetry.modelRing.resetDailyQuotaButton"
            static let telemetryAnalyticsDeck = "telemetry.zone.analytics"
            static let telemetryABGuardCard = "telemetry.abGuard.card"
            static let telemetryABGuardRunButton = "telemetry.abGuard.runButton"
            static let telemetryABGuardBaselineButton = "telemetry.abGuard.baselineButton"
            static let telemetryABGuardVerdictBadge = "telemetry.abGuard.verdictBadge"
            static let telemetryAmbientStatusBadge = "telemetry.ambient.statusBadge"
            static let telemetryTurnTraceSection = "telemetry.zone.turnTrace"
            static let telemetryTurnTraceClearButton = "telemetry.turnTrace.clearButton"
            static let pipelineMainCard = "pipeline.main.card"
            static let pipelineModePicker = "pipeline.main.modePicker"
            static let pipelineCascadeStopButton = "pipeline.main.cascadeStopButton"
            static let pipelineHarnessChip = "pipeline.main.harnessChip"
            static let pipelineHarnessPopover = "pipeline.main.harnessPopover"
            static let pipelineSubagentGrid = "pipeline.subagent.grid"
            static let pipelineSubagentPinButton = "pipeline.subagent.pinButton"
            static let pipelineSubagentInspectorPopover = "pipeline.subagent.inspectorPopover"
            static let pipelineSlotResetButton = "pipeline.slot.resetButton"
            static let pipelineModelMoveUpButton = "pipeline.model.moveUp"
            static let pipelineModelMoveDownButton = "pipeline.model.moveDown"
            static let pipelineAgentTreeNode = "pipeline.agentTree.node"
            static let pipelineAgentDismissButton = "pipeline.agentTree.dismissButton"
            static let pipelineAgentInspectorButton = "pipeline.agentTree.inspectorButton"
            static let learnedGuardrailsZone = "harness.learnedGuardrails.zone"
            static let learnedGuardrailsAutoInjectToggle = "harness.learnedGuardrails.autoInjectToggle"
            static let learnedGuardrailRow = "harness.learnedGuardrails.row"
            static let learnedGuardrailApproveButton = "harness.learnedGuardrails.approveButton"
            static let learnedGuardrailDismissButton = "harness.learnedGuardrails.dismissButton"
            static let learnedGuardrailDeleteButton = "harness.learnedGuardrails.deleteButton"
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
        package static let contextGraphCanvas = scopedID(Tokens.scope, Tokens.contextGraphCanvas)
        package static let contextGraphTooltip = scopedID(Tokens.scope, Tokens.contextGraphTooltip)
        package static let contextGraphNodePopover = scopedID(Tokens.scope, Tokens.contextGraphNodePopover)
        package static let contextGraphBottomBar = scopedID(Tokens.scope, Tokens.contextGraphBottomBar)
        package static let contextGraphFooterBar = scopedID(Tokens.scope, Tokens.contextGraphFooterBar)
        package static let contextGraphIssuesToggle = scopedID(Tokens.scope, Tokens.contextGraphIssuesToggle)

        package static func contextGraphDepthOption(_ value: String) -> String {
            scopedID(Tokens.scope, Tokens.contextGraphDepthOption, item: value)
        }

        package static let contextGraphLensPicker = scopedID(Tokens.scope, Tokens.contextGraphLensPicker)
        package static let contextGraphFilterButton = scopedID(Tokens.scope, Tokens.contextGraphFilterButton)
        package static let contextGraphFilterPopover = scopedID(Tokens.scope, Tokens.contextGraphFilterPopover)
        package static let contextGraphZoomOutButton = scopedID(Tokens.scope, Tokens.contextGraphZoomOutButton)
        package static let contextGraphFitButton = scopedID(Tokens.scope, Tokens.contextGraphFitButton)
        package static let contextGraphZoomInButton = scopedID(Tokens.scope, Tokens.contextGraphZoomInButton)
        package static let contextGraphOpenObsidianButton = scopedID(
            Tokens.scope,
            Tokens.contextGraphOpenObsidianButton
        )
        package static let contextGraphLocalFocusButton = scopedID(Tokens.scope, Tokens.contextGraphLocalFocusButton)
        package static let contextGraphMentionButton = scopedID(Tokens.scope, Tokens.contextGraphMentionButton)
        package static let contextGraphSteeringSection = scopedID(Tokens.scope, Tokens.contextGraphSteeringSection)

        package static func contextGraphSteeringModeButton(_ modeKey: String) -> String {
            scopedID(Tokens.scope, Tokens.contextGraphSteeringModeButton, item: modeKey)
        }

        package static let telemetrySummaryCard = scopedID(Tokens.scope, Tokens.telemetrySummaryCard)
        package static let telemetryChartZone = scopedID(Tokens.scope, Tokens.telemetryChartZone)
        package static let telemetryTurnResetButton = scopedID(Tokens.scope, Tokens.telemetryTurnResetButton)
        package static let telemetryGroupingPicker = scopedID(Tokens.scope, Tokens.telemetryGroupingPicker)
        package static let telemetrySummaryBar = scopedID(Tokens.scope, Tokens.telemetrySummaryBar)
        package static let telemetryHoverTooltip = scopedID(Tokens.scope, Tokens.telemetryHoverTooltip)
        package static let telemetryModelRingsRibbon = scopedID(Tokens.scope, Tokens.telemetryModelRingsRibbon)
        package static let telemetryModelFilterResetButton = scopedID(
            Tokens.scope,
            Tokens.telemetryModelFilterResetButton
        )
        package static let telemetryAnalyticsDeck = scopedID(Tokens.scope, Tokens.telemetryAnalyticsDeck)
        package static let telemetryABGuardCard = scopedID(Tokens.scope, Tokens.telemetryABGuardCard)
        package static let telemetryABGuardRunButton = scopedID(Tokens.scope, Tokens.telemetryABGuardRunButton)
        package static let telemetryABGuardBaselineButton = scopedID(
            Tokens.scope,
            Tokens.telemetryABGuardBaselineButton
        )
        package static let telemetryABGuardVerdictBadge = scopedID(
            Tokens.scope,
            Tokens.telemetryABGuardVerdictBadge
        )
        package static let telemetryAmbientStatusBadge = scopedID(Tokens.scope, Tokens.telemetryAmbientStatusBadge)
        package static let telemetryTurnTraceSection = scopedID(Tokens.scope, Tokens.telemetryTurnTraceSection)
        package static let telemetryTurnTraceClearButton = scopedID(Tokens.scope, Tokens.telemetryTurnTraceClearButton)

        package static func telemetryModelRingCard(_ modelKey: String) -> String {
            scopedID(Tokens.scope, Tokens.telemetryModelRingCard, item: modelKey)
        }

        package static func telemetryModelRingPinButton(_ modelKey: String) -> String {
            scopedID(Tokens.scope, Tokens.telemetryModelRingPinButton, item: modelKey)
        }

        package static func telemetryModelRingDetailsButton(_ modelKey: String) -> String {
            scopedID(Tokens.scope, Tokens.telemetryModelRingDetailsButton, item: modelKey)
        }

        package static func telemetryModelQuotaPopover(_ modelKey: String) -> String {
            scopedID(Tokens.scope, Tokens.telemetryModelQuotaPopover, item: modelKey)
        }

        package static func telemetryModelResetDailyQuotaButton(_ modelKey: String) -> String {
            scopedID(Tokens.scope, Tokens.telemetryModelResetDailyQuotaButton, item: modelKey)
        }

        package static let pipelineMainCard = scopedID(Tokens.scope, Tokens.pipelineMainCard)
        package static let pipelineModePicker = scopedID(Tokens.scope, Tokens.pipelineModePicker)
        package static let pipelineCascadeStopButton = scopedID(Tokens.scope, Tokens.pipelineCascadeStopButton)
        package static let pipelineSubagentGrid = scopedID(Tokens.scope, Tokens.pipelineSubagentGrid)

        package static func pipelineHarnessChip(_ category: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineHarnessChip, item: category)
        }

        package static func pipelineHarnessPopover(_ category: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineHarnessPopover, item: category)
        }

        package static func pipelineSubagentPinButton(_ actorCode: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineSubagentPinButton, item: actorCode)
        }

        package static func pipelineSubagentInspectorPopover(_ actorCode: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineSubagentInspectorPopover, item: actorCode)
        }

        package static func pipelineSlotResetButton(_ rawCode: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineSlotResetButton, item: rawCode)
        }

        package static func pipelineModelMoveUpButton(_ modelID: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineModelMoveUpButton, item: modelID)
        }

        package static func pipelineModelMoveDownButton(_ modelID: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineModelMoveDownButton, item: modelID)
        }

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

        package static func pipelineAgentTreeNode(_ agentID: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineAgentTreeNode, item: agentID)
        }

        package static func pipelineAgentDismissButton(_ agentID: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineAgentDismissButton, item: agentID)
        }

        package static func pipelineAgentInspectorButton(_ agentID: String) -> String {
            scopedID(Tokens.scope, Tokens.pipelineAgentInspectorButton, item: agentID)
        }

        package static let learnedGuardrailsZone = scopedID(Tokens.scope, Tokens.learnedGuardrailsZone)
        package static let learnedGuardrailsAutoInjectToggle = scopedID(
            Tokens.scope,
            Tokens.learnedGuardrailsAutoInjectToggle
        )

        package static func learnedGuardrailRow(_ lessonID: UUID) -> String {
            scopedID(Tokens.scope, Tokens.learnedGuardrailRow, item: lessonID.uuidString)
        }

        package static func learnedGuardrailApproveButton(_ lessonID: UUID) -> String {
            scopedID(Tokens.scope, Tokens.learnedGuardrailApproveButton, item: lessonID.uuidString)
        }

        package static func learnedGuardrailDismissButton(_ lessonID: UUID) -> String {
            scopedID(Tokens.scope, Tokens.learnedGuardrailDismissButton, item: lessonID.uuidString)
        }

        package static func learnedGuardrailDeleteButton(_ lessonID: UUID) -> String {
            scopedID(Tokens.scope, Tokens.learnedGuardrailDeleteButton, item: lessonID.uuidString)
        }
    }
}
