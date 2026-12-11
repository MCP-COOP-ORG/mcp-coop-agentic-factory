// ABOUTME: FeatureOrchestration/Context/ContextGraphCanvasRenderer.swift
// ROLE: Чистый рендерер узлов, направленных рёбер со стрелками, колец линз, маркеров Pin и LOD-подписей для SwiftUI Canvas.
// BOUNDARIES: Без состояния, жестов и импортов Engine*; использует исключительно ThemePalette и токены DesignSystem.
// CONTEXT: Разгружает ContextGraphCanvasView по принципу SRP, поддерживая единую визуальную геометрию карты контекста.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Чистый рендерер сцены графа контекста на SwiftUI `GraphicsContext`.
struct ContextGraphCanvasRenderer {
    enum Metrics {
        static let minNodeRadius: CGFloat = 6.5
        static let maxNodeRadius: CGFloat = 19.0
        static let turnZeroRingOffset: CGFloat = 3.5
        static let validationRingOffset: CGFloat = 2.5
        static let pulseRingOffset: CGFloat = 7.0
        static let pinBadgeRadius: CGFloat = 3.0
        static let pinBadgeOffsetFactor: CGFloat = 0.72
        static let labelHideZoom: CGFloat = 0.58
        static let largeGraphLabelZoom: CGFloat = 0.92
        static let arrowVisibleZoom: CGFloat = 0.72
        static let arrowLength: CGFloat = 7.0
        static let arrowHalfAngle: CGFloat = 0.44
        static let arrowTargetGap: CGFloat = 3.0
        static let labelTopOffset: CGFloat = 5.0
        static let labelPillHorizontalPadding: CGFloat = DSSpacing.xs
        static let labelPillVerticalPadding: CGFloat = DSSpacing.xxs
        static let labelPillOpacity: Double = 0.88
        static let dimOpacity: Double = 0.15
        static let pulseRingOpacity: Double = 0.65
        static let heatRingOpacity: Double = 0.35
        static let turnZeroRingOpacity: Double = 0.85
        static let tierAEdgeWidth: CGFloat = 1.4
        static let tierBEdgeWidth: CGFloat = 1.0
        static let highlightedEdgeWidth: CGFloat = 2.2
        static let tierBEdgeOpacity: Double = 0.45
        static let tierAEdgeOpacity: Double = 0.72
        static let tierBDashLength: CGFloat = 4
        static let tierBDashPattern: [CGFloat] = [tierBDashLength, tierBDashLength]
        static let centerFraction: CGFloat = DSControlMetrics.unitCenterFraction
        static let ambientOuterShadowExpand: CGFloat = 3.5
        static let ambientOuterShadowOpacity: Double = 0.08
        static let ambientInnerShadowExpand: CGFloat = 1.5
        static let ambientInnerShadowOpacity: Double = 0.15
        static let rimStrokeOpacity: Double = 0.32
        static let steeringRingOffset: CGFloat = 5.0
        static let steeringRingOpacity: Double = 0.88
        static let overlayBadgeOffsetFactor: CGFloat = 0.78
        static let overlayBadgeHorizontalPadding: CGFloat = DSSpacing.xs
        static let overlayBadgeVerticalPadding: CGFloat = 1.5
        static let overlayBadgeCornerRadius: CGFloat = DSRadius.xs
        static let overlayBadgeSpacing: CGFloat = 3.0
        static let overlayBadgePaddingSides: CGFloat = 2.0
    }

    enum OverlayTokens {
        static let handoffBadgePrefix = "H"
    }

    let scene: ContextGraphProjectedScene
    let lens: ContextGraphLensMode
    let theme: ThemePalette
    let positions: [String: CGPoint]
    let pinnedNodeIDs: Set<String>
    let nodeOverlaysByID: [String: ContextGraphNodeSteeringOverlay]
    let zoom: CGFloat
    let panOffset: CGSize

    func render(
        in context: inout GraphicsContext,
        size: CGSize,
        activeFocusID: String?,
        activeNeighbors: Set<String>
    ) {
        let needsArrowRadii = activeFocusID != nil
            || zoom >= Metrics.arrowVisibleZoom
            || scene.visibleEdges.contains(where: \.isPulsing)
        let radiiByID: [String: CGFloat] = needsArrowRadii
            ? Dictionary(uniqueKeysWithValues: scene.visibleNodes.map { ($0.id, Self.nodeRadius(for: $0)) })
            : [:]
        drawEdges(
            in: &context,
            size: size,
            radiiByID: radiiByID,
            activeFocusID: activeFocusID
        )
        drawNodes(
            in: &context,
            size: size,
            activeFocusID: activeFocusID,
            activeNeighbors: activeNeighbors
        )
    }

    static func nodeRadius(for projected: ContextGraphProjectedNode) -> CGFloat {
        Metrics.minNodeRadius + (Metrics.maxNodeRadius - Metrics.minNodeRadius) * projected.normalizedRadius
    }

    static func worldToScreen(
        _ world: CGPoint,
        in size: CGSize,
        zoom: CGFloat,
        panOffset: CGSize
    ) -> CGPoint {
        CGPoint(
            x: size.width * Metrics.centerFraction + panOffset.width + world.x * zoom,
            y: size.height * Metrics.centerFraction + panOffset.height + world.y * zoom
        )
    }

    // MARK: - Рёбра и направленные стрелки

    private func drawEdges(
        in context: inout GraphicsContext,
        size: CGSize,
        radiiByID: [String: CGFloat],
        activeFocusID: String?
    ) {
        let dimmedNodeIDs = Set(scene.visibleNodes.filter(\.isDimmed).map(\.id))
        for edge in scene.visibleEdges {
            guard let sourceWorld = positions[edge.sourceID],
                  let targetWorld = positions[edge.targetID] else {
                continue
            }
            let p1 = worldToScreen(sourceWorld, in: size)
            let p2 = worldToScreen(targetWorld, in: size)

            let isConnectedToFocus = activeFocusID == edge.sourceID || activeFocusID == edge.targetID
            let isEndpointDimmed = dimmedNodeIDs.contains(edge.sourceID) || dimmedNodeIDs.contains(edge.targetID)
            let isDimmed = (activeFocusID != nil && !isConnectedToFocus) || isEndpointDimmed
            let baseOpacity = edge.isTierA ? Metrics.tierAEdgeOpacity : Metrics.tierBEdgeOpacity
            let opacity = isDimmed ? Metrics.dimOpacity : (isConnectedToFocus ? 1.0 : baseOpacity)

            let color: Color = if edge.isBroken {
                theme.statusError
            } else if edge.isPulsing {
                theme.accentTeal
            } else if isConnectedToFocus {
                theme.accentPrimary
            } else {
                theme.borderHover
            }

            let lineWidth: CGFloat = if isConnectedToFocus || edge.isPulsing {
                Metrics.highlightedEdgeWidth
            } else if edge.isTierA {
                Metrics.tierAEdgeWidth
            } else {
                Metrics.tierBEdgeWidth
            }

            let strokeColor = color.opacity(opacity)
            var path = Path()
            path.move(to: p1)
            path.addLine(to: p2)

            let style = edge.isTierA || edge.isBroken || isConnectedToFocus
                ? StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                : StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: Metrics.tierBDashPattern)
            context.stroke(path, with: .color(strokeColor), style: style)

            let shouldDrawArrow = isConnectedToFocus
                || edge.isPulsing
                || (zoom >= Metrics.arrowVisibleZoom && !isDimmed)
            if shouldDrawArrow {
                let targetRadius = radiiByID[edge.targetID] ?? Metrics.minNodeRadius
                drawArrowhead(
                    from: p1,
                    to: p2,
                    targetRadius: targetRadius,
                    color: strokeColor,
                    in: &context
                )
            }
        }
    }

    private func drawArrowhead(
        from start: CGPoint,
        to end: CGPoint,
        targetRadius: CGFloat,
        color: Color,
        in context: inout GraphicsContext
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        let tipOffset = targetRadius + Metrics.arrowTargetGap
        guard length > tipOffset + Metrics.arrowLength else { return }

        let angle = atan2(dy, dx)
        let tip = CGPoint(
            x: end.x - cos(angle) * tipOffset,
            y: end.y - sin(angle) * tipOffset
        )
        let left = CGPoint(
            x: tip.x - cos(angle - Metrics.arrowHalfAngle) * Metrics.arrowLength,
            y: tip.y - sin(angle - Metrics.arrowHalfAngle) * Metrics.arrowLength
        )
        let right = CGPoint(
            x: tip.x - cos(angle + Metrics.arrowHalfAngle) * Metrics.arrowLength,
            y: tip.y - sin(angle + Metrics.arrowHalfAngle) * Metrics.arrowLength
        )

        var arrow = Path()
        arrow.move(to: tip)
        arrow.addLine(to: left)
        arrow.addLine(to: right)
        arrow.closeSubpath()
        context.fill(arrow, with: .color(color))
    }

    func worldToScreen(_ world: CGPoint, in size: CGSize) -> CGPoint {
        Self.worldToScreen(world, in: size, zoom: zoom, panOffset: panOffset)
    }

    func centeredRect(at center: CGPoint, radius: CGFloat) -> CGRect {
        CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
    }
}
