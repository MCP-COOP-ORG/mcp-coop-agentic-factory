// ABOUTME: DesignSystemTests/DSButtonStyleResolverTests.swift
// ROLE: Модульные тесты Swift Testing для резолвера DSButtonTokenResolver (Bare vs Pill x DSTone) и состояний.
// BOUNDARIES: Тестирует исключительно чистые модели и резолвер DesignSystem без запуска UI-рендера.
// CONTEXT: Верификация единой стратегии DSButtonStyle по всем тонам DSTone в темах Light и WarmGraphite.

@testable import DesignSystem
import SwiftUI
import Testing

@Suite("DSButtonTokenResolver Bare & Pill Matrix")
struct DSButtonStyleResolverTests {
    @Test
    func `All DSTone x presentation pairs resolve deterministically in idle state across themes`() {
        let idle = DSButtonInteractionState()

        for theme in [ThemePalette.light, ThemePalette.warmGraphite] {
            for presentation in DSButtonPresentation.allCases {
                for tone in DSTone.allCases {
                    let config = DSButtonConfiguration(presentation: presentation, tone: tone)
                    let first = DSButtonTokenResolver.resolve(theme: theme, configuration: config, state: idle)
                    let second = DSButtonTokenResolver.resolve(theme: theme, configuration: config, state: idle)

                    #expect(first == second)
                    #expect(first.opacity == 1.0)
                    #expect(first.scale == 1.0)
                    if presentation == .bare {
                        #expect(first.background == .clear)
                        #expect(first.border == .clear)
                        #expect(first.borderWidth == 0)
                    } else {
                        #expect(first.background == theme.surfaceElevated)
                        #expect(first.border == theme.borderSubtle)
                        #expect(first.borderWidth == DSStroke.subtle)
                    }
                }
            }
        }
    }

    @Test
    func `Hover, pressed, active, and disabled states resolve uniformly across Bare and Pill`() {
        for theme in [ThemePalette.light, ThemePalette.warmGraphite] {
            let bareAccent = DSButtonConfiguration.bare(tone: .accent)
            let pillNeutral = DSButtonConfiguration.pill(tone: .neutral)

            let hoveredBare = DSButtonTokenResolver.resolve(
                theme: theme,
                configuration: bareAccent,
                state: DSButtonInteractionState(isHovered: true)
            )
            #expect(hoveredBare.foreground == theme.accentPrimary)
            #expect(hoveredBare.background == .clear)

            let pressedPill = DSButtonTokenResolver.resolve(
                theme: theme,
                configuration: pillNeutral,
                state: DSButtonInteractionState(isPressed: true)
            )
            #expect(pressedPill.scale == DSControlMetrics.pressedScale)

            let activePill = DSButtonTokenResolver.resolve(
                theme: theme,
                configuration: pillNeutral,
                state: DSButtonInteractionState(isActive: true)
            )
            #expect(activePill.iconForeground == theme.tabActiveIcon)
            #expect(activePill.foreground == theme.textPrimary)
            #expect(activePill.background == theme.surfaceHover)
            #expect(activePill.border == theme.borderHover)

            let disabledPill = DSButtonTokenResolver.resolve(
                theme: theme,
                configuration: pillNeutral,
                state: DSButtonInteractionState(isHovered: true, isPressed: true, isDisabled: true)
            )
            #expect(disabledPill.opacity == DSOpacity.disabled)
            #expect(disabledPill.scale == 1.0)
            #expect(disabledPill.background == theme.surfaceElevated)
        }
    }

    @Test
    func `Preset factories and DSButtonSize preserve tone, size, and behavior`() {
        let behavior = DSButtonBehavior(isActive: true, tooltip: "Close")

        #expect(DSButtonSize.s.pointSize == DSControlMetrics.buttonSizeS)
        #expect(DSButtonSize.m.pointSize == DSControlMetrics.buttonSizeM)
        #expect(DSButtonSize.l.pointSize == DSControlMetrics.buttonSizeL)
        #expect(DSButtonConfiguration().size == .l)

        let bare = DSButtonConfiguration.bare(tone: .danger, size: .s, behavior: behavior)
        #expect(bare.presentation == .bare)
        #expect(bare.tone == .danger)
        #expect(bare.size == .s)
        #expect(bare.behavior == behavior)

        let pill = DSButtonConfiguration.pill(tone: .teal, size: .m, behavior: behavior)
        #expect(pill.presentation == .pill)
        #expect(pill.tone == .teal)
        #expect(pill.size == .m)
        #expect(pill.behavior == behavior)

        let circle = DSButtonConfiguration.circleFilled(tone: .accent, size: .m, behavior: behavior)
        #expect(circle.presentation == .circleFilled)
        #expect(circle.tone == .accent)
        #expect(circle.size == .m)
        #expect(circle.behavior == behavior)

        let activeCircle = DSButtonTokenResolver.resolve(
            theme: .warmGraphite,
            configuration: circle,
            state: DSButtonInteractionState(isActive: true)
        )
        #expect(activeCircle.iconForeground == ThemePalette.warmGraphite.textOnAccent)
        #expect(activeCircle.background == ThemePalette.warmGraphite.accentPrimary)
        #expect(activeCircle.shadowRadius > 0)

        let disabledCircle = DSButtonTokenResolver.resolve(
            theme: .warmGraphite,
            configuration: circle,
            state: DSButtonInteractionState(isActive: false, isDisabled: true)
        )
        #expect(disabledCircle.iconForeground == ThemePalette.warmGraphite.textMuted)
        #expect(disabledCircle.background == ThemePalette.warmGraphite.surfaceElevated)
        #expect(disabledCircle.shadowRadius == 0)
    }
}
