// ABOUTME: DesignSystem/Localization/AppStrings+ContextGraph.swift
// ROLE: Типизированные EN/RU строки локализации для карты контекста Context Graph Mission Map (линзы, фильтры, паспорт узла, контроллер).
// BOUNDARIES: Чистый слой локализации DesignSystem поверх AppStrings.tr/trFormat без доменной логики и импортов Engine*.
// CONTEXT: Дополняет AppStrings+Orchestration.swift без превышения потолка размера файла.

import Foundation

package extension AppStrings {
    /// Локализованные строки для контроллеров, линз, фильтров и паспорта узла Context Graph Mission Map.
    enum ContextGraph {
        private enum Keys {
            static let lensArchitecture = "orchestration.context.lens.architecture"
            static let lensTokens = "orchestration.context.lens.tokens"
            static let lensHealthAndLive = "orchestration.context.lens.healthAndLive"

            static let filterButton = "orchestration.context.filter.button"
            static let filterTitle = "orchestration.context.filter.title"
            static let filterSearchPlaceholder = "orchestration.context.filter.searchPlaceholder"
            static let filterEntityTypes = "orchestration.context.filter.entityTypes"
            static let filterOnlyWithIssues = "orchestration.context.filter.onlyWithIssues"
            static let filterMaxDepth = "orchestration.context.filter.maxDepth"
            static let filterAllDepths = "orchestration.context.filter.allDepths"
            static let filterActorScope = "orchestration.context.filter.actorScope"
            static let filterAllActors = "orchestration.context.filter.allActors"
            static let filterReset = "orchestration.context.filter.reset"

            static let zoomOut = "orchestration.context.zoomOut"
            static let zoomIn = "orchestration.context.zoomIn"
            static let fitToScreen = "orchestration.context.fitToScreen"
            static let tokenBudgetFormat = "orchestration.context.tokenBudgetFormat"
            static let untrackedPopoverTitle = "orchestration.context.untrackedPopoverTitle"

            static let nodeFilesAndTests = "orchestration.context.node.filesAndTests"
            static let nodeOpenInObsidian = "orchestration.context.node.openInObsidian"
            static let nodeLocalFocus = "orchestration.context.node.localFocus"
            static let nodeMention = "orchestration.context.node.mention"
            static let nodeMissingTag = "orchestration.context.node.missingTag"
            static let nodeQueryTokensFormat = "orchestration.context.node.queryTokensFormat"
            static let nodeHitsFormat = "orchestration.context.node.hitsFormat"
            static let nodePinTooltip = "orchestration.context.node.pinTooltip"
            static let nodeUnpinTooltip = "orchestration.context.node.unpinTooltip"
            static let filteredEmptyTitle = "orchestration.context.filteredEmptyTitle"
            static let filteredEmptySubtitle = "orchestration.context.filteredEmptySubtitle"
            static let footerIssues = "orchestration.context.footer.issues"
            static let footerIssuesFormat = "orchestration.context.footer.issuesFormat"
            static let footerDepthTooltipFormat = "orchestration.context.footer.depthTooltipFormat"
            static let footerResetAndRefreshTooltip = "orchestration.context.footer.resetAndRefreshTooltip"
            static let nodeSteeringTitle = "orchestration.context.node.steeringTitle"
            static let nodeSteeringDefault = "orchestration.context.node.steeringDefault"
            static let nodeSteeringWrite = "orchestration.context.node.steeringWrite"
            static let nodeSteeringRead = "orchestration.context.node.steeringRead"
            static let nodeSteeringFreeze = "orchestration.context.node.steeringFreeze"
            static let nodeHandoffTouchesFormat = "orchestration.context.node.handoffTouchesFormat"
            static let nodeActiveAgentsFormat = "orchestration.context.node.activeAgentsFormat"
        }

        private enum Defaults {
            static let lensArchitecture = "Architecture"
            static let lensTokens = "Tokens"
            static let lensHealthAndLive = "Health & Live"

            static let filterButton = "Filters"
            static let filterTitle = "Filters & Search"
            static let filterSearchPlaceholder = "Search nodes, tags, summary…"
            static let filterEntityTypes = "Entity Types"
            static let filterOnlyWithIssues = "Only with issues"
            static let filterMaxDepth = "Max Tree Depth"
            static let filterAllDepths = "All"
            static let filterActorScope = "Agent Scope"
            static let filterAllActors = "All"
            static let filterReset = "Reset Filters"

            static let zoomOut = "Zoom Out"
            static let zoomIn = "Zoom In"
            static let fitToScreen = "Fit to Screen"
            static let tokenBudgetFormat = "Turn-0: %lld / Total: %lld tok"
            static let untrackedPopoverTitle = "Untracked Swift Files (%lld)"

            static let nodeFilesAndTests = "Files & Tests (%lld)"
            static let nodeOpenInObsidian = "Obsidian"
            static let nodeLocalFocus = "Local Focus"
            static let nodeMention = "@Mention"
            static let nodeMissingTag = "missing"
            static let nodeQueryTokensFormat = "Slice: %lld tok"
            static let nodeHitsFormat = "Hits: %lld"
            static let nodePinTooltip = "Pin node position"
            static let nodeUnpinTooltip = "Unpin node position"
            static let filteredEmptyTitle = "No Matching Nodes"
            static let filteredEmptySubtitle = "Try adjusting or resetting the active graph filters."
            static let footerIssues = "Issues"
            static let footerIssuesFormat = "Issues (%lld)"
            static let footerDepthTooltipFormat = "Max depth: %lld"
            static let footerResetAndRefreshTooltip = "Reset view & refresh graph"
        }

        package static func lensArchitecture(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.lensArchitecture, manager: manager)
        }

        package static func lensTokens(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.lensTokens, manager: manager)
        }

        package static func lensHealthAndLive(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.lensHealthAndLive, manager: manager)
        }

        package static func filterButton(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterButton, manager: manager)
        }

        package static func filterTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterTitle, manager: manager)
        }

        package static func filterSearchPlaceholder(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterSearchPlaceholder, manager: manager)
        }

        package static func filterEntityTypes(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterEntityTypes, manager: manager)
        }

        package static func filterOnlyWithIssues(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterOnlyWithIssues, manager: manager)
        }

        package static func filterMaxDepth(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterMaxDepth, manager: manager)
        }

        package static func filterAllDepths(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterAllDepths, manager: manager)
        }

        package static func filterActorScope(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterActorScope, manager: manager)
        }

        package static func filterAllActors(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterAllActors, manager: manager)
        }

        package static func filterReset(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterReset, manager: manager)
        }

        package static func zoomOut(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.zoomOut, manager: manager)
        }

        package static func zoomIn(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.zoomIn, manager: manager)
        }

        package static func fitToScreen(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.fitToScreen, manager: manager)
        }

        package static func tokenBudget(turnZero: Int, total: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(
                Keys.tokenBudgetFormat,
                manager: manager,
                turnZero,
                total
            )
        }

        package static func untrackedPopoverTitle(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(
                Keys.untrackedPopoverTitle,
                manager: manager,
                count
            )
        }

        package static func nodeFilesAndTests(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.nodeFilesAndTests, manager: manager, count)
        }

        package static func nodeOpenInObsidian(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeOpenInObsidian, manager: manager)
        }

        package static func nodeLocalFocus(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeLocalFocus, manager: manager)
        }

        package static func nodeMention(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeMention, manager: manager)
        }

        package static func nodeMissingTag(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeMissingTag, manager: manager)
        }

        package static func nodeQueryTokens(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(
                Keys.nodeQueryTokensFormat,
                manager: manager,
                count
            )
        }

        package static func nodeHits(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.nodeHitsFormat, manager: manager, count)
        }

        package static func nodePinTooltip(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodePinTooltip, manager: manager)
        }

        package static func nodeUnpinTooltip(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeUnpinTooltip, manager: manager)
        }

        package static func filteredEmptyTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filteredEmptyTitle, manager: manager)
        }

        package static func filteredEmptySubtitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filteredEmptySubtitle, manager: manager)
        }

        package static func footerIssues(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.footerIssues, manager: manager)
        }

        package static func footerIssues(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.footerIssuesFormat, manager: manager, count)
        }

        package static func footerDepthTooltip(_ depth: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.footerDepthTooltipFormat, manager: manager, depth)
        }

        package static func footerResetAndRefreshTooltip(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.footerResetAndRefreshTooltip, manager: manager)
        }

        package static func nodeSteeringTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeSteeringTitle, manager: manager)
        }

        package static func nodeSteeringDefault(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeSteeringDefault, manager: manager)
        }

        package static func nodeSteeringWrite(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeSteeringWrite, manager: manager)
        }

        package static func nodeSteeringRead(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeSteeringRead, manager: manager)
        }

        package static func nodeSteeringFreeze(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeSteeringFreeze, manager: manager)
        }

        package static func nodeHandoffTouches(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.nodeHandoffTouchesFormat, manager: manager, count)
        }

        package static func nodeActiveAgents(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.nodeActiveAgentsFormat, manager: manager, count)
        }
    }
}
