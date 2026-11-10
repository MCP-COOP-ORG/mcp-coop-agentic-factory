//
//  AgentOutputCompactionDividerView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/Views
//  Горизонтальный разделитель чекпоинта сжатия контекста (/compact) с капсулой метрик токенов и раскрываемым аккордеоном сводки (AC-10 / Zero Magic / SRP)
//

import SwiftUI

/// Горизонтальный разделитель чекпоинта сжатия контекста сессии `/compact` (`AC-10`).
/// Визуализирует детерминированную границу контекста с указанием сокращения объёма токенов
/// и позволяет раскрыть семантическую сводку сжатой истории.
public struct AgentOutputCompactionDividerView: View {
    public let messageID: UUID
    public let summary: ContextCompactionSummaryMetadata

    @Environment(\.theme) private var theme
    @State private var isSummaryExpanded: Bool = false
    @State private var isPillHovered: Bool = false

    public init(
        messageID: UUID,
        summary: ContextCompactionSummaryMetadata
    ) {
        self.messageID = messageID
        self.summary = summary
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        let tileMetrics = theme.dimensions.tile

        VStack(spacing: workspaceMetrics.outputTurnBlockSpacing) {
            // Горизонтальная линия с центрированной кнопкой-капсулой
            HStack(spacing: tileMetrics.topRowItemSpacing) {
                lineDivider()

                pillButton(workspaceMetrics: workspaceMetrics, tileMetrics: tileMetrics)

                lineDivider()
            }

            // Раскрываемый блок семантической сводки
            if isSummaryExpanded && !summary.summaryMarkdown.isEmpty {
                summaryContentView(workspaceMetrics: workspaceMetrics, tileMetrics: tileMetrics)
            }
        }
        .padding(.vertical, workspaceMetrics.outputTurnBlockSpacing)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputCompactionDivider(messageID: messageID.uuidString))
    }

    // MARK: - Подкомпоненты

    @ViewBuilder
    private func lineDivider() -> some View {
        Rectangle()
            .fill(theme.borderSubtle)
            .frame(height: theme.dimensions.dividerThickness)
    }

    @ViewBuilder
    private func pillButton(
        workspaceMetrics: ThemeDimensions.Workspace,
        tileMetrics: ThemeDimensions.Tile
    ) -> some View {
        Button(action: {
            withAnimation(AppAnimations.microInteraction) {
                isSummaryExpanded.toggle()
            }
        }) {
            HStack(spacing: tileMetrics.chipContentSpacing) {
                Image(systemName: AppSymbols.slashCommandCompact)
                    .font(theme.typography.chevron)
                    .foregroundStyle(theme.accentTeal)

                Text(
                    AppStrings.slashCompactionDividerTitle(
                        beforeTokens: summary.estimatedTokensBefore,
                        afterTokens: summary.estimatedTokensAfter
                    )
                )
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textPrimary)

                Image(systemName: isSummaryExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                    .font(theme.typography.chevron)
                    .foregroundStyle(theme.textMuted)
            }
            .padding(.horizontal, workspaceMetrics.checkoutPillHorizontalPadding)
            .padding(.vertical, workspaceMetrics.checkoutPillVerticalPadding)
            .background(isPillHovered ? theme.surfaceHover : theme.surfaceSidebar)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        isPillHovered ? theme.accentTeal.opacity(AppAnimations.tileActiveBorderOpacity) : theme.borderSubtle,
                        lineWidth: theme.dimensions.dividerThickness
                    )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(AppStrings.slashCompactionShowSummaryTooltip)
        .onHover { hovering in
            isPillHovered = hovering
        }
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputCompactionToggle(messageID: messageID.uuidString))
    }

    @ViewBuilder
    private func summaryContentView(
        workspaceMetrics: ThemeDimensions.Workspace,
        tileMetrics: ThemeDimensions.Tile
    ) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            Text(styledMarkdown(summary.summaryMarkdown))
                .font(theme.typography.body)
                .foregroundStyle(theme.textPrimary)
                .lineSpacing(workspaceMetrics.outputLineSpacing)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(workspaceMetrics.outputQuestionCardPadding)
        }
        .frame(maxHeight: workspaceMetrics.outputCompactionPreviewMaxHeight)
        .background(theme.surfaceSidebar)
        .clipShape(RoundedRectangle(cornerRadius: tileMetrics.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: tileMetrics.cornerRadius, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
    }

    private func styledMarkdown(_ rawText: String) -> AttributedString {
        (try? AttributedString(markdown: rawText, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(rawText)
    }
}
