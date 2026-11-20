// ABOUTME: DesignSystem/Primitives/DSChatPrimitives.swift
// ROLE: Универсальные UI-примитивы и токены метрик для групповой ленты чата (DSAgentBadge, DSScrollEdgeFadeModifier, DSChatMetrics).
// BOUNDARIES: Запрещены бизнес-логика, импорты PresentationState/Engine* и хардкод цветов в обход ThemePalette.
// CONTEXT: Модуль DesignSystem (Primitives) пакета AgenticFactoryKit.

package import Domain
package import SwiftUI

/// Централизованные токены размеров и пропорций ленты чата (`Zero-Hardcode`).
nonisolated package enum DSChatMetrics {
    package static let userBubbleCompactWidthRatio: CGFloat = 0.50
    package static let userBubbleExpandedWidthRatio: CGFloat = 0.80
    package static let userBubbleCollapsedLineLimit: Int = 4
    package static let userBubbleCollapsedFadeHeight: CGFloat = 24
    package static let userHoverBarHeight: CGFloat = 24
    package static let scrollEdgeFadeHeight: CGFloat = 18
    package static let macScrollbarTrailingClearance: CGFloat = 14
    package static let stepDetailMaxHeight: CGFloat = 220
    package static let compactSummaryMaxHeight: CGFloat = 200
    package static let anchorDotDiameter: CGFloat = 4
    package static let anchorActiveDotDiameter: CGFloat = 6
    package static let anchorGroupBarWidth: CGFloat = 3
    package static let anchorGroupBarHeight: CGFloat = 14
    package static let anchorRailSpacing: CGFloat = 5
    package static let overlayCornerRadius: CGFloat = 12
    package static let overlayShadowRadius: CGFloat = 12
    package static let overlayShadowOpacity: Double = 0.18
    package static let overlayShadowOffsetY: CGFloat = 4
    package static let overlayMinimizedHeight: CGFloat = 34
    package static let agentBadgeCornerRadius: CGFloat = 5
    package static let microBadgeHorizontalPadding: CGFloat = 4
    package static let microBadgeVerticalPadding: CGFloat = 1.5
    package static let regularBadgeHorizontalPadding: CGFloat = 6
    package static let regularBadgeVerticalPadding: CGFloat = 2.5
    package static let liveProgressIndicatorScale: CGFloat = 0.55
    package static let codeCardMaxHeight: CGFloat = 320
    package static let microIconSize: CGFloat = 11
    package static let millisecondsPerSecond: Double = 1_000
    package static let liveTimerTickSeconds: TimeInterval = 1
}

private enum DSAgentBadgeTokens {
    static let subAgentToneCycleCount = 4
}

package extension ThemePalette {
    /// Семантический тон бейджа агента в групповой ленте чата.
    func tone(for actorTag: AgentActorTag) -> DSTone {
        switch actorTag {
        case .mainAgent:
            return .accent
        case let .subAgent(index):
            switch ((index - 1) % DSAgentBadgeTokens.subAgentToneCycleCount) {
            case 0: return .violet
            case 1: return .teal
            case 2: return .info
            default: return .warning
            }
        }
    }
}

/// Размерный вариант бейджа агента в ленте чата.
nonisolated package enum DSAgentBadgeSize: Sendable {
    case regular
    case micro
}

/// Унифицированный цветной бейдж идентификатора агента (`[MA]`, `[SA-1]`) с опциональной ролью.
package struct DSAgentBadge: View {
    @Environment(\.theme) private var theme

    private let actorTag: AgentActorTag
    private let roleTitle: String?
    private let size: DSAgentBadgeSize

    package init(
        actorTag: AgentActorTag,
        roleTitle: String? = nil,
        size: DSAgentBadgeSize = .regular
    ) {
        self.actorTag = actorTag
        self.roleTitle = roleTitle
        self.size = size
    }

    package var body: some View {
        let tone = theme.tone(for: actorTag)
        let foreground = theme.foregroundColor(for: tone)
        let horizontalPad = size == .micro
            ? DSChatMetrics.microBadgeHorizontalPadding
            : DSChatMetrics.regularBadgeHorizontalPadding
        let verticalPad = size == .micro
            ? DSChatMetrics.microBadgeVerticalPadding
            : DSChatMetrics.regularBadgeVerticalPadding

        HStack(spacing: DSSpacing.xs) {
            Text(verbatim: actorTag.bracketedBadge)
                .font(size == .micro ? DSTypography.monoMicro : DSTypography.monoCaption)
                .foregroundStyle(foreground)
                .padding(.horizontal, horizontalPad)
                .padding(.vertical, verticalPad)
                .background(
                    RoundedRectangle(cornerRadius: DSChatMetrics.agentBadgeCornerRadius, style: .continuous)
                        .fill(theme.subtleFillColor(for: tone))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DSChatMetrics.agentBadgeCornerRadius, style: .continuous)
                        .strokeBorder(theme.subtleBorderColor(for: tone), lineWidth: DSStroke.subtle)
                )

            if let roleTitle = roleTitle?.trimmedNonEmpty, size == .regular {
                Text(verbatim: roleTitle)
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }
        }
    }
}

/// Модификатор мягкого градиентного затухания верхнего и нижнего краёв прокручиваемой области.
package struct DSScrollEdgeFadeModifier: ViewModifier {
    private let fadeHeight: CGFloat

    package init(fadeHeight: CGFloat = DSChatMetrics.scrollEdgeFadeHeight) {
        self.fadeHeight = fadeHeight
    }

    package func body(content: Content) -> some View {
        content
            .mask {
                VStack(spacing: .zero) {
                    LinearGradient(
                        colors: [.clear, .primary],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: fadeHeight)
                    Color.primary
                    LinearGradient(
                        colors: [.primary, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: fadeHeight)
                }
            }
    }
}

package extension View {
    /// Применяет мягкое затухание верхнего и нижнего краёв прокручиваемой ленты.
    func dsScrollEdgeFade(height: CGFloat = DSChatMetrics.scrollEdgeFadeHeight) -> some View {
        modifier(DSScrollEdgeFadeModifier(fadeHeight: height))
    }

    /// Оформляет интерактивную строку-плашку на приподнятой поверхности с контуром и курсором руки.
    func dsElevatedInteractiveRow() -> some View {
        modifier(DSElevatedInteractiveRowModifier())
    }
}

private struct DSElevatedInteractiveRowModifier: ViewModifier {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, DSSpacing.sm)
            .padding(.vertical, DSSpacing.xs)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                    .fill(isHovered ? theme.surfaceHover : theme.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                    .strokeBorder(isHovered ? theme.borderHover : theme.borderSubtle, lineWidth: DSStroke.subtle)
            )
            .contentShape(.rect(cornerRadius: DSRadius.md))
            .onHover { hovering in
                withAnimation(DSAnimation.hover) {
                    isHovered = hovering
                }
            }
    }
}

/// Унифицированная кнопка копирования с временной индикацией успеха (`DRY` для баблов и блоков кода).
package struct DSCopyIconButton: View {
    private enum Tokens {
        static let resetDelaySeconds: Double = 1.2
    }

    @State private var isCopied = false

    private let tooltip: String
    private let copiedTooltip: String
    private let accessibilityID: String
    private let onCopy: () -> Void

    package init(
        tooltip: String,
        copiedTooltip: String,
        accessibilityID: String,
        onCopy: @escaping () -> Void
    ) {
        self.tooltip = tooltip
        self.copiedTooltip = copiedTooltip
        self.accessibilityID = accessibilityID
        self.onCopy = onCopy
    }

    package var body: some View {
        DSIconButton(
            systemImage: isCopied ? AppSymbols.checkmark : AppSymbols.copy,
            tooltip: isCopied ? copiedTooltip : tooltip,
            variant: .chromeless,
            size: .compact,
            iconSize: DSControlMetrics.barIconSize,
            tone: isCopied ? .success : nil,
            isActive: isCopied,
            accessibilityID: accessibilityID
        ) {
            onCopy()
            isCopied = true
            Task {
                try? await Task.sleep(for: .seconds(Tokens.resetDelaySeconds))
                isCopied = false
            }
        }
    }
}

/// Унифицированная пара кнопок оценки качества выполнения задачи агентом (👍 / 👎) в стиле сайдбаров.
package struct DSAgentTaskRatingBar: View {
    private let rating: AgentTurnTaskRating?
    private let positiveTooltip: String
    private let negativeTooltip: String
    private let positiveAccessibilityID: String
    private let negativeAccessibilityID: String
    private let onSelect: (AgentTurnTaskRating) -> Void

    package init(
        rating: AgentTurnTaskRating?,
        positiveTooltip: String,
        negativeTooltip: String,
        positiveAccessibilityID: String,
        negativeAccessibilityID: String,
        onSelect: @escaping (AgentTurnTaskRating) -> Void
    ) {
        self.rating = rating
        self.positiveTooltip = positiveTooltip
        self.negativeTooltip = negativeTooltip
        self.positiveAccessibilityID = positiveAccessibilityID
        self.negativeAccessibilityID = negativeAccessibilityID
        self.onSelect = onSelect
    }

    package var body: some View {
        let isPositive = rating == .positive
        let isNegative = rating == .negative

        HStack(spacing: DSSpacing.xxs) {
            DSIconButton(
                systemImage: isPositive ? AppSymbols.thumbsUpFill : AppSymbols.thumbsUp,
                tooltip: positiveTooltip,
                variant: .chromeless,
                size: .compact,
                iconSize: DSControlMetrics.barIconSize,
                tone: isPositive ? .success : nil,
                isActive: isPositive,
                accessibilityID: positiveAccessibilityID
            ) {
                onSelect(.positive)
            }

            DSIconButton(
                systemImage: isNegative ? AppSymbols.thumbsDownFill : AppSymbols.thumbsDown,
                tooltip: negativeTooltip,
                variant: .chromeless,
                size: .compact,
                iconSize: DSControlMetrics.barIconSize,
                tone: isNegative ? .danger : nil,
                isActive: isNegative,
                accessibilityID: negativeAccessibilityID
            ) {
                onSelect(.negative)
            }
        }
    }
}

/// Прокручиваемая поверхность для моноширинного вывода шагов, превью `/learn` и `/compact`.
package struct DSCodeScrollSurface: View {
    @Environment(\.theme) private var theme

    private let text: String
    private let maxHeight: CGFloat

    package init(text: String, maxHeight: CGFloat = DSChatMetrics.stepDetailMaxHeight) {
        self.text = text
        self.maxHeight = maxHeight
    }

    package var body: some View {
        ScrollView(.vertical) {
            Text(verbatim: text)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(DSSpacing.sm)
        }
        .frame(maxHeight: maxHeight)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(theme.surfaceInput)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
    }
}
