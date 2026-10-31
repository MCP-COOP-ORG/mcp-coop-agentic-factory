//
//  AgentLogRowView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentLogs/Components
//  Карточка отдельной записи в потоке логов ИИ-агента: тонкий семантический бордер, иконка статуса, бейдж [MA]:/[SA-1]:, однострочный текст с троеточием, консистентный переход textSecondary -> textPrimary при ховере и тултип только при усечении текста (Clean Architecture / Zero Magic Numbers)
//

import SwiftUI

/// Изолированный UI-компонент одной строки-карточки лога работы ИИ-агента (`Features/AgentLogs/Components`).
/// Формат строки:
/// `[Иконка статуса] [MA]: Текст лога в одну строку с усечением троеточием...`
/// В состоянии покоя текст и иконка приглушены (`textSecondary` / `statusIconInactiveOpacity`), как в верхних табах и сайдбаре,
/// а при наведении курсора (`onHover`) плавно становятся яркими (`textPrimary` / `statusIconActiveOpacity`) и показывают полный текст лога в нативном тултипе только если сообщение было усечено.
public struct AgentLogRowView: View {
    public let entry: AgentLogEntry
    public let accessibilityID: String

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    public init(
        entry: AgentLogEntry,
        accessibilityID: String
    ) {
        self.entry = entry
        self.accessibilityID = accessibilityID
    }

    public var body: some View {
        let dimensions = theme.dimensions
        let statusColor = entry.level.statusColor(in: theme)
        let borderOpacity = isHovered
            ? AppAnimations.logRowBorderHoverOpacity
            : AppAnimations.logRowBorderIdleOpacity
        let iconOpacity = isHovered
            ? AppAnimations.statusIconActiveOpacity
            : AppAnimations.statusIconInactiveOpacity

        HStack(alignment: .center, spacing: dimensions.inspectorLogRowItemSpacing) {
            Image(systemName: entry.level.systemImage)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(statusColor.opacity(iconOpacity))
                .accessibilityHidden(true)

            Text(entry.actorTag.formattedBadge)
                .font(theme.typography.logActorBadge)
                .foregroundStyle(isHovered ? theme.textSecondary : theme.textMuted)
                .fixedSize(horizontal: true, vertical: false)

            AppTruncatedTextView(
                entry.message,
                font: theme.typography.logMessage,
                foregroundStyle: isHovered ? theme.textPrimary : theme.textSecondary,
                truncationMode: .tail,
                tooltipText: entry.fullTooltipText,
                accessibilityID: accessibilityID
            )
        }
        .padding(.horizontal, dimensions.inspectorLogRowHorizontalPadding)
        .padding(.vertical, dimensions.inspectorLogRowVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(
                cornerRadius: dimensions.inspectorLogRowCornerRadius,
                style: .continuous
            )
            .fill(isHovered ? theme.surfaceHover : theme.surfaceContent)
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: dimensions.inspectorLogRowCornerRadius,
                style: .continuous
            )
            .strokeBorder(
                statusColor.opacity(borderOpacity),
                lineWidth: dimensions.dividerThickness
            )
        )
        .contentShape(
            RoundedRectangle(
                cornerRadius: dimensions.inspectorLogRowCornerRadius,
                style: .continuous
            )
        )
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}
