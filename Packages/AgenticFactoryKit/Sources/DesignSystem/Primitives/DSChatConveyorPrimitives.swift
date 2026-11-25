// ABOUTME: DesignSystem/Primitives/DSChatConveyorPrimitives.swift
// ROLE: Переиспользуемые примитивы конвейерного мессенджера чата (DSAgentAvatar, DSMessageStatusGlyph, DSCenteredStatusPill).
// BOUNDARIES: Запрещены бизнес-логика, импорты PresentationState/Engine* и хардкод цветов в обход ThemePalette.
// CONTEXT: Модуль DesignSystem (Primitives) пакета AgenticFactoryKit.

package import Domain
package import SwiftUI

/// Размерный вариант круглого аватара агента в конвейерном чате.
package nonisolated enum DSAgentAvatarSize: Sendable {
    case regular
    case micro

    var diameter: CGFloat {
        switch self {
        case .regular: DSChatMetrics.avatarSizeRegular
        case .micro: DSChatMetrics.avatarSizeMicro
        }
    }
}

/// Круглый аватар агента с сокращённым именем (`MA`, `SA1`, `SA2`…), цветом роли и мягкой пульсацией при активности.
package struct DSAgentAvatar: View, Equatable {
    private enum Tokens {
        static let regularFontRatio: CGFloat = 0.37
        static let microFontRatio: CGFloat = 0.44
        static let pulseRingExpansion: CGFloat = 3
        static let pulseMinOpacity: Double = 0.22
        static let pulseMaxOpacity: Double = 0.65
        static let minLabelScaleFactor: CGFloat = 0.65
    }

    @Environment(\.theme) private var theme
    @State private var isPulsing = false

    private let actorTag: AgentActorTag
    private let size: DSAgentAvatarSize
    private let isActive: Bool

    package init(
        actorTag: AgentActorTag,
        size: DSAgentAvatarSize = .regular,
        isActive: Bool = false
    ) {
        self.actorTag = actorTag
        self.size = size
        self.isActive = isActive
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.actorTag == rhs.actorTag &&
            lhs.size == rhs.size &&
            lhs.isActive == rhs.isActive
    }

    private var shortLabel: String {
        switch actorTag {
        case .mainAgent:
            AgentActorTag.mainAgentCode
        case let .subAgent(index):
            "\(AgentActorTag.subAgentCodePrefix)\(max(1, index))"
        }
    }

    package var body: some View {
        let tone = theme.tone(for: actorTag)
        let foreground = theme.toneColor(for: tone)
        let diameter = size.diameter
        let fontRatio = size == .regular ? Tokens.regularFontRatio : Tokens.microFontRatio

        ZStack {
            if isActive {
                Circle()
                    .stroke(
                        foreground.opacity(isPulsing ? Tokens.pulseMaxOpacity : Tokens.pulseMinOpacity),
                        lineWidth: DSStroke.focused
                    )
                    .frame(
                        width: diameter + Tokens.pulseRingExpansion,
                        height: diameter + Tokens.pulseRingExpansion
                    )
                    .animation(isPulsing ? DSAnimation.pulse : .default, value: isPulsing)
            }

            Circle()
                .fill(theme.subtleFillColor(for: tone))
                .overlay(
                    Circle()
                        .strokeBorder(theme.subtleBorderColor(for: tone), lineWidth: DSStroke.subtle)
                )
                .overlay(
                    Text(verbatim: shortLabel)
                        .font(.system(size: diameter * fontRatio, weight: .bold, design: .rounded))
                        .foregroundStyle(foreground)
                        .minimumScaleFactor(Tokens.minLabelScaleFactor)
                        .lineLimit(1)
                )
                .frame(width: diameter, height: diameter)
        }
        .frame(width: diameter, height: diameter)
        .onAppear {
            if isActive {
                isPulsing = true
            }
        }
        .onChange(of: isActive) { _, active in
            isPulsing = active
        }
    }
}

/// Компактный индикатор жизненного статуса пользовательского промпта в правом нижнем углу баббла.
package struct DSMessageStatusGlyph: View, Equatable {
    private enum Tokens {
        static let glyphSize: CGFloat = 10
        static let doubleCheckOverlapSpacing: CGFloat = -5
        static let progressRingSize: CGFloat = 11
    }

    @Environment(\.theme) private var theme

    private let status: PromptTurnDeliveryStatus
    private let accessibilityID: String?

    package init(status: PromptTurnDeliveryStatus, accessibilityID: String? = nil) {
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
