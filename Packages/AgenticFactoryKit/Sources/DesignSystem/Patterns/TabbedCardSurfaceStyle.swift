// ABOUTME: DesignSystem/Patterns/TabbedCardSurfaceStyle.swift
// ROLE: Конфигурация внутренней поверхности TabbedCardContainer и эллиптическая маска прозрачности поверх DSRecessedSurfaceBackground.
// BOUNDARIES: Содержит исключительно визуальную конфигурацию и маску прозрачности без бизнес-логики и CPU-генерации шума.
// CONTEXT: Используется в TabbedCardContainer и WorkbenchRootView для настройки сепии и радиального просветления слотов.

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

    /// Тёплый матовый оттенок сепии с Metal-зерном (по умолчанию).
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

/// Внутренняя утопленная подложка рабочей области карточки поверх единого `DSRecessedSurfaceBackground`.
struct TabbedCardInnerSurface: View {
    private let config: TabbedCardSurfaceConfig
    private let cornerRadius: CGFloat

    init(
        config: TabbedCardSurfaceConfig,
        cornerRadius: CGFloat
    ) {
        self.config = config
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        DSRecessedSurfaceBackground(
            cornerRadius: cornerRadius,
            hasSepiaTint: config.hasSepiaGrain
        )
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
        .drawingGroup(opaque: false)
    }
}
