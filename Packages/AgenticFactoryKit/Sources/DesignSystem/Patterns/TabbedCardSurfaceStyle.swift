// ABOUTME: DesignSystem/Patterns/TabbedCardSurfaceStyle.swift
// ROLE: Конфигурация внутренней поверхности карточек TabbedCardContainer, радиальная маска и процедурная текстура сепии.
// BOUNDARIES: Содержит исключительно визуальные токены, маску прозрачности и генерацию тайла шума в памяти.
// CONTEXT: Используется в TabbedCardContainer и WorkbenchRootView для настройки фактуры и прозрачности слотов.

package import SwiftUI

/// Конфигурация внутренней поверхности и прозрачности рабочей области `TabbedCardContainer`.
package nonisolated struct TabbedCardSurfaceConfig: Sendable, Equatable {
    private enum PresetTokens {
        static let opaqueOpacity: Double = 1.0
        static let radialCenterOpacity: Double = 0.70
        static let radialEdgeOpacity: Double = 0.90
    }

    package let hasSepiaGrain: Bool
    package let centerOpacity: Double
    package let edgeOpacity: Double

    package var hasRadialFade: Bool {
        centerOpacity < edgeOpacity
    }

    package init(
        hasSepiaGrain: Bool = true,
        centerOpacity: Double = PresetTokens.opaqueOpacity,
        edgeOpacity: Double = PresetTokens.opaqueOpacity
    ) {
        self.hasSepiaGrain = hasSepiaGrain
        self.centerOpacity = centerOpacity
        self.edgeOpacity = edgeOpacity
    }

    /// Тёплый матовый оттенок сепии с минимальной бумажной текстурой (по умолчанию).
    package static let sepia = TabbedCardSurfaceConfig(
        hasSepiaGrain: true,
        centerOpacity: PresetTokens.opaqueOpacity,
        edgeOpacity: PresetTokens.opaqueOpacity
    )

    /// Сепия с радиальным просветлением от центра к краям (проявляет фоновую сетку в центре).
    package static let sepiaRadial = TabbedCardSurfaceConfig(
        hasSepiaGrain: true,
        centerOpacity: PresetTokens.radialCenterOpacity,
        edgeOpacity: PresetTokens.radialEdgeOpacity
    )

    /// Чистая поверхность `theme.surfaceContent` без текстуры и радиальной прозрачности.
    // periphery:ignore
    package static let plain = TabbedCardSurfaceConfig(
        hasSepiaGrain: false,
        centerOpacity: PresetTokens.opaqueOpacity,
        edgeOpacity: PresetTokens.opaqueOpacity
    )
}

/// Переиспользуемая эллиптическая маска прозрачности от центра к краям блока.
struct TabbedCardRadialFadeMask: View {
    private enum MaskTokens {
        static let maskColorHex: UInt32 = 0xFFFFFF
        static let startFraction: CGFloat = 0.12
        static let endFraction: CGFloat = 0.85
        static let midLocation: CGFloat = 0.5
        static let endLocation: CGFloat = 1.0
        static let midBlendFactor: Double = 0.35
    }

    private let centerOpacity: Double
    private let edgeOpacity: Double

    init(centerOpacity: Double, edgeOpacity: Double) {
        self.centerOpacity = centerOpacity
        self.edgeOpacity = edgeOpacity
    }

    var body: some View {
        let midOpacity = centerOpacity + (edgeOpacity - centerOpacity) * MaskTokens.midBlendFactor
        EllipticalGradient(
            stops: [
                .init(
                    color: Color(hex: MaskTokens.maskColorHex, opacity: centerOpacity),
                    location: .zero
                ),
                .init(
                    color: Color(hex: MaskTokens.maskColorHex, opacity: midOpacity),
                    location: MaskTokens.midLocation
                ),
                .init(
                    color: Color(hex: MaskTokens.maskColorHex, opacity: edgeOpacity),
                    location: MaskTokens.endLocation
                )
            ],
            center: .center,
            startRadiusFraction: MaskTokens.startFraction,
            endRadiusFraction: MaskTokens.endFraction
        )
    }
}

/// Переиспользуемый слой сепия-оттенка и процедурного бумажного зерна (DRY для карточек и неактивных вкладок).
struct SepiaGrainLayer: View {
    private enum GrainTokens {
        static let grainTileScale: CGFloat = 0.5
        static let tileSize: Int = 128
        static let bitsPerComponent: Int = 8
        static let bytesPerPixel: Int = 1
        static let baseLuminance: UInt8 = 128
        static let grainAmplitude: UInt64 = 72
        static let halfAmplitude: Int = 36
        static let prngSeed: UInt64 = 0x9E37_79B9_7F4A_7C15
        static let shiftA: UInt64 = 13
        static let shiftB: UInt64 = 7
        static let shiftC: UInt64 = 17
        static let unitDisplayScale: CGFloat = 1
    }

    private static let cachedGrainImage: Image = makeGrainImage()

    private let tintHex: UInt32
    private let tintOpacity: Double
    private let grainOpacity: Double

    init(tintHex: UInt32, tintOpacity: Double, grainOpacity: Double) {
        self.tintHex = tintHex
        self.tintOpacity = tintOpacity
        self.grainOpacity = grainOpacity
    }

    var body: some View {
        ZStack {
            Color(hex: tintHex)
                .opacity(tintOpacity)

            Rectangle()
                .fill(
                    ImagePaint(
                        image: Self.cachedGrainImage,
                        scale: GrainTokens.grainTileScale
                    )
                )
                .blendMode(.softLight)
                .opacity(grainOpacity)
        }
        .allowsHitTesting(false)
    }

    private static func makeGrainImage() -> Image {
        let size = GrainTokens.tileSize
        let count = size * size
        var pixels = [UInt8](repeating: GrainTokens.baseLuminance, count: count)
        var state = GrainTokens.prngSeed

        for index in pixels.indices {
            state ^= state << GrainTokens.shiftA
            state ^= state >> GrainTokens.shiftB
            state ^= state << GrainTokens.shiftC
            let delta = Int(state % GrainTokens.grainAmplitude) - GrainTokens.halfAmplitude
            let value = Int(GrainTokens.baseLuminance) + delta
            pixels[index] = UInt8(clamping: value)
        }

        let data = Data(pixels)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        // Параметр decode передаётся как nil; буфер пикселей и CGDataProvider полностью владеют данными в текущем
        // скоупе.
        guard
            let provider = CGDataProvider(data: data as CFData),
            let cgImage = unsafe CGImage(
                width: size,
                height: size,
                bitsPerComponent: GrainTokens.bitsPerComponent,
                bitsPerPixel: GrainTokens.bitsPerComponent,
                bytesPerRow: size * GrainTokens.bytesPerPixel,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        else {
            return Image(size: CGSize(width: size, height: size)) { _ in }
        }

        return Image(
            decorative: cgImage,
            scale: GrainTokens.unitDisplayScale,
            orientation: .up
        )
    }
}

private enum InactiveTabTokens {
    static let baseFillOpacity: Double = 0.72
    static let whiteSepiaTintHex: UInt32 = 0xF2EDE4
    static let whiteSepiaTintOpacity: Double = 0.08
    static let grainOpacity: Double = 0.10
    static let borderOpacity: Double = 0.72
}

/// Полупрозрачная «белая сепия» с зерном и мягким контуром для неактивных вкладок `TabbedCardContainer`.
struct InactiveTabStyledShape<TabShape: Shape>: View {
    @Environment(\.theme) private var theme

    private let shape: TabShape
    private let borderWidth: CGFloat

    init(shape: TabShape, borderWidth: CGFloat) {
        self.shape = shape
        self.borderWidth = borderWidth
    }

    var body: some View {
        ZStack {
            shape.fill(theme.surfaceContent.opacity(InactiveTabTokens.baseFillOpacity))
            SepiaGrainLayer(
                tintHex: InactiveTabTokens.whiteSepiaTintHex,
                tintOpacity: InactiveTabTokens.whiteSepiaTintOpacity,
                grainOpacity: InactiveTabTokens.grainOpacity
            )
        }
        .clipShape(shape)
        .overlay(
            shape.stroke(
                theme.borderStrong.opacity(InactiveTabTokens.borderOpacity),
                style: StrokeStyle(
                    lineWidth: borderWidth,
                    lineCap: .round,
                    lineJoin: .round
                )
            )
        )
    }
}

/// Внутренняя подложка рабочей области карточки с опциональной сепией, зерном и радиальной прозрачностью.
struct TabbedCardInnerSurface: View {
    private enum SurfaceTokens {
        static let sepiaTintHex: UInt32 = 0xD4B88C
        static let sepiaTintOpacity: Double = 0.035
        static let grainOpacity: Double = 0.08
    }

    @Environment(\.theme) private var theme

    private let config: TabbedCardSurfaceConfig
    private let cornerRadius: CGFloat
    private let innerShadowRadius: CGFloat
    private let innerShadowOpacity: Double
    private let innerShadowOffsetY: CGFloat

    init(
        config: TabbedCardSurfaceConfig,
        cornerRadius: CGFloat,
        innerShadowRadius: CGFloat,
        innerShadowOpacity: Double,
        innerShadowOffsetY: CGFloat
    ) {
        self.config = config
        self.cornerRadius = cornerRadius
        self.innerShadowRadius = innerShadowRadius
        self.innerShadowOpacity = innerShadowOpacity
        self.innerShadowOffsetY = innerShadowOffsetY
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            shape.fill(
                theme.surfaceContent.shadow(
                    .inner(
                        color: theme.cardShadowColor.opacity(innerShadowOpacity),
                        radius: innerShadowRadius,
                        x: .zero,
                        y: innerShadowOffsetY
                    )
                )
            )

            if config.hasSepiaGrain {
                SepiaGrainLayer(
                    tintHex: SurfaceTokens.sepiaTintHex,
                    tintOpacity: SurfaceTokens.sepiaTintOpacity,
                    grainOpacity: SurfaceTokens.grainOpacity
                )
            }
        }
        .clipShape(shape)
        .mask {
            if config.hasRadialFade {
                TabbedCardRadialFadeMask(
                    centerOpacity: config.centerOpacity,
                    edgeOpacity: config.edgeOpacity
                )
            } else {
                shape
            }
        }
    }
}

/// Вырезает скруглённый прямоугольник внутренней области из базовой формы для заполнения по правилу even-odd.
struct EvenOddCutoutShape<Base: Shape>: Shape {
    private let base: Base
    private let cutoutRect: CGRect?
    private let cutoutCornerRadius: CGFloat

    init(base: Base, cutoutRect: CGRect?, cutoutCornerRadius: CGFloat) {
        self.base = base
        self.cutoutRect = cutoutRect
        self.cutoutCornerRadius = cutoutCornerRadius
    }

    nonisolated func path(in rect: CGRect) -> Path {
        var path = base.path(in: rect)
        if let cutoutRect, cutoutRect.width > .zero, cutoutRect.height > .zero {
            path.addRoundedRect(
                in: cutoutRect,
                cornerSize: CGSize(width: cutoutCornerRadius, height: cutoutCornerRadius),
                style: .continuous
            )
        }
        return path
    }
}
