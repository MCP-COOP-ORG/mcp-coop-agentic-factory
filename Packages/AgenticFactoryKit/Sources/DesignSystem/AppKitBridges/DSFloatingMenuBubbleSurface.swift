// ABOUTME: DesignSystem/AppKitBridges/DSFloatingMenuBubbleSurface.swift
// ROLE: Органическая форма пузыря с плавным хвостиком Безье и Liquid Glass поверхностью для всплывающих меню.
// BOUNDARIES: Чистый SwiftUI без AppKit и бизнес-моделей; использует только ThemePalette, LanguageManager и шкалы DesignSystem.
// CONTEXT: Визуальная оболочка для DSFloatingMenuPanelBridge (DesignSystem/AppKitBridges).

package import SwiftUI

nonisolated enum FloatingMenuPanelTokens {
    static let defaultPrimaryWidth: CGFloat = 310
    static let defaultSubmenuWidth: CGFloat = 360
    static let anchorGapY: CGFloat = 10
    static let submenuGapX: CGFloat = DSSpacing.sm
    static let screenMargin: CGFloat = DSSpacing.md
    static let cornerRadius: CGFloat = 16
    static let borderAlpha: CGFloat = 0.20
    static let darkGlassTintOpacity: Double = 0.74
    static let lightGlassTintOpacity: Double = 0.84
    static let hitTestBackdropOpacity: Double = 0.01
    static let minPanelHeight: CGFloat = 48
    static let appearDuration: TimeInterval = 0.14
    static let morphDuration: TimeInterval = 0.14
    static let dismissDuration: TimeInterval = 0.09
    static let tailWidth: CGFloat = 18
    static let tailHeight: CGFloat = 8
    static let tailLeadingInset: CGFloat = 24
    static let tailCurveControlRatio: CGFloat = 0.35
    static let tailTipCurveRatio: CGFloat = 0.14
    static let halfFactor: CGFloat = DSControlMetrics.unitCenterFraction
    static let arcTopDegrees: Double = -90
    static let arcRightDegrees: Double = 0
    static let arcBottomDegrees: Double = 90
    static let arcLeftDegrees: Double = 180
    static let arcTopEndDegrees: Double = 270
}

/// Органическая форма пузыря Liquid Glass с плавно скруглённым нижним хвостиком-указателем в стиле macOS 26.
struct FloatingMenuBubbleShape: Shape {
    let cornerRadius: CGFloat
    let tailWidth: CGFloat
    let tailHeight: CGFloat
    let tailLeadingInset: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        let body = CGRect(
            x: rect.minX,
            y: rect.minY,
            width: rect.width,
            height: max(rect.height - tailHeight, cornerRadius * 2)
        )
        let r = min(cornerRadius, body.width / 2, body.height / 2)
        let halfTail = tailWidth / 2
        let tailMidX = min(
            max(body.minX + tailLeadingInset + halfTail, body.minX + r + halfTail),
            body.maxX - r - halfTail
        )

        var path = Path()
        path.move(to: CGPoint(x: body.minX + r, y: body.minY))
        path.addLine(to: CGPoint(x: body.maxX - r, y: body.minY))
        path.addArc(
            center: CGPoint(x: body.maxX - r, y: body.minY + r),
            radius: r,
            startAngle: .degrees(FloatingMenuPanelTokens.arcTopDegrees),
            endAngle: .degrees(FloatingMenuPanelTokens.arcRightDegrees),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: body.maxX, y: body.maxY - r))
        path.addArc(
            center: CGPoint(x: body.maxX - r, y: body.maxY - r),
            radius: r,
            startAngle: .degrees(FloatingMenuPanelTokens.arcRightDegrees),
            endAngle: .degrees(FloatingMenuPanelTokens.arcBottomDegrees),
            clockwise: false
        )
        appendBottomTail(to: &path, bodyMaxY: body.maxY, tailMidX: tailMidX, halfTail: halfTail)
        path.addLine(to: CGPoint(x: body.minX + r, y: body.maxY))
        path.addArc(
            center: CGPoint(x: body.minX + r, y: body.maxY - r),
            radius: r,
            startAngle: .degrees(FloatingMenuPanelTokens.arcBottomDegrees),
            endAngle: .degrees(FloatingMenuPanelTokens.arcLeftDegrees),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: body.minX, y: body.minY + r))
        path.addArc(
            center: CGPoint(x: body.minX + r, y: body.minY + r),
            radius: r,
            startAngle: .degrees(FloatingMenuPanelTokens.arcLeftDegrees),
            endAngle: .degrees(FloatingMenuPanelTokens.arcTopEndDegrees),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }

    private nonisolated func appendBottomTail(
        to path: inout Path,
        bodyMaxY: CGFloat,
        tailMidX: CGFloat,
        halfTail: CGFloat
    ) {
        guard tailHeight > 0 else { return }
        let baseCurveOffset = tailWidth * FloatingMenuPanelTokens.tailCurveControlRatio
        let tipCurveOffset = tailWidth * FloatingMenuPanelTokens.tailTipCurveRatio
        path.addLine(to: CGPoint(x: tailMidX + halfTail, y: bodyMaxY))
        path.addCurve(
            to: CGPoint(x: tailMidX, y: bodyMaxY + tailHeight),
            control1: CGPoint(x: tailMidX + baseCurveOffset, y: bodyMaxY),
            control2: CGPoint(x: tailMidX + tipCurveOffset, y: bodyMaxY + tailHeight)
        )
        path.addCurve(
            to: CGPoint(x: tailMidX - halfTail, y: bodyMaxY),
            control1: CGPoint(x: tailMidX - tipCurveOffset, y: bodyMaxY + tailHeight),
            control2: CGPoint(x: tailMidX - baseCurveOffset, y: bodyMaxY)
        )
    }
}

struct FloatingMenuPanelSurface<Content: View>: View {
    let width: CGFloat
    let showsBottomTail: Bool
    let theme: ThemePalette
    let locale: Locale
    let languageManager: LanguageManager
    let content: Content

    var body: some View {
        let tailHeight = showsBottomTail ? FloatingMenuPanelTokens.tailHeight : 0
        let shape = FloatingMenuBubbleShape(
            cornerRadius: FloatingMenuPanelTokens.cornerRadius,
            tailWidth: FloatingMenuPanelTokens.tailWidth,
            tailHeight: tailHeight,
            tailLeadingInset: FloatingMenuPanelTokens.tailLeadingInset
        )
        let tintOpacity = theme.colorScheme == .dark
            ? FloatingMenuPanelTokens.darkGlassTintOpacity
            : FloatingMenuPanelTokens.lightGlassTintOpacity

        content
            .frame(width: width, alignment: .topLeading)
            .padding(.bottom, tailHeight)
            .background(shape.fill(theme.surfaceContent.opacity(FloatingMenuPanelTokens.hitTestBackdropOpacity)))
            .contentShape(shape)
            .glassEffect(.regular.tint(theme.surfaceContent.opacity(tintOpacity)), in: shape)
            .overlay(shape.stroke(
                theme.borderHover.opacity(FloatingMenuPanelTokens.borderAlpha),
                lineWidth: DSStroke.subtle
            ))
            .appAppearanceEnvironment(palette: theme, locale: locale)
            .environment(languageManager)
    }
}

/// Переиспользуемая оболочка тултипа Liquid Glass с центрированным нижним хвостиком Безье (как у нативных поповеров
/// macOS 26).
package struct DSBubbleTooltipSurface<Content: View>: View {
    @Environment(\.theme) private var theme

    private let width: CGFloat
    private let content: Content

    package init(width: CGFloat, @ViewBuilder content: () -> Content) {
        self.width = width
        self.content = content()
    }

    package var body: some View {
        let tailHeight = FloatingMenuPanelTokens.tailHeight
        let centeredTailInset = max(0, (width - FloatingMenuPanelTokens.tailWidth) * FloatingMenuPanelTokens.halfFactor)
        let shape = FloatingMenuBubbleShape(
            cornerRadius: FloatingMenuPanelTokens.cornerRadius,
            tailWidth: FloatingMenuPanelTokens.tailWidth,
            tailHeight: tailHeight,
            tailLeadingInset: centeredTailInset
        )
        let tintOpacity = theme.colorScheme == .dark
            ? FloatingMenuPanelTokens.darkGlassTintOpacity
            : FloatingMenuPanelTokens.lightGlassTintOpacity

        content
            .padding(DSSpacing.md)
            .frame(width: width, alignment: .leading)
            .padding(.bottom, tailHeight)
            .background(shape.fill(theme.surfaceContent.opacity(FloatingMenuPanelTokens.hitTestBackdropOpacity)))
            .glassEffect(.regular.tint(theme.surfaceContent.opacity(tintOpacity)), in: shape)
            .overlay(shape.stroke(
                theme.borderHover.opacity(FloatingMenuPanelTokens.borderAlpha),
                lineWidth: DSStroke.subtle
            ))
    }
}
