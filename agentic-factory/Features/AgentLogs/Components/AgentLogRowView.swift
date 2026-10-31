//
//  AgentLogRowView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentLogs/Components
//  Карточка отдельной записи в потоке логов ИИ-агента: тонкий семантический бордер, иконка статуса, бейдж [MA]:/[SA-1]:, однострочный текст с троеточием и тултип при наведении (Clean Architecture / Zero Magic Numbers)
//

import SwiftUI

/// Изолированный UI-компонент одной строки-карточки лога работы ИИ-агента (`Features/AgentLogs/Components`).
/// Формат строки:
/// `[Иконка статуса] [MA]: Текст лога в одну строку с усечением троеточием...`
/// Рамка карточки (`1pt`) окрашена в семантический цвет уровня лога (`statusSuccess`, `statusInfo`, `statusWarning`, `statusError`),
/// а при наведении курсора (`onHover`) плавно подсвечивается и показывает полный текст лога в нативном тултипе (`.help(...)`).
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

        HStack(alignment: .center, spacing: dimensions.inspectorLogRowItemSpacing) {
            Image(systemName: entry.level.systemImage)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(statusColor)
                .accessibilityHidden(true)

            Text(entry.actorTag.formattedBadge)
                .font(theme.typography.logActorBadge)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: true, vertical: false)

            Text(entry.message)
                .font(theme.typography.logMessage)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(accessibilityID)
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
        .help(entry.fullTooltipText)
    }
}
