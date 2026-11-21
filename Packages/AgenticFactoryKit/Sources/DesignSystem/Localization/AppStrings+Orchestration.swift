// ABOUTME: DesignSystem/Localization/AppStrings+Orchestration.swift
// ROLE: Типизированные строки локализации для карты-пульта Pipeline, субагентов, харнесса, MCP, графа контекста и телеметрии.
// BOUNDARIES: Чистый слой локализации DesignSystem поверх AppStrings.tr/trFormat без доменной логики и импортов Engine*.
// CONTEXT: Предоставляет централизованный EN/RU-словарь для всех виджетов и поповеров FeatureOrchestration.

import Foundation

package extension AppStrings {
    /// Localized copy for orchestration views: cognitive pipeline, subagents, harness, MCP, context graph, and
    /// telemetry.
    enum Orchestration {
        private enum Keys {
            static let pipelineSectionTitle = "orchestration.pipeline.sectionTitle"
            static let pipelineEmptyTitle = "orchestration.pipeline.emptyTitle"
            static let pipelineEmptySubtitle = "orchestration.pipeline.emptySubtitle"
            static let modelsTagLabel = "workspace.models.tagLabel"
            static let modelsNotConnected = "workspace.models.notConnected"
            static let modelsPrimarySuffix = "workspace.models.primarySuffix"
            static let modelsFallbackSuffix = "workspace.models.fallbackSuffix"
            static let modelsPopoverSubtitle = "workspace.models.popover.subtitle"
            static let modelsPopoverAddModel = "workspace.models.popover.addModelButton"
            static let subagentsSectionTitle = "orchestration.subagents.sectionTitle"
            static let subagentControlSubtitle = "workspace.subagent.controlCard.subtitle"
            static let subagentSleepResetButton = "workspace.subagent.controlCard.sleepResetButton"
            static let subagentStopButton = "workspace.subagent.controlCard.stopButton"
            static let subagentBriefTitle = "workspace.subagent.context.briefTitle"
            static let subagentBriefSubtitle = "workspace.subagent.context.briefSubtitle"
            static let subagentNoBrief = "orchestration.subagent.noBrief"
            static let subagentReadTag = "workspace.subagent.context.fileReadTag"
            static let subagentModifiedTag = "workspace.subagent.context.fileModifiedTag"
            static let subagentRecommendedTag = "workspace.subagent.context.recommendedTag"
            static let subagentQueriedTag = "workspace.subagent.context.queriedTag"

            static let harnessSectionTitle = "orchestration.harness.sectionTitle"
            static let harnessRulesGroup = "orchestration.harness.rulesGroup"
            static let harnessSkillsGroup = "orchestration.harness.skillsGroup"
            static let harnessHooksGroup = "orchestration.harness.hooksGroup"
            static let harnessEmptyTitle = "orchestration.harness.emptyTitle"
            static let harnessEmptySubtitle = "orchestration.harness.emptySubtitle"

            static let mcpSectionTitle = "orchestration.mcp.sectionTitle"
            static let mcpSyncButton = "orchestration.mcp.syncButton"
            static let mcpAddConnectorButton = "orchestration.mcp.addConnectorButton"
            static let mcpDeleteConnectorButton = "orchestration.mcp.deleteConnectorButton"
            static let mcpToolsTag = "workspace.mcp.toolsTag"
            static let mcpEmptyTitle = "orchestration.mcp.emptyTitle"
            static let mcpEmptySubtitle = "orchestration.mcp.emptySubtitle"

            static let contextSectionTitle = "orchestration.context.sectionTitle"
            static let contextRefreshButton = "orchestration.context.refreshButton"
            static let contextEmptyTitle = "orchestration.context.emptyTitle"
            static let contextEmptySubtitle = "orchestration.context.emptySubtitle"
            static let contextTokensFormat = "orchestration.context.tokensFormat"
            static let contextIssuesFormat = "orchestration.context.issuesFormat"
            static let contextRelationsHeader = "orchestration.context.relationsHeader"
            static let contextTagsHeader = "orchestration.context.tagsHeader"
            static let contextUntrackedFormat = "orchestration.context.untrackedFormat"

            static let telemetrySectionTitle = "orchestration.telemetry.sectionTitle"
            static let telemetryEmptyTitle = "orchestration.telemetry.emptyTitle"
            static let telemetryEmptySubtitle = "orchestration.telemetry.emptySubtitle"
            static let telemetryInputTokens = "orchestration.telemetry.inputTokens"
            static let telemetryOutputTokens = "orchestration.telemetry.outputTokens"
            static let telemetryCacheRead = "orchestration.telemetry.cacheRead"
            static let telemetryCacheCreation = "orchestration.telemetry.cacheCreation"
            static let telemetrySavedLocallyPrefix = "telemetry.savedLocally.prefix"
            static let telemetryContoursHeader = "orchestration.telemetry.contoursHeader"
            static let telemetryContourBranch = "orchestration.telemetry.contour.branch"
            static let telemetryContourProgressive = "orchestration.telemetry.contour.progressive"
            static let telemetryContourReadCache = "orchestration.telemetry.contour.readCache"
            static let telemetryContourCompaction = "orchestration.telemetry.contour.compaction"
            static let telemetryContourPinnedPrompt = "orchestration.telemetry.contour.pinnedPrompt"
            static let telemetryErrorTitle = "orchestration.error.title"

            static let pipelineModeLoop = "orchestration.pipeline.mode.loop"
            static let pipelineModeGraph = "orchestration.pipeline.mode.graph"
            static let pipelineCascadeStop = "orchestration.pipeline.cascadeStop"
            static let pipelineHarnessSkills = "orchestration.pipeline.harness.skills"
            static let pipelineHarnessRules = "orchestration.pipeline.harness.rules"
            static let pipelineHarnessHooks = "orchestration.pipeline.harness.hooks"
            static let pipelineHarnessMCP = "orchestration.pipeline.harness.mcp"
            static let pipelineHarnessEmptyCategory = "orchestration.pipeline.harness.emptyCategory"
            static let pipelineHarnessScopeLocal = "orchestration.pipeline.harness.scopeLocal"
            static let pipelineHarnessScopeGlobal = "orchestration.pipeline.harness.scopeGlobal"
            static let pipelineSubagentPinTooltip = "orchestration.pipeline.subagent.pinTooltip"
            static let pipelineSubagentSleepShort = "orchestration.pipeline.subagent.sleepShort"
            static let pipelineSubagentPermissionsTitle = "orchestration.pipeline.subagent.permissionsTitle"
            static let pipelineSubagentReadOnly = "orchestration.pipeline.subagent.readOnly"
            static let pipelineSubagentWriteAllowed = "orchestration.pipeline.subagent.writeAllowed"
            static let pipelineSubagentMCPInherited = "orchestration.pipeline.subagent.mcpInherited"
            static let pipelineSubagentMCPReadOnly = "orchestration.pipeline.subagent.mcpReadOnly"
            static let pipelineSubagentMCPDisabled = "orchestration.pipeline.subagent.mcpDisabled"
            static let pipelineSubagentWarmMemoryTitle = "orchestration.pipeline.subagent.warmMemoryTitle"
            static let pipelineSubagentWarmMemoryEmpty = "orchestration.pipeline.subagent.warmMemoryEmpty"
            static let pipelineSlotSessionOverride = "orchestration.pipeline.slot.sessionOverride"
            static let pipelineSlotResetToGlobal = "orchestration.pipeline.slot.resetToGlobal"
            static let pipelineSlotDefaultBadge = "orchestration.pipeline.slot.defaultBadge"
            static let pipelineSlotDecisionSkipped = "orchestration.pipeline.slot.degradation.decisionSkipped"
            static let pipelineSlotExecutionHandledByThinking = "orchestration.pipeline.slot.degradation.executionHandledByThinking"
            static let pipelineSlotThinkingDisconnected = "orchestration.pipeline.slot.degradation.thinkingDisconnected"
            static let pipelineSlotModelsCountFormat = "orchestration.pipeline.slot.modelsCountFormat"
            static let pipelineSlotMoveUp = "orchestration.pipeline.slot.moveUp"
            static let pipelineSlotMoveDown = "orchestration.pipeline.slot.moveDown"
        }

        package static func pipelineSectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSectionTitle, default: "Cognitive Pipeline", manager: manager)
        }

        package static func pipelineEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineEmptyTitle, default: "No Active Pipeline", manager: manager)
        }

        package static func pipelineEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.pipelineEmptySubtitle,
                default: "Start or select a session to configure cognitive model slots.",
                manager: manager
            )
        }

        package static func modelsTagLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.modelsTagLabel, default: "Models", manager: manager)
        }

        package static func modelsNotConnected(manager: LanguageManager? = nil) -> String {
            tr(Keys.modelsNotConnected, default: "Not Connected", manager: manager)
        }

        package static func modelsPrimarySuffix(manager: LanguageManager? = nil) -> String {
            tr(Keys.modelsPrimarySuffix, default: "Primary", manager: manager)
        }

        package static func modelsFallbackSuffix(manager: LanguageManager? = nil) -> String {
            tr(Keys.modelsFallbackSuffix, default: "Fallback", manager: manager)
        }

        package static func modelsPopoverSubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.modelsPopoverSubtitle,
                default: "Select active models for this module (top model is primary, others act as fallback).",
                manager: manager
            )
        }

        package static func modelsPopoverAddModel(manager: LanguageManager? = nil) -> String {
            tr(Keys.modelsPopoverAddModel, default: "Add Model in Settings…", manager: manager)
        }

        package static func subagentsSectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentsSectionTitle, default: "Subagents", manager: manager)
        }

        package static func subagentControlSubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.subagentControlSubtitle,
                default: "Subagents are orchestrated by [MA] via delegate_subagent. Inspect this specialist's live trace and scoped context, or manage its session lifecycle.",
                manager: manager
            )
        }

        package static func subagentSleepResetButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentSleepResetButton, default: "Sleep (Reset Memory)", manager: manager)
        }

        package static func subagentStopButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentStopButton, default: "Stop", manager: manager)
        }

        package static func subagentBriefTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentBriefTitle, default: "Delegated Task Brief", manager: manager)
        }

        package static func subagentBriefSubtitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentBriefSubtitle, default: "Scoped task brief from [MA] Orchestrator", manager: manager)
        }

        package static func subagentNoBrief(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentNoBrief, default: "No active task delegated yet.", manager: manager)
        }

        package static func subagentReadTag(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentReadTag, default: "Read", manager: manager)
        }

        package static func subagentModifiedTag(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentModifiedTag, default: "Modified", manager: manager)
        }

        package static func subagentRecommendedTag(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentRecommendedTag, default: "Recommended", manager: manager)
        }

        package static func subagentQueriedTag(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentQueriedTag, default: "Queried", manager: manager)
        }

        package static func harnessSectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessSectionTitle, default: "Harness Capabilities", manager: manager)
        }

        package static func harnessRulesGroup(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessRulesGroup, default: "Rules", manager: manager)
        }

        package static func harnessSkillsGroup(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessSkillsGroup, default: "Skills", manager: manager)
        }

        package static func harnessHooksGroup(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessHooksGroup, default: "Hooks", manager: manager)
        }

        package static func harnessEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessEmptyTitle, default: "No Harness Items", manager: manager)
        }

        package static func harnessEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.harnessEmptySubtitle,
                default: "Rules, AAIF skills, and lifecycle hooks discovered in your workspace will appear here.",
                manager: manager
            )
        }

        package static func mcpSectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpSectionTitle, default: "MCP Connectors", manager: manager)
        }

        package static func mcpSyncButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpSyncButton, default: "Sync", manager: manager)
        }

        package static func mcpAddConnectorButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpAddConnectorButton, default: "Add Connector", manager: manager)
        }

        package static func mcpDeleteConnectorButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpDeleteConnectorButton, default: "Remove", manager: manager)
        }

        package static func mcpToolsTag(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpToolsTag, default: "Tools", manager: manager)
        }

        package static func mcpEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpEmptyTitle, default: "No MCP Connectors", manager: manager)
        }

        package static func mcpEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.mcpEmptySubtitle,
                default: "Add an MCP server to expose external tools and resources to your agents.",
                manager: manager
            )
        }

        package static func contextSectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.contextSectionTitle, default: "Context Graph", manager: manager)
        }

        package static func contextRefreshButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.contextRefreshButton, default: "Refresh", manager: manager)
        }

        package static func contextEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.contextEmptyTitle, default: "No Context Graph Found", manager: manager)
        }

        package static func contextEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.contextEmptySubtitle,
                default: "Refresh to scan .context/ nodes, relations, and AST symbols.",
                manager: manager
            )
        }

        package static func contextTokens(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.contextTokensFormat, default: "%d tok", manager: manager, count)
        }

        package static func contextIssues(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.contextIssuesFormat, default: "%d issues", manager: manager, count)
        }

        package static func contextRelationsHeader(manager: LanguageManager? = nil) -> String {
            tr(Keys.contextRelationsHeader, default: "Relations", manager: manager)
        }

        package static func contextTagsHeader(manager: LanguageManager? = nil) -> String {
            tr(Keys.contextTagsHeader, default: "Tags", manager: manager)
        }

        package static func contextUntracked(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.contextUntrackedFormat, default: "%d untracked Swift files", manager: manager, count)
        }

        package static func telemetrySectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetrySectionTitle, default: "LLM & Cache Telemetry", manager: manager)
        }

        package static func telemetryEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryEmptyTitle, default: "No Telemetry Recorded", manager: manager)
        }

        package static func telemetryEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.telemetryEmptySubtitle,
                default: "Run an agent turn to inspect token usage and KV-cache contour savings.",
                manager: manager
            )
        }

        package static func telemetryInputTokens(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryInputTokens, default: "Input Tokens", manager: manager)
        }

        package static func telemetryOutputTokens(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryOutputTokens, default: "Output Tokens", manager: manager)
        }

        package static func telemetryCacheRead(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryCacheRead, default: "Cache Read", manager: manager)
        }

        package static func telemetryCacheCreation(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryCacheCreation, default: "Cache Write", manager: manager)
        }

        package static func telemetrySavedLocallyPrefix(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetrySavedLocallyPrefix, default: "Saved Locally (Contours #2–#5): ", manager: manager)
        }

        package static func telemetryContoursHeader(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContoursHeader, default: "5-Contour KV-Cache Breakdown", manager: manager)
        }

        package static func telemetryContourBranch(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContourBranch, default: "Branch Isolation", manager: manager)
        }

        package static func telemetryContourProgressive(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContourProgressive, default: "Progressive Disclosure", manager: manager)
        }

        package static func telemetryContourReadCache(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContourReadCache, default: "SHA-256 Read Cache", manager: manager)
        }

        package static func telemetryContourCompaction(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContourCompaction, default: "Masking Compaction", manager: manager)
        }

        package static func telemetryContourPinnedPrompt(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContourPinnedPrompt, default: "Pinned System Prompt", manager: manager)
        }

        package static func errorTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryErrorTitle, default: "Orchestration Error", manager: manager)
        }

        package static func pipelineModeLoop(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineModeLoop, default: "Loop", manager: manager)
        }

        package static func pipelineModeGraph(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineModeGraph, default: "Graph", manager: manager)
        }

        package static func pipelineCascadeStop(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineCascadeStop, default: "Stop", manager: manager)
        }

        package static func pipelineHarnessSkills(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessSkills, default: "Skills", manager: manager)
        }

        package static func pipelineHarnessRules(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessRules, default: "Rules", manager: manager)
        }

        package static func pipelineHarnessHooks(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessHooks, default: "Hooks", manager: manager)
        }

        package static func pipelineHarnessMCP(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessMCP, default: "MCP", manager: manager)
        }

        package static func pipelineHarnessEmptyCategory(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessEmptyCategory, default: "No active items in this category.", manager: manager)
        }

        package static func pipelineHarnessScopeLocal(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessScopeLocal, default: "Local", manager: manager)
        }

        package static func pipelineHarnessScopeGlobal(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessScopeGlobal, default: "Global", manager: manager)
        }

        package static func pipelineSubagentPinTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentPinTooltip, default: "Pin subagent to top", manager: manager)
        }

        package static func pipelineSubagentSleepShort(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentSleepShort, default: "Sleep", manager: manager)
        }

        package static func pipelineSubagentPermissionsTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentPermissionsTitle, default: "Role Permissions", manager: manager)
        }

        package static func pipelineSubagentReadOnly(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentReadOnly, default: "Read-Only FS", manager: manager)
        }

        package static func pipelineSubagentWriteAllowed(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentWriteAllowed, default: "Write FS", manager: manager)
        }

        package static func pipelineSubagentMCPInherited(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentMCPInherited, default: "MCP: Inherited", manager: manager)
        }

        package static func pipelineSubagentMCPReadOnly(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentMCPReadOnly, default: "MCP: Read-Only", manager: manager)
        }

        package static func pipelineSubagentMCPDisabled(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentMCPDisabled, default: "MCP: Disabled", manager: manager)
        }

        package static func pipelineSubagentWarmMemoryTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentWarmMemoryTitle, default: "Warm Memory (KV-Cache)", manager: manager)
        }

        package static func pipelineSubagentWarmMemoryEmpty(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentWarmMemoryEmpty, default: "Cold (0 tok)", manager: manager)
        }

        package static func pipelineSlotSessionOverride(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSlotSessionOverride, default: "Session", manager: manager)
        }

        package static func pipelineSlotResetToGlobal(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSlotResetToGlobal, default: "Reset to Global", manager: manager)
        }

        package static func pipelineSlotDefaultBadge(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSlotDefaultBadge, default: "Default", manager: manager)
        }

        package static func pipelineSlotDecisionSkipped(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSlotDecisionSkipped, default: "Skipped in Graph", manager: manager)
        }

        package static func pipelineSlotExecutionHandledByThinking(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSlotExecutionHandledByThinking, default: "Handled by [THK]", manager: manager)
        }

        package static func pipelineSlotThinkingDisconnected(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSlotThinkingDisconnected, default: "No active model", manager: manager)
        }

        package static func pipelineSlotModelsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.pipelineSlotModelsCountFormat, default: "Models (%d)", manager: manager, count)
        }

        package static func pipelineSlotMoveUp(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSlotMoveUp, default: "Move priority up", manager: manager)
        }

        package static func pipelineSlotMoveDown(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSlotMoveDown, default: "Move priority down", manager: manager)
        }
    }
}
