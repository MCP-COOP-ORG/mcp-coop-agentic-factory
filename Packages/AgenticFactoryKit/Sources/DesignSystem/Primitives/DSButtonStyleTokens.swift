// ABOUTME: DesignSystem/Primitives/DSButtonStyleTokens.swift
// ROLE: Минимальная модель конфигурации (Bare vs Pill x DSTone) и резолвер токенов DSButtonTokenResolver.
// BOUNDARIES: Чистые типы конфигурации и расчёт цветов из ThemePalette и DesignSystemScaleTokens без SwiftUI View.
// CONTEXT: Токенный фундамент единой нативной стратегии DSButtonStyle в модуле DesignSystem (Primitives).

package import SwiftUI

/// Три базовых представления кнопки: чистая без фона (`.bare`), в капсуле (`.pill`) и круглая с заливкой
/// (`.circleFilled`).
package nonisolated enum DSButtonPresentation: String, CaseIterable, Sendable {
    case bare
    case pill
    case circleFilled
}

private nonisolated enum DSCircleButtonTokens {
    static let diameterS: CGFloat = 22
    static let diameterM: CGFloat = 26
    static let diameterL: CGFloat = 30
    static let iconSizeS: CGFloat = 10
    static let iconSizeM: CGFloat = 12
    static let iconSizeL: CGFloat = 14
    static let highlightBorderOpacity: Double = 0.28
    static let shadowOpacity: Double = 0.36
    static let shadowRadius: CGFloat = 6
    static let shadowYOffset: CGFloat = 2
}

/// Три унифицированных размера кнопок `DSButtonStyle` (`S = 10pt`, `M = 14pt`, `L = 18pt`).
package nonisolated enum DSButtonSize: String, CaseIterable, Sendable {
    case s
    case m
    case l

    /// Базовый размер иконки и минимального слота кнопки в пунктах.
    package var pointSize: CGFloat {
        switch self {
        case .s: DSControlMetrics.buttonSizeS
        case .m: DSControlMetrics.buttonSizeM
        case .l: DSControlMetrics.buttonSizeL
        }
    }

    var circleDiameter: CGFloat {
        switch self {
        case .s: DSCircleButtonTokens.diameterS
        case .m: DSCircleButtonTokens.diameterM
        case .l: DSCircleButtonTokens.diameterL
        }
    }

    var circleIconSize: CGFloat {
        switch self {
        case .s: DSCircleButtonTokens.iconSizeS
        case .m: DSCircleButtonTokens.iconSizeM
        case .l: DSCircleButtonTokens.iconSizeL
        }
    }

    var pillHorizontalPadding: CGFloat {
        switch self {
        case .s: DSSpacing.md
        case .m: DSSpacing.lg
        case .l: DSSpacing.xl
        }
    }

    var pillVerticalPadding: CGFloat {
        switch self {
        case .s: DSSpacing.xs
        case .m: DSSpacing.sm
        case .l: DSSpacing.md
        }
    }
}

/// Поведенческие флаги кнопки: активное состояние и текстовая подсказка при наведении.
package nonisolated struct DSButtonBehavior: Sendable, Equatable {
    package var isActive: Bool
    package var tooltip: String

    package static let standard = DSButtonBehavior()

    package init(
        isActive: Bool = false,
        tooltip: String = ""
    ) {
        self.isActive = isActive
        self.tooltip = tooltip
    }
}

/// Единая конфигурация нативной стратегии `DSButtonStyle`.
package nonisolated struct DSButtonConfiguration: Sendable, Equatable {
    package var presentation: DSButtonPresentation
    package var tone: DSTone
    package var size: DSButtonSize
    package var behavior: DSButtonBehavior

    package init(
        presentation: DSButtonPresentation = .bare,
        tone: DSTone = .neutral,
        size: DSButtonSize = .l,
        behavior: DSButtonBehavior = .standard
    ) {
        self.presentation = presentation
        self.tone = tone
        self.size = size
        self.behavior = behavior
    }

    var horizontalPadding: CGFloat {
        presentation == .pill ? size.pillHorizontalPadding : .zero
    }

    var verticalPadding: CGFloat {
        presentation == .pill ? size.pillVerticalPadding : .zero
    }
}

package extension DSButtonConfiguration {
    /// Чистая кнопка без подложки и рамки (иконка или иконка с текстом).
    static func bare(
        tone: DSTone = .neutral,
        size: DSButtonSize = .l,
        behavior: DSButtonBehavior = .standard
    ) -> Self {
        Self(presentation: .bare, tone: tone, size: size, behavior: behavior)
    }

    /// Кнопка в лёгкой капсуле `Capsule` с единым поведением и семантическим цветом `DSTone`.
    static func pill(
        tone: DSTone = .neutral,
        size: DSButtonSize = .l,
        behavior: DSButtonBehavior = .standard
    ) -> Self {
        Self(presentation: .pill, tone: tone, size: size, behavior: behavior)
    }

    /// Круглая акцентная кнопка с объёмной заливкой и мягкой тенью в активном состоянии.
    static func circleFilled(
        tone: DSTone = .accent,
        size: DSButtonSize = .m,
        behavior: DSButtonBehavior = .standard
    ) -> Self {
        Self(presentation: .circleFilled, tone: tone, size: size, behavior: behavior)
    }
}

/// Мгновенное интерактивное состояние кнопки для детерминированного расчёта токенов.
package nonisolated struct DSButtonInteractionState: Sendable, Equatable {
    package let isHovered: Bool
    package let isPressed: Bool
    package let isActive: Bool
    package let isDisabled: Bool

    package var isInteractive: Bool {
        !isDisabled
    }

    package init(
        isHovered: Bool = false,
        isPressed: Bool = false,
        isActive: Bool = false,
        isDisabled: Bool = false
    ) {
        self.isHovered = isHovered
        self.isPressed = isPressed
        self.isActive = isActive
        self.isDisabled = isDisabled
    }
}

/// Разрешённые визуальные токены кнопки для конкретного состояния и темы.
package nonisolated struct DSButtonResolvedTokens: Sendable, Equatable {
    package let foreground: Color
    package let iconForeground: Color
    package let background: Color
    package let border: Color
    package let borderWidth: CGFloat
    package let opacity: Double
    package let scale: CGFloat
    package let shadowColor: Color
    package let shadowRadius: CGFloat
    package let shadowYOffset: CGFloat
}

/// Детерминированный `@MainActor`-резолвер единого стиля кнопок поверх `ThemePalette`.
package enum DSButtonTokenResolver {
    private struct ResolveContext {
        let theme: ThemePalette
        let presentation: DSButtonPresentation
        let tone: DSTone
        let isActive: Bool
        let isInteractiveHovered: Bool
    }

    /// Вычисляет визуальные токены кнопки для `.bare`, `.pill` и `.circleFilled` с любым `DSTone`.
    package static func resolve(
        theme: ThemePalette,
        configuration: DSButtonConfiguration,
        state: DSButtonInteractionState
    ) -> DSButtonResolvedTokens {
        let isInteractivePressed = state.isPressed && state.isInteractive
        let scale: CGFloat = isInteractivePressed ? DSControlMetrics.pressedScale : 1.0

        if configuration.presentation == .circleFilled {
            return resolveCircleFilled(
                theme: theme,
                tone: configuration.tone,
                isActive: state.isActive && state.isInteractive,
                scale: scale
            )
        }

        let context = ResolveContext(
            theme: theme,
            presentation: configuration.presentation,
            tone: configuration.tone,
            isActive: state.isActive,
            isInteractiveHovered: state.isHovered && state.isInteractive
        )
        return DSButtonResolvedTokens(
            foreground: resolveForeground(context, activeNeutralColor: theme.textPrimary),
            iconForeground: resolveForeground(context, activeNeutralColor: theme.tabActiveIcon),
            background: resolveBackground(context),
            border: resolveBorder(context),
            borderWidth: configuration.presentation == .pill ? DSStroke.subtle : .zero,
            opacity: state.isDisabled ? DSOpacity.disabled : 1.0,
            scale: scale,
            shadowColor: .clear,
            shadowRadius: .zero,
            shadowYOffset: .zero
        )
    }

    private static func resolveCircleFilled(
        theme: ThemePalette,
        tone: DSTone,
        isActive: Bool,
        scale: CGFloat
    ) -> DSButtonResolvedTokens {
        let accent = theme.toneColor(for: tone)
        let foreground = isActive ? theme.textOnAccent : theme.textMuted
        return DSButtonResolvedTokens(
            foreground: foreground,
            iconForeground: foreground,
            background: isActive ? accent : theme.surfaceElevated,
            border: isActive ? theme.textOnAccent.opacity(DSCircleButtonTokens.highlightBorderOpacity) : theme
                .borderSubtle,
            borderWidth: DSStroke.subtle,
            opacity: 1.0,
            scale: scale,
            shadowColor: isActive ? accent.opacity(DSCircleButtonTokens.shadowOpacity) : .clear,
            shadowRadius: isActive ? DSCircleButtonTokens.shadowRadius : .zero,
            shadowYOffset: isActive ? DSCircleButtonTokens.shadowYOffset : .zero
        )
    }

    private static func resolveForeground(
        _ context: ResolveContext,
        activeNeutralColor: Color
    ) -> Color {
        if context.tone == .neutral {
            if context.isActive {
                return activeNeutralColor
            }
            return context.isInteractiveHovered ? context.theme.textPrimary : context.theme.textSecondary
        }
        let base = context.theme.toneColor(for: context.tone)
        return (context.isActive || context.isInteractiveHovered) ? base : base.opacity(DSOpacity.inactiveIcon)
    }

    private static func resolveBackground(_ context: ResolveContext) -> Color {
        guard context.presentation == .pill else {
            return .clear
        }
        if context.tone == .neutral {
            return (context.isActive || context.isInteractiveHovered)
                ? context.theme.surfaceHover
                : context.theme.surfaceElevated
        }
        if context.isActive {
            return context.theme.toneColor(for: context.tone).opacity(DSOpacity.tintHover)
        }
        return context.isInteractiveHovered
            ? context.theme.subtleFillColor(for: context.tone)
            : context.theme.surfaceElevated
    }

    private static func resolveBorder(_ context: ResolveContext) -> Color {
        guard context.presentation == .pill else {
            return .clear
        }
        if context.tone == .neutral {
            return (context.isActive || context.isInteractiveHovered)
                ? context.theme.borderHover
                : context.theme.borderSubtle
        }
        return (context.isActive || context.isInteractiveHovered)
            ? context.theme.subtleBorderColor(for: context.tone)
            : context.theme.borderSubtle
    }
}
