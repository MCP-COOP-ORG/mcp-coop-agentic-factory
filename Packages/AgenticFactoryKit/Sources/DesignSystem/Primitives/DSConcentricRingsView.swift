// ABOUTME: DesignSystem/Primitives/DSConcentricRingsView.swift
// ROLE: Адаптивный примитив 2 или 3 концентрических колец прогресса в стиле Apple Health Activity Rings.
// BOUNDARIES: Чистая SwiftUI-вьюха на токенах ThemePalette, DSStroke, DSOpacity, DSTypography и DSAnimation.
// CONTEXT: Используется в карточках моделей обсерватории телеметрии и в витрине DesignSystemGalleryView.

package import SwiftUI

/// Концентрические кольца прогресса (2 контура: квота/ресурс + кэш; 3 контура: квота + контекст + кэш).
package struct DSConcentricRingsView: View {
    package enum SizeTokens {
        package static let compact: CGFloat = 44
        package static let regular: CGFloat = 54
    }

    private enum Tokens {
        static let twoRingOuterLineWidthRatio: CGFloat = 0.115
        static let twoRingInnerLineWidthRatio: CGFloat = 0.095
        static let twoRingInnerInsetRatio: CGFloat = 0.28
        static let twoRingCenterFontRatio: CGFloat = 0.22
        static let twoRingLabelMinScale: CGFloat = 0.75

        static let threeRingLineWidthRatio: CGFloat = 0.072
        static let threeRingMinLineWidth: CGFloat = 2.8
        static let threeRingMiddleInsetRatio: CGFloat = 0.20
        static let threeRingInnerInsetRatio: CGFloat = 0.40
        static let threeRingCenterFontRatio: CGFloat = 0.20
        static let threeRingLabelMinScale: CGFloat = 0.65

        static let minimumLineWidth: CGFloat = 3.5
        static let startAngleDegrees: Double = -90
        static let trackOpacityMultiplier: Double = 0.22
    }

    @Environment(\.theme) private var theme

    private let outerProgress: Double
    private let middleProgress: Double?
    private let innerProgress: Double
    private let outerTone: DSTone
    private let middleTone: DSTone
    private let innerTone: DSTone
    private let customOuterColor: Color?
    private let customMiddleColor: Color?
    private let customInnerColor: Color?
    private let centerLabel: String
    private let diameter: CGFloat

    package init(
        outerProgress: Double,
        middleProgress: Double? = nil,
        innerProgress: Double,
        outerTone: DSTone = .success,
        middleTone: DSTone = .accent,
        innerTone: DSTone = .teal,
        outerColor: Color? = nil,
        middleColor: Color? = nil,
        innerColor: Color? = nil,
        centerLabel: String,
        diameter: CGFloat = SizeTokens.regular
    ) {
        self.outerProgress = min(1.0, max(0.0, outerProgress))
        self.middleProgress = middleProgress.map { min(1.0, max(0.0, $0)) }
        self.innerProgress = min(1.0, max(0.0, innerProgress))
        self.outerTone = outerTone
        self.middleTone = middleTone
        self.innerTone = innerTone
        self.customOuterColor = outerColor
        self.customMiddleColor = middleColor
        self.customInnerColor = innerColor
        self.centerLabel = centerLabel
        self.diameter = max(SizeTokens.compact, diameter)
    }

    private var hasThreeRings: Bool {
        middleProgress != nil
    }

    private var outerLineWidth: CGFloat {
        if hasThreeRings {
            return max(Tokens.threeRingMinLineWidth, diameter * Tokens.threeRingLineWidthRatio)
        }
        return max(Tokens.minimumLineWidth, diameter * Tokens.twoRingOuterLineWidthRatio)
    }

    private var middleLineWidth: CGFloat {
        max(Tokens.threeRingMinLineWidth, diameter * Tokens.threeRingLineWidthRatio)
    }

    private var innerLineWidth: CGFloat {
        if hasThreeRings {
            return max(Tokens.threeRingMinLineWidth, diameter * Tokens.threeRingLineWidthRatio)
        }
        return max(Tokens.minimumLineWidth, diameter * Tokens.twoRingInnerLineWidthRatio)
    }

    private var middleDiameter: CGFloat {
        max(middleLineWidth * 2, diameter - diameter * Tokens.threeRingMiddleInsetRatio)
    }

    private var innerDiameter: CGFloat {
        let insetRatio = hasThreeRings ? Tokens.threeRingInnerInsetRatio : Tokens.twoRingInnerInsetRatio
        return max(innerLineWidth * 2, diameter - diameter * insetRatio)
    }

    package var body: some View {
        let outerColor = customOuterColor ?? theme.toneColor(for: outerTone)
        let middleColor = customMiddleColor ?? theme.toneColor(for: middleTone)
        let innerColor = customInnerColor ?? theme.toneColor(for: innerTone)
        let fontRatio = hasThreeRings ? Tokens.threeRingCenterFontRatio : Tokens.twoRingCenterFontRatio
        let minScale = hasThreeRings ? Tokens.threeRingLabelMinScale : Tokens.twoRingLabelMinScale

        ZStack {
            // Внешнее кольцо: узкое горлышко квот (HTTP / RPM / TPM / RPD) или контекст/доля
            ringLayer(
                progress: outerProgress,
                color: outerColor,
                lineWidth: outerLineWidth,
                ringDiameter: diameter
            )

            // Среднее кольцо (опционально): остаток контекстного окна при наличии квот
            if let middleProgress {
                ringLayer(
                    progress: middleProgress,
                    color: middleColor,
                    lineWidth: middleLineWidth,
                    ringDiameter: middleDiameter
                )
            }

            // Внутреннее кольцо: процент попадания в кэш модели
            ringLayer(
                progress: innerProgress,
                color: innerColor,
                lineWidth: innerLineWidth,
                ringDiameter: innerDiameter
            )

            Text(centerLabel)
                .font(.system(size: diameter * fontRatio, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(minScale)
        }
        .frame(width: diameter, height: diameter)
    }

    @ViewBuilder
    private func ringLayer(
        progress: Double,
        color: Color,
        lineWidth: CGFloat,
        ringDiameter: CGFloat
    ) -> some View {
        Circle()
            .stroke(
                color.opacity(Tokens.trackOpacityMultiplier),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            .frame(width: ringDiameter, height: ringDiameter)
        Circle()
            .trim(from: 0, to: progress)
            .stroke(
                color,
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            .frame(width: ringDiameter, height: ringDiameter)
            .rotationEffect(.degrees(Tokens.startAngleDegrees))
            .animation(DSAnimation.micro, value: progress)
    }
}

private struct DSConcentricRingsPreviewRow: View {
    private enum Tokens {
        static let healthyOuter = 0.78
        static let healthyInner = 0.64
        static let threeRingOuter = 0.85
        static let threeRingMiddle = 0.62
        static let threeRingInner = 0.44
        static let criticalOuter = 0.08
        static let criticalInner = 0.15
    }

    var body: some View {
        HStack(spacing: DSSpacing.md) {
            DSConcentricRingsView(
                outerProgress: Tokens.healthyOuter,
                innerProgress: Tokens.healthyInner,
                outerTone: .success,
                innerTone: .teal,
                centerLabel: "78%"
            )
            DSConcentricRingsView(
                outerProgress: Tokens.threeRingOuter,
                middleProgress: Tokens.threeRingMiddle,
                innerProgress: Tokens.threeRingInner,
                outerTone: .accent,
                middleTone: .teal,
                innerTone: .violet,
                centerLabel: "85%"
            )
            DSConcentricRingsView(
                outerProgress: Tokens.criticalOuter,
                innerProgress: Tokens.criticalInner,
                outerTone: .danger,
                innerTone: .teal,
                centerLabel: "8%"
            )
        }
        .padding(DSSpacing.lg)
    }
}

#Preview("Light") {
    DSConcentricRingsPreviewRow()
        .appAppearanceEnvironment(palette: .light, locale: Locale(identifier: "en"))
}

#Preview("WarmGraphite") {
    DSConcentricRingsPreviewRow()
        .background(ThemePalette.warmGraphite.surfaceContent)
        .appAppearanceEnvironment(palette: .warmGraphite, locale: Locale(identifier: "ru"))
}
