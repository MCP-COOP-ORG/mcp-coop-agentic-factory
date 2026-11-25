// ABOUTME: FeatureOrchestration/Harness/HarnessEntityTileAndPopoverView.swift
// ROLE: Плитка сущности (Rule/Skill/Hook) с независимым DSToggle, Hover-сигналом и нативным .popover-паспортом.
// BOUNDARIES: Чистый SwiftUI View в DSPopoverContainer(surface: .nativeGlass); делегирует @Mention в PromptComposerStore.
// CONTEXT: Реализует Progressive Disclosure для плиток Rules, Skills и Hooks в пультах 5-колоночной сетки.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Плитка сущности харнесса (`Rule` / `Skill` / `Hook`) с тумблером и нативным `.popover`-паспортом.
struct HarnessEntityTileAndPopoverView: View {
    private enum LayoutTokens {
        static let popoverWidth: CGFloat = DSControlMetrics.popoverInspectorWidth
        static let maxPopoverBodyHeight: CGFloat = DSControlMetrics.popoverMaxBodyHeight
    }

    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(PromptComposerStore.self) private var promptComposerStore: PromptComposerStore?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let entity: HarnessEntityDescriptor
    let selectedAgentTag: AgentActorTag
    let isEnabled: Bool
    let coordinateSpaceName: String
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let onHoverChanged: ((HarnessEntityDescriptor, CGRect)?) -> Void

    @State private var isHovered = false
    @State private var isDropTarget = false
    @State private var isPopoverPresented = false
    @State private var popoverBodyHeight: CGFloat = 0

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        let supportsDragAndPin = entity.kind != .hookEvent
        let isPinned = supportsDragAndPin && orchestrationStore.isHarnessEntityPinned(entity.id, kind: entity.kind)

        DSSurfaceCard(padding: .zero) {
            HStack(spacing: .zero) {
                if supportsDragAndPin {
                    DSCardDragPinRail(
                        isPinned: isPinned,
                        isHovered: isHovered,
                        pinTooltip: AppStrings.HarnessDeck.agentPinTooltip(manager: languageManager)
                    ) {
                        Task {
                            await orchestrationStore.togglePinHarnessEntity(entity.id, kind: entity.kind)
                        }
                    }

                    DSDivider(axis: .vertical)
                }

                VStack(alignment: .leading, spacing: .zero) {
                    Text(entity.title)
                        .font(DSTypography.bodyMedium)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    Spacer(minLength: .zero)

                    metricsSummaryLine

                    Spacer(minLength: .zero)

                    entityFooterRow
                }
                .padding(.horizontal, DSSpacing.sm)
                .padding(.vertical, DSSpacing.xs)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .frame(
                width: cardWidth,
                height: cardHeight,
                alignment: .leading
            )
            .clipShape(RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous))
        }
        .harnessInteractiveRibbonCard(
            itemID: entity.id,
            isHovered: isHovered,
            isDropTarget: isDropTarget,
            allowsDragDrop: supportsDragAndPin,
            interaction: HarnessRibbonCardInteraction(
                coordinateSpaceName: coordinateSpaceName,
                onTap: { isPopoverPresented = true },
                onHoverChanged: { hovering, rect in
                    isHovered = hovering
                    onHoverChanged(hovering ? (entity, rect) : nil)
                },
                onDropTargetChanged: { isDropTarget = $0 },
                onDropItem: { sourceID in
                    Task {
                        await orchestrationStore.reorderHarnessEntity(sourceID, before: entity.id, kind: entity.kind)
                    }
                }
            )
        )
        .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
            passportPopoverContent
        }
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.entityTile(entity.id))
    }

    private var scopeBadge: some View {
        let scopeText = entity.scope == .local
            ? AppStrings.HarnessDeck.scopeLocal(manager: languageManager)
            : AppStrings.HarnessDeck.scopeGlobal(manager: languageManager)
        return DSBadge(text: scopeText, tone: entity.scope == .local ? .accent : .neutral)
    }

    private var entityFooterRow: some View {
        HStack(spacing: DSSpacing.xs) {
            scopeBadge
            Spacer(minLength: DSSpacing.xs)
            DSToggle(
                title: "",
                isOn: Binding(
                    get: { isEnabled },
                    set: { newValue in
                        Task {
                            await orchestrationStore.setHarnessEntityEnabled(
                                entity.id,
                                for: selectedAgentTag,
                                isEnabled: newValue
                            )
                        }
                    }
                ),
                accessibilityID: AppAccessibilityIDs.HarnessDeck.entityToggle(entity.id)
            )
        }
    }

    @ViewBuilder
    private var metricsSummaryLine: some View {
        switch entity.payload {
        case let .rule(sectionCount, estimatedTokens, _):
            Text(
                "\(AppStrings.HarnessDeck.tokensShort(estimatedTokens, manager: languageManager)) · \(AppStrings.HarnessDeck.sectionsCount(sectionCount, manager: languageManager))"
            )
            .font(DSTypography.caption.monospacedDigit())
            .foregroundStyle(theme.textSecondary)
            .lineLimit(1)

        case let .skill(_, scriptNames, referenceNames, _, _):
            let parts = [
                AppStrings.HarnessDeck.tokensShort(entity.estimatedDeckTokens, manager: languageManager),
                scriptNames.isEmpty ? nil : AppStrings.HarnessDeck.scriptsCount(
                    scriptNames.count,
                    manager: languageManager
                ),
                referenceNames.isEmpty ? nil : AppStrings.HarnessDeck.referencesCount(
                    referenceNames.count,
                    manager: languageManager
                )
            ].compactMap(\.self)
            Text(parts.joined(separator: " · "))
                .font(DSTypography.caption.monospacedDigit())
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)

        case let .hookEvent(_, groupName, commands, _, _):
            let cmdText = AppStrings.HarnessDeck.commandsCount(commands.count, manager: languageManager)
            let lineText = groupName.isEmpty ? cmdText : "\(cmdText) · \(groupName)"
            Text(lineText)
                .font(DSTypography.caption.monospacedDigit())
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)

        case .mcpServer:
            EmptyView()
        }
    }

    private var passportPopoverContent: some View {
        DSPopoverContainer(width: LayoutTokens.popoverWidth, surface: .nativeGlass) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                popoverHeader

                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.sm) {
                        Text(entity.canonicalFilePath)
                            .font(DSTypography.monoCaption)
                            .foregroundStyle(theme.textMuted)
                            .lineLimit(2)
                            .truncationMode(.middle)

                        popoverPayloadDetails
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newHeight in
                        if newHeight > 0 {
                            popoverBodyHeight = newHeight
                        }
                    }
                }
                .frame(height: popoverBodyHeight > 0 ? min(popoverBodyHeight, LayoutTokens.maxPopoverBodyHeight) : nil)
                .scrollDisabled(popoverBodyHeight <= LayoutTokens.maxPopoverBodyHeight)

                DSDivider()
                popoverFooter
            }
        }
        .onExitCommand { isPopoverPresented = false }
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.entityPopover)
    }

    private var popoverHeader: some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(
                text: entity.scope == .local
                    ? AppStrings.HarnessDeck.scopeLocal(manager: languageManager)
                    : AppStrings.HarnessDeck.scopeGlobal(manager: languageManager),
                tone: entity.scope == .local ? .accent : .neutral
            )
            Text(entity.title)
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            Spacer()
            DSBadge(
                text: isEnabled
                    ? AppStrings.HarnessDeck.popoverEnabledForAgent(manager: languageManager)
                    : AppStrings.HarnessDeck.popoverDisabledForAgent(manager: languageManager),
                tone: isEnabled ? .success : .neutral
            )
            Button {
                isPopoverPresented = false
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.close)
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .m)))
        }
    }

    @ViewBuilder
    private var popoverPayloadDetails: some View {
        switch entity.payload {
        case let .rule(_, estimatedTokens, sectionHeadings):
            DSBadge(
                text: AppStrings.HarnessDeck.agentRuleTokens(estimatedTokens, manager: languageManager),
                tone: .info,
                isMonospaced: true
            )
            if !sectionHeadings.isEmpty {
                detailSection(
                    title: AppStrings.HarnessDeck.popoverHeadingsTitle(manager: languageManager),
                    items: sectionHeadings
                )
            }

        case let .skill(description, scriptNames, referenceNames, compatibility, allowedTools):
            Text(description)
                .font(DSTypography.body)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            let policy = entity.resolvedSkillInvocationPolicy
            let policySummary = "user:\(policy.isUserInvocable ? "on" : "off") · model:\(policy.isModelInvocationDisabled ? "off" : "on")"
            HStack(spacing: DSSpacing.xs) {
                DSChip(
                    text: "\(AppStrings.HarnessDeck.popoverInvocationPolicy(manager: languageManager)): \(policySummary)",
                    tone: .accent
                )
                if let compatibility, !compatibility.isEmpty {
                    DSChip(text: compatibility, tone: .neutral)
                }
            }
            if !allowedTools.isEmpty {
                detailSection(
                    title: AppStrings.HarnessDeck.popoverAllowedToolsTitle(manager: languageManager),
                    items: allowedTools
                )
            }
            if !scriptNames.isEmpty {
                detailSection(
                    title: AppStrings.HarnessDeck.popoverScriptsTitle(manager: languageManager),
                    items: scriptNames
                )
            }
            if !referenceNames.isEmpty {
                detailSection(
                    title: AppStrings.HarnessDeck.popoverReferencesTitle(manager: languageManager),
                    items: referenceNames
                )
            }

        case let .hookEvent(_, groupName, commands, matchers, _):
            if !groupName.isEmpty {
                DSChip(text: groupName, tone: .accent)
            }
            if !matchers.isEmpty {
                detailSection(
                    title: AppStrings.HarnessDeck.popoverMatchersTitle(manager: languageManager),
                    items: matchers
                )
            }
            if !commands.isEmpty {
                detailSection(
                    title: AppStrings.HarnessDeck.popoverCommandsTitle(manager: languageManager),
                    items: commands
                )
            }
            Text(AppStrings.HarnessDeck.popoverHookTrustHint(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.statusWarning)
                .fixedSize(horizontal: false, vertical: true)

        case .mcpServer:
            EmptyView()
        }
    }

    private func detailSection(title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(title)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
            ForEach(items, id: \.self) { entry in
                Text(entry)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var popoverFooter: some View {
        HStack(spacing: DSSpacing.md) {
            let openTitle = entity.kind == .hookEvent
                ? AppStrings.HarnessDeck.popoverOpenHooksFile(manager: languageManager)
                : AppStrings.HarnessDeck.popoverOpenFile(manager: languageManager)
            Button {
                orchestrationStore.openHarnessFile(canonicalPath: entity.canonicalFilePath)
                isPopoverPresented = false
            } label: {
                DSButtonLabel(openTitle, leadingSymbol: AppSymbols.openExternalApp)
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.entityOpenFile)

            Spacer()

            if entity.kind != .hookEvent, let promptComposerStore {
                Button {
                    let candidate = AtMentionCandidateDescriptor(
                        id: entity.id,
                        category: .filesAndFolders,
                        badge: .file,
                        insertionToken: entity.sourceDisplayPath,
                        title: entity.title,
                        subtitle: entity.sourceDisplayPath,
                        target: .workspaceFile(relativePath: entity.sourceDisplayPath)
                    )
                    promptComposerStore.applyAtMentionCandidate(candidate)
                    isPopoverPresented = false
                } label: {
                    DSButtonLabel(
                        AppStrings.HarnessDeck.popoverMention(manager: languageManager),
                        leadingSymbol: AppSymbols.mention
                    )
                }
                .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
                .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.entityMention)
            }
        }
    }
}
