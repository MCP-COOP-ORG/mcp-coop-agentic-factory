// ABOUTME: FeatureOrchestration/Harness/HarnessAgentsRibbonView.swift
// ROLE: Верхняя лента агентов пульта Harness Control Deck на базе DSTileDeck + DSTile (.l для [MA], .m для [SA]).
// BOUNDARIES: Чистый SwiftUI View поверх OrchestrationStore; запрещены прямые вызовы Engine* и магические числа.
// CONTEXT: Отображает [MA] (locked + Save Default) и [SA-1..N] со сводкой счётчиков R/S/H/M, токенов и прав RO/Write.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

private struct HarnessAgentDeckItem: Identifiable {
    let id: String
    let actorTag: AgentActorTag
}

/// Горизонтальная лента агентов в верхней зоне пульта `Harness Control Deck`.
struct HarnessAgentsRibbonView: View {
    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var agentItems: [HarnessAgentDeckItem] {
        orchestrationStore.orderedHarnessAgents.map { tag in
            HarnessAgentDeckItem(id: tag.code, actorTag: tag)
        }
    }

    private enum Tokens {
        static let minDelegationDepth = 1
        static let maxDelegationDepth = 3
        static let blueprintColumnsCount = 3
    }

    var body: some View {
        let items = agentItems
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSTileDeck(
                header: DSTileDeckHeader(
                    title: AppStrings.HarnessDeck.zoneAgentsTitle(manager: languageManager),
                    systemImage: AppSymbols.telemetryAgents,
                    countText: "\(items.count)",
                    description: AppStrings.Orchestration.harnessAgentsDescription(manager: languageManager),
                    addButtonTitle: nil
                ),
                items: items,
                behavior: DSTileDeckBehavior(
                    showsPinDragRail: true,
                    allowsReorder: true,
                    pinTooltip: AppStrings.HarnessDeck.agentPinTooltip(manager: languageManager),
                    lockedTooltip: AppStrings.HarnessDeck.agentPinnedLockedTooltip(manager: languageManager),
                    isPinned: { orchestrationStore.isHarnessAgentPinned($0.actorTag) },
                    isLocked: { $0.actorTag.isDefaultRoot },
                    onTogglePin: { itemID in
                        guard let actorTag = AgentActorTag.parse(itemID) else { return }
                        Task { await orchestrationStore.toggleSubagentPin(actorTag) }
                    },
                    onReorder: { sourceID, targetID in
                        guard let sourceTag = AgentActorTag.parse(sourceID),
                              let targetTag = AgentActorTag.parse(targetID),
                              !sourceTag.isDefaultRoot,
                              !targetTag.isDefaultRoot else {
                            return
                        }
                        Task { await orchestrationStore.moveSubagent(sourceTag, before: targetTag) }
                    }
                )
            ) { item in
                agentTile(for: item.actorTag)
            }

            sessionPresetRow

            if !orchestrationStore.roleBlueprintsByDepartment.isEmpty {
                roleBlueprintsCatalogSection
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.agentsZone)
    }

    /// Компактная строка выбора стартового пресета сессии (`rootRoleSlug`, `maxDelegationDepth`).
    private var sessionPresetRow: some View {
        let currentPreset = orchestrationStore.sessionPreset
        return HStack(spacing: DSSpacing.sm) {
            Image(systemName: AppSymbols.sessionPreset)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.accentPrimary)

            Text(AppStrings.SquadHandoffs.harnessSessionPresetLabel(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            sessionPresetMenu(currentPreset: currentPreset)

            DSBadge(
                text: "\(AppStrings.SquadHandoffs.harnessRootRoleLabel(manager: languageManager)): \(currentPreset.rootRoleSlug)",
                tone: .neutral,
                isMonospaced: true
            )

            DSBadge(
                text: "\(AppStrings.SquadHandoffs.harnessMaxDepthLabel(manager: languageManager)): \(currentPreset.maxDelegationDepth)",
                tone: .info,
                isMonospaced: true
            )

            Spacer(minLength: .zero)
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
    }

    private func sessionPresetMenu(currentPreset: SystemHarnessSessionPreset) -> some View {
        Menu {
            DSMenuOptionButton(
                title: SystemHarnessSessionPreset.defaultPreset.displayName,
                isSelected: currentPreset.id == SystemHarnessSessionPreset.defaultPreset.id
                    && currentPreset.maxDelegationDepth == SystemHarnessSessionPreset.defaultPreset.maxDelegationDepth
            ) {
                Task { await orchestrationStore.selectSessionPreset(.defaultPreset) }
            }

            Divider()

            ForEach(Tokens.minDelegationDepth ... Tokens.maxDelegationDepth, id: \.self) { depth in
                let basePresetID = if let range = currentPreset.id.range(of: "-depth-", options: .backwards) {
                    String(currentPreset.id[..<range.lowerBound])
                } else {
                    currentPreset.id
                }
                let depthPreset = SystemHarnessSessionPreset(
                    id: "\(basePresetID)-depth-\(depth)",
                    displayName: currentPreset.displayName,
                    rootRoleSlug: currentPreset.rootRoleSlug,
                    availableRoleSlugs: currentPreset.availableRoleSlugs,
                    maxDelegationDepth: depth
                )
                DSMenuOptionButton(
                    title: "\(AppStrings.SquadHandoffs.harnessMaxDepthLabel(manager: languageManager)): \(depth)",
                    isSelected: currentPreset.maxDelegationDepth == depth
                ) {
                    Task { await orchestrationStore.selectSessionPreset(depthPreset) }
                }
            }
        } label: {
            DSButtonLabel(
                currentPreset.displayName,
                leadingSymbol: AppSymbols.sessionPreset,
                trailingSymbol: AppSymbols.chevronDown
            )
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.ds(.pill(tone: .accent, size: .s)))
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.harnessSessionPresetPicker)
    }

    /// Каталог призрачных чертежей ролей, сгруппированный по департаментам `AgentDepartmentKind`.
    private var roleBlueprintsCatalogSection: some View {
        let groups = orchestrationStore.roleBlueprintsByDepartment
        let totalCount = groups.reduce(0) { $0 + $1.roles.count }
        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: AppSymbols.departmentTree)
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)
                Text(AppStrings.SquadHandoffs.harnessRoleBlueprintsHeader(manager: languageManager))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)
                DSBadge(
                    text: AppStrings.SquadHandoffs.harnessRoleBlueprintsCount(totalCount, manager: languageManager),
                    tone: .neutral,
                    isMonospaced: true
                )
                Spacer(minLength: .zero)
            }

            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: DSSpacing.sm),
                    count: Tokens.blueprintColumnsCount
                ),
                alignment: .leading,
                spacing: DSSpacing.sm
            ) {
                ForEach(groups) { group in
                    departmentBlueprintCard(group)
                }
            }
        }
        .padding(DSSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
    }

    private func departmentBlueprintCard(_ group: HarnessRoleBlueprintDepartmentGroup) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: AppSymbols.departmentTree)
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.accentPrimary)
                Text(AppStrings.SquadHandoffs.departmentTitle(group.department, manager: languageManager))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: .zero)
                DSBadge(text: "\(group.roles.count)", tone: .neutral, isMonospaced: true)
            }

            ForEach(group.roles) { role in
                HStack(spacing: DSSpacing.xs) {
                    Text(role.displayName)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: .zero)
                    DSBadge(
                        text: role.accessSummary,
                        tone: role.filesystemWriteAllowed ? .warning : .neutral,
                        isMonospaced: true
                    )
                }
            }
        }
        .padding(DSSpacing.xs)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(theme.surfaceContent)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
    }

    private func agentTile(for actorTag: AgentActorTag) -> some View {
        let isSelected = orchestrationStore.selectedHarnessAgentTag == actorTag
        let summary = orchestrationStore.harnessSummary(for: actorTag)
        let roleSpec = orchestrationStore.roleSpecsByTag[actorTag]
        let manifest = orchestrationStore.agentCatalog.manifest(for: actorTag)
        let displayName = roleSpec?.displayName ?? manifest?.name ?? actorTag.defaultRoleTitle
        let allowsWrite = roleSpec?.filesystemWriteAllowed ?? actorTag.isDefaultRoot
        let tileSize: DSTileSize = actorTag.isDefaultRoot ? .l : .m

        let control: DSTileControl? = if actorTag.isDefaultRoot {
            .action(
                title: AppStrings.HarnessDeck.agentSaveDefault(manager: languageManager),
                systemImage: AppSymbols.save,
                tone: .neutral
            ) {
                Task { await orchestrationStore.saveCurrentHarnessAsRoleDefaults(for: actorTag) }
            }
        } else {
            nil
        }

        return DSTile(size: tileSize, tone: .accent, isSelected: isSelected) {
            withAnimation(DSAnimation.panelSpring) {
                orchestrationStore.selectHarnessAgent(actorTag)
            }
        } content: {
            DSTileContent(
                model: agentTileModel(
                    actorTag: actorTag,
                    displayName: displayName,
                    summary: summary,
                    allowsWrite: allowsWrite
                ),
                control: control
            )
        }
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.agentCard(actorTag.code))
    }

    private func agentTileModel(
        actorTag: AgentActorTag,
        displayName: String,
        summary: HarnessAgentConfigurationSummary,
        allowsWrite: Bool
    ) -> DSTileModel {
        let disclosureText = summary.isMCPLazyDisclosureActive
            ? AppStrings.HarnessDeck.agentMCPLazy(toolsCount: summary.activeMCPToolsCount, manager: languageManager)
            : AppStrings.HarnessDeck.agentMCPEager(
                toolsCount: summary.activeMCPToolsCount,
                limit: HarnessControlDeckTokens.mcpEagerToolsLimit,
                manager: languageManager
            )
        let permissionTag = DSTileTag(
            text: allowsWrite
                ? AppStrings.HarnessDeck.agentWriteAllowed(manager: languageManager)
                : AppStrings.HarnessDeck.agentReadOnly(manager: languageManager),
            tone: allowsWrite ? .accent : .neutral
        )
        let tags: [DSTileTag] = if actorTag.isDefaultRoot {
            [
                DSTileTag(
                    text: disclosureText,
                    tone: summary.isMCPLazyDisclosureActive ? .warning : .success,
                    isMonospaced: true
                ),
                permissionTag
            ]
        } else {
            [permissionTag]
        }

        return DSTileModel(
            titleBadge: .monogram(
                text: theme.actorAvatarLabel(for: actorTag),
                tone: theme.tone(for: actorTag),
                isActive: false
            ),
            title: displayName,
            subtitle: AppStrings.HarnessDeck.agentSummaryCounters(
                rules: summary.enabledRulesCount,
                skills: summary.enabledSkillsCount,
                hooks: summary.enabledHooksCount,
                mcp: summary.enabledMCPCount,
                manager: languageManager
            ),
            trailingTop: .metric(
                text: AppStrings.HarnessDeck.agentRuleTokens(summary.estimatedRuleTokens, manager: languageManager),
                tone: summary.estimatedRuleTokens > 0 ? .accent : .neutral
            ),
            tags: tags
        )
    }
}
