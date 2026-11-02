//
//  HoverTracking.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единый модификатор отслеживания наведения курсора с анимацией `hoverTransition` (DRY)
//

import SwiftUI

extension View {
    /// Обновляет `isHovered` при входе/выходе курсора с единой анимацией наведения.
    func trackHover(_ isHovered: Binding<Bool>) -> some View {
        onHover { hovering in
            withAnimation(AppAnimations.hoverTransition) {
                isHovered.wrappedValue = hovering
            }
        }
    }
}
