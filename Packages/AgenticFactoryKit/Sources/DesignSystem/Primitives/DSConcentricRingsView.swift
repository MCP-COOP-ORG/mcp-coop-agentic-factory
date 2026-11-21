// ABOUTME: DesignSystem/Primitives/DSConcentricRingsView.swift
// ROLE: Переиспользуемый примитив двух концентрических колец прогресса в стиле Apple Health Activity Rings.
// BOUNDARIES: Чистая SwiftUI-вьюха на токенах ThemePalette, DSStroke, DSOpacity, DSTypography и DSAnimation.
// CONTEXT: Используется в карточках моделей обсерватории телеметрии и в витрине DesignSystemGalleryView.

package import SwiftUI

/// Двухконтурные концентрические кольца прогресса (внешнее — ресурс/квота, внутреннее — Cache Hit %).
package struct DSConcentricRingsView: View {
    package enum SizeTokens {
        package static let compact: CGFloat = 44
        package static let regular: CGFloat = 54
        // periphery:ignore
        package static let prominent: CGFloat = 68
    }

    private enum Tokens {
        static let outerLineWidthRatio: CGFloat = 0.115
        static let innerLineWidthRatio: CGFloat = 0.095
        static let innerInsetRatio: CGFloat = 0.28
        static let minimumLineWidth: CGFloat = 3.5
        static let startAngleDegrees: Double = -90
        static let trackOpacityMultiplier: Double = 0.22
        static let centerFontRatio: CGFloat = 0.22
        static let labelMinimumScaleFactor: CGFloat = 0.75
    }

    @Environment(\.theme) private var theme

    private let outerProgress: Double
    private let innerProgress: Double
    private let outerTone: DSTone
    private let innerTone: DSTone
    private let customOuterColor: Color?
    private let customInnerColor: Color?
    private let centerLabel: String
    private let diameter: CGFloat

    package init(
        outerProgress: Double,
        innerProgress: Double,
        outerTone: DSTone = .success,
        innerTone: DSTone = .teal,
        outerColor: Color? = nil,
        innerColor: Color? = nil,
        centerLabel: String,
        diameter: CGFloat = SizeTokens.regular
    ) {
        self.outerProgress = min(1.0, max(0.0, outerProgress))
        self.innerProgress = min(1.0, max(0.0, innerProgress))
        self.outerTone = outerTone
        self.innerTone = innerTone
        self.customOuterColor = outerColor
        self.customInnerColor = innerColor
        self.centerLabel = centerLabel
        self.diameter = max(SizeTokens.compact, diameter)
    }

    private var outerLineWidth: CGFloat {
        max(Tokens.minimumLineWidth, diameter * Tokens.outerLineWidthRatio)
    }

    private var innerLineWidth: CGFloat {
        max(Tokens.minimumLineWidth, diameter * Tokens.innerLineWidthRatio)
    }

    private var innerDiameter: CGFloat {
        max(outerLineWidth * 2, diameter - diameter * Tokens.innerInsetRatio)
    }

    package var body: some View {
        let outerColor = customOuterColor ?? theme.toneColor(for: outerTone)
        let innerColor = customInnerColor ?? theme.toneColor(for: innerTone)

        ZStack {
            // Внешнее кольцо: остаток контекста или live-квоты провайдера
            Circle()
                .stroke(
                    outerColor.opacity(Tokens.trackOpacityMultiplier),
                    style: StrokeStyle(lineWidth: outerLineWidth, lineCap: .round)
                )
            Circle()
                .trim(from: 0, to: outerProgress)
                .stroke(
                    outerColor,
                    style: StrokeStyle(lineWidth: outerLineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(Tokens.startAngleDegrees))
                .animation(DSAnimation.micro, value: outerProgress)

            // Внутреннее кольцо: процент попадания в кэш модели
            Circle()
                .stroke(
                    innerColor.opacity(Tokens.trackOpacityMultiplier),
                    style: StrokeStyle(lineWidth: innerLineWidth, lineCap: .round)
                )
                .frame(width: innerDiameter, height: innerDiameter)
            Circle()
                .trim(from: 0, to: innerProgress)
                .stroke(
                    innerColor,
                    style: StrokeStyle(lineWidth: innerLineWidth, lineCap: .round)
                )
                .frame(width: innerDiameter, height: innerDiameter)
                .rotationEffect(.degrees(Tokens.startAngleDegrees))
                .animation(DSAnimation.micro, value: innerProgress)

            Text(centerLabel)
                .font(.system(size: diameter * Tokens.centerFontRatio, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(Tokens.labelMinimumScaleFactor)
        }
        .frame(width: diameter, height: diameter)
    }
}

#Preview("Light") {
    HStack(spacing: DSSpacing.md) {
        DSConcentricRingsView(
            outerProgress: 0.78,
            innerProgress: 0.64,
            outerTone: .success,
            innerTone: .teal,
            centerLabel: "78%"
        )
        DSConcentricRingsView(
            outerProgress: 0.22,
            innerProgress: 0.41,
            outerTone: .warning,
            innerTone: .teal,
            centerLabel: "22%"
        )
        DSConcentricRingsView(
            outerProgress: 0.08,
            innerProgress: 0.15,
            outerTone: .danger,
            innerTone: .teal,
            centerLabel: "8%"
        )
    }
    .padding(DSSpacing.lg)
    .appAppearanceEnvironment(palette: .light, locale: Locale(identifier: "en"))
}

#Preview("WarmGraphite") {
    HStack(spacing: DSSpacing.md) {
        DSConcentricRingsView(
            outerProgress: 0.78,
            innerProgress: 0.64,
            outerTone: .success,
            innerTone: .teal,
            centerLabel: "78%"
        )
        DSConcentricRingsView(
            outerProgress: 0.22,
            innerProgress: 0.41,
            outerTone: .warning,
            innerTone: .teal,
            centerLabel: "22%"
        )
        DSConcentricRingsView(
            outerProgress: 0.08,
            innerProgress: 0.15,
            outerTone: .danger,
            innerTone: .teal,
            centerLabel: "8%"
        )
    }
    .padding(DSSpacing.lg)
    .background(ThemePalette.warmGraphite.surfaceContent)
    .appAppearanceEnvironment(palette: .warmGraphite, locale: Locale(identifier: "ru"))
}
