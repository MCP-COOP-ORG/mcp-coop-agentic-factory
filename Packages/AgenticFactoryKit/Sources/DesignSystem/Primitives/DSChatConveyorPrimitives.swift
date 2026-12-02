// ABOUTME: DesignSystem/Primitives/DSChatConveyorPrimitives.swift
// ROLE: Примитивы конвейера сообщений чата: DSAgentAvatar, DSMessageStatusGlyph, DSCenteredStatusPill.
// BOUNDARIES: Чистые SwiftUI View-компоненты поверх ThemePalette без доменной логики и сторов.
// CONTEXT: Обеспечивает аватары акторов, глифы статуса доставки и центрированные пилюли состояний для FeatureChat.

package import SwiftUI

/// Размерный вариант круглого аватара агента в конвейерном чате и плитках `DSTile`.
package nonisolated enum DSAgentAvatarSize: Sendable {
    private enum Tokens {
        static let compactDiameter: CGFloat = 22
    }

    case regular
    case compact
    case micro

    var diameter: CGFloat {
        switch self {
        case .regular: DSChatMetrics.avatarSizeRegular
        case .compact: Tokens.compactDiameter
        case .micro: DSChatMetrics.avatarSizeMicro
        }
    }
}

/// Круглый аватар с коротким кодом (`MA`, `SA1`…) или иконкой роли, цветом и мягкой пульсацией.
package struct DSAgentAvatar: View, Equatable {
    private enum Tokens {
        static let regularFontRatio: CGFloat = 0.37
        static let compactFontRatio: CGFloat = 0.40
        static let microFontRatio: CGFloat = 0.44
        static let symbolFontRatio: CGFloat = 0.48
        static let pulseRingExpansion: CGFloat = 3
        static let pulseMinOpacity: Double = 0.22
        static let pulseMaxOpacity: Double = 0.65
        static let pulseDuration: Double = 1.05
        static let minLabelScaleFactor: CGFloat = 0.65
    }

    private enum Content: Equatable {
        case label(String)
        case symbol(String)
    }

    @Environment(\.theme) private var theme

    private let content: Content
    private let tone: DSTone
    private let size: DSAgentAvatarSize
    private let isActive: Bool

    package init(
        label: String,
        tone: DSTone,
        size: DSAgentAvatarSize = .compact,
        isActive: Bool = false
    ) {
        self.content = .label(label)
        self.tone = tone
        self.size = size
        self.isActive = isActive
    }

    package init(
        systemImage: String,
        tone: DSTone,
        size: DSAgentAvatarSize = .compact,
        isActive: Bool = false
    ) {
        self.content = .symbol(systemImage)
        self.tone = tone
        self.size = size
        self.isActive = isActive
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.content == rhs.content &&
            lhs.tone == rhs.tone &&
            lhs.size == rhs.size &&
            lhs.isActive == rhs.isActive
    }

    private var fontRatio: CGFloat {
        switch size {
        case .regular: Tokens.regularFontRatio
        case .compact: Tokens.compactFontRatio
        case .micro: Tokens.microFontRatio
        }
    }

    package var body: some View {
        let foreground = theme.toneColor(for: tone)
        let diameter = size.diameter

        Circle()
            .fill(theme.subtleFillColor(for: tone))
            .overlay(
                Circle()
                    .strokeBorder(theme.subtleBorderColor(for: tone), lineWidth: DSStroke.subtle)
            )
            .overlay {
                switch content {
                case let .symbol(systemImage):
                    Image(systemName: systemImage)
                        .font(.system(size: diameter * Tokens.symbolFontRatio, weight: .semibold))
                        .foregroundStyle(foreground)
                case let .label(label):
                    Text(verbatim: label)
                        .font(.system(size: diameter * fontRatio, weight: .bold, design: .rounded))
                        .foregroundStyle(foreground)
                        .minimumScaleFactor(Tokens.minLabelScaleFactor)
                        .lineLimit(1)
                }
            }
            .overlay {
                if isActive {
                    PhaseAnimator([false, true]) { isExpanded in
                        Circle()
                            .stroke(
                                foreground.opacity(isExpanded ? Tokens.pulseMaxOpacity : Tokens.pulseMinOpacity),
                                lineWidth: DSStroke.focused
                            )
                            .frame(
                                width: diameter + Tokens.pulseRingExpansion,
                                height: diameter + Tokens.pulseRingExpansion
                            )
                    } animation: { _ in
                        .easeInOut(duration: Tokens.pulseDuration)
                    }
                }
            }
            .frame(width: diameter, height: diameter)
    }
}

/// Визуальное состояние индикатора доставки пользовательского промпта в `DSMessageStatusGlyph`.
package nonisolated enum DSDeliveryGlyphState: Equatable, Sendable {
    case queued
    case inProgress
    case completed
    case failed
    case cancelled
}

/// Компактный индикатор жизненного статуса пользовательского промпта в правом нижнем углу баббла.
package struct DSMessageStatusGlyph: View, Equatable {
    private enum Tokens {
        static let glyphSize: CGFloat = 10
        static let doubleCheckOverlapSpacing: CGFloat = -5
        static let progressRingSize: CGFloat = 11
    }

    @Environment(\.theme) private var theme

    private let status: DSDeliveryGlyphState
    private let accessibilityID: String?

    package init(status: DSDeliveryGlyphState, accessibilityID: String? = nil) {
        self.status = status
        self.accessibilityID = accessibilityID
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.status == rhs.status && lhs.accessibilityID == rhs.accessibilityID
    }

    package var body: some View {
        glyphContent
            .accessibilityIdentifier(accessibilityID ?? "")
    }

    @ViewBuilder
    private var glyphContent: some View {
        switch status {
        case .queued:
            Image(systemName: AppSymbols.clock)
                .font(.system(size: Tokens.glyphSize, weight: .medium))
                .foregroundStyle(theme.textMuted)
        case .inProgress:
            DSActivityRing(
                isActive: true,
                tone: .accent,
                size: Tokens.progressRingSize
            )
        case .completed:
            HStack(spacing: Tokens.doubleCheckOverlapSpacing) {
                Image(systemName: AppSymbols.checkmark)
                    .font(.system(size: Tokens.glyphSize, weight: .semibold))
                Image(systemName: AppSymbols.checkmark)
                    .font(.system(size: Tokens.glyphSize, weight: .semibold))
            }
            .foregroundStyle(theme.accentPrimary)
        case .failed:
            Image(systemName: AppSymbols.statusWarning)
                .font(.system(size: Tokens.glyphSize, weight: .medium))
                .foregroundStyle(theme.statusError)
        case .cancelled:
            Image(systemName: AppSymbols.statusWarning)
                .font(.system(size: Tokens.glyphSize, weight: .medium))
                .foregroundStyle(theme.statusWarning)
        }
    }
}

/// Универсальная центрированная пилюля-контейнер для конвейера операций, статусов Thinking и системных карточек.
package struct DSCenteredStatusPill<Header: View, Detail: View>: View {
    @Environment(\.theme) private var theme

    private let tone: DSTone
    private let maxWidth: CGFloat
    private let header: Header
    private let detail: Detail

    package init(
        tone: DSTone = .neutral,
        maxWidth: CGFloat = DSChatMetrics.centeredPillMaxWidth,
        @ViewBuilder header: () -> Header,
        @ViewBuilder detail: () -> Detail
    ) {
        self.tone = tone
        self.maxWidth = maxWidth
        self.header = header()
        self.detail = detail()
    }

    package var body: some View {
        let borderColor = tone == .neutral ? theme.borderSubtle : theme.subtleBorderColor(for: tone)
        let fillColor = tone == .neutral ? theme.surfaceElevated : theme.subtleFillColor(for: tone)

        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            header
            detail
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.xs)
        .frame(maxWidth: maxWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.card, style: .continuous)
                .fill(fillColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.card, style: .continuous)
                .strokeBorder(borderColor, lineWidth: DSStroke.subtle)
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

package extension DSCenteredStatusPill where Detail == EmptyView {
    init(
        tone: DSTone = .neutral,
        maxWidth: CGFloat = DSChatMetrics.centeredPillMaxWidth,
        @ViewBuilder header: () -> Header
    ) {
        self.init(tone: tone, maxWidth: maxWidth, header: header) {
            EmptyView()
        }
    }
}
