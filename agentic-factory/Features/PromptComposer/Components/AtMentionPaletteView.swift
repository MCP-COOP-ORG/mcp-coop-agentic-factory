//
//  AtMentionPaletteView.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Всплывающая вверх палитра автодополнения @-меншенов над карточкой композера:
//  категории 7 контуров, приоритетные элементы сессии и ранжированный поиск кандидатов (AC-1..AC-3 / Swift 6 @MainActor / Zero Magic)
//

import SwiftUI

// MARK: - Элемент плоского списка палитры (AtMentionPaletteItem — AC-2)

/// Элемент плоского списка отображения палитры автодополнения `@`-меншенов.
/// Позволяет контроллеру автодополнения единым индексом `selectedIndex`
/// перемещаться стрелками `↑` / `↓` по категориям, приоритетным элементам и результатам поиска.
public enum AtMentionPaletteItem: Identifiable, Equatable, Sendable {
    case category(category: AtMentionCategoryKind, count: Int)
    case candidate(AtMentionCandidateDescriptor)

    public var id: String {
        switch self {
        case let .category(category, _):
            return "category:\(category.rawValue)"
        case let .candidate(descriptor):
            return "candidate:\(descriptor.id)"
        }
    }
}

// MARK: - Всплывающая палитра @-меншенов (AtMentionPaletteView — AC-2)

/// Всплывающая вверх карточка автодополнения `@` над `PromptComposerView` (`AC-2`).
/// Построена поверх универсального контейнера `PromptAutocompletePaletteScaffoldView`.
public struct AtMentionPaletteView: View {
    public let items: [AtMentionPaletteItem]
    public let selectedIndex: Int
    public let selectedCategory: AtMentionCategoryKind?
    public let onSelectCategory: (AtMentionCategoryKind) -> Void
    public let onSelectCandidate: (AtMentionCandidateDescriptor) -> Void
    public let onStepBackToCategories: () -> Void

    @Environment(\.theme) private var theme

    public init(
        items: [AtMentionPaletteItem],
        selectedIndex: Int,
        selectedCategory: AtMentionCategoryKind? = nil,
        onSelectCategory: @escaping (AtMentionCategoryKind) -> Void,
        onSelectCandidate: @escaping (AtMentionCandidateDescriptor) -> Void,
        onStepBackToCategories: @escaping () -> Void
    ) {
        self.items = items
        self.selectedIndex = selectedIndex
        self.selectedCategory = selectedCategory
        self.onSelectCategory = onSelectCategory
        self.onSelectCandidate = onSelectCandidate
        self.onStepBackToCategories = onStepBackToCategories
    }

    public var body: some View {
        let promptMetrics = theme.dimensions.prompt

        PromptAutocompletePaletteScaffoldView(
            items: items,
            selectedIndex: selectedIndex,
            maxVisibleRows: promptMetrics.atMentionPaletteMaxVisibleRows,
            accessibilityIdentifier: AppAccessibilityIDs.workspacePromptAtMentionPalette,
            header: {
                headerView(promptMetrics: promptMetrics)
            },
            emptyView: {
                emptyStateView
            },
            rowView: { item, _, isSelected in
                switch item {
                case let .category(category, count):
                    AtMentionCategoryRowView(
                        category: category,
                        count: count,
                        isSelected: isSelected,
                        onSelect: {
                            onSelectCategory(category)
                        }
                    )
                    .equatable()

                case let .candidate(candidate):
                    AtMentionCandidateRowView(
                        candidate: candidate,
                        isSelected: isSelected,
                        onSelect: {
                            onSelectCandidate(candidate)
                        }
                    )
                    .equatable()
                }
            }
        )
    }

    // MARK: - Подкомпоненты шапки и пустого состояния

    @ViewBuilder
    private func headerView(promptMetrics: ThemeDimensions.Prompt) -> some View {
        if let selectedCategory {
            categoryHeaderView(selectedCategory: selectedCategory, promptMetrics: promptMetrics)
        } else {
            rootHeaderView(promptMetrics: promptMetrics)
        }
    }

    @ViewBuilder
    private func rootHeaderView(promptMetrics: ThemeDimensions.Prompt) -> some View {
        HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
            Image(systemName: AppSymbols.atMentionTrigger)
                .font(theme.typography.chevron)
                .foregroundStyle(theme.textMuted)

            Text(AppStrings.atMentionPaletteHeaderHint)
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textSecondary)

            Spacer(minLength: .zero)
        }
        .padding(.horizontal, promptMetrics.atMentionPaletteRowHorizontalPadding)
        .padding(.top, promptMetrics.atMentionPalettePadding)
        .padding(.bottom, promptMetrics.atMentionPaletteRowSpacing)
    }

    @ViewBuilder
    private func categoryHeaderView(
        selectedCategory: AtMentionCategoryKind,
        promptMetrics: ThemeDimensions.Prompt
    ) -> some View {
        HStack(spacing: promptMetrics.atMentionPaletteCategoryHeaderSpacing) {
            Button(action: onStepBackToCategories) {
                HStack(spacing: theme.dimensions.tile.tagVerticalSpacing) {
                    Image(systemName: AppSymbols.chevronLeft)
                        .font(theme.typography.chevron)
                    Text(AppStrings.atMentionPaletteBackToAllTitle)
                        .font(theme.typography.tileTag)
                }
                .foregroundStyle(theme.accentTeal)
            }
            .buttonStyle(.plain)
            .help(AppStrings.atMentionPaletteBackToAllTitle)
            .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAtMentionCategoryBackButton)

            Text(AppSymbols.breadcrumbDotSeparator)
                .foregroundStyle(theme.textMuted)

            Image(systemName: selectedCategory.systemImage)
                .font(theme.typography.chevron)
                .foregroundStyle(selectedCategory.accentColor(in: theme))

            Text(selectedCategory.localizedTitle)
                .font(theme.typography.tileTag.weight(.semibold))
                .foregroundStyle(theme.textPrimary)

            Spacer(minLength: .zero)

            Text(AppStrings.atMentionPaletteCategoryHeaderHint(categoryTitle: selectedCategory.localizedTitle))
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textMuted)
        }
        .padding(.horizontal, promptMetrics.atMentionPaletteRowHorizontalPadding)
        .padding(.top, promptMetrics.atMentionPalettePadding)
        .padding(.bottom, promptMetrics.atMentionPaletteRowSpacing)
    }

    @ViewBuilder
    private var emptyStateView: some View {
        HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
            Image(systemName: AppSymbols.tileInfo)
                .font(theme.typography.chevron)
                .foregroundStyle(theme.textMuted)

            Text(AppStrings.atMentionPaletteEmptyTitle)
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textSecondary)

            Spacer(minLength: .zero)
        }
        .padding(.horizontal, theme.dimensions.prompt.atMentionPaletteRowHorizontalPadding)
        .padding(.vertical, theme.dimensions.prompt.atMentionPaletteRowVerticalPadding)
    }
}

// MARK: - Строка категории палитры (AtMentionCategoryRowView — Equatable Subview)

/// Строка категории верхнего уровня палитры `@`-меншенов (`Equatable`) с бейджем и количеством.
public struct AtMentionCategoryRowView: View, Equatable {
    public let category: AtMentionCategoryKind
    public let count: Int
    public let isSelected: Bool
    public let onSelect: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    public static func == (lhs: AtMentionCategoryRowView, rhs: AtMentionCategoryRowView) -> Bool {
        lhs.category == rhs.category && lhs.count == rhs.count && lhs.isSelected == rhs.isSelected
    }

    public var body: some View {
        let promptMetrics = theme.dimensions.prompt
        let tileMetrics = theme.dimensions.tile
        let accentColor = category.accentColor(in: theme)

        Button(action: onSelect) {
            HStack(spacing: tileMetrics.topRowItemSpacing) {
                // Иконка категории
                Image(systemName: category.systemImage)
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(isSelected ? theme.accentTeal : accentColor)
                    .frame(width: promptMetrics.atMentionPaletteIconWidth, alignment: .center)

                // Заголовок категории
                Text(category.localizedTitle)
                    .font(theme.typography.logActorBadge)
                    .foregroundStyle(theme.textPrimary)

                // Мини-бейдж категории по умолчанию: [FILE], [SYM], [AGENT] и т.д.
                Text(category.defaultBadge.rawValue)
                    .font(theme.typography.tileCodeBadge)
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, tileMetrics.codeBadgeHorizontalPadding)
                    .padding(.vertical, tileMetrics.codeBadgeVerticalPadding)
                    .background(accentColor.opacity(AppAnimations.tileCodeBadgeFillOpacity))
                    .clipShape(RoundedRectangle(cornerRadius: tileMetrics.codeBadgeCornerRadius, style: .continuous))

                // Краткое описание категории
                Text(category.localizedSummary)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: .zero)

                // Количество элементов, если известно (> 0)
                if count > 0 {
                    Text(String(count))
                        .font(theme.typography.tileCodeBadge)
                        .foregroundStyle(theme.textMuted)
                }

                // Шеврон входа в категорию
                Image(systemName: AppSymbols.chevronRight)
                    .font(theme.typography.chevron)
                    .foregroundStyle(theme.textMuted)
            }
            .padding(.horizontal, promptMetrics.atMentionPaletteRowHorizontalPadding)
            .padding(.vertical, promptMetrics.atMentionPaletteRowVerticalPadding)
            .background(rowBackgroundFill)
            .clipShape(RoundedRectangle(cornerRadius: promptMetrics.atMentionPaletteRowCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: promptMetrics.atMentionPaletteRowCornerRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? theme.accentTeal.opacity(AppAnimations.tileActiveBorderOpacity) : .clear,
                        lineWidth: theme.dimensions.dividerThickness
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAtMentionCategoryRow(category: category.rawValue))
    }

    private var rowBackgroundFill: Color {
        if isSelected {
            return theme.accentTeal.opacity(AppAnimations.autocompletePaletteSelectedRowFillOpacity)
        } else if isHovered {
            return theme.surfaceHover
        } else {
            return .clear
        }
    }
}

// MARK: - Строка кандидата сущности (AtMentionCandidateRowView — Equatable Subview)

/// Строка конкретной сущности контура в палитре `@`-меншенов (`Equatable`) с бейджем, заголовком и путём.
public struct AtMentionCandidateRowView: View, Equatable {
    public let candidate: AtMentionCandidateDescriptor
    public let isSelected: Bool
    public let onSelect: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    public static func == (lhs: AtMentionCandidateRowView, rhs: AtMentionCandidateRowView) -> Bool {
        lhs.candidate == rhs.candidate && lhs.isSelected == rhs.isSelected
    }

    public var body: some View {
        let promptMetrics = theme.dimensions.prompt
        let tileMetrics = theme.dimensions.tile
        let badgeColor = candidate.badge.accentColor(in: theme)

        Button(action: onSelect) {
            HStack(spacing: tileMetrics.topRowItemSpacing) {
                // Иконка сущности
                Image(systemName: candidate.badge.systemImage)
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(isSelected ? theme.accentTeal : badgeColor)
                    .frame(width: promptMetrics.atMentionPaletteIconWidth, alignment: .center)

                // Бейдж типа: [FILE], [DIR], [SYM], [CTX], [GIT], [AGENT], [ART], [MCP]
                Text(candidate.badge.rawValue)
                    .font(theme.typography.tileCodeBadge)
                    .foregroundStyle(badgeColor)
                    .padding(.horizontal, tileMetrics.codeBadgeHorizontalPadding)
                    .padding(.vertical, tileMetrics.codeBadgeVerticalPadding)
                    .background(badgeColor.opacity(AppAnimations.tileCodeBadgeFillOpacity))
                    .clipShape(RoundedRectangle(cornerRadius: tileMetrics.codeBadgeCornerRadius, style: .continuous))

                // Заголовок сущности (имя файла, имя символа, slug агента)
                Text(candidate.title)
                    .font(theme.typography.logActorBadge)
                    .foregroundStyle(theme.textPrimary)

                // Опциональный подзаголовок (относительный путь, сигнатура, статус diff)
                if let subtitle = candidate.subtitle {
                    Text(subtitle)
                        .font(theme.typography.tileTag)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                // Индикатор приоритетного элемента текущей сессии (AC-1, AC-2)
                if candidate.isPrioritySessionItem {
                    HStack(spacing: tileMetrics.chipContentSpacing) {
                        Image(systemName: AppSymbols.slashRecommendedBadge)
                            .font(theme.typography.tileChipIcon)
                        Text(AppStrings.atMentionPalettePrioritySectionLabel)
                            .font(theme.typography.tileCodeBadge)
                    }
                    .foregroundStyle(theme.statusWarning)
                    .padding(.horizontal, tileMetrics.codeBadgeHorizontalPadding)
                    .padding(.vertical, tileMetrics.codeBadgeVerticalPadding)
                    .background(theme.statusWarning.opacity(AppAnimations.tileCodeBadgeFillOpacity))
                    .clipShape(RoundedRectangle(cornerRadius: tileMetrics.codeBadgeCornerRadius, style: .continuous))
                }

                Spacer(minLength: .zero)
            }
            .padding(.horizontal, promptMetrics.atMentionPaletteRowHorizontalPadding)
            .padding(.vertical, promptMetrics.atMentionPaletteRowVerticalPadding)
            .background(rowBackgroundFill)
            .clipShape(RoundedRectangle(cornerRadius: promptMetrics.atMentionPaletteRowCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: promptMetrics.atMentionPaletteRowCornerRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? theme.accentTeal.opacity(AppAnimations.tileActiveBorderOpacity) : .clear,
                        lineWidth: theme.dimensions.dividerThickness
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAtMentionCandidateRow(id: candidate.id))
    }

    private var rowBackgroundFill: Color {
        if isSelected {
            return theme.accentTeal.opacity(AppAnimations.autocompletePaletteSelectedRowFillOpacity)
        } else if isHovered {
            return theme.surfaceHover
        } else {
            return .clear
        }
    }
}
