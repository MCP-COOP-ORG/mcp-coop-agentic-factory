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
        let inset = TabbedCardMetrics.borderWidth / GeometryTokens.halfDivisor
        let bodyLeft = rect.minX + inset
        let bodyRight = rect.maxX - inset
        let bodyTop = rect.minY + TabbedCardMetrics.tabHeight + inset
        let bodyBottom = rect.maxY - inset
        let bodyRadius = TabbedCardMetrics.bodyCornerRadius
        let edgeRadius = TabbedCardMetrics.bodyTabEdgeCornerRadius

        let topLeftRadius = placement.isLeading ? edgeRadius : bodyRadius
        let topRightRadius = placement.isLeading ? bodyRadius : edgeRadius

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
        let tabLeft = abs(rawTabLeft - bodyLeft) <= GeometryTokens.edgeSnapTolerance ? bodyLeft : rawTabLeft
        let tabRight = abs(rawTabRight - bodyRight) <= GeometryTokens.edgeSnapTolerance ? bodyRight : rawTabRight
        let tabTopY = rect.minY + inset

        var path = Path()
        path.move(to: CGPoint(x: bodyLeft, y: (bodyTop + bodyBottom) / GeometryTokens.halfDivisor))

        if hasActiveTab, tabLeft <= bodyLeft {
            path.addLine(to: CGPoint(x: bodyLeft, y: bodyTop))
        } else {
            path.addArc(
                tangent1End: CGPoint(x: bodyLeft, y: bodyTop),
                tangent2End: CGPoint(x: hasActiveTab ? tabLeft : bodyRight, y: bodyTop),
                radius: topLeftRadius
            )
            if hasActiveTab {
                path.addLine(to: CGPoint(x: tabLeft, y: bodyTop))
            }
        }

        if hasActiveTab {
            path.addArc(
                tangent1End: CGPoint(x: tabLeft + slant, y: tabTopY),
                tangent2End: CGPoint(x: (tabLeft + tabRight) / GeometryTokens.halfDivisor, y: tabTopY),
                radius: tRadius
            )
            path.addArc(
                tangent1End: CGPoint(x: tabRight - slant, y: tabTopY),
                tangent2End: CGPoint(x: tabRight, y: bodyTop),
                radius: tRadius
            )
            path.addLine(to: CGPoint(x: tabRight, y: bodyTop))
        }

        if hasActiveTab, tabRight >= bodyRight {
            path.addLine(to: CGPoint(x: bodyRight, y: bodyBottom - bodyRadius))
        } else {
            path.addArc(
                tangent1End: CGPoint(x: bodyRight, y: bodyTop),
                tangent2End: CGPoint(x: bodyRight, y: bodyBottom),
                radius: topRightRadius
            )
        }

        path.addArc(
            tangent1End: CGPoint(x: bodyRight, y: bodyBottom),
            tangent2End: CGPoint(x: bodyLeft, y: bodyBottom),
            radius: bodyRadius
        )
        path.addArc(
            tangent1End: CGPoint(x: bodyLeft, y: bodyBottom),
            tangent2End: CGPoint(x: bodyLeft, y: bodyTop),
            radius: bodyRadius
        )
        path.closeSubpath()

        guard placement.isBottom else { return path }
        let flip = CGAffineTransform(translationX: .zero, y: rect.minY + rect.maxY)
            .scaledBy(x: GeometryTokens.unitScaleX, y: GeometryTokens.flipScaleY)
        return path.applying(flip)
    }
}
