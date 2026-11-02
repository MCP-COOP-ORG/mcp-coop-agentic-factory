//
//  InfoTileTagChipView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Изолированный чип-тег плитки: иконка категории + выделенное значение; название и список элементов — в нативном тултипе, закреплённом на самом чипе (SRP / Zero Magic)
//

import SwiftUI

struct InfoTileTagChipView: View {
    let tag: InfoTileTagItem
    let accent: Color
    let isEmphasized: Bool
    let tileID: String

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private var emphasisText: String? {
        tag.valueText ?? tag.count.map { String($0) }
    }

    private var tooltipText: String {
        [tag.formattedText, tag.tooltipText]
            .compactMap { $0 }
            .joined(separator: InfoTileSyntaxTokens.tooltipLineSeparator)
    }

    var body: some View {
        let metrics = theme.dimensions.tile
        let shape = RoundedRectangle(cornerRadius: metrics.chipCornerRadius, style: .continuous)

        HStack(spacing: metrics.chipContentSpacing) {
            Image(systemName: tag.category.systemImage)
                .font(theme.typography.tileChipIcon)
                .foregroundStyle(accent)
                .frame(width: metrics.chipIconSize, height: metrics.chipIconSize)

            if let emphasisText {
                Text(verbatim: emphasisText)
                    .font(theme.typography.tileChipValue)
                    .foregroundStyle(isEmphasized || isHovered ? theme.textPrimary : theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, metrics.chipHorizontalPadding)
        .frame(height: metrics.chipHeight)
        .background(shape.fill(accent.opacity(isHovered ? AppAnimations.tileChipHoverFillOpacity : AppAnimations.tileChipFillOpacity)))
        .overlay(shape.strokeBorder(accent.opacity(isHovered ? AppAnimations.tileChipHoverBorderOpacity : AppAnimations.tileChipBorderOpacity), lineWidth: metrics.borderWidth))
        .contentShape(shape)
        .pointerStyle(.link)
        .trackHover($isHovered)
        .help(tooltipText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tag.formattedText)
        .accessibilityIdentifier(AppAccessibilityIDs.infoTileTagItem(tileID: tileID, tagID: tag.id))
    }
}
