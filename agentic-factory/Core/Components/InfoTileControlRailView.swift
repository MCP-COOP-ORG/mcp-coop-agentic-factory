//
//  InfoTileControlRailView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Левая рейка плитки, залитая цветом типа: булавка (45° закрашенная = Pin / 0° контурная = Unpin) и точки захвата 2×3 с курсорами-руками (SRP)
//

import SwiftUI

struct InfoTileControlRailView: View {
    let pinMode: InfoTilePinMode
    let tileID: String
    let accent: Color
    let fillOpacity: Double
    let isTileHovered: Bool
    let isDragging: Bool
    var onTogglePin: (() -> Void)? = nil

    @Environment(\.theme) private var theme
    @State private var isPinHovered = false

    var body: some View {
        let metrics = theme.dimensions.tile

        VStack(alignment: .center, spacing: metrics.controlRailItemSpacing) {
            if pinMode.showsPinControl {
                pinControlView
                    .offset(y: -metrics.pinLiftOffset)
            }

            gripDotsMatrixView
        }
        .padding(.vertical, metrics.controlRailVerticalPadding)
        .frame(width: metrics.controlRailWidth)
        .frame(maxHeight: .infinity)
        .background(accent.opacity(fillOpacity))
    }

    /// Наклон булавки: закреплённая наклонена под `45°`, незакреплённая стоит ровно (`0°`).
    private var pinRotationAngle: Angle {
        .degrees(
            pinMode.isPinned
                ? AppAnimations.tilePinnedTiltDegrees
                : AppAnimations.tileUnpinnedTiltDegrees
        )
    }

    /// Цвет булавки: закреплённая — закрашенная серым (`textSecondary`), незакреплённая — приглушённый контур (`textMuted`).
    private var pinIconColor: Color {
        if isPinHovered && pinMode.isInteractive {
            return theme.textSecondary.opacity(AppAnimations.tilePinHoverOpacity)
        }
        if pinMode.isLocked {
            return theme.textSecondary.opacity(AppAnimations.tilePinLockedGrayOpacity)
        }
        if pinMode.isPinned {
            return theme.textSecondary.opacity(AppAnimations.tilePinPinnedGrayOpacity)
        }
        return theme.textMuted.opacity(AppAnimations.tilePinUnpinnedOutlineOpacity)
    }

    private var pinTooltipText: String {
        switch pinMode {
        case .none:
            return ""
        case .pinnedLocked:
            return AppStrings.tilePinnedLockedTooltip
        case let .configurable(pinned):
            return pinned ? AppStrings.tileUnpinTooltip : AppStrings.tilePinTooltip
        }
    }

    private var pinSymbolImage: some View {
        Image(systemName: pinMode.isPinned ? AppSymbols.tilePinFilled : AppSymbols.tilePinOutline)
            .font(theme.typography.tilePinIcon)
            .foregroundStyle(pinIconColor)
            .rotationEffect(pinRotationAngle)
    }

    @ViewBuilder
    private var pinControlView: some View {
        if pinMode.isInteractive {
            Button {
                onTogglePin?()
            } label: {
                pinSymbolImage
                    .animation(AppAnimations.tileReorderSpring, value: pinMode.isPinned)
            }
            .buttonStyle(.plain)
            .pointerStyle(.link)
            .help(pinTooltipText)
            .trackHover($isPinHovered)
            .accessibilityIdentifier(AppAccessibilityIDs.infoTilePin(id: tileID))
        } else {
            pinSymbolImage
                .help(pinTooltipText)
                .accessibilityIdentifier(AppAccessibilityIDs.infoTilePin(id: tileID))
        }
    }

    /// Векторная матрица точек захвата `2×3` с курсором открытой руки (сжатой при перетаскивании); у закреплённых навсегда плиток курсор не меняется.
    private var gripDotsMatrixView: some View {
        let metrics = theme.dimensions.tile
        let dotOpacity = pinMode.isLocked
            ? AppAnimations.tileGripIdleOpacity * AppAnimations.tilePinLockedGrayOpacity
            : (isTileHovered || isDragging ? AppAnimations.tileGripHoverOpacity : AppAnimations.tileGripIdleOpacity)

        return VStack(spacing: metrics.gripDotSpacing) {
            ForEach(0..<metrics.gripRows, id: \.self) { _ in
                HStack(spacing: metrics.gripDotSpacing) {
                    ForEach(0..<metrics.gripColumns, id: \.self) { _ in
                        Circle()
                            .fill(theme.textSecondary.opacity(dotOpacity))
                            .frame(width: metrics.gripDotSize, height: metrics.gripDotSize)
                    }
                }
            }
        }
        .contentShape(Rectangle().inset(by: -theme.dimensions.iconButtonHoverPadding))
        .pointerStyle(pinMode.isLocked ? nil : (isDragging ? .grabActive : .grabIdle))
        .accessibilityIdentifier(AppAccessibilityIDs.infoTileGrip(id: tileID))
        .accessibilityHidden(true)
    }
}
