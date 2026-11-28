// ABOUTME: DesignSystem/Patterns/TabbedCardShapes.swift
// ROLE: Векторные формы SwiftUI Shape для скошенных неактивных вкладок и единого бесшовного контура TabbedCardContainer.
// BOUNDARIES: Содержит исключительно геометрию Path без состояния, цветов и бизнес-логики.
// CONTEXT: Используется с .dsLiquidGlassSurface(in:) для единого стекла активной вкладки и тела карточки без шва.

import SwiftUI

private nonisolated enum FolderTabGeometry {
    static let halfDivisor: CGFloat = 2
    static let maxSlantWidthRatio: CGFloat = 0.28
    static let edgeSnapTolerance: CGFloat = 2
    static let flipScaleY: CGFloat = -1
    static let unitScaleX: CGFloat = 1

    static func flipVerticallyIfNeeded(_ path: Path, in rect: CGRect, isBottom: Bool) -> Path {
        guard isBottom else { return path }
        let flip = CGAffineTransform(translationX: .zero, y: rect.minY + rect.maxY)
            .scaledBy(x: unitScaleX, y: flipScaleY)
        return path.applying(flip)
    }
}

/// Трапециевидная форма неактивной вкладки (верхняя или нижняя ориентация).
struct InactiveFolderTabShape: Shape {
    let isBottom: Bool
    let seamBleed: CGFloat
    let flatLeading: Bool
    let flatTrailing: Bool

    init(
        isBottom: Bool,
        seamBleed: CGFloat = .zero,
        flatLeading: Bool = false,
        flatTrailing: Bool = false
    ) {
        self.isBottom = isBottom
        self.seamBleed = seamBleed
        self.flatLeading = flatLeading
        self.flatTrailing = flatTrailing
    }

    nonisolated func path(in rect: CGRect) -> Path {
        let slant = min(TabbedCardMetrics.tabSlantWidth, rect.width * FolderTabGeometry.maxSlantWidthRatio)
        let leftSlant = flatLeading ? .zero : slant
        let rightSlant = flatTrailing ? .zero : slant
        let seamY = rect.maxY - seamBleed
        let maxAvailableRadius = (rect.width - leftSlant - rightSlant) / FolderTabGeometry.halfDivisor
        let leftRadius = min(
            flatLeading ? TabbedCardMetrics.bodyCornerRadius : TabbedCardMetrics.tabTopCornerRadius,
            maxAvailableRadius,
            max(.zero, seamY - rect.minY)
        )
        let rightRadius = min(
            flatTrailing ? TabbedCardMetrics.bodyCornerRadius : TabbedCardMetrics.tabTopCornerRadius,
            maxAvailableRadius,
            max(.zero, seamY - rect.minY)
        )

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: seamY))
        path.addArc(
            tangent1End: CGPoint(x: rect.minX + leftSlant, y: rect.minY),
            tangent2End: CGPoint(x: rect.midX, y: rect.minY),
            radius: leftRadius
        )
        path.addArc(
            tangent1End: CGPoint(x: rect.maxX - rightSlant, y: rect.minY),
            tangent2End: CGPoint(x: rect.maxX, y: seamY),
            radius: rightRadius
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: seamY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()

        return FolderTabGeometry.flipVerticallyIfNeeded(path, in: rect, isBottom: isBottom)
    }
}

/// Единый бесшовный контур «активная трапециевидная вкладка + тело карточки» с привязкой к ведущему или ведомому краю.
struct UnifiedFolderCardShape: Shape {
    let activeTabEdgeOffset: CGFloat
    let activeTabWidth: CGFloat
    let placement: TabbedCardTabPlacement

    nonisolated func path(in rect: CGRect) -> Path {
        let metrics = makeTopEdgeMetrics(in: rect)
        var path = Path()
        path.move(to: CGPoint(x: metrics.left, y: (metrics.top + metrics.bottom) / FolderTabGeometry.halfDivisor))
        appendTopEdgeWithTab(to: &path, metrics: metrics)
        path.addArc(
            tangent1End: CGPoint(x: metrics.right, y: metrics.bottom),
            tangent2End: CGPoint(x: metrics.left, y: metrics.bottom),
            radius: metrics.bodyRadius
        )
        path.addArc(
            tangent1End: CGPoint(x: metrics.left, y: metrics.bottom),
            tangent2End: CGPoint(x: metrics.left, y: metrics.top),
            radius: metrics.bodyRadius
        )
        path.closeSubpath()
        return FolderTabGeometry.flipVerticallyIfNeeded(path, in: rect, isBottom: placement.isBottom)
    }

    private nonisolated func makeTopEdgeMetrics(in rect: CGRect) -> TopEdgeMetrics {
        let bodyLeft = rect.minX
        let bodyRight = rect.maxX
        let bodyTop = rect.minY + TabbedCardMetrics.tabHeight
        let bodyBottom = rect.maxY
        let bodyRadius = TabbedCardMetrics.bodyCornerRadius
        let edgeRadius = TabbedCardMetrics.bodyTabEdgeCornerRadius

        let hasActiveTab = activeTabWidth > .zero
        let slant = hasActiveTab
            ? min(TabbedCardMetrics.tabSlantWidth, activeTabWidth * FolderTabGeometry.maxSlantWidthRatio)
            : .zero
        let tRadius = hasActiveTab
            ? min(
                TabbedCardMetrics.tabTopCornerRadius,
                (activeTabWidth - slant * FolderTabGeometry.halfDivisor) / FolderTabGeometry.halfDivisor,
                TabbedCardMetrics.tabHeight
            )
            : .zero

        let rawTabLeft: CGFloat
        let rawTabRight: CGFloat
        if placement.isLeading {
            rawTabLeft = max(bodyLeft, bodyLeft + activeTabEdgeOffset)
            rawTabRight = min(bodyRight, rawTabLeft + activeTabWidth)
        } else {
            rawTabRight = min(bodyRight, bodyRight - activeTabEdgeOffset)
            rawTabLeft = max(bodyLeft, rawTabRight - activeTabWidth)
        }

        return TopEdgeMetrics(
            left: bodyLeft,
            right: bodyRight,
            top: bodyTop,
            bottom: bodyBottom,
            tlRadius: placement.isLeading ? edgeRadius : bodyRadius,
            trRadius: placement.isLeading ? bodyRadius : edgeRadius,
            bodyRadius: bodyRadius,
            tabActive: hasActiveTab,
            tabLeft: abs(rawTabLeft - bodyLeft) <= FolderTabGeometry.edgeSnapTolerance ? bodyLeft : rawTabLeft,
            tabRight: abs(rawTabRight - bodyRight) <= FolderTabGeometry.edgeSnapTolerance ? bodyRight : rawTabRight,
            tabTopY: rect.minY,
            slant: slant,
            tabRadius: tRadius
        )
    }

    private struct TopEdgeMetrics {
        let left: CGFloat
        let right: CGFloat
        let top: CGFloat
        let bottom: CGFloat
        let tlRadius: CGFloat
        let trRadius: CGFloat
        let bodyRadius: CGFloat
        let tabActive: Bool
        let tabLeft: CGFloat
        let tabRight: CGFloat
        let tabTopY: CGFloat
        let slant: CGFloat
        let tabRadius: CGFloat
    }

    private nonisolated func appendTopEdgeWithTab(to path: inout Path, metrics: TopEdgeMetrics) {
        if metrics.tabActive, metrics.tabLeft <= metrics.left {
            path.addLine(to: CGPoint(x: metrics.left, y: metrics.top))
        } else {
            path.addArc(
                tangent1End: CGPoint(x: metrics.left, y: metrics.top),
                tangent2End: CGPoint(x: metrics.tabActive ? metrics.tabLeft : metrics.right, y: metrics.top),
                radius: metrics.tlRadius
            )
            if metrics.tabActive {
                path.addLine(to: CGPoint(x: metrics.tabLeft, y: metrics.top))
            }
        }

        if metrics.tabActive {
            let isFlushLeading = metrics.tabLeft <= metrics.left
            let isFlushTrailing = metrics.tabRight >= metrics.right
            let leftSlant = isFlushLeading ? .zero : metrics.slant
            let rightSlant = isFlushTrailing ? .zero : metrics.slant
            let leftRadius = isFlushLeading ? metrics.bodyRadius : metrics.tabRadius
            let rightRadius = isFlushTrailing ? metrics.bodyRadius : metrics.tabRadius

            path.addArc(
                tangent1End: CGPoint(x: metrics.tabLeft + leftSlant, y: metrics.tabTopY),
                tangent2End: CGPoint(
                    x: (metrics.tabLeft + metrics.tabRight) / FolderTabGeometry.halfDivisor,
                    y: metrics.tabTopY
                ),
                radius: leftRadius
            )
            path.addArc(
                tangent1End: CGPoint(x: metrics.tabRight - rightSlant, y: metrics.tabTopY),
                tangent2End: CGPoint(x: metrics.tabRight, y: metrics.top),
                radius: rightRadius
            )
            if !isFlushTrailing {
                path.addLine(to: CGPoint(x: metrics.tabRight, y: metrics.top))
            }
        }

        if metrics.tabActive, metrics.tabRight >= metrics.right {
            path.addLine(to: CGPoint(x: metrics.right, y: metrics.bottom - metrics.bodyRadius))
        } else {
            path.addArc(
                tangent1End: CGPoint(x: metrics.right, y: metrics.top),
                tangent2End: CGPoint(x: metrics.right, y: metrics.bottom),
                radius: metrics.trRadius
            )
        }
    }
}
