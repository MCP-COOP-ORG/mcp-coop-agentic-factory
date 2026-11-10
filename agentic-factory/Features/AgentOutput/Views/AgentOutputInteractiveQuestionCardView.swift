//
//  AgentOutputInteractiveQuestionCardView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/Views
//  Интерактивная карточка вопроса выравнивания требований (/grill-me) с кнопками выбора вариантов и бейджем Recommended (AC-6 / Zero Magic / SRP)
//

import SwiftUI

/// Интерактивная карточка единственного вопроса выравнивания архитектурных требований `/grill-me` (`AC-6`).
/// Отображает шапку с иконкой `AppSymbols.slashCommandGrillMe`, текст вопроса и список интерактивных кнопок-опций.
/// При выборе варианта или переходе хода в архив переходит в спокойный read-only статус с отметкой выбранного ответа.
public struct AgentOutputInteractiveQuestionCardView: View {
    public let messageID: UUID
    public let payload: InteractiveGrillQuestionPayload
    public let isInteractive: Bool
    public let onSelectOption: (InteractiveGrillOption) -> Void

    @Environment(\.theme) private var theme

    public init(
        messageID: UUID,
        payload: InteractiveGrillQuestionPayload,
        isInteractive: Bool,
        onSelectOption: @escaping (InteractiveGrillOption) -> Void
    ) {
        self.messageID = messageID
        self.payload = payload
        self.isInteractive = isInteractive
        self.onSelectOption = onSelectOption
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace

        VStack(alignment: .leading, spacing: workspaceMetrics.outputQuestionOptionSpacing) {
            // Шапка карточки вопроса
            headerView(workspaceMetrics: workspaceMetrics)

            // Текст вопроса
            Text(payload.question)
                .font(theme.typography.body)
                .foregroundStyle(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, theme.dimensions.tile.tagVerticalSpacing)

            // Список вариантов ответа
            VStack(alignment: .leading, spacing: workspaceMetrics.outputQuestionOptionSpacing) {
                ForEach(payload.options) { option in
                    let isSelected = payload.selectedOptionID == option.id
                    let canSelect = isInteractive && payload.selectedOptionID == nil

                    AgentOutputInteractiveQuestionOptionRowView(
                        messageID: messageID,
                        option: option,
                        isSelected: isSelected,
                        canSelect: canSelect,
                        onSelect: {
                            onSelectOption(option)
                        }
                    )
                }
            }
        }
        .padding(workspaceMetrics.outputQuestionCardPadding)
        .background(theme.surfaceSidebar)
        .clipShape(RoundedRectangle(cornerRadius: workspaceMetrics.outputQuestionCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: workspaceMetrics.outputQuestionCardCornerRadius, style: .continuous)
                .strokeBorder(
                    theme.accentViolet.opacity(AppAnimations.tileActiveBorderOpacity),
                    lineWidth: theme.dimensions.dividerThickness
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputGrillCard(messageID: messageID.uuidString))
    }

    @ViewBuilder
    private func headerView(workspaceMetrics: ThemeDimensions.Workspace) -> some View {
        HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
            Image(systemName: AppSymbols.slashCommandGrillMe)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.accentViolet)

            Text(AppStrings.slashGrillCardHeaderTitle)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.textPrimary)

            Spacer(minLength: .zero)
        }
        .padding(.bottom, theme.dimensions.tile.tagVerticalSpacing)
    }
}

// MARK: - Строка варианта ответа

/// Строка кнопки варианта ответа внутри карточки `/grill-me` с поддержкой бейджа `Recommended`, подсветки выбора и блокировки.
struct AgentOutputInteractiveQuestionOptionRowView: View {
    let messageID: UUID
    let option: InteractiveGrillOption
    let isSelected: Bool
    let canSelect: Bool
    let onSelect: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        let tileMetrics = theme.dimensions.tile

        Button(action: onSelect) {
            HStack(alignment: .top, spacing: tileMetrics.topRowItemSpacing) {
                // Иконка выбора (галочка при выбранном варианте или радио-точка в интерактивном режиме)
                statusIndicator(tileMetrics: tileMetrics)

                VStack(alignment: .leading, spacing: tileMetrics.tagVerticalSpacing) {
                    HStack(spacing: tileMetrics.chipContentSpacing) {
                        Text(option.title)
                            .font(theme.typography.body.bold())
                            .foregroundStyle(theme.textPrimary)

                        if option.isRecommended {
                            recommendedBadgeView(tileMetrics: tileMetrics)
                        }

                        Spacer(minLength: .zero)
                    }

                    if let description = option.description {
                        Text(description)
                            .font(theme.typography.tileTag)
                            .foregroundStyle(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, workspaceMetrics.outputQuestionOptionHorizontalPadding)
            .padding(.vertical, workspaceMetrics.outputQuestionOptionVerticalPadding)
            .background(rowBackgroundFill)
            .clipShape(RoundedRectangle(cornerRadius: tileMetrics.cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: tileMetrics.cornerRadius, style: .continuous)
                    .strokeBorder(rowBorderStroke, lineWidth: theme.dimensions.dividerThickness)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canSelect)
        .onHover { hovering in
            if canSelect {
                isHovered = hovering
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputGrillOption(messageID: messageID.uuidString, optionID: option.id))
    }

    @ViewBuilder
    private func statusIndicator(tileMetrics: ThemeDimensions.Tile) -> some View {
        if isSelected {
            Image(systemName: AppSymbols.checkmark)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.statusSuccess)
                .frame(width: tileMetrics.accessorySlotSize, alignment: .center)
        } else {
            Circle()
                .strokeBorder(canSelect && isHovered ? theme.accentTeal : theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
                .frame(width: tileMetrics.activityRingSize, height: tileMetrics.activityRingSize)
                .frame(width: tileMetrics.accessorySlotSize, alignment: .center)
        }
    }

    @ViewBuilder
    private func recommendedBadgeView(tileMetrics: ThemeDimensions.Tile) -> some View {
        HStack(spacing: tileMetrics.gripDotSpacing) {
            Image(systemName: AppSymbols.slashRecommendedBadge)
                .font(theme.typography.chevron)

            Text(AppStrings.slashGrillRecommendedBadge)
                .font(theme.typography.logActorBadge)
        }
        .foregroundStyle(theme.accentViolet)
        .padding(.horizontal, tileMetrics.codeBadgeHorizontalPadding)
        .padding(.vertical, tileMetrics.codeBadgeVerticalPadding)
        .background(theme.accentViolet.opacity(AppAnimations.tileCodeBadgeFillOpacity))
        .clipShape(RoundedRectangle(cornerRadius: tileMetrics.codeBadgeCornerRadius, style: .continuous))
    }

    private var rowBackgroundFill: Color {
        if isSelected {
            return theme.accentTeal.opacity(AppAnimations.tileSelectedTintOpacity)
        } else if canSelect && isHovered {
            return theme.surfaceHover
        } else {
            return theme.surfaceContent
        }
    }

    private var rowBorderStroke: Color {
        if isSelected {
            return theme.statusSuccess.opacity(AppAnimations.tileSelectedBorderOpacity)
        } else if canSelect && isHovered {
            return theme.accentTeal.opacity(AppAnimations.tileActiveBorderOpacity)
        } else {
            return theme.borderSubtle
        }
    }
}
