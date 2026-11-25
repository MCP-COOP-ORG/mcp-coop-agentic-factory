// ABOUTME: FeatureOrchestration/Harness/HarnessAndMCPWidget.swift
// ROLE: Корневой 5-ленточный хост пульта Harness Control Deck (0.22 / 0.19 × 3 / 0.21) с координатным Hover-тултипом.
// BOUNDARIES: Чистый SwiftUI View поверх OrchestrationStore, DesignSystem и PromptComposerStore; без прямого I/O.
// CONTEXT: Организует 5-зонную композицию (агенты, Rules, Skills, Hooks, MCP) без глобального вертикального скролла.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Корневой 5-зонный пульт конфигурации агента (`Harness Control Deck`).
package struct HarnessAndMCPWidget: View {
    private enum LayoutTokens {
        static let agentsWeight: CGFloat = 0.22
        static let middleWeight: CGFloat = 0.19
        static let mcpWeight: CGFloat = 0.21
        static let sectionHeaderHeight: CGFloat = 18
        static let agentsCardMinHeight: CGFloat = 74
        static let agentsCardMaxHeight: CGFloat = 84
        static let entityCardMinHeight: CGFloat = 68
        static let entityCardMaxHeight: CGFloat = DSControlMetrics.ribbonCardHeight
        static let mcpCardMinHeight: CGFloat = 68
        static let mcpCardMaxHeight: CGFloat = DSControlMetrics.ribbonCardHeight
        static let entityVisibleColumns: CGFloat = 5
        static let minEntityCardWidth: CGFloat = 148
        static let hoverDebounceMs: Int = 200
        static let hoverTooltipWidth: CGFloat = 290
        static let tooltipFallbackHeight: CGFloat = 64
        static let tooltipGap: CGFloat = 8
        static let tooltipViewportMargin: CGFloat = 12
        static let deckCoordinateSpace = "harness.controlDeck.coordinateSpace"
        static let edgePaddingMultiplier: CGFloat = 2
        static let ribbonGapCount: CGFloat = 4
        static let ribbonHeaderCount: CGFloat = 5
        static let entityHorizontalGapCount: CGFloat = 4
        static let halfFactor: CGFloat = DSControlMetrics.unitCenterFraction
        static let descriptionLineLimit = 3
    }

    private enum HoverTarget: Equatable {
        case agent(AgentActorTag, CGRect)
        case entity(HarnessEntityDescriptor, CGRect)
        case mcp(MCPServerSessionSnapshot, CGRect)

        var targetRect: CGRect {
            switch self {
            case let .agent(_, rect), let .entity(_, rect), let .mcp(_, rect):
                rect
            }
        }

        var prefersBelowCard: Bool {
            if case .agent = self {
                return true
            }
            return false
        }
    }

    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var pendingHoverTarget: HoverTarget?
    @State private var activeHoverTarget: HoverTarget?
    @State private var hoverDebounceTask: Task<Void, Never>?
    @State private var tooltipMeasuredHeight: CGFloat = 0

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var selectedAgentTag: AgentActorTag {
        orchestrationStore.selectedHarnessAgentTag
    }

    package var body: some View {
        let summary = orchestrationStore.harnessSummary(for: selectedAgentTag)

        GeometryReader { proxy in
            deckContent(summary: summary, viewportSize: proxy.size)
        }
        .onChange(of: orchestrationStore.activeSessionID) { _, _ in
            cancelHover()
        }
        .onDisappear {
            cancelHover()
        }
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.deckRoot)
    }

    private func deckContent(
        summary: HarnessAgentConfigurationSummary,
        viewportSize: CGSize
    ) -> some View {
        let metrics = deckLayoutMetrics(for: viewportSize)
        return VStack(alignment: .leading, spacing: .zero) {
            HarnessAgentsRibbonView(
                coordinateSpaceName: LayoutTokens.deckCoordinateSpace,
                cardHeight: metrics.agentsCardHeight,
                headerHeight: LayoutTokens.sectionHeaderHeight
            ) { hovered in
                scheduleHover(hovered.map { .agent($0.0, $0.1) })
            }

            Spacer(minLength: DSSpacing.sm)

            entityZonesStack(summary: summary, metrics: metrics)

            Spacer(minLength: DSSpacing.sm)

            HarnessMCPRibbonView(
                selectedAgentTag: selectedAgentTag,
                coordinateSpaceName: LayoutTokens.deckCoordinateSpace,
                cardHeight: metrics.mcpCardHeight,
                headerHeight: LayoutTokens.sectionHeaderHeight
            ) { hovered in
                scheduleHover(hovered.map { .mcp($0.0, $0.1) })
            }
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .coordinateSpace(name: LayoutTokens.deckCoordinateSpace)
        .overlay(alignment: .topLeading) {
            if let activeHoverTarget {
                hoverTooltipView(for: activeHoverTarget)
                    .onGeometryChange(for: CGFloat.self) { tooltipProxy in
                        tooltipProxy.size.height
                    } action: { newHeight in
                        if newHeight > 0 {
                            tooltipMeasuredHeight = newHeight
                        }
                    }
                    .position(
                        smartTooltipPosition(
                            for: activeHoverTarget.targetRect,
                            prefersBelow: activeHoverTarget.prefersBelowCard,
                            viewportSize: viewportSize
                        )
                    )
                    .allowsHitTesting(false)
            }
        }
    }

    private func scheduleHover(_ target: HoverTarget?) {
        pendingHoverTarget = target
        hoverDebounceTask?.cancel()
        guard let target else {
            activeHoverTarget = nil
            return
        }
        hoverDebounceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(LayoutTokens.hoverDebounceMs))
            guard !Task.isCancelled, pendingHoverTarget == target else { return }
            activeHoverTarget = target
        }
    }

    private func cancelHover() {
        hoverDebounceTask?.cancel()
        hoverDebounceTask = nil
        pendingHoverTarget = nil
        activeHoverTarget = nil
    }

    private func smartTooltipPosition(
        for targetRect: CGRect,
        prefersBelow: Bool,
        viewportSize: CGSize
    ) -> CGPoint {
        let halfWidth = LayoutTokens.hoverTooltipWidth * LayoutTokens.halfFactor
        let effectiveHeight = tooltipMeasuredHeight > 0 ? tooltipMeasuredHeight : LayoutTokens.tooltipFallbackHeight
        let halfHeight = effectiveHeight * LayoutTokens.halfFactor

        let minX = halfWidth + LayoutTokens.tooltipViewportMargin
        let maxX = max(minX, viewportSize.width - halfWidth - LayoutTokens.tooltipViewportMargin)
        let clampedX = min(maxX, max(minX, targetRect.midX))

        let preferredY = prefersBelow
            ? targetRect.maxY + halfHeight + LayoutTokens.tooltipGap
            : targetRect.minY - halfHeight - LayoutTokens.tooltipGap
        let minY = halfHeight + LayoutTokens.tooltipViewportMargin
        let maxY = max(minY, viewportSize.height - halfHeight - LayoutTokens.tooltipViewportMargin)
        return CGPoint(x: clampedX, y: min(maxY, max(minY, preferredY)))
    }

    private func hoverTooltipView(for target: HoverTarget) -> some View {
        DSBubbleTooltipSurface(width: LayoutTokens.hoverTooltipWidth) {
            hoverTooltipBody(for: target)
        }
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.entityHoverTooltip)
    }

    @ViewBuilder
    private func hoverTooltipBody(for target: HoverTarget) -> some View {
        switch target {
        case let .agent(actorTag, _):
            agentHoverTooltipContent(for: actorTag)

        case let .entity(entity, _):
            entityHoverTooltipContent(for: entity)

        case let .mcp(snapshot, _):
            mcpHoverTooltipContent(for: snapshot)
        }
    }

    private func agentHoverTooltipContent(for actorTag: AgentActorTag) -> some View {
        let roleSpec = orchestrationStore.roleSpecsByTag[actorTag]
        let manifest = orchestrationStore.agentCatalog.manifest(for: actorTag)
        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text("[\(actorTag.code)] \(roleSpec?.displayName ?? manifest?.name ?? actorTag.defaultRoleTitle)")
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
            Text(roleSpec?.description ?? manifest?.description ?? "")
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(LayoutTokens.descriptionLineLimit)
        }
    }

    private func entityHoverTooltipContent(for entity: HarnessEntityDescriptor) -> some View {
        let scopeText = entity.scope == .local
            ? AppStrings.HarnessDeck.scopeLocal(manager: languageManager)
            : AppStrings.HarnessDeck.scopeGlobal(manager: languageManager)

        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                Text(entity.title)
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: DSSpacing.xxs)
                DSBadge(text: scopeText, tone: entity.scope == .local ? .accent : .neutral)
            }

            entityTooltipPayloadDetails(for: entity)
        }
    }

    @ViewBuilder
    private func entityTooltipPayloadDetails(for entity: HarnessEntityDescriptor) -> some View {
        switch entity.payload {
        case let .rule(sectionCount, estimatedTokens, headings):
            Text(
                "\(AppStrings.HarnessDeck.tokensShort(estimatedTokens, manager: languageManager)) · \(AppStrings.HarnessDeck.sectionsCount(sectionCount, manager: languageManager))"
            )
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.accentPrimary)
            if !headings.isEmpty {
                Text(headings.prefix(Int(LayoutTokens.edgePaddingMultiplier)).joined(separator: " · "))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }

        case let .skill(_, scriptNames, referenceNames, _, allowedTools):
            skillTooltipDetails(
                entity: entity,
                scriptNames: scriptNames,
                referenceNames: referenceNames,
                allowedTools: allowedTools
            )

        case let .hookEvent(_, _, commands, matchers, timeouts):
            let timeoutText = timeouts.first.map {
                " · \(AppStrings.HarnessDeck.hookTimeoutShort($0, manager: languageManager))"
            } ?? ""
            Text(
                "\(AppStrings.HarnessDeck.commandsCount(commands.count, manager: languageManager))\(timeoutText)"
            )
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.accentPrimary)
            if let firstMatcher = matchers.first, !firstMatcher.isEmpty {
                Text(firstMatcher)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }

        case .mcpServer:
            EmptyView()
        }
    }

    @ViewBuilder
    private func skillTooltipDetails(
        entity: HarnessEntityDescriptor,
        scriptNames: [String],
        referenceNames: [String],
        allowedTools: [String]
    ) -> some View {
        let policy = entity.resolvedSkillInvocationPolicy
        let parts = [
            AppStrings.HarnessDeck.tokensShort(entity.estimatedDeckTokens, manager: languageManager),
            scriptNames.isEmpty ? nil : AppStrings.HarnessDeck.scriptsCount(
                scriptNames.count,
                manager: languageManager
            ),
            referenceNames.isEmpty ? nil : AppStrings.HarnessDeck.referencesCount(
                referenceNames.count,
                manager: languageManager
            ),
            allowedTools.isEmpty ? nil : AppStrings.HarnessDeck.toolsCount(
                allowedTools.count,
                manager: languageManager
            )
        ].compactMap(\.self)
        Text(parts.joined(separator: " · "))
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.accentPrimary)
            .lineLimit(1)
        Text(
            AppStrings.HarnessDeck.skillInvocationPolicySummary(
                userInvocable: policy.isUserInvocable,
                modelEnabled: !policy.isModelInvocationDisabled,
                manager: languageManager
            )
        )
        .font(DSTypography.microBadge)
        .foregroundStyle(theme.textSecondary)
        .lineLimit(1)
    }

    private func mcpHoverTooltipContent(for snapshot: MCPServerSessionSnapshot) -> some View {
        let roCount = snapshot.discoveredTools.filter(\.annotations.readOnlyHint).count
        let destructiveCount = snapshot.discoveredTools.filter(\.annotations.destructiveHint).count
        let annotationSummary = [
            roCount > 0 ? "\(roCount) \(AppStrings.HarnessDeck.mcpBadgeReadOnly(manager: languageManager))" :
                nil,
            destructiveCount > 0 ?
                "\(destructiveCount) \(AppStrings.HarnessDeck.mcpBadgeDestructive(manager: languageManager))" :
                nil
        ].compactMap(\.self).joined(separator: ", ")

        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(snapshot.serverTitle)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            Text(
                "\(AppStrings.mcpStatusBadge(snapshot.status, manager: languageManager)) · \(snapshot.transport.shortLabel)"
            )
            .font(DSTypography.caption)
            .foregroundStyle(theme.textSecondary)
            Text(
                "\(AppStrings.HarnessDeck.toolsCount(snapshot.discoveredTools.count, manager: languageManager))"
                    + (annotationSummary.isEmpty ? "" : " (\(annotationSummary))")
                    + " · \(AppStrings.HarnessDeck.resourcesCount(snapshot.discoveredResources.count, manager: languageManager))"
            )
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.accentPrimary)
            .lineLimit(1)
        }
    }

    private struct DeckLayoutMetrics {
        let agentsCardHeight: CGFloat
        let entityCardHeight: CGFloat
        let mcpCardHeight: CGFloat
        let entityCardWidth: CGFloat
    }

    private func deckLayoutMetrics(for size: CGSize) -> DeckLayoutMetrics {
        let chromeHeight = DSSpacing.sm * LayoutTokens.edgePaddingMultiplier
            + DSSpacing.sm * LayoutTokens.ribbonGapCount
            + (LayoutTokens.sectionHeaderHeight + DSSpacing.xxs) * LayoutTokens.ribbonHeaderCount
        let cardsBudget = max(0, size.height - chromeHeight)
        let agentsCardHeight = min(
            LayoutTokens.agentsCardMaxHeight,
            max(LayoutTokens.agentsCardMinHeight, floor(cardsBudget * LayoutTokens.agentsWeight))
        )
        let entityCardHeight = min(
            LayoutTokens.entityCardMaxHeight,
            max(LayoutTokens.entityCardMinHeight, floor(cardsBudget * LayoutTokens.middleWeight))
        )
        let mcpCardHeight = min(
            LayoutTokens.mcpCardMaxHeight,
            max(LayoutTokens.mcpCardMinHeight, floor(cardsBudget * LayoutTokens.mcpWeight))
        )
        let entityCardWidth = max(
            LayoutTokens.minEntityCardWidth,
            floor(
                (size.width - DSSpacing.md * LayoutTokens.edgePaddingMultiplier
                    - DSSpacing.sm * LayoutTokens.entityHorizontalGapCount) / LayoutTokens.entityVisibleColumns
            )
        )
        return DeckLayoutMetrics(
            agentsCardHeight: agentsCardHeight,
            entityCardHeight: entityCardHeight,
            mcpCardHeight: mcpCardHeight,
            entityCardWidth: entityCardWidth
        )
    }

    @ViewBuilder
    private func entityZonesStack(
        summary: HarnessAgentConfigurationSummary,
        metrics: DeckLayoutMetrics
    ) -> some View {
        HarnessEntitiesRibbonSectionView(
            entityKind: .rule,
            title: AppStrings.HarnessDeck.zoneRulesTitle(manager: languageManager),
            systemImage: AppSymbols.document,
            emptyMessage: AppStrings.HarnessDeck.emptyRules(manager: languageManager),
            enabledCount: summary.enabledRulesCount,
            totalCount: summary.totalRulesCount,
            estimatedRuleTokens: summary.estimatedRuleTokens,
            selectedAgentTag: selectedAgentTag,
            zoneAccessibilityID: AppAccessibilityIDs.HarnessDeck.rulesZone,
            coordinateSpaceName: LayoutTokens.deckCoordinateSpace,
            cardWidth: metrics.entityCardWidth,
            cardHeight: metrics.entityCardHeight,
            headerHeight: LayoutTokens.sectionHeaderHeight
        ) { hovered in
            scheduleHover(hovered.map { .entity($0.0, $0.1) })
        }

        Spacer(minLength: DSSpacing.sm)

        HarnessEntitiesRibbonSectionView(
            entityKind: .skill,
            title: AppStrings.HarnessDeck.zoneSkillsTitle(manager: languageManager),
            systemImage: AppSymbols.wandAndStars,
            emptyMessage: AppStrings.HarnessDeck.emptySkills(manager: languageManager),
            enabledCount: summary.enabledSkillsCount,
            totalCount: summary.totalSkillsCount,
            estimatedRuleTokens: nil,
            selectedAgentTag: selectedAgentTag,
            zoneAccessibilityID: AppAccessibilityIDs.HarnessDeck.skillsZone,
            coordinateSpaceName: LayoutTokens.deckCoordinateSpace,
            cardWidth: metrics.entityCardWidth,
            cardHeight: metrics.entityCardHeight,
            headerHeight: LayoutTokens.sectionHeaderHeight
        ) { hovered in
            scheduleHover(hovered.map { .entity($0.0, $0.1) })
        }

        Spacer(minLength: DSSpacing.sm)

        HarnessEntitiesRibbonSectionView(
            entityKind: .hookEvent,
            title: AppStrings.HarnessDeck.zoneHooksTitle(manager: languageManager),
            systemImage: AppSymbols.hook,
            emptyMessage: AppStrings.HarnessDeck.emptyHooks(manager: languageManager),
            enabledCount: summary.enabledHooksCount,
            totalCount: summary.totalHooksCount,
            estimatedRuleTokens: nil,
            selectedAgentTag: selectedAgentTag,
            zoneAccessibilityID: AppAccessibilityIDs.HarnessDeck.hooksZone,
            coordinateSpaceName: LayoutTokens.deckCoordinateSpace,
            cardWidth: metrics.entityCardWidth,
            cardHeight: metrics.entityCardHeight,
            headerHeight: LayoutTokens.sectionHeaderHeight
        ) { hovered in
            scheduleHover(hovered.map { .entity($0.0, $0.1) })
        }
    }
}
