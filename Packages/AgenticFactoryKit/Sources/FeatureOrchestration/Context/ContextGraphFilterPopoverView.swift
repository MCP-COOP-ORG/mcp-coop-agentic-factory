// ABOUTME: FeatureOrchestration/Context/ContextGraphFilterPopoverView.swift
// ROLE: Поповер фильтрации и поиска карты контекста (поиск, типы сущностей, ошибки, глубина дерева и скоуп субагента).
// BOUNDARIES: Чистый SwiftUI View, читающий/изменяющий ContextGraphFilterCriteria в OrchestrationStore.
// CONTEXT: Вызывается из ContextGraphBottomControlBarView; использует DSPopoverContainer и DesignSystem.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Поповер фильтров, поиска и скоупа субагентов для Context Graph Mission Map.
struct ContextGraphFilterPopoverView: View {
    private enum Tokens {
        static let popoverWidth: CGFloat = 310
        static let entityChipMinWidth: CGFloat = 72
        static let maxDepthMin = 1
        static let maxDepthMax = 4
        static let maxDepthOptions: [Int] = Array(maxDepthMin ... maxDepthMax)
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var searchBinding: Binding<String> {
        Binding(
            get: { orchestrationStore.contextGraphFilter.searchQuery },
            set: { newValue in
                var updated = orchestrationStore.contextGraphFilter
                updated.searchQuery = newValue
                orchestrationStore.updateContextGraphFilter(updated)
            }
        )
    }

    private var onlyIssuesBinding: Binding<Bool> {
        Binding(
            get: { orchestrationStore.contextGraphFilter.onlyWithIssues },
            set: { newValue in
                var updated = orchestrationStore.contextGraphFilter
                updated.onlyWithIssues = newValue
                orchestrationStore.updateContextGraphFilter(updated)
            }
        )
    }

    private var availableActorTags: [AgentActorTag] {
        var tags: [AgentActorTag] = [.mainAgent]
        let subagentTags = Set(orchestrationStore.subagentWorkingContexts.keys)
            .union(orchestrationStore.roleSpecsByTag.keys)
            .filter(\.isSubAgent)
            .sorted { $0.code < $1.code }
        tags.append(contentsOf: subagentTags)
        return tags
    }

    var body: some View {
        DSPopoverContainer(width: Tokens.popoverWidth, surface: .nativeGlass) {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                HStack {
                    Text(AppStrings.ContextGraph.filterTitle(manager: languageManager))
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    if orchestrationStore.contextGraphFilter.isActive {
                        Button {
                            orchestrationStore.resetContextGraphFilters()
                        } label: {
                            DSButtonLabel(AppStrings.ContextGraph.filterReset(manager: languageManager))
                        }
                        .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
                    }
                }

                DSTextField(
                    placeholder: AppStrings.ContextGraph.filterSearchPlaceholder(manager: languageManager),
                    text: searchBinding,
                    isSearch: true
                )

                entityTypesSection

                DSToggle(
                    title: AppStrings.ContextGraph.filterOnlyWithIssues(manager: languageManager),
                    isOn: onlyIssuesBinding
                )

                depthSection
                actorScopeSection
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphFilterPopover)
    }

    private var entityTypesSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.ContextGraph.filterEntityTypes(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: Tokens.entityChipMinWidth), spacing: DSSpacing.xs)],
                alignment: .leading,
                spacing: DSSpacing.xs
            ) {
                ForEach(ContextEntityKind.allCases, id: \.self) { kind in
                    let isSelected = orchestrationStore.contextGraphFilter.includedKinds.contains(kind)
                    DSChip(
                        text: kind.codeBadge,
                        tone: isSelected ? theme.tone(for: kind) : .neutral,
                        onTap: {
                            toggleKind(kind)
                        }
                    )
                    .opacity(isSelected ? 1.0 : DSOpacity.disabled)
                }
            }
        }
    }

    private var depthSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.ContextGraph.filterMaxDepth(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            HStack(spacing: DSSpacing.xs) {
                let currentDepth = orchestrationStore.contextGraphFilter.maxTreeDepth
                DSChip(
                    text: AppStrings.ContextGraph.filterAllDepths(manager: languageManager),
                    tone: currentDepth == nil ? .accent : .neutral,
                    onTap: { setMaxDepth(nil) }
                )
                ForEach(Tokens.maxDepthOptions, id: \.self) { depth in
                    DSChip(
                        text: "\(depth)",
                        tone: currentDepth == depth ? .accent : .neutral,
                        onTap: { setMaxDepth(depth) }
                    )
                }
            }
        }
    }

    private var actorScopeSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.ContextGraph.filterActorScope(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.xs) {
                    let currentActor = orchestrationStore.contextGraphFilter.scopedActorTag
                    DSChip(
                        text: AppStrings.ContextGraph.filterAllActors(manager: languageManager),
                        tone: currentActor == nil ? .accent : .neutral,
                        onTap: { setActorScope(nil) }
                    )
                    ForEach(availableActorTags) { tag in
                        DSChip(
                            text: tag.bracketedBadge,
                            tone: currentActor == tag ? .accent : .neutral,
                            onTap: { setActorScope(tag) }
                        )
                    }
                }
            }
        }
    }

    private func toggleKind(_ kind: ContextEntityKind) {
        var updated = orchestrationStore.contextGraphFilter
        if updated.includedKinds.contains(kind) {
            if updated.includedKinds.count > 1 {
                updated.includedKinds.remove(kind)
            }
        } else {
            updated.includedKinds.insert(kind)
        }
        orchestrationStore.updateContextGraphFilter(updated)
    }

    private func setMaxDepth(_ depth: Int?) {
        var updated = orchestrationStore.contextGraphFilter
        updated.maxTreeDepth = depth
        orchestrationStore.updateContextGraphFilter(updated)
    }

    private func setActorScope(_ actorTag: AgentActorTag?) {
        var updated = orchestrationStore.contextGraphFilter
        updated.scopedActorTag = actorTag
        orchestrationStore.updateContextGraphFilter(updated)
    }
}
