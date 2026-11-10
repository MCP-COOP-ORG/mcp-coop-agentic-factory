//
//  SlashCommandPaletteView.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Всплывающая вверх палитра автодополнения Slash-команд (/) над карточкой композера: список встроенных SystemHarness [SYS] и AAIF SKILL.md [SKILL] с навигацией ↑↓, выбором Return/Tab и подсказками аргументов (AC-3, AC-5 / Swift 6 @MainActor / Zero Magic)
//

import SwiftUI

/// Всплывающая вверх карточка автодополнения `/` над карточкой `PromptComposerView` (`AC-3`, `AC-5`).
/// Отображает отфильтрованный список инженерных команд `[SYS]` и открытых навыков `[SKILL]`
/// с поддержкой автоматической прокрутки к выбранному элементу при навигации стрелками клавиатуры.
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

        VStack(alignment: .leading, spacing: .zero) {
            // Верхняя строка с подсказкой навигации по клавиатуре
            headerHintView(promptMetrics: promptMetrics)
                .fixedSize(horizontal: false, vertical: true)

            AppDivider()

            // Динамическая высота строго по контенту для 1...5 строк; если команд больше 5 — высота ровно в 5 строк и вертикальный скролл
            if commands.count <= promptMetrics.slashPaletteMaxVisibleRows {
                commandRowsVStack(items: commands, promptMetrics: promptMetrics)
            } else {
                commandRowsVStack(
                    items: Array(commands.prefix(promptMetrics.slashPaletteMaxVisibleRows)),
                    promptMetrics: promptMetrics
                )
                .hidden()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay {
                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: true) {
                            commandRowsVStack(items: commands, promptMetrics: promptMetrics)
                        }
                        .onAppear {
                            scrollToSelectedCommand(using: proxy, animated: false)
                        }
                        .onChange(of: selectedIndex) { _, _ in
                            scrollToSelectedCommand(using: proxy, animated: true)
                        }
                    }
                }
            }
        }
        .background(theme.surfaceSidebar)
        .clipShape(RoundedRectangle(cornerRadius: promptMetrics.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: promptMetrics.cornerRadius, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .shadow(
            color: Color.black.opacity(AppAnimations.slashPaletteShadowOpacity),
            radius: promptMetrics.slashPaletteShadowRadius,
            x: .zero,
            y: promptMetrics.slashPaletteShadowYOffset
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptSlashPalette)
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

    @ViewBuilder
    private func commandRowsVStack(
        items: [SlashCommandDescriptor],
        promptMetrics: ThemeDimensions.Prompt
    ) -> some View {
        VStack(alignment: .leading, spacing: promptMetrics.slashPaletteRowSpacing) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, command in
                SlashCommandPaletteRowView(
                    command: command,
                    isSelected: index == selectedIndex,
                    onSelect: {
                        onSelect(command)
                    }
                )
                .equatable()
                .id(command.id)
            }
        }
        .padding(promptMetrics.slashPalettePadding)
    }

    private func scrollToSelectedCommand(using proxy: ScrollViewProxy, animated: Bool) {
        guard commands.indices.contains(selectedIndex) else {
            return
        }
        let targetID = commands[selectedIndex].id
        if animated {
            withAnimation(AppAnimations.microInteraction) {
                proxy.scrollTo(targetID, anchor: .center)
            }
        } else {
            proxy.scrollTo(targetID, anchor: .center)
        }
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
