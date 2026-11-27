// ABOUTME: DesignSystem/Shell/AppBackgroundPatternView.swift
// ROLE: Корневой самый нижний фоновый слой окна (аналог тега <body> в HTML) с заливкой surfaceWindow и векторным SVG-тайлом.
// BOUNDARIES: Запрещено обращение к Bundle.main — векторный паттерн загружается строго через Bundle.module.
// CONTEXT: Нижний фоновый слой главного окна в WorkbenchShell поверх активной палитры ThemePalette.

package import SwiftUI

/// Корневая подложка окна приложения (`surfaceWindow` + повторяющийся векторный SVG-паттерн активной темы).
struct AppBackgroundPatternView: View {
    private enum PatternMetrics {
        static let tileScale: CGFloat = 1.0
    }

    @Environment(\.theme) private var theme

    init() {}

    var body: some View {
        ZStack {
            theme.surfaceWindow
            Rectangle()
                .fill(
                    ImagePaint(
                        image: Image(theme.backgroundPatternAssetName, bundle: .module),
                        scale: PatternMetrics.tileScale
                    )
                )
        }
        .drawingGroup(opaque: true)
        .ignoresSafeArea()
    }
}

package extension View {
    /// Укладывает тематический фон с векторным SVG-паттерном на самый нижний слой представления (`.ignoresSafeArea()`).
    func appWindowBackground() -> some View {
        background {
            AppBackgroundPatternView()
        }
    }
}
