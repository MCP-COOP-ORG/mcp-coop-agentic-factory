// ABOUTME: FeatureOrchestration/Context/ContextGraphHoverTooltipView.swift
// ROLE: Неинтерактивный тултип беглого взгляда Liquid Glass с хвостиком Безье при наведении на узел карты контекста.
// BOUNDARIES: Чистый SwiftUI View поверх DSPopoverContainer(surface: .floatingGlass(showsBottomTail: true)) с allowsHitTesting(false).
// CONTEXT: Реализует первый уровень Progressive Disclosure (Hover Tooltip) поверх ContextGraphCanvasView.

import DesignSystem
import Domain
import SwiftUI

/// Лёгкий тултип Liquid Glass с хвостиком, указывающим точно на кружок узла.
struct ContextGraphHoverTooltipView: View {
    private enum Tokens {
        static let maxWidth: CGFloat = DSControlMetrics.popoverDefaultWidth
        static let fallbackHeight: CGFloat = 62
        static let nodeClearance: CGFloat = 4
        static let viewportMargin: CGFloat = DSSpacing.lg
        static let halfFactor: CGFloat = DSControlMetrics.unitCenterFraction
    }

    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let node: ContextGraphNodeDescriptor
    let targetScreenPoint: CGPoint
    let nodeRadius: CGFloat
    let viewportSize: CGSize

    @State private var measuredHeight: CGFloat = 0

    init(
        node: ContextGraphNodeDescriptor,
        targetScreenPoint: CGPoint,
        nodeRadius: CGFloat,
        viewportSize: CGSize
    ) {
        self.node = node
        self.targetScreenPoint = targetScreenPoint
        self.nodeRadius = nodeRadius
        self.viewportSize = viewportSize
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        DSPopoverContainer(width: Tokens.maxWidth, surface: .floatingGlass(showsBottomTail: true)) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.xs) {
                    DSBadge(
                        text: node.kind.codeBadge,
                        tone: theme.tone(for: node.kind),
                        isMonospaced: true
                    )
                    Text(node.title)
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                }

                HStack(spacing: DSSpacing.xs) {
                    DSBadge(
                        text: AppStrings.Orchestration.contextTokens(node.markdownTokens, manager: languageManager),
                        tone: .neutral,
                        isMonospaced: true
                    )
                    DSBadge(
                        text: AppStrings.ContextGraph.nodeQueryTokens(node.querySliceTokens, manager: languageManager),
                        tone: .info,
                        isMonospaced: true
                    )
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            if newHeight > 0 {
                measuredHeight = newHeight
            }
        }
        .position(smartPosition)
        .allowsHitTesting(false)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphTooltip)
    }

    private var smartPosition: CGPoint {
        let halfWidth = Tokens.maxWidth * Tokens.halfFactor
        let effectiveHeight = measuredHeight > 0 ? measuredHeight : Tokens.fallbackHeight
        let halfHeight = effectiveHeight * Tokens.halfFactor

        let minX = halfWidth + Tokens.viewportMargin
        let maxX = max(minX, viewportSize.width - halfWidth - Tokens.viewportMargin)
        let clampedX = min(maxX, max(minX, targetScreenPoint.x))

        let preferredAboveY = targetScreenPoint.y - nodeRadius - Tokens.nodeClearance - halfHeight
        let minY = halfHeight + Tokens.viewportMargin
        let maxY = max(minY, viewportSize.height - halfHeight - Tokens.viewportMargin)
        return CGPoint(x: clampedX, y: max(minY, min(maxY, preferredAboveY)))
    }
}
