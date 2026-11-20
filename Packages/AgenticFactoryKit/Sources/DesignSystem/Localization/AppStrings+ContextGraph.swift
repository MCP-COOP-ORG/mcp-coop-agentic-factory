// ABOUTME: DesignSystem/Localization/AppStrings+ContextGraph.swift
// ROLE: Типизированные EN/RU строки локализации для карты контекста Context Graph Mission Map (линзы, фильтры, паспорт узла, контроллер).
// BOUNDARIES: Чистый слой локализации DesignSystem поверх AppStrings.tr/trFormat без доменной логики и импортов Engine*.
// CONTEXT: Дополняет AppStrings+Orchestration.swift без превышения потолка размера файла.

import Foundation

package extension AppStrings {
    /// Localized copy for Context Graph Mission Map controls, lenses, filters, and node passport.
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
            static let modeEnabled = "orchestration.context.modeEnabled"
            static let modeDisabled = "orchestration.context.modeDisabled"
            static let exitFocusFormat = "orchestration.context.exitFocusFormat"
            static let tokenBudgetFormat = "orchestration.context.tokenBudgetFormat"
            static let untrackedPopoverTitle = "orchestration.context.untrackedPopoverTitle"

            static let nodeTechStack = "orchestration.context.node.techStack"
            static let nodeFilesAndTests = "orchestration.context.node.filesAndTests"
            static let nodeAstSymbols = "orchestration.context.node.astSymbols"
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
            static let modeEnabled = "Graph: On"
            static let modeDisabled = "Graph: Off"
            static let exitFocusFormat = "Exit Focus (%@ · %lldh)"
            static let tokenBudgetFormat = "Turn-0: %lld / Total: %lld tok"
            static let untrackedPopoverTitle = "Untracked Swift Files (%lld)"

            static let nodeTechStack = "Tech Stack (%lld)"
            static let nodeFilesAndTests = "Files & Tests (%lld)"
            static let nodeAstSymbols = "AST Symbols (%lld)"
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
        }

        package static func lensArchitecture(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.lensArchitecture, default: Defaults.lensArchitecture, manager: manager)
        }

        package static func lensTokens(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.lensTokens, default: Defaults.lensTokens, manager: manager)
        }

        package static func lensHealthAndLive(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.lensHealthAndLive, default: Defaults.lensHealthAndLive, manager: manager)
        }

        package static func filterButton(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterButton, default: Defaults.filterButton, manager: manager)
        }

        package static func filterTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterTitle, default: Defaults.filterTitle, manager: manager)
        }

        package static func filterSearchPlaceholder(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterSearchPlaceholder, default: Defaults.filterSearchPlaceholder, manager: manager)
        }

        package static func filterEntityTypes(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterEntityTypes, default: Defaults.filterEntityTypes, manager: manager)
        }

        package static func filterOnlyWithIssues(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterOnlyWithIssues, default: Defaults.filterOnlyWithIssues, manager: manager)
        }

        package static func filterMaxDepth(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterMaxDepth, default: Defaults.filterMaxDepth, manager: manager)
        }

        package static func filterAllDepths(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterAllDepths, default: Defaults.filterAllDepths, manager: manager)
        }

        package static func filterActorScope(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterActorScope, default: Defaults.filterActorScope, manager: manager)
        }

        package static func filterAllActors(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterAllActors, default: Defaults.filterAllActors, manager: manager)
        }

        package static func filterReset(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filterReset, default: Defaults.filterReset, manager: manager)
        }

        package static func zoomOut(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.zoomOut, default: Defaults.zoomOut, manager: manager)
        }

        package static func zoomIn(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.zoomIn, default: Defaults.zoomIn, manager: manager)
        }

        package static func fitToScreen(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.fitToScreen, default: Defaults.fitToScreen, manager: manager)
        }

        package static func modeEnabled(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.modeEnabled, default: Defaults.modeEnabled, manager: manager)
        }

        package static func modeDisabled(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.modeDisabled, default: Defaults.modeDisabled, manager: manager)
        }

        package static func exitFocus(_ nodeTitle: String, hops: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.exitFocusFormat, default: Defaults.exitFocusFormat, manager: manager, nodeTitle, hops)
        }

        package static func tokenBudget(turnZero: Int, total: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.tokenBudgetFormat, default: Defaults.tokenBudgetFormat, manager: manager, turnZero, total)
        }

        package static func untrackedPopoverTitle(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.untrackedPopoverTitle, default: Defaults.untrackedPopoverTitle, manager: manager, count)
        }

        package static func nodeTechStack(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.nodeTechStack, default: Defaults.nodeTechStack, manager: manager, count)
        }

        package static func nodeFilesAndTests(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.nodeFilesAndTests, default: Defaults.nodeFilesAndTests, manager: manager, count)
        }

        package static func nodeAstSymbols(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.nodeAstSymbols, default: Defaults.nodeAstSymbols, manager: manager, count)
        }

        package static func nodeOpenInObsidian(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeOpenInObsidian, default: Defaults.nodeOpenInObsidian, manager: manager)
        }

        package static func nodeLocalFocus(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeLocalFocus, default: Defaults.nodeLocalFocus, manager: manager)
        }

        package static func nodeMention(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeMention, default: Defaults.nodeMention, manager: manager)
        }

        package static func nodeMissingTag(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeMissingTag, default: Defaults.nodeMissingTag, manager: manager)
        }

        package static func nodeQueryTokens(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.nodeQueryTokensFormat, default: Defaults.nodeQueryTokensFormat, manager: manager, count)
        }

        package static func nodeHits(_ count: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.nodeHitsFormat, default: Defaults.nodeHitsFormat, manager: manager, count)
        }

        package static func nodePinTooltip(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodePinTooltip, default: Defaults.nodePinTooltip, manager: manager)
        }

        package static func nodeUnpinTooltip(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.nodeUnpinTooltip, default: Defaults.nodeUnpinTooltip, manager: manager)
        }

        package static func filteredEmptyTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filteredEmptyTitle, default: Defaults.filteredEmptyTitle, manager: manager)
        }

        package static func filteredEmptySubtitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.filteredEmptySubtitle, default: Defaults.filteredEmptySubtitle, manager: manager)
        }
    }
}
