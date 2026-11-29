// ABOUTME: DesignSystem/Primitives/DSChatPrimitives.swift
// ROLE: Универсальные UI-примитивы и токены метрик для групповой ленты чата (DSScrollEdgeFadeModifier, DSChatMetrics, DSCopyIconButton).
// BOUNDARIES: Запрещены бизнес-логика, импорты PresentationState/Engine* и хардкод цветов в обход ThemePalette.
// CONTEXT: Модуль DesignSystem (Primitives) пакета AgenticFactoryKit.

package import Domain
package import SwiftUI

/// Централизованные токены размеров и пропорций ленты чата (`Zero-Hardcode`).
package nonisolated enum DSChatMetrics {
    package static let userBubbleExpandedWidthRatio: CGFloat = 0.80
    package static let userBubbleMaxWidthRatio: CGFloat = 0.72
    package static let agentBubbleMaxWidthRatio: CGFloat = 0.86
    package static let agentBubbleMaxReadableWidth: CGFloat = 740
    package static let telegramBubbleCornerRadius: CGFloat = 14
    package static let groupedBubbleInnerCornerRadius: CGFloat = 6
    package static let bubblePaddingHorizontal: CGFloat = 14
    package static let bubblePaddingVertical: CGFloat = 11
    package static let bodyLineSpacing: CGFloat = 4
    package static let codeLineSpacing: CGFloat = 3
    package static let paragraphSpacing: CGFloat = 10
    package static let listItemSpacing: CGFloat = 4
    package static let listMarkerWidth: CGFloat = 18
    package static let blockquoteBarWidth: CGFloat = 3
    package static let turnBlockSpacing: CGFloat = 16
    package static let bubbleContactShadowRadius: CGFloat = 2
    package static let bubbleContactShadowY: CGFloat = 1
    package static let bubbleContactShadowOpacity: Double = 0.14
    package static let bubbleAmbientShadowRadius: CGFloat = 10
    package static let bubbleAmbientShadowY: CGFloat = 4
    package static let bubbleAmbientShadowOpacity: Double = 0.08
    package static let bubbleTopBevelOpacityDark: Double = 0.14
    package static let bubbleTopBevelOpacityLight: Double = 0.55
    package static let avatarSizeRegular: CGFloat = DSControlMetrics.largeIconSlot
    package static let avatarSizeMicro: CGFloat = 16
    package static let centeredPillMaxWidth: CGFloat = 560
    package static let queuedBubbleOpacity: Double = 0.78
    package static let userBubbleCollapsedLineLimit: Int = 4
    package static let userBubbleCollapsedFadeHeight: CGFloat = 24
    package static let userActionFooterHeight: CGFloat = 24
    package static let scrollEdgeFadeHeight: CGFloat = 18
    package static let timelineTopPadding: CGFloat = 28
    package static let timelineBottomPadding: CGFloat = 32
    package static let timelineBottomOverlayExtraPadding: CGFloat = 112
    package static let autoScrollBottomThreshold: CGFloat = 64
    package static let scrollSpyLineRatio: CGFloat = 0.28
    package static let scrollSpyMaxOffsetY: CGFloat = 160
    package static let macScrollbarTrailingClearance: CGFloat = 14
    package static let stepDetailMaxHeight: CGFloat = 220
    package static let compactSummaryMaxHeight: CGFloat = 200
    package static let anchorDotDiameter: CGFloat = 4.5
    package static let anchorActiveDotDiameter: CGFloat = 5.5
    package static let anchorHoveredDotDiameter: CGFloat = 6.5
    package static let anchorGroupPillWidth: CGFloat = 4
    package static let anchorGroupPillHeight: CGFloat = 12
    package static let anchorGroupPillHoveredHeight: CGFloat = 15
    package static let anchorBeadHitWidth: CGFloat = 16
    package static let anchorDotSlotHeight: CGFloat = 10
    package static let anchorGroupSlotHeight: CGFloat = 16
    package static let anchorPreviewPopoverWidth: CGFloat = 264
    package static let anchorGroupPopoverWidth: CGFloat = 310
    package static let anchorGroupPopoverMaxListHeight: CGFloat = 230
    package static let anchorPreviewLineLimit: Int = 2
    package static let anchorPopoverLeadingGap: CGFloat = 6
    package static let welcomeLogoMaxWidth: CGFloat = 360
    package static let welcomeLogoOpacity: Double = 0.72
    package static let anchorRailSpacing: CGFloat = 2
    package static let scrollToBottomBottomPadding: CGFloat = 14
    package static let overlayCornerRadius: CGFloat = 12
    package static let overlayShadowRadius: CGFloat = 12
    package static let overlayShadowOpacity: Double = 0.18
    package static let overlayShadowOffsetY: CGFloat = 4
    package static let overlayMinimizedHeight: CGFloat = 34
    package static let codeCardMaxHeight: CGFloat = 320
    package static let microIconSize: CGFloat = 11
    package static let streamingCursorWidth: CGFloat = 2
    package static let streamingCursorHeight: CGFloat = 14
    package static let streamingCursorCornerRadius: CGFloat = 1
    package static let streamingCursorOpacity: Double = 0.75
    package static let millisecondsPerSecond: Double = SharedUnitTokens.millisecondsPerSecond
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
            .accent
        case let .subAgent(index):
            switch (index - 1) % DSAgentBadgeTokens.subAgentToneCycleCount {
            case 0: .violet
            case 1: .teal
            case 2: .info
            default: .warning
            }
        }
    }
}

/// Модификатор мягкого градиентного затухания верхнего и нижнего краёв прокручиваемой области.
struct DSScrollEdgeFadeModifier: ViewModifier {
    private let fadeHeight: CGFloat

    init(fadeHeight: CGFloat = DSChatMetrics.scrollEdgeFadeHeight) {
        self.fadeHeight = fadeHeight
    }

    func body(content: Content) -> some View {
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

    /// Применяет объёмную поверхность бабла чата: мягкую двухуровневую тень на непрозрачной подложке и верхний
    /// specular-блик.
    func dsChatBubbleElevation(
        in shape: some InsettableShape,
        fill: Color
    ) -> some View {
        modifier(DSChatBubbleElevationModifier(shape: shape, fill: fill))
    }
}

private struct DSChatBubbleElevationModifier<BubbleShape: InsettableShape>: ViewModifier {
    @Environment(\.theme) private var theme
    let shape: BubbleShape
    let fill: Color

    func body(content: Content) -> some View {
        let bevelOpacity = theme.colorScheme == .dark
            ? DSChatMetrics.bubbleTopBevelOpacityDark
            : DSChatMetrics.bubbleTopBevelOpacityLight
        let bevelGradient = LinearGradient(
            colors: [
                theme.borderHover.opacity(bevelOpacity),
                theme.borderSubtle,
                theme.borderSubtle
            ],
            startPoint: .top,
            endPoint: .bottom
        )

        content
            .background {
                shape
                    .fill(fill)
                    .shadow(
                        color: theme.cardShadowColor.opacity(DSChatMetrics.bubbleContactShadowOpacity),
                        radius: DSChatMetrics.bubbleContactShadowRadius,
                        x: .zero,
                        y: DSChatMetrics.bubbleContactShadowY
                    )
                    .shadow(
                        color: theme.cardShadowColor.opacity(DSChatMetrics.bubbleAmbientShadowOpacity),
                        radius: DSChatMetrics.bubbleAmbientShadowRadius,
                        x: .zero,
                        y: DSChatMetrics.bubbleAmbientShadowY
                    )
            }
            .overlay(
                shape.strokeBorder(bevelGradient, lineWidth: DSStroke.subtle)
            )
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
        Button {
            onCopy()
            isCopied = true
            Task {
                try? await Task.sleep(for: .seconds(Tokens.resetDelaySeconds))
                isCopied = false
            }
        } label: {
            DSButtonLabel(leadingSymbol: isCopied ? AppSymbols.checkmark : AppSymbols.copy)
        }
        .buttonStyle(.ds(.bare(
            tone: isCopied ? .success : .neutral,
            size: .s,
            behavior: DSButtonBehavior(
                isActive: isCopied,
                tooltip: isCopied ? copiedTooltip : tooltip
            )
        )))
        .accessibilityIdentifier(accessibilityID)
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

        HStack(spacing: DSSpacing.md) {
            Button {
                onSelect(.positive)
            } label: {
                DSButtonLabel(leadingSymbol: isPositive ? AppSymbols.thumbsUpFill : AppSymbols.thumbsUp)
            }
            .buttonStyle(.ds(.bare(
                tone: isPositive ? .success : .neutral,
                size: .s,
                behavior: DSButtonBehavior(isActive: isPositive, tooltip: positiveTooltip)
            )))
            .accessibilityIdentifier(positiveAccessibilityID)

            Button {
                onSelect(.negative)
            } label: {
                DSButtonLabel(leadingSymbol: isNegative ? AppSymbols.thumbsDownFill : AppSymbols.thumbsDown)
            }
            .buttonStyle(.ds(.bare(
                tone: isNegative ? .danger : .neutral,
                size: .s,
                behavior: DSButtonBehavior(isActive: isNegative, tooltip: negativeTooltip)
            )))
            .accessibilityIdentifier(negativeAccessibilityID)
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
