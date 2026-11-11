//
//  SlashCommandPaletteView.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Всплывающая вверх палитра автодополнения Slash-команд (/) над карточкой композера: список встроенных SystemHarness [SYS] и AAIF SKILL.md [SKILL] с навигацией ↑↓, выбором Return/Tab и подсказками аргументов (AC-3, AC-5 / Swift 6 @MainActor / Zero Magic)
//

import SwiftUI

/// Всплывающая вверх карточка автодополнения `/` над карточкой `PromptComposerView` (`AC-3`, `AC-5`).
/// Отображает отфильтрованный список инженерных команд `[SYS]` и открытых навыков `[SKILL]`
/// поверх универсального каркаса `PromptAutocompletePaletteScaffoldView`.
public struct SlashCommandPaletteView: View {
    public let commands: [SlashCommandDescriptor]
    public let selectedIndex: Int
    public let onSelect: (SlashCommandDescriptor) -> Void

    @Environment(\.theme) private var theme

    public init(
        commands: [SlashCommandDescriptor],
        selectedIndex: Int,
        onSelect: @escaping (SlashCommandDescriptor) -> Void
    ) {
        self.commands = commands
        self.selectedIndex = selectedIndex
        self.onSelect = onSelect
    }

    public var body: some View {
        let promptMetrics = theme.dimensions.prompt

        PromptAutocompletePaletteScaffoldView(
            items: commands,
            selectedIndex: selectedIndex,
            maxVisibleRows: promptMetrics.slashPaletteMaxVisibleRows,
            accessibilityIdentifier: AppAccessibilityIDs.workspacePromptSlashPalette,
            header: {
                headerHintView(promptMetrics: promptMetrics)
            },
            rowView: { command, _, isSelected in
                SlashCommandPaletteRowView(
                    command: command,
                    isSelected: isSelected,
                    onSelect: {
                        onSelect(command)
                    }
                )
                .equatable()
            }
        )
    }

    // MARK: - Подкомпоненты

    @ViewBuilder
    private func headerHintView(promptMetrics: ThemeDimensions.Prompt) -> some View {
        HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
            Image(systemName: AppSymbols.processDefaultFallback)
                .font(theme.typography.chevron)
                .foregroundStyle(theme.textMuted)

            Text(AppStrings.slashPaletteHeaderHint)
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textSecondary)

            Spacer(minLength: .zero)
        }
        .padding(.horizontal, promptMetrics.slashPaletteRowHorizontalPadding)
        .padding(.top, promptMetrics.slashPalettePadding)
        .padding(.bottom, promptMetrics.slashPaletteRowSpacing)
    }
}

// MARK: - Строка палитры Slash-команд (Equatable Subview)

/// Высокопроизводительная строка списка палитры Slash-команд (`Equatable`) с выделением курсором и бейджем источника.
struct SlashCommandPaletteRowView: View, Equatable {
    let command: SlashCommandDescriptor
    let isSelected: Bool
    let onSelect: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    static func == (lhs: SlashCommandPaletteRowView, rhs: SlashCommandPaletteRowView) -> Bool {
        lhs.command == rhs.command && lhs.isSelected == rhs.isSelected
    }

    var body: some View {
        let promptMetrics = theme.dimensions.prompt
        let tileMetrics = theme.dimensions.tile

        Button(action: onSelect) {
            HStack(spacing: tileMetrics.topRowItemSpacing) {
                // Иконка команды
                Image(systemName: command.symbolName)
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(isSelected ? theme.accentTeal : theme.textSecondary)
                    .frame(width: promptMetrics.slashPaletteIconWidth, alignment: .center)

                // Команда /slug жирным моноширинным шрифтом
                Text(command.displayCommand)
                    .font(theme.typography.logActorBadge)
                    .foregroundStyle(theme.textPrimary)

                // Опциональная приглушённая подсказка аргументов
                if let hint = command.argumentHint {
                    Text(hint)
                        .font(theme.typography.tileCodeBadge)
                        .foregroundStyle(theme.textMuted)
                }

                // Бейдж источника: [SYS] или [SKILL]
                sourceBadgeView(tileMetrics: tileMetrics)

                // Краткое описание команды в одну строку
                Text(command.summary)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: .zero)
            }
            .padding(.horizontal, promptMetrics.slashPaletteRowHorizontalPadding)
            .padding(.vertical, promptMetrics.slashPaletteRowVerticalPadding)
            .background(rowBackgroundFill)
            .clipShape(RoundedRectangle(cornerRadius: promptMetrics.slashPaletteRowCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: promptMetrics.slashPaletteRowCornerRadius, style: .continuous)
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
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptSlashPaletteRow(slug: command.slug))
    }

    private var rowBackgroundFill: Color {
        if isSelected {
            return theme.accentTeal.opacity(AppAnimations.slashPaletteSelectedRowFillOpacity)
        } else if isHovered {
            return theme.surfaceHover
        } else {
            return .clear
        }
    }

    @ViewBuilder
    private func sourceBadgeView(tileMetrics: ThemeDimensions.Tile) -> some View {
        Text(command.source.badgeCode)
            .font(theme.typography.tileCodeBadge)
            .foregroundStyle(command.source.isSystemHarness ? theme.accentTeal : theme.accentViolet)
            .padding(.horizontal, tileMetrics.codeBadgeHorizontalPadding)
            .padding(.vertical, tileMetrics.codeBadgeVerticalPadding)
            .background(
                (command.source.isSystemHarness ? theme.accentTeal : theme.accentViolet)
                    .opacity(AppAnimations.tileCodeBadgeFillOpacity)
            )
            .clipShape(RoundedRectangle(cornerRadius: tileMetrics.codeBadgeCornerRadius, style: .continuous))
    }
}
