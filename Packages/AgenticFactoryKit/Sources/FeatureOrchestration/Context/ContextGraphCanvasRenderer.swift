// ABOUTME: FeatureOrchestration/Context/ContextGraphCanvasRenderer.swift
// ROLE: Чистый рендерер узлов, направленных рёбер со стрелками, колец линз, маркеров Pin и LOD-подписей для SwiftUI Canvas.
// BOUNDARIES: Без состояния, жестов и импортов Engine*; использует исключительно ThemePalette и токены DesignSystem.
// CONTEXT: Разгружает ContextGraphCanvasView по принципу SRP, поддерживая единую визуальную геометрию карты контекста.

import DesignSystem
import Domain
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
    }

    let scene: ContextGraphProjectedScene
    let lens: ContextGraphLensMode
    let theme: ThemePalette
    let positions: [String: CGPoint]
    let pinnedNodeIDs: Set<String>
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
        for edge in scene.visibleEdges {
            guard let sourceWorld = positions[edge.sourceID],
                  let targetWorld = positions[edge.targetID] else {
                continue
            }
            let p1 = worldToScreen(sourceWorld, in: size)
            let p2 = worldToScreen(targetWorld, in: size)

            let isConnectedToFocus = activeFocusID == edge.sourceID || activeFocusID == edge.targetID
            let isDimmedBySelection = activeFocusID != nil && !isConnectedToFocus
            let baseOpacity = edge.isTierA ? Metrics.tierAEdgeOpacity : Metrics.tierBEdgeOpacity
            let opacity = isDimmedBySelection ? Metrics.dimOpacity : (isConnectedToFocus ? 1.0 : baseOpacity)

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
                || (zoom >= Metrics.arrowVisibleZoom && !isDimmedBySelection)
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

    // MARK: - Узлы, кольца и маркер Pin

    private func drawNodes(
        in context: inout GraphicsContext,
        size: CGSize,
        activeFocusID: String?,
        activeNeighbors: Set<String>
    ) {
        let hideLabelsByZoom = zoom < Metrics.labelHideZoom
            || (scene.shouldFadeLabelsByDefault && zoom < Metrics.largeGraphLabelZoom)

        for projected in scene.visibleNodes {
            guard let worldPos = positions[projected.id] else { continue }
            let screenPos = worldToScreen(worldPos, in: size)
            let radius = Self.nodeRadius(for: projected)

            let isFocused = activeFocusID == projected.id
            let isNeighbor = activeNeighbors.contains(projected.id)
            let isDimmedBySelection = activeFocusID != nil && !isFocused && !isNeighbor
            let effectiveOpacity = (isDimmedBySelection || projected.isDimmed) ? Metrics.dimOpacity : 1.0

            drawNodeRings(
                projected: projected,
                screenPos: screenPos,
                radius: radius,
                effectiveOpacity: effectiveOpacity,
                in: &context
            )

            let circleRect = centeredRect(at: screenPos, radius: radius)
            context.fill(
                Path(ellipseIn: circleRect),
                with: .color(nodeFillColor(for: projected).opacity(effectiveOpacity))
            )

            if isFocused {
                context.stroke(
                    Path(ellipseIn: circleRect),
                    with: .color(theme.textPrimary),
                    lineWidth: DSStroke.focused
                )
            }

            if pinnedNodeIDs.contains(projected.id) {
                let pinCenter = CGPoint(
                    x: screenPos.x + radius * Metrics.pinBadgeOffsetFactor,
                    y: screenPos.y - radius * Metrics.pinBadgeOffsetFactor
                )
                context.fill(
                    Path(ellipseIn: centeredRect(at: pinCenter, radius: Metrics.pinBadgeRadius)),
                    with: .color(theme.accentPrimary.opacity(effectiveOpacity))
                )
            }

            let showLabel = !isFocused && (!hideLabelsByZoom || isNeighbor || projected.isPulsing)
            if showLabel {
                drawNodeLabel(
                    title: projected.node.title,
                    screenPos: screenPos,
                    radius: radius,
                    isHighlighted: isNeighbor || projected.isPulsing,
                    effectiveOpacity: effectiveOpacity,
                    in: &context
                )
            }
        }
    }

    private func drawNodeLabel(
        title: String,
        screenPos: CGPoint,
        radius: CGFloat,
        isHighlighted: Bool,
        effectiveOpacity: Double,
        in context: inout GraphicsContext
    ) {
        let displayTitle = truncatedTitle(title)
        let labelText = Text(displayTitle)
            .font(DSTypography.caption)
            .foregroundStyle(theme.textPrimary.opacity(effectiveOpacity))
        let resolved = context.resolve(labelText)
        let textSize = resolved.measure(
            in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        )
        let pillTop = screenPos.y + radius + Metrics.labelTopOffset

        guard isHighlighted else {
            context.draw(
                resolved,
                at: CGPoint(x: screenPos.x, y: pillTop),
                anchor: .top
            )
            return
        }

        let pillWidth = textSize.width + Metrics.labelPillHorizontalPadding * 2
        let pillHeight = textSize.height + Metrics.labelPillVerticalPadding * 2
        let pillRect = CGRect(
            x: screenPos.x - pillWidth * Metrics.centerFraction,
            y: pillTop,
            width: pillWidth,
            height: pillHeight
        )
        let pillPath = Path(roundedRect: pillRect, cornerRadius: DSRadius.xs)
        let fillColor = theme.surfaceContent.opacity(Metrics.labelPillOpacity * effectiveOpacity)
        let borderColor = theme.borderSubtle.opacity(effectiveOpacity)

        context.fill(pillPath, with: .color(fillColor))
        context.stroke(pillPath, with: .color(borderColor), lineWidth: DSStroke.subtle)
        context.draw(
            resolved,
            at: CGPoint(x: pillRect.midX, y: pillRect.midY),
            anchor: .center
        )
    }

    private func truncatedTitle(_ raw: String) -> String {
        let limit = DSControlMetrics.barTitleCharacterLimit
        guard raw.count > limit else { return raw }
        return String(raw.prefix(limit - 1)) + "…"
    }

    private func drawNodeRings(
        projected: ContextGraphProjectedNode,
        screenPos: CGPoint,
        radius: CGFloat,
        effectiveOpacity: Double,
        in context: inout GraphicsContext
    ) {
        if projected.isPulsing {
            context.stroke(
                Path(ellipseIn: centeredRect(at: screenPos, radius: radius + Metrics.pulseRingOffset)),
                with: .color(theme.accentTeal.opacity(Metrics.pulseRingOpacity * effectiveOpacity)),
                lineWidth: DSStroke.focused
            )
        } else if projected.heatLevel > 0 {
            context.stroke(
                Path(ellipseIn: centeredRect(at: screenPos, radius: radius + Metrics.turnZeroRingOffset)),
                with: .color(theme.accentTeal
                    .opacity(Metrics.heatRingOpacity * projected.heatLevel * effectiveOpacity)),
                lineWidth: DSStroke.subtle
            )
        }

        if lens == .tokens, projected.isTurnZeroIncluded {
            context.stroke(
                Path(ellipseIn: centeredRect(at: screenPos, radius: radius + Metrics.turnZeroRingOffset)),
                with: .color(theme.accentPrimary.opacity(Metrics.turnZeroRingOpacity * effectiveOpacity)),
                lineWidth: DSStroke.focused
            )
        }

        if let severity = projected.node.worstValidationStatus {
            let ringColor = severity == .error ? theme.statusError : theme.statusWarning
            context.stroke(
                Path(ellipseIn: centeredRect(at: screenPos, radius: radius + Metrics.validationRingOffset)),
                with: .color(ringColor.opacity(effectiveOpacity)),
                lineWidth: DSStroke.focused
            )
        }
    }

    private func nodeFillColor(for projected: ContextGraphProjectedNode) -> Color {
        switch lens {
        case .architecture, .tokens:
            return theme.color(for: projected.node.kind)
        case .healthAndLive:
            if projected.isPulsing {
                return theme.accentTeal
            }
            switch projected.node.worstValidationStatus {
            case .error: return theme.statusError
            case .warning: return theme.statusWarning
            case .none:
                if projected.hasUntrackedWarning {
                    return theme.statusWarning
                }
                return projected.heatLevel > 0 ? theme.statusSuccess : theme.textMuted
            }
        }
    }

    private func worldToScreen(_ world: CGPoint, in size: CGSize) -> CGPoint {
        Self.worldToScreen(world, in: size, zoom: zoom, panOffset: panOffset)
    }

    private func centeredRect(at center: CGPoint, radius: CGFloat) -> CGRect {
        CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
    }
}
