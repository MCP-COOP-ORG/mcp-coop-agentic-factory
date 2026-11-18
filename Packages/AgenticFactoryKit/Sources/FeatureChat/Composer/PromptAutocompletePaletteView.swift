// ABOUTME: FeatureChat/Composer/PromptAutocompletePaletteView.swift
// ROLE: Плавающая палитра автодополнения / слэш-команд и @-упоминаний поверх DSPopoverContainer.
// BOUNDARIES: Читает только PromptComposerStore и DesignSystem без бизнес-логики и собственных кешей.
// CONTEXT: Модуль FeatureChat (Composer) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

private enum PaletteMetrics {
    static let paletteWidth: CGFloat = 420
    static let maxListHeight: CGFloat = 220
}

struct PromptAutocompletePaletteView: View {
    let languageManager: LanguageManager

    @Environment(PromptComposerStore.self) private var composerStore
    @Environment(\.theme) private var theme
    @State private var selectedCategory: AtMentionCategoryKind?

    var body: some View {
        DSPopoverContainer(width: PaletteMetrics.paletteWidth, surface: .card) {
            if composerStore.activeSlashMatch != nil {
                slashPaletteContent
                    .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.slashPalette)
            } else if composerStore.activeAtMentionMatch != nil {
                atMentionPaletteContent
                    .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.atMentionPalette)
            }
        }
    }

    private var slashPaletteContent: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.PromptComposer.slashPaletteHeaderHint(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)

            DSDivider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(composerStore.filteredSlashCommands) { command in
                        slashRow(command)
                    }
                }
            }
            .frame(maxHeight: PaletteMetrics.maxListHeight)
        }
    }

    private func slashRow(_ command: SlashCommandDescriptor) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSPopoverOptionRow(
                title: "\(command.displayCommand) — \(command.title)",
                subtitle: command.summary,
                systemImage: command.symbolName,
                tone: command.source.isSystemHarness ? .accent : .violet,
                accessibilityID: AppAccessibilityIDs.PromptComposer.slashPaletteOption(command.id)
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

    private var atMentionPaletteContent: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            headerHintRow

            categoryFilterStrip

            DSDivider()

            let candidates = filteredAtMentionCandidates
            if candidates.isEmpty {
                Text(AppStrings.PromptComposer.atMentionPaletteEmpty(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                    .padding(.vertical, DSSpacing.sm)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: DSSpacing.xxs) {
                        let priorityItems = candidates.filter(\.isPrioritySessionItem)
                        let regularItems = candidates.filter { !$0.isPrioritySessionItem }

                        if !priorityItems.isEmpty {
                            Text(AppStrings.PromptComposer.atMentionPalettePrioritySection(manager: languageManager))
                                .font(DSTypography.microBadge)
                                .foregroundStyle(theme.textMuted)
                                .padding(.horizontal, DSSpacing.xs)
                            ForEach(priorityItems) { candidate in
                                atMentionRow(candidate)
                            }
                        }

                        ForEach(regularItems) { candidate in
                            atMentionRow(candidate)
                        }
                    }
                }
                .frame(maxHeight: PaletteMetrics.maxListHeight)
            }
        }
    }

    @ViewBuilder
    private var headerHintRow: some View {
        if let selectedCategory {
            HStack(spacing: DSSpacing.xs) {
                DSButton(
                    title: AppStrings.PromptComposer.atMentionPaletteBackToAll(manager: languageManager),
                    leadingSymbol: AppSymbols.chevronRight,
                    variant: .ghost,
                    size: .compact
                ) {
                    self.selectedCategory = nil
                }
                Text(AppStrings.PromptComposer.atMentionPaletteCategoryHeaderHint(
                    AppStrings.atMentionContourTitle(selectedCategory, manager: languageManager),
                    manager: languageManager
                ))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)
            }
        } else {
            Text(AppStrings.PromptComposer.atMentionPaletteHeaderHint(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
        }
    }

    private var categoryFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(AtMentionCategoryKind.allCases) { category in
                    let isSelected = selectedCategory == category
                    DSChip(
                        text: AppStrings.atMentionContourTitle(category, manager: languageManager),
                        tone: isSelected ? theme.tone(for: category) : .neutral,
                        onTap: {
                            selectedCategory = isSelected ? nil : category
                        }
                    )
                }
            }
        }
    }

    private var filteredAtMentionCandidates: [AtMentionCandidateDescriptor] {
        guard let selectedCategory else {
            return composerStore.filteredAtMentions
        }
        return composerStore.filteredAtMentions.filter { $0.category == selectedCategory }
    }

    private func atMentionRow(_ candidate: AtMentionCandidateDescriptor) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSPopoverOptionRow(
                title: candidate.title,
                subtitle: candidate.subtitle,
                tone: theme.tone(for: candidate.badge),
                accessibilityID: AppAccessibilityIDs.PromptComposer.atMentionPaletteOption(candidate.id)
            ) {
                composerStore.applyAtMentionCandidate(candidate)
            }

            DSBadge(
                text: AppStrings.atMentionBadgeLabel(candidate.badge, manager: languageManager),
                tone: theme.tone(for: candidate.badge),
                isMonospaced: true
            )
        }
    }
}
