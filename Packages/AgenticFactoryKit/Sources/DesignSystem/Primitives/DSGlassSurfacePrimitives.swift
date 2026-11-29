// ABOUTME: DesignSystem/Primitives/DSGlassSurfacePrimitives.swift
// ROLE: Единые Liquid Glass и утопленные Metal-поверхности (.dsLiquidGlassSurface, DSRecessedSurfaceBackground, .dsRecessedSurface).
// BOUNDARIES: Чистые презентационные примитивы DesignSystem поверх ThemePalette и DesignSystemScaleTokens без доменных зависимостей.
// CONTEXT: Единый источник правды для стеклянных рамок (шапка, модалки, карточки) и утопленных рабочих областей с fineGrainNoise.

package import SwiftUI

private struct DSLiquidGlassSurfaceModifier<SurfaceShape: Shape>: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let shape: SurfaceShape
    let tintOpacity: Double
    let hasMatteBacking: Bool
    let showsRimStroke: Bool
    let containerSpacing: CGFloat

    func body(content: Content) -> some View {
        content
            .background {
                if reduceTransparency {
                    shape.fill(theme.surfaceElevated)
                        .allowsHitTesting(false)
                } else {
                    GlassEffectContainer(spacing: containerSpacing) {
                        ZStack {
                            if hasMatteBacking {
                                shape.fill(.regularMaterial)
                            }
                            Color.clear
                                .glassEffect(
                                    .regular.tint(theme.surfaceContent.opacity(tintOpacity)),
                                    in: shape
                                )
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .overlay {
                if showsRimStroke {
                    shape.stroke(
                        theme.borderHover.opacity(DSOpacity.borderTint),
                        lineWidth: DSStroke.subtle
                    )
                    .allowsHitTesting(false)
                }
            }
    }
}

/// Утопленная внутренняя поверхность с внутренней тенью, Metal-шейдером `fineGrainNoise` и опциональной сепией.
struct DSRecessedSurfaceBackground: View {
    private enum Tokens {
        static let innerShadowRadius: CGFloat = 3
        static let innerShadowY: CGFloat = 1
        static let innerShadowOpacity: Double = 0.45
        static let grainIntensity: Float = 0.025
        static let sepiaTintHex: UInt32 = 0xD4B88C
        static let sepiaTintOpacity: Double = 0.035
    }

    @Environment(\.theme) private var theme

    private let cornerRadius: CGFloat
    private let hasSepiaTint: Bool

    init(
        cornerRadius: CGFloat = DSRadius.sm,
        hasSepiaTint: Bool = false
    ) {
        self.cornerRadius = cornerRadius
        self.hasSepiaTint = hasSepiaTint
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            shape
                .fill(
                    theme.surfaceContent.shadow(
                        .inner(
                            color: theme.cardShadowColor.opacity(Tokens.innerShadowOpacity),
                            radius: Tokens.innerShadowRadius,
                            x: .zero,
                            y: Tokens.innerShadowY
                        )
                    )
                )
                .colorEffect(
                    ShaderLibrary.bundle(.module).fineGrainNoise(
                        .float(Tokens.grainIntensity)
                    )
                )

            if hasSepiaTint {
                Color(hex: Tokens.sepiaTintHex)
                    .opacity(Tokens.sepiaTintOpacity)
                    .allowsHitTesting(false)
            }
        }
        .clipShape(shape)
    }
}

package extension View {
    /// Оборачивает представление в единую Liquid Glass подложку (`GlassEffectContainer` + `.regular.tint`,
    /// с непрозрачным фолбэком при `accessibilityReduceTransparency` и опциональной контурной окаёмкой).
    func dsLiquidGlassSurface(
        in shape: some Shape,
        tintOpacity: Double = DSOpacity.glassTint,
        hasMatteBacking: Bool = false,
        showsRimStroke: Bool = false,
        containerSpacing: CGFloat = DSSpacing.md
    ) -> some View {
        modifier(
            DSLiquidGlassSurfaceModifier(
                shape: shape,
                tintOpacity: tintOpacity,
                hasMatteBacking: hasMatteBacking,
                showsRimStroke: showsRimStroke,
                containerSpacing: containerSpacing
            )
        )
    }

    /// Применяет единую утопленную подложку с внутренней тенью, Metal-зерном и опциональным сепия-оттенком.
    func dsRecessedSurface(
        cornerRadius: CGFloat = DSRadius.sm,
        hasSepiaTint: Bool = false
    ) -> some View {
        background(
            DSRecessedSurfaceBackground(
                cornerRadius: cornerRadius,
                hasSepiaTint: hasSepiaTint
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
