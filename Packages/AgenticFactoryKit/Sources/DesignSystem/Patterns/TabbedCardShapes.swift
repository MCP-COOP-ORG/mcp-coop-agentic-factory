// ABOUTME: DesignSystem/Patterns/TabbedCardShapes.swift
// ROLE: Векторные формы SwiftUI Shape для неактивных вкладок и единого контура карточки TabbedCardContainer.
// BOUNDARIES: Содержит исключительно геометрию Path без состояния, цветов и бизнес-логики.
// CONTEXT: Вынесено из TabbedCardContainer.swift для соблюдения лимита размера файла (< 500 строк).

package import SwiftUI

struct InactiveFolderTabShape: Shape {
    private nonisolated enum GeometryTokens {
        static let halfDivisor: CGFloat = 2
        static let maxSlantWidthRatio: CGFloat = 0.28
        static let flipScaleY: CGFloat = -1
        static let unitScaleX: CGFloat = 1
    }

    let underlap: CGFloat
    let isBottom: Bool

    nonisolated func path(in rect: CGRect) -> Path {
        let inset = TabbedCardMetrics.borderWidth / GeometryTokens.halfDivisor
        let slant = min(TabbedCardMetrics.tabSlantWidth, rect.width * GeometryTokens.maxSlantWidthRatio)
        let radius = min(
            TabbedCardMetrics.tabTopCornerRadius,
            (rect.width - TabbedCardMetrics.borderWidth - slant * GeometryTokens.halfDivisor) / GeometryTokens
                .halfDivisor,
            rect.height - inset
        )
        let seamY = rect.maxY + inset
        let underlapY = seamY + underlap
        let topY = rect.minY + inset

        var path = Path()
        path.move(to: CGPoint(x: rect.minX + inset, y: underlapY))
        path.addLine(to: CGPoint(x: rect.minX + inset, y: seamY))
        path.addArc(
            tangent1End: CGPoint(x: rect.minX + inset + slant, y: topY),
            tangent2End: CGPoint(x: rect.midX, y: topY),
            radius: radius
        )
        path.addArc(
            tangent1End: CGPoint(x: rect.maxX - inset - slant, y: topY),
            tangent2End: CGPoint(x: rect.maxX - inset, y: seamY),
            radius: radius
        )
        path.addLine(to: CGPoint(x: rect.maxX - inset, y: seamY))
        path.addLine(to: CGPoint(x: rect.maxX - inset, y: underlapY))
        path.closeSubpath()

        guard isBottom else { return path }
        let flip = CGAffineTransform(translationX: .zero, y: rect.minY + rect.maxY)
            .scaledBy(x: GeometryTokens.unitScaleX, y: GeometryTokens.flipScaleY)
        return path.applying(flip)
    }
}

struct UnifiedFolderCardShape: Shape {
    private nonisolated enum GeometryTokens {
        static let halfDivisor: CGFloat = 2
        static let maxSlantWidthRatio: CGFloat = 0.28
        static let edgeSnapTolerance: CGFloat = 2
        static let flipScaleY: CGFloat = -1
        static let unitScaleX: CGFloat = 1
    }

    let activeTabRect: CGRect
    let placement: TabbedCardTabPlacement

    nonisolated func path(in rect: CGRect) -> Path {
        let metrics = makeTopEdgeMetrics(in: rect)
        var path = Path()
        path.move(to: CGPoint(x: metrics.left, y: (metrics.top + metrics.bottom) / GeometryTokens.halfDivisor))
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
        return flippedIfNeeded(path, in: rect)
    }

    private nonisolated func makeTopEdgeMetrics(in rect: CGRect) -> TopEdgeMetrics {
        let inset = TabbedCardMetrics.borderWidth / GeometryTokens.halfDivisor
        let bodyLeft = rect.minX + inset
        let bodyRight = rect.maxX - inset
        let bodyTop = rect.minY + TabbedCardMetrics.tabHeight + inset
        let bodyBottom = rect.maxY - inset
        let bodyRadius = TabbedCardMetrics.bodyCornerRadius
        let edgeRadius = TabbedCardMetrics.bodyTabEdgeCornerRadius

        let hasActiveTab = activeTabRect.width > TabbedCardMetrics.borderWidth
        let slant = hasActiveTab
            ? min(TabbedCardMetrics.tabSlantWidth, activeTabRect.width * GeometryTokens.maxSlantWidthRatio)
            : .zero
        let tRadius = hasActiveTab
            ? min(
                TabbedCardMetrics.tabTopCornerRadius,
                (activeTabRect.width - TabbedCardMetrics.borderWidth - slant * GeometryTokens.halfDivisor) /
                    GeometryTokens.halfDivisor,
                TabbedCardMetrics.tabHeight - inset
            )
            : .zero

        let rawTabLeft = max(bodyLeft, activeTabRect.minX + inset)
        let rawTabRight = min(bodyRight, activeTabRect.maxX - inset)
        return TopEdgeMetrics(
            left: bodyLeft,
            right: bodyRight,
            top: bodyTop,
            bottom: bodyBottom,
            tlRadius: placement.isLeading ? edgeRadius : bodyRadius,
            trRadius: placement.isLeading ? bodyRadius : edgeRadius,
            bodyRadius: bodyRadius,
            tabActive: hasActiveTab,
            tabLeft: abs(rawTabLeft - bodyLeft) <= GeometryTokens.edgeSnapTolerance ? bodyLeft : rawTabLeft,
            tabRight: abs(rawTabRight - bodyRight) <= GeometryTokens.edgeSnapTolerance ? bodyRight : rawTabRight,
            tabTopY: rect.minY + inset,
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
            path.addArc(
                tangent1End: CGPoint(x: metrics.tabLeft + metrics.slant, y: metrics.tabTopY),
                tangent2End: CGPoint(
                    x: (metrics.tabLeft + metrics.tabRight) / GeometryTokens.halfDivisor,
                    y: metrics.tabTopY
                ),
                radius: metrics.tabRadius
            )
            path.addArc(
                tangent1End: CGPoint(x: metrics.tabRight - metrics.slant, y: metrics.tabTopY),
                tangent2End: CGPoint(x: metrics.tabRight, y: metrics.top),
                radius: metrics.tabRadius
            )
            path.addLine(to: CGPoint(x: metrics.tabRight, y: metrics.top))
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

    private nonisolated func flippedIfNeeded(_ path: Path, in rect: CGRect) -> Path {
        guard placement.isBottom else { return path }
        let flip = CGAffineTransform(translationX: .zero, y: rect.minY + rect.maxY)
            .scaledBy(x: GeometryTokens.unitScaleX, y: GeometryTokens.flipScaleY)
        return path.applying(flip)
    }
}
