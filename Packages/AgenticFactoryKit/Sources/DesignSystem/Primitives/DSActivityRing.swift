// ABOUTME: DesignSystem/Primitives/DSActivityRing.swift
// ROLE: Переиспользуемый анимированный индикатор активности с опциональным счётчиком внутри кольца.
// BOUNDARIES: Запрещены доменные модели, сетевой ввод-вывод и сырые цветовые/шрифтовые литералы.
// CONTEXT: Единый примитив живой активности для DSInfoTile, карточки [MA], сетки субагентов и когнитивных слотов.

package import SwiftUI

/// Кольцевой индикатор живой активности с опциональным счётчиком работающих процессов.
package struct DSActivityRing: View {
    package enum SizeTokens {
        package static let compact: CGFloat = 12
        package static let regular: CGFloat = 16
        // periphery:ignore
        package static let prominent: CGFloat = 20
    }

    private enum Tokens {
        static let strokeRatio: CGFloat = 0.145
        static let minimumStrokeWidth: CGFloat = 1.5
        static let trimEnd: CGFloat = 0.72
        static let fullRotationDegrees: Double = 360
        static let countFontRatio: CGFloat = 0.54
    }

    @Environment(\.theme) private var theme
    @State private var isSpinning = false

    private let isActive: Bool
    private let count: Int?
    private let tone: DSTone
    private let size: CGFloat

    package init(
        isActive: Bool,
        count: Int? = nil,
        tone: DSTone = .accent,
        size: CGFloat = SizeTokens.compact
    ) {
        self.isActive = isActive
        self.count = count
        self.tone = tone
        self.size = size
    }

    private var ringColor: Color {
        switch tone {
        case .neutral:
            theme.textSecondary
        case .accent:
            theme.accentPrimary
        default:
            theme.toneColor(for: tone)
        }
    }

    private var strokeWidth: CGFloat {
        max(Tokens.minimumStrokeWidth, size * Tokens.strokeRatio)
    }

    package var body: some View {
        ZStack {
            if isActive {
                Circle()
                    .trim(from: 0, to: Tokens.trimEnd)
                    .stroke(
                        ringColor,
                        style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(isSpinning ? Tokens.fullRotationDegrees : 0))
                    .animation(isSpinning ? DSAnimation.orbitSpin : .default, value: isSpinning)
            } else if let count, count > 0 {
                Circle()
                    .stroke(ringColor.opacity(DSOpacity.borderTint), lineWidth: strokeWidth)
            }

            if let count, count > 0 {
                Text(verbatim: "\(count)")
                    .font(.system(size: size * Tokens.countFontRatio, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isActive ? ringColor : theme.textSecondary)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            if isActive {
                isSpinning = true
            }
        }
        .onChange(of: isActive) { _, active in
            isSpinning = active
        }
    }
}
