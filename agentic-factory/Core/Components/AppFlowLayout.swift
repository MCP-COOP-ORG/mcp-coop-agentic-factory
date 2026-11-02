//
//  AppFlowLayout.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Нативный Layout с авто-переносом элементов по строкам (используется чипами-тегами плитки)
//

import SwiftUI

// MARK: - Адаптивный контейнер с авто-переносом тегов по строкам (SwiftUI Layout Protocol)
/// Нативный `Layout` для автоматического переноса текстовых тегов на новые строки (от 1 до бесконечности) с адаптивной высотой по контенту (`AC-8`).
struct AppFlowLayout: Layout {
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat

    init(horizontalSpacing: CGFloat, verticalSpacing: CGFloat) {
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let arrangement = computeArrangement(maxWidth: maxWidth, subviews: subviews)
        return arrangement.totalSize
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let arrangement = computeArrangement(maxWidth: bounds.width, subviews: subviews)
        for placement in arrangement.placements {
            let subview = subviews[placement.index]
            let origin = CGPoint(
                x: bounds.minX + placement.frame.minX,
                y: bounds.minY + placement.frame.minY
            )
            subview.place(
                at: origin,
                anchor: .topLeading,
                proposal: ProposedViewSize(placement.frame.size)
            )
        }
    }

    private struct ItemPlacement {
        let index: Int
        let frame: CGRect
    }

    private struct ArrangementResult {
        let placements: [ItemPlacement]
        let totalSize: CGSize
    }

    private func computeArrangement(maxWidth: CGFloat, subviews: Subviews) -> ArrangementResult {
        guard !subviews.isEmpty else {
            return ArrangementResult(placements: [], totalSize: .zero)
        }

        var placements: [ItemPlacement] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var currentRowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for (index, subview) in subviews.enumerated() {
            let idealSize = subview.sizeThatFits(.unspecified)
            let clampedWidth = maxWidth.isFinite ? min(idealSize.width, maxWidth) : idealSize.width
            let itemSize = CGSize(width: clampedWidth, height: idealSize.height)

            if currentX > 0 && (currentX + itemSize.width) > maxWidth {
                currentX = 0
                currentY += currentRowHeight + verticalSpacing
                currentRowHeight = 0
            }

            let frame = CGRect(origin: CGPoint(x: currentX, y: currentY), size: itemSize)
            placements.append(ItemPlacement(index: index, frame: frame))

            currentX += itemSize.width + horizontalSpacing
            currentRowHeight = max(currentRowHeight, itemSize.height)
            maxRowWidth = max(maxRowWidth, frame.maxX)
        }

        let totalHeight = currentY + currentRowHeight
        let finalWidth = maxWidth.isFinite ? maxWidth : maxRowWidth
        return ArrangementResult(
            placements: placements,
            totalSize: CGSize(width: finalWidth, height: totalHeight)
        )
    }
}
