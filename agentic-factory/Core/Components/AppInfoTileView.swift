//
//  AppInfoTileView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальная информационная плитка в плоском стиле: рейка цвета типа, чипы-теги, слот статуса и фиксированная высота (SOLID / DRY / Zero Magic)
//

import SwiftUI

// MARK: - Универсальная информационная плитка (AppInfoTileView)
/// Универсальный Core-компонент информационной плитки (`Agents`, `Hooks`, `Skills`, `MCP`, `Models`, `Context`) в **плоском (flat) стиле**:
/// - сплошная поверхность `surfaceContent`, тонкая обводка `borderSubtle`, обводка и рейка цвета типа (`InfoTileKind`), пунктирная рамка при drag;
/// - левая рейка с булавкой и точками захвата (`InfoTileControlRailView`), верхний ряд: `[CODE]`-чип, название и слот статуса (`InfoTileTopAccessoryView`), нижний ряд: чипы-теги (`InfoTileTagChipView`) и кнопка `i`;
/// - фиксированная высота `tileHeight` для консистентной сетки.
struct AppInfoTileView<Item: InfoTilePresentable>: View {
    let item: Item
    let isSelected: Bool
    let isDragging: Bool
    let tileAccessibilityID: String?
    var onSelect: (() -> Void)? = nil
    var onTogglePin: (() -> Void)? = nil
    var onTopAccessoryTap: (() -> Void)? = nil
    var onBottomAccessoryTap: (() -> Void)? = nil

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private var tileStringID: String {
        String(describing: item.id)
    }

    private var resolvedTileAccessibilityID: String {
        tileAccessibilityID ?? AppAccessibilityIDs.infoTile(id: tileStringID)
    }

    private var tileAccessibilityLabel: String {
        if let codeBadge = item.codeBadge, !codeBadge.isEmpty {
            return "\(codeBadge) \(item.title)"
        }
        return item.title
    }

    private var tileAccessibilityValue: String {
        item.codeBadge ?? item.title
    }

    private var kindAccent: Color {
        item.kind.accentColor(in: theme)
    }

    var body: some View {
        tileGridContent
            .background(flatBackground)
            .overlay(flatBorder)
            .animation(AppAnimations.hoverTransition, value: isSelected)
            .animation(AppAnimations.hoverTransition, value: item.isActive)
            .scaleEffect(isDragging ? AppAnimations.tileDragScale : AppAnimations.tileIdleScale)
            .opacity(isDragging ? AppAnimations.tileDraggedOpacity : AppAnimations.statusIconActiveOpacity)
            .contentShape(tileShape)
            .onTapGesture {
                onSelect?()
            }
            .trackHover($isHovered)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
            .accessibilityLabel(tileAccessibilityLabel)
            .accessibilityValue(tileAccessibilityValue)
            .accessibilityIdentifier(resolvedTileAccessibilityID)
    }

    private var tileGridContent: some View {
        let tileMetrics = theme.dimensions.tile
        return HStack(alignment: .center, spacing: .zero) {
            InfoTileControlRailView(
                pinMode: item.pinMode,
                tileID: tileStringID,
                accent: kindAccent,
                fillOpacity: railFillOpacity,
                isTileHovered: isHovered,
                isDragging: isDragging,
                onTogglePin: onTogglePin
            )

            VStack(alignment: .leading, spacing: .zero) {
                topPrimaryRow
                Rectangle()
                    .fill(theme.borderSubtle)
                    .frame(height: theme.dimensions.dividerThickness)
                bottomTagsAndInfoRow
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: tileMetrics.tileHeight)
        .clipShape(tileShape)
    }

    /// Заливка левой рейки цветом типа: тусклая в покое, ярче при hover, насыщенная при active/selected.
    private var railFillOpacity: Double {
        if isSelected || item.isActive { return AppAnimations.tileRailActiveFillOpacity }
        if isHovered || isDragging { return AppAnimations.tileRailHoverFillOpacity }
        return AppAnimations.tileRailIdleFillOpacity
    }

    // MARK: - Верхний ряд ([CODE]-чип + название с авто-тултипом при ellipsis + слот статуса)

    private var topPrimaryRow: some View {
        let tileMetrics = theme.dimensions.tile
        return HStack(alignment: .center, spacing: tileMetrics.topRowItemSpacing) {
            if let codeBadge = item.codeBadge, !codeBadge.isEmpty {
                Text(codeBadge)
                    .font(theme.typography.tileCodeBadge)
                    .foregroundStyle(kindAccent)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, tileMetrics.codeBadgeHorizontalPadding)
                    .padding(.vertical, tileMetrics.codeBadgeVerticalPadding)
                    .background(
                        RoundedRectangle(cornerRadius: tileMetrics.codeBadgeCornerRadius, style: .continuous)
                            .fill(kindAccent.opacity(AppAnimations.tileCodeBadgeFillOpacity))
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.infoTileCode(id: tileStringID))
            }

            AppTruncatedTextView(
                item.title,
                font: theme.typography.tileTitle,
                foregroundStyle: isSelected || isHovered
                    ? theme.textPrimary
                    : theme.textPrimary.opacity(AppAnimations.tileTitleIdleOpacity),
                truncationMode: .tail,
                accessibilityID: AppAccessibilityIDs.infoTileTitle(id: tileStringID),
                expandsToFullWidth: true
            )

            if item.topAccessory != .none {
                InfoTileTopAccessoryView(
                    accessory: item.topAccessory,
                    accent: kindAccent,
                    tileID: tileStringID,
                    onTap: onTopAccessoryTap
                )
            }
        }
        .frame(maxHeight: .infinity)
        .padding(.horizontal, tileMetrics.rowHorizontalPadding)
    }

    // MARK: - Нижний ряд (чипы-теги с авто-переносом и тултипами + кнопка i)

    private var bottomTagsAndInfoRow: some View {
        let tileMetrics = theme.dimensions.tile

        return HStack(alignment: .center, spacing: tileMetrics.bottomRowItemSpacing) {
            AppFlowLayout(
                horizontalSpacing: tileMetrics.tagHorizontalSpacing,
                verticalSpacing: tileMetrics.tagVerticalSpacing
            ) {
                ForEach(item.tags) { tag in
                    InfoTileTagChipView(
                        tag: tag,
                        accent: kindAccent,
                        isEmphasized: isSelected || isHovered,
                        tileID: tileStringID
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppAccessibilityIDs.infoTileTagsRow(id: tileStringID))

            if item.bottomAccessory != .none {
                bottomRightAccessoryView
            }
        }
        .frame(maxHeight: .infinity)
        .padding(.horizontal, tileMetrics.rowHorizontalPadding)
    }

    @ViewBuilder
    private var bottomRightAccessoryView: some View {
        switch item.bottomAccessory {
        case .none:
            EmptyView()

        case .info:
            bottomSlotButton(
                systemName: AppSymbols.tileInfo,
                hoverColor: theme.statusInfo,
                tooltip: item.infoTooltip ?? AppStrings.tileInfoTooltip
            )

        case let .icon(systemName):
            bottomSlotButton(
                systemName: systemName,
                hoverColor: theme.textPrimary,
                tooltip: ""
            )
        }
    }

    private func bottomSlotButton(systemName: String, hoverColor: Color, tooltip: String) -> some View {
        let tileMetrics = theme.dimensions.tile
        return InfoTileSlotButton(
            tooltip: tooltip,
            accessibilityID: AppAccessibilityIDs.infoTileBottomAccessory(id: tileStringID),
            action: onBottomAccessoryTap
        ) { hovered in
            Image(systemName: systemName)
                .font(theme.typography.tileAccessoryIcon)
                .foregroundStyle(hovered ? hoverColor : theme.textMuted)
                .frame(width: tileMetrics.accessorySlotSize, height: tileMetrics.accessorySlotSize)
        }
    }

    // MARK: - Плоская поверхность и обводка цвета типа и состояния (без материалов, градиентов и теней)

    private var tileShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: theme.dimensions.tile.cornerRadius, style: .continuous)
    }

    private var flatBackground: some View {
        ZStack {
            tileShape.fill(theme.surfaceContent)
            if isSelected {
                tileShape.fill(kindAccent.opacity(AppAnimations.tileSelectedTintOpacity))
            } else if isHovered {
                tileShape.fill(theme.surfaceHover)
                tileShape.fill(kindAccent.opacity(AppAnimations.tileHoverTintOpacity))
            }
        }
    }

    /// Приоритет обводки: dragging (пунктир) → selected → active → hover → idle (`borderSubtle`).
    private var flatBorder: some View {
        let metrics = theme.dimensions.tile
        let color: Color = {
            if isDragging { return kindAccent.opacity(AppAnimations.tileDraggingBorderOpacity) }
            if isSelected { return kindAccent.opacity(AppAnimations.tileSelectedBorderOpacity) }
            if item.isActive { return kindAccent.opacity(AppAnimations.tileActiveBorderOpacity) }
            if isHovered { return kindAccent.opacity(AppAnimations.tileHoverBorderOpacity) }
            return theme.borderSubtle
        }()
        let style = StrokeStyle(
            lineWidth: metrics.borderWidth,
            dash: isDragging ? [metrics.draggingDashLength, metrics.draggingDashGap] : []
        )
        return tileShape.strokeBorder(color, style: style)
    }
}
