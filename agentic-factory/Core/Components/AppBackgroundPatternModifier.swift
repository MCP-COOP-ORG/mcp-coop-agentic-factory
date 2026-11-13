//
//  AppBackgroundPatternModifier.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальный тайловый фон приложения (Repeat pattern)
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Нативное представление тайлового паттерна (все стили, цвета и прозрачности задаются внутри SVG)
public struct AppBackgroundPatternView: View {
    public init() {}

    public var body: some View {
        Rectangle()
            .fill(
                ImagePaint(
                    image: Image("MathBackgroundPattern"),
                    scale: 1.0
                )
            )
            .ignoresSafeArea()
    }
}

public struct AppBackgroundPatternModifier: ViewModifier {
    public func body(content: Content) -> some View {
        content
            .background(
                AppBackgroundPatternView()
            )
    }
}

public extension View {
    /// Устанавливает повторяющийся паттерн фона math.svg
    func appBackgroundPattern() -> some View {
        modifier(AppBackgroundPatternModifier())
    }
}
