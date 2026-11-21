// ABOUTME: FeatureOrchestration/Harness/HarnessAgentsRibbonView.swift
// ROLE: Верхняя зона (Зона 1) пульта Harness Control Deck — горизонтальная лента агентов с Pin, DnD и сводкой бюджета.
// BOUNDARIES: Чистый SwiftUI View поверх OrchestrationStore; запрещены прямые вызовы Engine* и магические числа.
// CONTEXT: Отображает [MA] (locked) и [SA-1..N] (200pt ↔ 300pt), счётчики R/S/H/M, токены, Eager/Lazy и Save/Reset.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Горизонтальная лента агентов в верхней зоне пульта `Harness Control Deck`.
struct HarnessAgentsRibbonView: View {
    private enum LayoutTokens {
        static let inactiveCardWidth: CGFloat = 216
        static let activeCardWidth: CGFloat = 300
    }

    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var hoveredAgentTag: AgentActorTag?
    @State private var dropTargetAgentTag: AgentActorTag?

    let coordinateSpaceName: String
    let cardHeight: CGFloat
    let headerHeight: CGFloat
    let onHoverAgentChanged: ((AgentActorTag, CGRect)?) -> Void

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            sectionHeader

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.sm) {
                    ForEach(orchestrationStore.orderedHarnessAgents, id: \.self) { actorTag in
                        agentCard(for: actorTag)
                    }
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.agentsZone)
    }

    private var sectionHeader: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: AppSymbols.telemetryAgents)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            Text(AppStrings.HarnessDeck.zoneAgentsTitle(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            DSBadge(
                text: "\(orchestrationStore.orderedHarnessAgents.count)",
                tone: .neutral,
                isMonospaced: true
            )
            Spacer(minLength: DSSpacing.sm)
        }
        .frame(height: headerHeight)
    }

    private func agentCard(for actorTag: AgentActorTag) -> some View {
        let isSelected = orchestrationStore.selectedHarnessAgentTag == actorTag
        let isHovered = hoveredAgentTag == actorTag
        let isDropTarget = dropTargetAgentTag == actorTag
        let isPinned = orchestrationStore.isHarnessAgentPinned(actorTag)
        let summary = orchestrationStore.harnessSummary(for: actorTag)
        let roleSpec = orchestrationStore.roleSpecsByTag[actorTag]
        let manifest = orchestrationStore.agentCatalog.manifest(for: actorTag)
        let displayName = roleSpec?.displayName ?? manifest?.name ?? actorTag.defaultRoleTitle
        let allowsWrite = roleSpec?.filesystemWriteAllowed ?? (actorTag == .mainAgent)

        return agentCardSurface(
            AgentCardSurfaceInput(
                actorTag: actorTag,
                displayName: displayName,
                isSelected: isSelected,
                isHovered: isHovered,
                isPinned: isPinned,
                summary: summary,
                allowsWrite: allowsWrite
            )
        )
        .modifier(
            HarnessCardChromeModifier(
                isHighlighted: isSelected || isDropTarget,
                isTinted: isSelected,
                isHovered: isHovered
            )
        )
        .onTapGesture {
            withAnimation(DSAnimation.panelSpring) {
                orchestrationStore.selectHarnessAgent(actorTag)
            }
        }
        .pointingHandCursor()
        .harnessHoverTracking(coordinateSpaceName: coordinateSpaceName) { hovering, rect in
            hoveredAgentTag = hovering ? actorTag : (hoveredAgentTag == actorTag ? nil : hoveredAgentTag)
            onHoverAgentChanged(hovering ? (actorTag, rect) : nil)
        }
        .modifier(subagentDragDropModifier(for: actorTag))
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.agentCard(actorTag.code))
    }

    private func subagentDragDropModifier(for actorTag: AgentActorTag) -> SubagentDragDropModifier {
        SubagentDragDropModifier(
            actorTag: actorTag,
            onTargetChanged: { targeted in
                if targeted {
                    dropTargetAgentTag = actorTag
                } else if dropTargetAgentTag == actorTag {
                    dropTargetAgentTag = nil
                }
            },
            onDropCode: { sourceCode in
                guard let sourceTag = AgentActorTag.parse(code: sourceCode),
                      sourceTag.isSubAgent,
                      actorTag.isSubAgent else {
                    return false
                }
                Task {
                    await orchestrationStore.moveSubagent(sourceTag, before: actorTag)
                }
                return true
            }
        )
    }

    private struct AgentCardSurfaceInput {
        let actorTag: AgentActorTag
        let displayName: String
        let isSelected: Bool
        let isHovered: Bool
        let isPinned: Bool
        let summary: HarnessAgentConfigurationSummary
        let allowsWrite: Bool
    }

    private func agentCardSurface(_ input: AgentCardSurfaceInput) -> some View {
        DSSurfaceCard(padding: .zero) {
            HStack(spacing: .zero) {
                DSCardDragPinRail(
                    isPinned: input.isPinned,
                    isHovered: input.isHovered,
                    isLocked: input.actorTag == .mainAgent,
                    pinTooltip: AppStrings.HarnessDeck.agentPinTooltip(manager: languageManager),
                    lockedTooltip: AppStrings.HarnessDeck.agentPinnedLockedTooltip(manager: languageManager),
                    pinAccessibilityID: AppAccessibilityIDs.HarnessDeck.agentPin(input.actorTag.code)
                ) {
                    Task {
                        await orchestrationStore.toggleSubagentPin(input.actorTag)
                    }
                }

                DSDivider(axis: .vertical)

                agentCardBody(
                    actorTag: input.actorTag,
                    displayName: input.displayName,
                    isSelected: input.isSelected,
                    summary: input.summary,
                    allowsWrite: input.allowsWrite
                )
            }
            .frame(
                width: input.isSelected ? LayoutTokens.activeCardWidth : LayoutTokens.inactiveCardWidth,
                height: cardHeight,
                alignment: .leading
            )
            .clipShape(RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous))
        }
    }

    private func agentCardBody(
        actorTag: AgentActorTag,
        displayName: String,
        isSelected: Bool,
        summary: HarnessAgentConfigurationSummary,
        allowsWrite: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: .zero) {
            agentCardHeaderRow(
                actorTag: actorTag,
                displayName: displayName,
                isSelected: isSelected,
                hasSessionOverride: summary.hasSessionOverride
            )
            Spacer(minLength: .zero)
            agentCardCountersRow(summary: summary)
            Spacer(minLength: .zero)
            agentCardFooterRow(for: actorTag, isSelected: isSelected, summary: summary, allowsWrite: allowsWrite)
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func agentCardHeaderRow(
        actorTag: AgentActorTag,
        displayName: String,
        isSelected: Bool,
        hasSessionOverride: Bool
    ) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(
                text: "[\(actorTag.code)]",
                tone: isSelected ? .accent : .neutral,
                isMonospaced: true
            )
            Text(displayName)
                .font(DSTypography.bodyMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: DSSpacing.xxs)

            if hasSessionOverride {
                DSBadge(
                    text: AppStrings.HarnessDeck.agentOverrideBadge(manager: languageManager),
                    tone: .warning
                )
            }
        }
    }

    private func agentCardCountersRow(summary: HarnessAgentConfigurationSummary) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Text(
                AppStrings.HarnessDeck.agentSummaryCounters(
                    rules: summary.enabledRulesCount,
                    skills: summary.enabledSkillsCount,
                    hooks: summary.enabledHooksCount,
                    mcp: summary.enabledMCPCount,
                    manager: languageManager
                )
            )
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.textSecondary)
            .lineLimit(1)

            Spacer(minLength: DSSpacing.xxs)

            Text(AppStrings.HarnessDeck.agentRuleTokens(
                summary.estimatedRuleTokens,
                manager: languageManager
            ))
            .font(DSTypography.monoCaption)
            .foregroundStyle(summary.estimatedRuleTokens > 0 ? theme.accentPrimary : theme.textMuted)
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private func agentCardFooterRow(
        for actorTag: AgentActorTag,
        isSelected: Bool,
        summary: HarnessAgentConfigurationSummary,
        allowsWrite: Bool
    ) -> some View {
        if isSelected {
            expandedActionsRow(for: actorTag, summary: summary, allowsWrite: allowsWrite)
        } else {
            HStack(spacing: DSSpacing.xs) {
                DSBadge(
                    text: allowsWrite
                        ? AppStrings.HarnessDeck.agentWriteAllowed(manager: languageManager)
                        : AppStrings.HarnessDeck.agentReadOnly(manager: languageManager),
                    tone: allowsWrite ? .info : .neutral
                )
                Spacer(minLength: DSSpacing.xxs)
                if summary.hasSessionOverride {
                    DSBadge(
                        text: AppStrings.HarnessDeck.agentOverrideBadge(manager: languageManager),
                        tone: .warning
                    )
                } else {
                    Text(AppStrings.HarnessDeck.agentWriteAllowed(manager: languageManager))
                        .font(DSTypography.microBadge)
                        .opacity(0)
                }
            }
        }
    }

    private func expandedActionsRow(
        for actorTag: AgentActorTag,
        summary: HarnessAgentConfigurationSummary,
        allowsWrite: Bool
    ) -> some View {
        HStack(spacing: DSSpacing.xs) {
            let disclosureText = summary.isMCPLazyDisclosureActive
                ? AppStrings.HarnessDeck.agentMCPLazy(toolsCount: summary.activeMCPToolsCount, manager: languageManager)
                : AppStrings.HarnessDeck.agentMCPEager(
                    toolsCount: summary.activeMCPToolsCount,
                    limit: HarnessControlDeckTokens.mcpEagerToolsLimit,
                    manager: languageManager
                )
            DSBadge(
                text: disclosureText,
                tone: summary.isMCPLazyDisclosureActive ? .warning : .success,
                isMonospaced: true
            )

            DSBadge(
                text: allowsWrite
                    ? AppStrings.HarnessDeck.agentWriteAllowed(manager: languageManager)
                    : AppStrings.HarnessDeck.agentReadOnly(manager: languageManager),
                tone: allowsWrite ? .info : .neutral
            )

            Spacer(minLength: DSSpacing.xxs)

            if summary.hasSessionOverride {
                DSButton(
                    title: AppStrings.HarnessDeck.agentResetDefault(manager: languageManager),
                    leadingSymbol: AppSymbols.resetOverride,
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.HarnessDeck.agentResetDefault(actorTag.code)
                ) {
                    Task {
                        await orchestrationStore.resetHarnessToRoleDefaults(for: actorTag)
                    }
                }
            }

            DSButton(
                title: AppStrings.HarnessDeck.agentSaveDefault(manager: languageManager),
                leadingSymbol: AppSymbols.save,
                variant: .secondary,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.HarnessDeck.agentSaveDefault(actorTag.code)
            ) {
                Task {
                    await orchestrationStore.saveCurrentHarnessAsRoleDefaults(for: actorTag)
                }
            }
        }
    }
}

private struct SubagentDragDropModifier: ViewModifier {
    let actorTag: AgentActorTag
    let onTargetChanged: (Bool) -> Void
    let onDropCode: (String) -> Bool

    func body(content: Content) -> some View {
        if actorTag.isSubAgent {
            content
                .draggable(actorTag.code)
                .dropDestination(for: String.self) { droppedCodes, _ in
                    onTargetChanged(false)
                    guard let sourceCode = droppedCodes.first else { return false }
                    return onDropCode(sourceCode)
                } isTargeted: { targeted in
                    onTargetChanged(targeted)
                }
        } else {
            content
        }
    }
}

struct HarnessCardChromeModifier: ViewModifier {
    @Environment(\.theme) private var theme

    let isHighlighted: Bool
    let isTinted: Bool
    let isHovered: Bool

    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                    .strokeBorder(
                        isHighlighted
                            ? theme.accentPrimary
                            : (isHovered ? theme.borderHover : Color.clear),
                        lineWidth: isHighlighted ? DSStroke.focused : DSStroke.subtle
                    )
            )
            .background(
                RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                    .fill(
                        isTinted
                            ? theme.accentPrimary.opacity(DSOpacity.tintSubtle)
                            : (isHovered ? theme.surfaceHover : Color.clear)
                    )
            )
            .contentShape(.rect(cornerRadius: DSRadius.md))
    }
}

private struct HarnessHoverTrackingModifier: ViewModifier {
    let coordinateSpaceName: String
    let onHoverChanged: (Bool, CGRect) -> Void

    @State private var frameInDeck: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(coordinateSpaceName))
            } action: { newFrame in
                frameInDeck = newFrame
            }
            .onHover { hovering in
                onHoverChanged(hovering, frameInDeck)
            }
    }
}

extension View {
    func harnessHoverTracking(
        coordinateSpaceName: String,
        onHoverChanged: @escaping (Bool, CGRect) -> Void
    ) -> some View {
        modifier(HarnessHoverTrackingModifier(coordinateSpaceName: coordinateSpaceName, onHoverChanged: onHoverChanged))
    }

    // swiftlint:disable:next function_parameter_count
    func harnessInteractiveRibbonCard(
        itemID: String,
        isHovered: Bool,
        isDropTarget: Bool,
        allowsDragDrop: Bool = true,
        coordinateSpaceName: String,
        onTap: @escaping () -> Void,
        onHoverChanged: @escaping (Bool, CGRect) -> Void,
        onDropTargetChanged: @escaping (Bool) -> Void,
        onDropItem: @escaping (String) -> Void
    ) -> some View {
        self
            .modifier(
                HarnessCardChromeModifier(
                    isHighlighted: isDropTarget,
                    isTinted: false,
                    isHovered: isHovered
                )
            )
            .onTapGesture(perform: onTap)
            .pointingHandCursor()
            .harnessHoverTracking(coordinateSpaceName: coordinateSpaceName, onHoverChanged: onHoverChanged)
            .modifier(
                OptionalRibbonDragDropModifier(
                    itemID: itemID,
                    isEnabled: allowsDragDrop,
                    onDropTargetChanged: onDropTargetChanged,
                    onDropItem: onDropItem
                )
            )
    }
}

private struct OptionalRibbonDragDropModifier: ViewModifier {
    let itemID: String
    let isEnabled: Bool
    let onDropTargetChanged: (Bool) -> Void
    let onDropItem: (String) -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content
                .draggable(itemID)
                .dropDestination(for: String.self) { droppedIDs, _ in
                    onDropTargetChanged(false)
                    guard let sourceID = droppedIDs.first else { return false }
                    onDropItem(sourceID)
                    return true
                } isTargeted: { targeted in
                    onDropTargetChanged(targeted)
                }
        } else {
            content
        }
    }
}
