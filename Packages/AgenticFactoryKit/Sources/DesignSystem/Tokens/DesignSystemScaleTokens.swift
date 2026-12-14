// ABOUTME: DesignSystem/Tokens/DesignSystemScaleTokens.swift
// ROLE: Единая система числовых шкал отступов, радиусов, обводок, прозрачностей, метрик, типографики и анимаций.
// BOUNDARIES: Чистые константные пространства имён без логики представления; метрики геометрии отмечены nonisolated.
// CONTEXT: Единые визуальные шкалы DesignSystem, используемые всеми примитивами, паттернами и фичами.

package import SwiftUI

/// Шкала отступов дизайн-системы (шаг сетки `2pt`/`4pt`).
package nonisolated enum DSSpacing {
    package static let xxs: CGFloat = 2
    package static let xs: CGFloat = 4
    package static let sm: CGFloat = 6
    package static let md: CGFloat = 8
    package static let lg: CGFloat = 12
    package static let xl: CGFloat = 16
    package static let xxl: CGFloat = 20
    package static let xxxl: CGFloat = 24
}

/// Шкала скруглений углов для контролов, карточек и модальных окон.
package nonisolated enum DSRadius {
    package static let xs: CGFloat = 4
    package static let sm: CGFloat = 6
    package static let md: CGFloat = 8
    package static let lg: CGFloat = 10
    package static let card: CGFloat = 12
}

/// Шкала толщин контуров (`1pt` для вложенных контролов, `2pt` для папочных карточек и модалок).
package nonisolated enum DSStroke {
    package static let subtle: CGFloat = 1
    package static let focused: CGFloat = 1.5
    package static let strong: CGFloat = 2
}

/// Шкала прозрачностей для заливок тонов, отключённых состояний и теней оверлеев.
package nonisolated enum DSOpacity {
    package static let tintSubtle: Double = 0.12
    package static let tintHover: Double = 0.20
    package static let borderTint: Double = 0.38
    package static let disabled: Double = 0.45
    package static let inactiveIcon: Double = 0.55
    package static let popoverShadow: Double = 0.24
    package static let modalBackdrop: Double = 0.42
    package static let glassTint: Double = 0.35
    package static let glassTintSubtle: Double = 0.18
}

/// Фиксированные геометрические метрики интерактивных контролов, плиток, деревьев и модальных окон.
package nonisolated enum DSControlMetrics {
    package static let compactHeight: CGFloat = 24
    package static let regularHeight: CGFloat = 28
    package static let largeHeight: CGFloat = 32
    package static let iconSlot: CGFloat = 24
    package static let largeIconSlot: CGFloat = 28
    package static let tileHeight: CGFloat = 58
    package static let ribbonCardWidth: CGFloat = 248
    package static let ribbonCardHeight: CGFloat = 76
    package static let treeRowHeight: CGFloat = 28
    package static let treeIndentStep: CGFloat = 16
    package static let popoverDefaultWidth: CGFloat = 260
    package static let popoverInspectorWidth: CGFloat = 340
    package static let popoverMaxBodyHeight: CGFloat = 360
    package static let popoverRowEstimatedHeight: CGFloat = 34
    package static let codeLineHeight: CGFloat = 20
    package static let barIconSize: CGFloat = 14
    package static let statusDotSize: CGFloat = 8
    package static let barTitleCharacterLimit: Int = 24
    package static let composerAttachmentThumbSize: CGFloat = 22
    package static let composerAttachmentRemoveSize: CGFloat = 12
    package static let composerDropBorderWidth: CGFloat = 1.5
    package static let buttonSizeS: CGFloat = 10
    package static let buttonSizeM: CGFloat = 14
    package static let buttonSizeL: CGFloat = 18
    package static let trailingChevronScale: CGFloat = 0.72
    package static let pressedScale: CGFloat = 0.98
    package static let pinRotationDegrees: Double = 45
    package static let unitCenterFraction: CGFloat = 0.5
    package static let millisecondsPerSecond: Double = 1000
}

/// Семантические стили типографики дизайн-системы.
package enum DSTypography {
    package static let codeFontSize: CGFloat = 12
    package static let pageTitle: Font = .title3.weight(.semibold)
    package static let sectionTitle: Font = .headline
    package static let cardTitle: Font = .subheadline.weight(.semibold)
    package static let body: Font = .body
    package static let bodyMedium: Font = .body.weight(.medium)
    package static let callout: Font = .callout
    package static let caption: Font = .caption
    package static let captionMedium: Font = .caption.weight(.medium)
    package static let microBadge: Font = .caption2.weight(.semibold)
    package static let monoBody: Font = .callout.monospacedDigit()
    package static let monoCaption: Font = .caption.monospaced()
    package static let monoMicro: Font = .caption2.monospaced().weight(.semibold)
}

/// Предустановленные кривые анимации для микро-взаимодействий, панелей и индикаторов.
package enum DSAnimation {
    private enum Tokens {
        static let hoverDuration: Double = 0.12
        static let microDuration: Double = 0.15
        static let panelDuration: Double = 0.24
        static let tileSelectionDuration: Double = 0.30
        static let smoothScrollDuration: Double = 0.48
        static let listResponse: Double = 0.26
        static let listDamping: Double = 0.82
        static let orbitDuration: Double = 1.15
        static let pulseDuration: Double = 0.85
    }

    package static let hover = Animation.easeInOut(duration: Tokens.hoverDuration)
    package static let micro = Animation.easeInOut(duration: Tokens.microDuration)
    package static let panelSpring = Animation.spring(duration: Tokens.panelDuration, bounce: 0)
    package static let tileSelection = Animation.spring(duration: Tokens.tileSelectionDuration, bounce: 0)
    package static let smoothScroll = Animation.easeInOut(duration: Tokens.smoothScrollDuration)
    package static let listReorder = Animation.spring(
        response: Tokens.listResponse,
        dampingFraction: Tokens.listDamping
    )
    package static let orbitSpin = Animation.linear(duration: Tokens.orbitDuration)
        .repeatForever(autoreverses: false)
    package static let pulse = Animation.easeInOut(duration: Tokens.pulseDuration)
        .repeatForever(autoreverses: true)
}
