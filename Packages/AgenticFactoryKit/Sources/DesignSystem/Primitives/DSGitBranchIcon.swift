// ABOUTME: DesignSystem/Primitives/DSGitBranchIcon.swift
// ROLE: Векторная иконка git-ветки (ствол с тремя полыми узлами и ответвлением) и универсальный источник иконок DSIconSource.
// BOUNDARIES: Чистая SwiftUI-графика DesignSystem без бизнес-логики и импортов Feature*.
// CONTEXT: Модуль DesignSystem (Primitives) пакета AgenticFactoryKit.

package import SwiftUI

/// Универсальный источник иконки для кнопок шапки и строк поповера.
package enum DSIconSource: Equatable, Sendable {
    case symbol(String)
    case gitBranch
}

/// Отрисовывает иконку из `DSIconSource` с единым размером и поддержкой `foregroundStyle`.
package struct DSIconView: View {
    private let source: DSIconSource
    private let size: CGFloat
    private let weight: Font.Weight

    package init(
        source: DSIconSource,
        size: CGFloat,
        weight: Font.Weight = .medium
    ) {
        self.source = source
        self.size = size
        self.weight = weight
    }

    package var body: some View {
        switch source {
        case let .symbol(name):
            Image(systemName: name)
                .font(.system(size: size, weight: weight))
        case .gitBranch:
            DSGitBranchIcon()
                .frame(width: size, height: size)
        }
    }
}

/// Векторная иконка Git-ветки (вертикальный ствол с тремя полыми кружками-узлами и изогнутым ответвлением
/// вправо-вверх).
package struct DSGitBranchIcon: View {
    private enum GeometryTokens {
        static let nodeRadiusRatio: CGFloat = 0.128
        static let leftXRatio: CGFloat = 0.30
        static let rightXRatio: CGFloat = 0.72
        static let topYRatio: CGFloat = 0.22
        static let bottomYRatio: CGFloat = 0.78
        static let branchStartYRatio: CGFloat = 0.60
        static let strokeWidthRatio: CGFloat = 0.105
        static let curveControlYOffsetRatio: CGFloat = 0.16
        static let centerDivisorRatio: CGFloat = 0.5
        static let minimumStrokeWidth: CGFloat = 1.1
        static let diameterMultiplier: CGFloat = 2
    }

    package init() {}

    package var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let originX = (size.width - side) * GeometryTokens.centerDivisorRatio
            let originY = (size.height - side) * GeometryTokens.centerDivisorRatio
            let lineWidth = max(GeometryTokens.minimumStrokeWidth, side * GeometryTokens.strokeWidthRatio)
            let radius = side * GeometryTokens.nodeRadiusRatio

            let topLeft = CGPoint(
                x: originX + side * GeometryTokens.leftXRatio,
                y: originY + side * GeometryTokens.topYRatio
            )
            let bottomLeft = CGPoint(
                x: originX + side * GeometryTokens.leftXRatio,
                y: originY + side * GeometryTokens.bottomYRatio
            )
            let topRight = CGPoint(
                x: originX + side * GeometryTokens.rightXRatio,
                y: originY + side * GeometryTokens.topYRatio
            )
            let branchStart = CGPoint(
                x: topLeft.x,
                y: originY + side * GeometryTokens.branchStartYRatio
            )

            var lines = Path()
            lines.move(to: CGPoint(x: topLeft.x, y: topLeft.y + radius))
            lines.addLine(to: CGPoint(x: bottomLeft.x, y: bottomLeft.y - radius))

            lines.move(to: branchStart)
            lines.addCurve(
                to: CGPoint(x: topRight.x, y: topRight.y + radius),
                control1: CGPoint(x: topLeft.x, y: branchStart.y - side * GeometryTokens.curveControlYOffsetRatio),
                control2: CGPoint(
                    x: topRight.x,
                    y: topRight.y + radius + side * GeometryTokens.curveControlYOffsetRatio
                )
            )

            let strokeStyle = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            context.stroke(lines, with: .foreground, style: strokeStyle)

            for center in [topLeft, bottomLeft, topRight] {
                let rect = CGRect(
                    x: center.x - radius,
                    y: center.y - radius,
                    width: radius * GeometryTokens.diameterMultiplier,
                    height: radius * GeometryTokens.diameterMultiplier
                )
                context.stroke(Path(ellipseIn: rect), with: .foreground, style: strokeStyle)
            }
        }
    }
}
