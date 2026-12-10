// ABOUTME: DesignSystem/Patterns/DSTile.swift
// ROLE: Универсальный примитив плитки в 4 размерах (S/M/L/XL) с единым хромом, состояниями и опциональной рельсой Pin/Drag.
// BOUNDARIES: Чистый SwiftUI-примитив DesignSystem без бизнес-логики и знаний о конкретных доменных сущностях.
// CONTEXT: Базовая ячейка для конвейерных лент DSTileDeck и переиспользуемых карточек во всех фичах.

package import SwiftUI

/// Четыре стандартных размера универсального примитива плитки `DSTile`.
package enum DSTileSize: String, CaseIterable, Sendable, Hashable {
    case s
    case m
    case l
    case xl

    private enum Metrics {
        static let columnSpacing: CGFloat = DSSpacing.sm
        static let sColumns: Int = 5
        static let mColumns: Int = 4
        static let lColumns: Int = 3
        static let xlColumns: Int = 1
        static let sMinWidth: CGFloat = 156
        static let mMinWidth: CGFloat = 200
        static let lMinWidth: CGFloat = 260
        static let xlMinWidth: CGFloat = 360
        static let standardHeight: CGFloat = DSControlMetrics.ribbonCardHeight
    }

    /// Сколько плиток данного размера помещается в один ряд по ширине поля (`XL=1, L=3, M=4, S=5`).
    package var columnsPerRow: Int {
        switch self {
        case .s: Metrics.sColumns
        case .m: Metrics.mColumns
        case .l: Metrics.lColumns
        case .xl: Metrics.xlColumns
        }
    }

    /// Минимальная защитная ширина плитки до включения горизонтального скролла.
    package var minimumWidth: CGFloat {
        switch self {
        case .s: Metrics.sMinWidth
        case .m: Metrics.mMinWidth
        case .l: Metrics.lMinWidth
        case .xl: Metrics.xlMinWidth
        }
    }

    /// Вычисляет ширину плитки кратно ширине родительского поля `DSTileDeck` с учётом зазоров.
    package func resolvedWidth(forDeckWidth deckWidth: CGFloat?) -> CGFloat {
        guard let deckWidth, deckWidth > .zero else { return minimumWidth }
        let count = CGFloat(columnsPerRow)
        let totalSpacing = Metrics.columnSpacing * CGFloat(columnsPerRow - 1)
        let calculated = floor((deckWidth - totalSpacing) / count)
        return max(minimumWidth, calculated)
    }

    /// Единая высота для всех размеров плиток (размер влияет только на ширину).
    package var height: CGFloat {
        Metrics.standardHeight
    }
}

/// Контекст ячейки, автоматически передаваемый каркасом `DSTileDeck` вложенной плитке `DSTile`.
package struct DSTileCellContext {
    package let showsPinDragRail: Bool
    package let isPinned: Bool
    package let isLocked: Bool
    package let isDropTarget: Bool
    package let dragPayload: String?
    package let pinTooltip: String
    package let lockedTooltip: String
    package let pinAccessibilityID: String?
    package let onTogglePin: () -> Void

    package static let standalone = Self(
        showsPinDragRail: false,
        isPinned: false,
        isLocked: false,
        isDropTarget: false,
        dragPayload: nil,
        pinTooltip: "",
        lockedTooltip: "",
        pinAccessibilityID: nil,
        onTogglePin: {}
    )

    package init(
        showsPinDragRail: Bool,
        isPinned: Bool,
        isLocked: Bool,
        isDropTarget: Bool,
        dragPayload: String? = nil,
        pinTooltip: String = "",
        lockedTooltip: String = "",
        pinAccessibilityID: String? = nil,
        onTogglePin: @escaping () -> Void = {}
    ) {
        self.showsPinDragRail = showsPinDragRail
        self.isPinned = isPinned
        self.isLocked = isLocked
        self.isDropTarget = isDropTarget
        self.dragPayload = dragPayload
        self.pinTooltip = pinTooltip
        self.lockedTooltip = lockedTooltip
        self.pinAccessibilityID = pinAccessibilityID
        self.onTogglePin = onTogglePin
    }
}

package extension EnvironmentValues {
    @Entry var dsTileCellContext: DSTileCellContext = .standalone
    @Entry var dsTileSize: DSTileSize = .m
    @Entry var dsTileDeckWidth: CGFloat?
}

private enum DSTileContentTokens {
    static let horizontalPadding: CGFloat = 10
    static let verticalPadding: CGFloat = 6
    static let categoryHoverBorderOpacity: Double = 0.55
}

/// Универсальный примитив плитки с 4 размерами (`S / M / L / XL`), единым хромом и фиксированной геометрией.
package struct DSTile<Content: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.dsTileCellContext) private var cellContext
    @Environment(\.dsTileDeckWidth) private var deckWidth

    @State private var isHovered = false

    private let size: DSTileSize
    private let tone: DSTone
    private let isSelected: Bool
    private let onTap: (() -> Void)?
    private let content: () -> Content

    package init(
        size: DSTileSize = .m,
        tone: DSTone = .neutral,
        isSelected: Bool = false,
        onTap: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.size = size
        self.tone = tone
        self.isSelected = isSelected
        self.onTap = onTap
        self.content = content
    }

    private var isHighlighted: Bool {
        cellContext.isDropTarget || isSelected
    }

    private var borderColor: Color {
        if isHighlighted {
            return tone == .neutral ? theme.accentPrimary : theme.toneColor(for: tone)
        }
        if tone != .neutral {
            return isHovered
                ? theme.toneColor(for: tone).opacity(DSTileContentTokens.categoryHoverBorderOpacity)
                : theme.subtleBorderColor(for: tone)
        }
        return isHovered ? theme.borderHover : theme.borderSubtle
    }

    private var fillColor: Color {
        isSelected ? theme.surfaceSelected : theme.surfaceElevated
    }

    package var body: some View {
        HStack(spacing: .zero) {
            if cellContext.showsPinDragRail {
                DSCardDragPinRail(
                    isPinned: cellContext.isPinned,
                    isHovered: isHovered,
                    isLocked: cellContext.isLocked,
                    tone: tone,
                    dragPayload: cellContext.dragPayload,
                    pinTooltip: cellContext.pinTooltip,
                    lockedTooltip: cellContext.lockedTooltip,
                    pinAccessibilityID: cellContext.pinAccessibilityID,
                    onTogglePin: cellContext.onTogglePin
                )
                DSDivider(axis: .vertical)
            }

            content()
                .environment(\.dsTileSize, size)
                .padding(.horizontal, DSTileContentTokens.horizontalPadding)
                .padding(.vertical, DSTileContentTokens.verticalPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(
            width: size.resolvedWidth(forDeckWidth: deckWidth),
            height: size.height,
            alignment: .leading
        )
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(fillColor)
                .animation(DSAnimation.tileSelection, value: isSelected)
        )
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(
                    borderColor,
                    lineWidth: isHighlighted ? DSStroke.focused : DSStroke.subtle
                )
                .animation(DSAnimation.hover, value: isHovered)
                .animation(DSAnimation.tileSelection, value: isSelected)
        )
        .contentShape(.rect(cornerRadius: DSRadius.md))
        .modifier(DSTileTapModifier(onTap: onTap))
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(DSAnimation.tileSelection, value: size)
    }
}

private struct DSTileTapModifier: ViewModifier {
    let onTap: (() -> Void)?

    func body(content: Content) -> some View {
        if let onTap {
            content
                .onTapGesture(perform: onTap)
                .pointingHandCursor()
        } else {
            content
        }
    }
}
