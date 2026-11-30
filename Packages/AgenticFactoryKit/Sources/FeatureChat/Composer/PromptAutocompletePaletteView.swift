// ABOUTME: FeatureChat/Composer/PromptAutocompletePaletteView.swift
// ROLE: Контент нативного всплывающего меню и каскадного подменю `/` команд и `@`-упоминаний для NSPanel.
// BOUNDARIES: Чистая SwiftUI-вьюха поверх DesignSystem и PromptComposerStore без бизнес-логики и импортов AppKit.
// CONTEXT: Модуль FeatureChat (Composer), рендерится внутри DSFloatingMenuPanelBridge над композером.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

enum PromptAutocompleteMenuMetrics {
    static let primaryWidth: CGFloat = 310
    static let fuzzyPrimaryWidth: CGFloat = 420
    static let submenuWidth: CGFloat = 360
    static let singleLineRowHeight: CGFloat = 32
    static let twoLineRowHeight: CGFloat = 44
    static let sectionHeaderHeight: CGFloat = 24
    static let maxListHeight: CGFloat = 264
    static let anchorOffsetY: CGFloat = 14
    static let contentPadding: CGFloat = 10
    static let scrollerTrailingPadding: CGFloat = 10
    static let submenuHoverIntentMilliseconds = 160
    static let submenuHoverIntentDelay: Duration = .milliseconds(submenuHoverIntentMilliseconds)
}

/// Основное всплывающее меню `/` команд и гибридного `@`-автодополнения в стиле macOS 26.
struct PromptPrimaryAutocompleteMenuView: View {
    let languageManager: LanguageManager

    @Environment(PromptComposerStore.self) private var composerStore
    @Environment(\.theme) private var theme
    @State private var hoverIntentTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            if composerStore.activeSlashMatch != nil {
                slashMenuContent
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.slashPalette)
            } else if composerStore.activeAtMentionMatch != nil {
                atMentionPrimaryContent
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.atMentionPalette)
            }
        }
        .padding(PromptAutocompleteMenuMetrics.contentPadding)
        .onDisappear { hoverIntentTask?.cancel() }
    }

    // MARK: - `/` Слэш-команды

    private var slashMenuContent: some View {
        let commands = composerStore.filteredSlashCommands
        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            PromptAutocompleteMenuHeader(
                text: AppStrings.PromptComposer.slashPaletteHeaderHint(manager: languageManager)
            )

            if commands.isEmpty {
                PromptAutocompleteEmptyLabel(languageManager: languageManager)
            } else {
                PromptAutocompleteBoundedList(
                    itemCount: commands.count,
                    rowHeight: PromptAutocompleteMenuMetrics.twoLineRowHeight,
                    scrollTarget: composerStore.highlightedPrimaryIndex,
                    keyboardScrollNonce: composerStore.keyboardScrollNonce
                ) {
                    ForEach(Array(commands.enumerated()), id: \.element.id) { index, command in
                        slashRow(command, index: index)
                            .id(index)
                    }
                }
            }
        }
    }

    private func slashRow(_ command: SlashCommandDescriptor, index: Int) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSPopoverOptionRow(
                title: "\(command.displayCommand) — \(command.title)",
                subtitle: command.summary,
                systemImage: command.symbolName,
                isKeyboardHighlighted: composerStore.highlightedPrimaryIndex == index,
                tone: command.source.isSystemHarness ? .accent : .violet,
                useSystemMenuHighlight: true,
                accessibilityID: AppAccessibilityIDs.PromptComposer.slashPaletteOption(command.id),
                onHoverChanged: { hovering in
                    if hovering {
                        composerStore.highlightPrimaryIndex(index)
                    }
                }
            ) {
                composerStore.applySlashCandidate(command)
            }

            DSBadge(
                text: AppStrings.slashCategoryBadge(command.source, manager: languageManager),
                tone: command.source.isSystemHarness ? .accent : .violet,
                isMonospaced: true
            )

            if command.blocksMutatingTools {
                DSBadge(
                    text: AppStrings.slashLifecycleModeTitle(.stickyReadOnly, manager: languageManager),
                    tone: .warning
                )
            }
        }
    }

    // MARK: - `@` Гибридное меню (категории + приоритетные элементы vs плоский fuzzy-поиск)

    @ViewBuilder
    private var atMentionPrimaryContent: some View {
        if composerStore.isAtMentionQueryEmpty {
            atMentionHybridRootContent
        } else {
            atMentionFuzzyListContent
        }
    }

    private var atMentionHybridRootContent: some View {
        let categories = composerStore.availableAtMentionCategories
        let priorityItems = composerStore.priorityAtMentionCandidates
        let estimatedHeight =
            CGFloat(categories.count) * PromptAutocompleteMenuMetrics.singleLineRowHeight
                + (priorityItems.isEmpty ? 0 : PromptAutocompleteMenuMetrics.sectionHeaderHeight)
                + CGFloat(priorityItems.count) * PromptAutocompleteMenuMetrics.twoLineRowHeight

        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            PromptAutocompleteMenuHeader(
                text: AppStrings.PromptComposer.atMentionPaletteHeaderHint(manager: languageManager)
            )

            if categories.isEmpty, priorityItems.isEmpty {
                PromptAutocompleteEmptyLabel(languageManager: languageManager)
            } else {
                PromptAutocompleteBoundedList(
                    estimatedHeight: estimatedHeight,
                    scrollTarget: composerStore.highlightedPrimaryIndex,
                    keyboardScrollNonce: composerStore.keyboardScrollNonce
                ) {
                    ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                        categoryRow(category, index: index)
                            .id(index)
                    }

                    if !priorityItems.isEmpty {
                        DSDivider()
                            .padding(.vertical, DSSpacing.xxs)

                        Text(AppStrings.PromptComposer.atMentionPalettePrioritySection(manager: languageManager))
                            .font(DSTypography.microBadge)
                            .foregroundStyle(theme.textMuted)
                            .padding(.horizontal, DSSpacing.xs)

                        ForEach(Array(priorityItems.enumerated()), id: \.element.id) { offset, candidate in
                            let rowIndex = categories.count + offset
                            PromptAtMentionRowView(
                                candidate: candidate,
                                isHighlighted: composerStore.openSubmenuCategory == nil
                                    && composerStore.highlightedPrimaryIndex == rowIndex,
                                languageManager: languageManager,
                                onHover: { composerStore.highlightPrimaryIndex(rowIndex) },
                                onSelect: { composerStore.applyAtMentionCandidate(candidate) }
                            )
                            .id(rowIndex)
                        }
                    }
                }
            }
        }
    }

    private var atMentionFuzzyListContent: some View {
        let candidates = composerStore.filteredAtMentions
        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            PromptAutocompleteMenuHeader(
                text: AppStrings.PromptComposer.atMentionPaletteHeaderHint(manager: languageManager)
            )

            if candidates.isEmpty {
                PromptAutocompleteEmptyLabel(languageManager: languageManager)
            } else {
                PromptAutocompleteBoundedList(
                    itemCount: candidates.count,
                    rowHeight: PromptAutocompleteMenuMetrics.twoLineRowHeight,
                    scrollTarget: composerStore.highlightedPrimaryIndex,
                    keyboardScrollNonce: composerStore.keyboardScrollNonce
                ) {
                    ForEach(Array(candidates.enumerated()), id: \.element.id) { index, candidate in
                        PromptAtMentionRowView(
                            candidate: candidate,
                            isHighlighted: composerStore.highlightedPrimaryIndex == index,
                            languageManager: languageManager,
                            onHover: { composerStore.highlightPrimaryIndex(index) },
                            onSelect: { composerStore.applyAtMentionCandidate(candidate) }
                        )
                        .id(index)
                    }
                }
            }
        }
    }

    private func categoryRow(_ category: AtMentionCategoryKind, index: Int) -> some View {
        let isHighlighted = composerStore.openSubmenuCategory == category
            || (composerStore.openSubmenuCategory == nil && composerStore.highlightedPrimaryIndex == index)
        return DSPopoverOptionRow(
            title: AppStrings.atMentionContourTitle(category, manager: languageManager),
            systemImage: categorySymbol(for: category),
            isKeyboardHighlighted: isHighlighted,
            hasSubmenu: true,
            tone: theme.tone(for: category),
            useSystemMenuHighlight: true,
            accessibilityID: AppAccessibilityIDs.PromptComposer.atMentionCategoryOption(category.rawValue),
            onHoverChanged: { hovering in
                hoverIntentTask?.cancel()
                guard hovering else { return }
                hoverIntentTask = Task {
                    try? await Task.sleep(for: PromptAutocompleteMenuMetrics.submenuHoverIntentDelay)
                    guard !Task.isCancelled else { return }
                    composerStore.selectSubmenuCategory(category)
                }
            }
        ) {
            hoverIntentTask?.cancel()
            composerStore.selectSubmenuCategory(category)
        }
    }

    private func categorySymbol(for category: AtMentionCategoryKind) -> String {
        switch category {
        case .filesAndFolders: AppSymbols.folder
        case .astSymbols: AppSymbols.sparkles
        case .contextGraph: AppSymbols.contextGraph
        case .git: AppSymbols.gitBranch
        case .subagents: AppSymbols.cpu
        case .artifacts: AppSymbols.artifactsAll
        case .mcpResources: AppSymbols.serverRack
        }
    }
}

/// Каскадное подменю справа для выбранной категории `@`-упоминаний.
struct PromptAtMentionSubmenuView: View {
    let languageManager: LanguageManager

    @Environment(PromptComposerStore.self) private var composerStore

    var body: some View {
        let candidates = composerStore.submenuAtMentionCandidates
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            if let category = composerStore.openSubmenuCategory {
                PromptAutocompleteMenuHeader(
                    text: AppStrings.atMentionContourTitle(category, manager: languageManager)
                )
            }

            if candidates.isEmpty {
                PromptAutocompleteEmptyLabel(languageManager: languageManager)
            } else {
                PromptAutocompleteBoundedList(
                    itemCount: candidates.count,
                    rowHeight: PromptAutocompleteMenuMetrics.twoLineRowHeight,
                    scrollTarget: composerStore.highlightedSubmenuIndex,
                    keyboardScrollNonce: composerStore.keyboardScrollNonce
                ) {
                    ForEach(Array(candidates.enumerated()), id: \.element.id) { index, candidate in
                        PromptAtMentionRowView(
                            candidate: candidate,
                            isHighlighted: composerStore.highlightedSubmenuIndex == index,
                            languageManager: languageManager,
                            onHover: { composerStore.highlightSubmenuIndex(index) },
                            onSelect: { composerStore.applyAtMentionCandidate(candidate) }
                        )
                        .id(index)
                    }
                }
            }
        }
        .padding(PromptAutocompleteMenuMetrics.contentPadding)
        .animation(DSAnimation.micro, value: composerStore.openSubmenuCategory)
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.atMentionSubmenu)
    }
}

// MARK: - Переиспользуемые внутренние примитивы меню (DRY)

private struct PromptAutocompleteMenuHeader: View {
    let text: String
    @Environment(\.theme) private var theme

    var body: some View {
        Text(text)
            .font(DSTypography.captionMedium)
            .foregroundStyle(theme.textSecondary)
            .lineLimit(1)
            .padding(.horizontal, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxs)
    }
}

private struct PromptAutocompleteEmptyLabel: View {
    let languageManager: LanguageManager
    @Environment(\.theme) private var theme

    var body: some View {
        Text(AppStrings.PromptComposer.atMentionPaletteEmpty(manager: languageManager))
            .font(DSTypography.caption)
            .foregroundStyle(theme.textMuted)
            .padding(.horizontal, DSSpacing.xs)
            .padding(.vertical, DSSpacing.sm)
    }
}

private struct PromptAtMentionRowView: View {
    let candidate: AtMentionCandidateDescriptor
    let isHighlighted: Bool
    let languageManager: LanguageManager
    let onHover: () -> Void
    let onSelect: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            DSPopoverOptionRow(
                title: candidate.title,
                subtitle: candidate.subtitle,
                isKeyboardHighlighted: isHighlighted,
                tone: theme.tone(for: candidate.badge),
                useSystemMenuHighlight: true,
                accessibilityID: AppAccessibilityIDs.PromptComposer.atMentionPaletteOption(candidate.id),
                onHoverChanged: { hovering in
                    if hovering {
                        onHover()
                    }
                },
                action: onSelect
            )

            DSBadge(
                text: AppStrings.atMentionBadgeLabel(candidate.badge, manager: languageManager),
                tone: theme.tone(for: candidate.badge),
                isMonospaced: true
            )
        }
    }
}

private struct PromptAutocompleteBoundedList<Content: View>: View {
    let estimatedHeight: CGFloat
    let scrollTarget: Int
    let keyboardScrollNonce: Int
    @ViewBuilder let content: () -> Content

    init(
        estimatedHeight: CGFloat,
        scrollTarget: Int,
        keyboardScrollNonce: Int,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.estimatedHeight = estimatedHeight
        self.scrollTarget = scrollTarget
        self.keyboardScrollNonce = keyboardScrollNonce
        self.content = content
    }

    init(
        itemCount: Int,
        rowHeight: CGFloat,
        scrollTarget: Int,
        keyboardScrollNonce: Int,
        @ViewBuilder content: @escaping () -> Content
    ) {
        let total = CGFloat(itemCount) * rowHeight + CGFloat(max(0, itemCount - 1)) * DSSpacing.xxs
        self.init(
            estimatedHeight: total,
            scrollTarget: scrollTarget,
            keyboardScrollNonce: keyboardScrollNonce,
            content: content
        )
    }

    var body: some View {
        let needsScroll = estimatedHeight > PromptAutocompleteMenuMetrics.maxListHeight
        let stack = VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            content()
        }
        if needsScroll {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    stack
                        .padding(.trailing, PromptAutocompleteMenuMetrics.scrollerTrailingPadding)
                }
                .scrollIndicators(.automatic)
                .frame(height: PromptAutocompleteMenuMetrics.maxListHeight)
                .onChange(of: keyboardScrollNonce) { _, _ in
                    proxy.scrollTo(scrollTarget, anchor: .center)
                }
            }
        } else {
            stack
        }
    }
}
