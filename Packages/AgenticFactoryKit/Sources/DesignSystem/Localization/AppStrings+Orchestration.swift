// ABOUTME: DesignSystem/Localization/AppStrings+Orchestration.swift
// ROLE: Типизированные строки локализации для карты-пульта Pipeline, субагентов, харнесса, MCP, графа контекста и телеметрии.
// BOUNDARIES: Чистый слой локализации DesignSystem поверх AppStrings.tr/trFormat без доменной логики и импортов Engine*.
// CONTEXT: Предоставляет централизованный EN/RU-словарь для всех виджетов и поповеров FeatureOrchestration.

import Foundation

package extension AppStrings {
    /// Localized copy for orchestration views: cognitive pipeline, subagents, harness, MCP, context graph, and
    /// telemetry.
    enum Orchestration {
        enum Keys {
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
            static let pipelineDepartmentManagement = "orchestration.pipeline.department.management"
            static let pipelineDepartmentManagementDescription = "orchestration.pipeline.department.management.description"
            static let pipelineDepartmentDiscovery = "orchestration.pipeline.department.discovery"
            static let pipelineDepartmentEngineering = "orchestration.pipeline.department.engineering"
            static let pipelineDepartmentQAAudit = "orchestration.pipeline.department.qaAudit"
            static let pipelineSubagentsDescription = "orchestration.pipeline.subagents.description"
            static let pipelineModelsTitle = "orchestration.pipeline.models.title"
            static let pipelineModelsDescription = "orchestration.pipeline.models.description"
            static let harnessAgentsDescription = "orchestration.harness.agents.description"
            static let harnessRulesDescription = "orchestration.harness.rules.description"
            static let harnessSkillsDescription = "orchestration.harness.skills.description"
            static let harnessHooksDescription = "orchestration.harness.hooks.description"
            static let harnessMCPDescription = "orchestration.harness.mcp.description"
            static let telemetryModelsDescription = "orchestration.telemetry.models.description"
            static let telemetryCacheTagFormat = "orchestration.telemetry.cacheTagFormat"
        }

        package static func pipelineSectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSectionTitle, manager: manager)
        }

        package static func pipelineEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineEmptyTitle, manager: manager)
        }

        package static func pipelineEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.pipelineEmptySubtitle,
                manager: manager
            )
        }

        package static func modelsTagLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.modelsTagLabel, manager: manager)
        }

        package static func modelsNotConnected(manager: LanguageManager? = nil) -> String {
            tr(Keys.modelsNotConnected, manager: manager)
        }

        package static func modelsPrimarySuffix(manager: LanguageManager? = nil) -> String {
            tr(Keys.modelsPrimarySuffix, manager: manager)
        }

        package static func modelsFallbackSuffix(manager: LanguageManager? = nil) -> String {
            tr(Keys.modelsFallbackSuffix, manager: manager)
        }

        package static func modelsPopoverSubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.modelsPopoverSubtitle,
                manager: manager
            )
        }

        package static func modelsPopoverAddModel(manager: LanguageManager? = nil) -> String {
            tr(Keys.modelsPopoverAddModel, manager: manager)
        }

        package static func subagentsSectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentsSectionTitle, manager: manager)
        }

        package static func subagentControlSubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.subagentControlSubtitle,
                manager: manager
            )
        }

        package static func subagentSleepResetButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentSleepResetButton, manager: manager)
        }

        package static func subagentStopButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentStopButton, manager: manager)
        }

        package static func subagentBriefTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentBriefTitle, manager: manager)
        }

        package static func subagentBriefSubtitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentBriefSubtitle, manager: manager)
        }

        package static func subagentNoBrief(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentNoBrief, manager: manager)
        }

        package static func subagentReadTag(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentReadTag, manager: manager)
        }

        package static func subagentModifiedTag(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentModifiedTag, manager: manager)
        }

        package static func subagentRecommendedTag(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentRecommendedTag, manager: manager)
        }

        package static func subagentQueriedTag(manager: LanguageManager? = nil) -> String {
            tr(Keys.subagentQueriedTag, manager: manager)
        }

        package static func harnessSectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessSectionTitle, manager: manager)
        }

        package static func harnessRulesGroup(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessRulesGroup, manager: manager)
        }

        package static func harnessSkillsGroup(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessSkillsGroup, manager: manager)
        }

        package static func harnessHooksGroup(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessHooksGroup, manager: manager)
        }

        package static func harnessEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessEmptyTitle, manager: manager)
        }

        package static func harnessEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.harnessEmptySubtitle,
                manager: manager
            )
        }

        package static func mcpSectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpSectionTitle, manager: manager)
        }

        package static func mcpSyncButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpSyncButton, manager: manager)
        }

        package static func mcpAddConnectorButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpAddConnectorButton, manager: manager)
        }

        package static func mcpDeleteConnectorButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpDeleteConnectorButton, manager: manager)
        }

        package static func mcpToolsTag(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpToolsTag, manager: manager)
        }

        package static func mcpEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.mcpEmptyTitle, manager: manager)
        }

        package static func mcpEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.mcpEmptySubtitle,
                manager: manager
            )
        }

        package static func contextSectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.contextSectionTitle, manager: manager)
        }

        package static func contextRefreshButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.contextRefreshButton, manager: manager)
        }

        package static func contextEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.contextEmptyTitle, manager: manager)
        }

        package static func contextEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.contextEmptySubtitle,
                manager: manager
            )
        }

        package static func contextTokens(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.contextTokensFormat, manager: manager, count)
        }

        package static func contextIssues(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.contextIssuesFormat, manager: manager, count)
        }

        package static func contextRelationsHeader(manager: LanguageManager? = nil) -> String {
            tr(Keys.contextRelationsHeader, manager: manager)
        }

        package static func contextTagsHeader(manager: LanguageManager? = nil) -> String {
            tr(Keys.contextTagsHeader, manager: manager)
        }

        package static func contextUntracked(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.contextUntrackedFormat, manager: manager, count)
        }

        package static func telemetrySectionTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetrySectionTitle, manager: manager)
        }

        package static func telemetryEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryEmptyTitle, manager: manager)
        }

        package static func telemetryEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.telemetryEmptySubtitle,
                manager: manager
            )
        }

        package static func telemetryInputTokens(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryInputTokens, manager: manager)
        }

        package static func telemetryOutputTokens(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryOutputTokens, manager: manager)
        }

        package static func telemetryCacheRead(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryCacheRead, manager: manager)
        }

        package static func telemetryCacheCreation(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryCacheCreation, manager: manager)
        }

        package static func telemetrySavedLocallyPrefix(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetrySavedLocallyPrefix, manager: manager)
        }

        package static func telemetryContoursHeader(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContoursHeader, manager: manager)
        }

        package static func telemetryContourBranch(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContourBranch, manager: manager)
        }

        package static func telemetryContourProgressive(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContourProgressive, manager: manager)
        }

        package static func telemetryContourReadCache(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContourReadCache, manager: manager)
        }

        package static func telemetryContourCompaction(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContourCompaction, manager: manager)
        }

        package static func telemetryContourPinnedPrompt(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryContourPinnedPrompt, manager: manager)
        }

        package static func errorTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryErrorTitle, manager: manager)
        }

        package static func pipelineModeLoop(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineModeLoop, manager: manager)
        }

        package static func pipelineModeGraph(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineModeGraph, manager: manager)
        }

        package static func pipelineCascadeStop(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineCascadeStop, manager: manager)
        }

        package static func pipelineHarnessSkills(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessSkills, manager: manager)
        }

        package static func pipelineHarnessRules(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessRules, manager: manager)
        }

        package static func pipelineHarnessHooks(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessHooks, manager: manager)
        }

        package static func pipelineHarnessMCP(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessMCP, manager: manager)
        }

        package static func pipelineHarnessEmptyCategory(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessEmptyCategory, manager: manager)
        }

        package static func pipelineHarnessScopeLocal(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessScopeLocal, manager: manager)
        }

        package static func pipelineHarnessScopeGlobal(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineHarnessScopeGlobal, manager: manager)
        }

        package static func pipelineDepartmentManagement(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineDepartmentManagement, manager: manager)
        }

        package static func pipelineDepartmentManagementDescription(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineDepartmentManagementDescription, manager: manager)
        }

        package static func pipelineDepartmentDiscovery(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineDepartmentDiscovery, manager: manager)
        }

        package static func pipelineDepartmentEngineering(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineDepartmentEngineering, manager: manager)
        }

        package static func pipelineDepartmentQAAudit(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineDepartmentQAAudit, manager: manager)
        }

        package static func pipelineSubagentsDescription(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineSubagentsDescription, manager: manager)
        }

        package static func pipelineModelsTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineModelsTitle, manager: manager)
        }

        package static func pipelineModelsDescription(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineModelsDescription, manager: manager)
        }

        package static func harnessAgentsDescription(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessAgentsDescription, manager: manager)
        }

        package static func harnessRulesDescription(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessRulesDescription, manager: manager)
        }

        package static func harnessSkillsDescription(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessSkillsDescription, manager: manager)
        }

        package static func harnessHooksDescription(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessHooksDescription, manager: manager)
        }

        package static func harnessMCPDescription(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessMCPDescription, manager: manager)
        }

        package static func telemetryModelsDescription(manager: LanguageManager? = nil) -> String {
            tr(Keys.telemetryModelsDescription, manager: manager)
        }

        package static func telemetryCacheTag(_ percent: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.telemetryCacheTagFormat, manager: manager, percent)
        }
    }
}
