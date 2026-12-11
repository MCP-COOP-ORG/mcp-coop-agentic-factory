// ABOUTME: FeatureOrchestration/Context/ContextGraphCanvasRenderer+Nodes.swift
// ROLE: Отрисовка матовых объёмных узлов с микротенями, колец линз, маркеров Pin и LOD-подписей для ContextGraphCanvasRenderer.
// BOUNDARIES: Без состояния, жестов и импортов Engine*; использует исключительно ThemePalette и токены DesignSystem.
// CONTEXT: Разгружает ContextGraphCanvasRenderer.swift по принципу SRP, сохраняя оба файла компактными (< 400 строк).

import DesignSystem
import Domain
import PresentationState
import SwiftUI

extension ContextGraphCanvasRenderer {
    struct SingleNodeDrawContext {
        let projected: ContextGraphProjectedNode
        let screenPos: CGPoint
        let isFocused: Bool
        let isNeighbor: Bool
        let hideLabelsByZoom: Bool
    }

    struct MatteNodeStyle {
        let fillColor: Color
        let circleRect: CGRect
        let screenPos: CGPoint
        let radius: CGFloat
        let isDimmed: Bool
        let isFocused: Bool
        let effectiveOpacity: Double
    }

    // MARK: - Узлы, кольца и маркер Pin

    func drawNodes(
        in context: inout GraphicsContext,
        size: CGSize,
        activeFocusID: String?,
        activeNeighbors: Set<String>
    ) {
        let hideLabelsByZoom = zoom < Metrics.labelHideZoom
            || (scene.shouldFadeLabelsByDefault && zoom < Metrics.largeGraphLabelZoom)

        let orderedNodes = scene.visibleNodes.filter(\.isDimmed) + scene.visibleNodes.filter { !$0.isDimmed }
        for projected in orderedNodes {
            guard let worldPos = positions[projected.id] else { continue }
            let isFocused = activeFocusID == projected.id
            let isNeighbor = activeNeighbors.contains(projected.id)
            drawSingleNode(
                SingleNodeDrawContext(
                    projected: projected,
                    screenPos: worldToScreen(worldPos, in: size),
                    isFocused: isFocused,
                    isNeighbor: isNeighbor,
                    hideLabelsByZoom: hideLabelsByZoom
                ),
                in: &context
            )
        }
    }

    private func drawSingleNode(
        _ item: SingleNodeDrawContext,
        in context: inout GraphicsContext
    ) {
        let projected = item.projected
        let screenPos = item.screenPos
        let radius = Self.nodeRadius(for: projected)
        let isDimmed = projected.isDimmed
        let effectiveOpacity = isDimmed ? Metrics.dimOpacity : 1.0

        drawNodeRings(
            projected: projected,
            screenPos: screenPos,
            radius: radius,
            effectiveOpacity: effectiveOpacity,
            in: &context
        )

        let circleRect = centeredRect(at: screenPos, radius: radius)
        drawMatteSphereNode(
            MatteNodeStyle(
                fillColor: nodeFillColor(for: projected),
                circleRect: circleRect,
                screenPos: screenPos,
                radius: radius,
                isDimmed: isDimmed,
                isFocused: item.isFocused,
                effectiveOpacity: effectiveOpacity
            ),
            in: &context
        )

        if item.isFocused {
            context.stroke(
                Path(ellipseIn: circleRect),
                with: .color(theme.textPrimary),
                lineWidth: DSStroke.focused
            )
        }

        drawNodeDecorations(
            item: item,
            radius: radius,
            effectiveOpacity: effectiveOpacity,
            in: &context
        )
    }

    private func drawNodeDecorations(
        item: SingleNodeDrawContext,
        radius: CGFloat,
        effectiveOpacity: Double,
        in context: inout GraphicsContext
    ) {
        let projected = item.projected
        let screenPos = item.screenPos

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

        if lens == .healthAndLive,
           !projected.isDimmed,
           let overlay = nodeOverlaysByID[projected.id],
           !overlay.activeAgentActors.isEmpty || overlay.handoffTouchCount > 0 {
            drawHealthLiveOverlayBadges(
                overlay: overlay,
                screenPos: screenPos,
                radius: radius,
                effectiveOpacity: effectiveOpacity,
                in: &context
            )
        }

        let showLabel = !projected.isDimmed
            && !item.isFocused
            && (!item.hideLabelsByZoom || item.isNeighbor || projected.isPulsing)
        if showLabel {
            drawNodeLabel(
                title: projected.node.title,
                screenPos: screenPos,
                radius: radius,
                isHighlighted: item.isNeighbor || projected.isPulsing,
                effectiveOpacity: effectiveOpacity,
                in: &context
            )
        }
    }

    private func drawMatteSphereNode(
        _ style: MatteNodeStyle,
        in context: inout GraphicsContext
    ) {
        if !style.isDimmed {
            let outerRect = centeredRect(
                at: style.screenPos,
                radius: style.radius + Metrics.ambientOuterShadowExpand
            )
            context.fill(
                Path(ellipseIn: outerRect),
                with: .color(theme.cardShadowColor.opacity(Metrics.ambientOuterShadowOpacity * style.effectiveOpacity))
            )

            let innerRect = centeredRect(
                at: style.screenPos,
                radius: style.radius + Metrics.ambientInnerShadowExpand
            )
            context.fill(
                Path(ellipseIn: innerRect),
                with: .color(theme.cardShadowColor.opacity(Metrics.ambientInnerShadowOpacity * style.effectiveOpacity))
            )
        }

        let circlePath = Path(ellipseIn: style.circleRect)
        context.fill(circlePath, with: .color(style.fillColor.opacity(style.effectiveOpacity)))

        if !style.isFocused {
            context.stroke(
                circlePath,
                with: .color(theme.borderSubtle.opacity(Metrics.rimStrokeOpacity * style.effectiveOpacity)),
                lineWidth: DSStroke.subtle
            )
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

        if let steeringMode = nodeOverlaysByID[projected.id]?.steeringMode {
            context.stroke(
                Path(ellipseIn: centeredRect(at: screenPos, radius: radius + Metrics.steeringRingOffset)),
                with: .color(steeringRingColor(for: steeringMode)
                    .opacity(Metrics.steeringRingOpacity * effectiveOpacity)),
                lineWidth: DSStroke.focused
            )
        }
    }

    private func steeringRingColor(for mode: ContextNodeAccessMode) -> Color {
        switch mode {
        case .writable: theme.statusSuccess
        case .readOnly: theme.statusInfo
        case .frozen: theme.statusWarning
        }
    }

    private func drawHealthLiveOverlayBadges(
        overlay: ContextGraphNodeSteeringOverlay,
        screenPos: CGPoint,
        radius: CGFloat,
        effectiveOpacity: Double,
        in context: inout GraphicsContext
    ) {
        var badges: [(text: String, accent: Color)] = []
        if !overlay.activeAgentActors.isEmpty {
            badges.append((text: "\(overlay.activeAgentActors.count)", accent: theme.accentTeal))
        }
        if overlay.handoffTouchCount > 0 {
            badges.append((
                text: "\(OverlayTokens.handoffBadgePrefix)\(overlay.handoffTouchCount)",
                accent: theme.accentViolet
            ))
        }
        guard !badges.isEmpty else { return }

        var cursorX = screenPos.x - radius * Metrics.overlayBadgeOffsetFactor
        let badgeY = screenPos.y - radius - Metrics.overlayBadgeVerticalPadding
        for badge in badges {
            let label = Text(badge.text)
                .font(DSTypography.microBadge)
                .foregroundStyle(theme.textPrimary.opacity(effectiveOpacity))
            let resolved = context.resolve(label)
            let textSize = resolved.measure(
                in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            )
            let pillWidth = textSize.width + Metrics.overlayBadgeHorizontalPadding * Metrics.overlayBadgePaddingSides
            let pillHeight = textSize.height + Metrics.overlayBadgeVerticalPadding * Metrics.overlayBadgePaddingSides
            let pillRect = CGRect(x: cursorX - pillWidth, y: badgeY - pillHeight, width: pillWidth, height: pillHeight)
            let pillPath = Path(roundedRect: pillRect, cornerRadius: Metrics.overlayBadgeCornerRadius)
            context.fill(pillPath, with: .color(theme.surfaceElevated.opacity(effectiveOpacity)))
            context.stroke(pillPath, with: .color(badge.accent.opacity(effectiveOpacity)), lineWidth: DSStroke.subtle)
            context.draw(resolved, at: CGPoint(x: pillRect.midX, y: pillRect.midY), anchor: .center)
            cursorX = pillRect.minX - Metrics.overlayBadgeSpacing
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
}
