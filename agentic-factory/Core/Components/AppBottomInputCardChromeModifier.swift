//
//  AppBottomInputCardChromeModifier.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единый модификатор фона и обводки фокуса для нижних карточек рабочей области Workspace (PromptComposerView ↔ WorkspaceTerminalView — DRY / 100% Visual Parity)
//

import SwiftUI

/// Единый модификатор фона и интерактивной обводки фокуса (`AppBottomInputCardChromeModifier`)
/// для нижних карточек ввода рабочей области (`PromptComposerView` и `WorkspaceTerminalView`).
/// Гарантирует абсолютную визуальную идентичность (100% Visual Parity) при переключении `Prompt` ↔ `Terminal`.
public struct AppBottomInputCardChromeModifier: ViewModifier {
    public let isFocused: Bool
    @Environment(\.theme) private var theme

    public init(isFocused: Bool) {
        self.isFocused = isFocused
    }

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: theme.dimensions.workspacePromptCornerRadius, style: .continuous)
                    .fill(theme.surfaceSidebar)
            )
            .overlay(
                RoundedRectangle(cornerRadius: theme.dimensions.workspacePromptCornerRadius, style: .continuous)
                    .strokeBorder(
                        isFocused ? theme.textMuted : theme.borderSubtle,
                        lineWidth: theme.dimensions.dividerThickness
                    )
                    .allowsHitTesting(false)
            )
    }
}

public extension View {
    /// Применяет единое визуальное оформление карточки (фон `surfaceSidebar` и обводку `strokeBorder`)
    /// со сменой акцента обводки при активном фокусе ввода (`isFocused`).
    func appBottomInputCardChrome(isFocused: Bool) -> some View {
        modifier(AppBottomInputCardChromeModifier(isFocused: isFocused))
    }
}
